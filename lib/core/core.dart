import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'engine.dart';
import 'hardware/hardware_detector.dart';
import 'models.dart';
import 'prefs.dart';
import 'server.dart';

class LogEntry {
  LogEntry({
    required this.ts,
    required this.method,
    required this.path,
    required this.status,
    required this.ms,
    required this.client,
    this.key = '',
    this.model = '',
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.error = '',
  });
  final int ts;
  final String method, path, client, key, model, error;
  final int status, ms, promptTokens, completionTokens;

  String get kind {
    if (path.contains('/chat/') || path.endsWith('/completions')) return 'chat';
    if (path.contains('/embeddings')) return 'embeddings';
    if (path.contains('/models')) return 'models';
    return 'other';
  }

  Map<String, dynamic> toJson() => {
        'ts': ts,
        'method': method,
        'path': path,
        'status': status,
        'ms': ms,
        'client': client,
        'key': key,
        'model': model,
        'pt': promptTokens,
        'ct': completionTokens,
        'error': error,
      };
  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        ts: j['ts'] as int,
        method: j['method'] as String,
        path: j['path'] as String,
        status: j['status'] as int,
        ms: j['ms'] as int,
        client: j['client'] as String,
        key: (j['key'] as String?) ?? '',
        model: (j['model'] as String?) ?? '',
        promptTokens: (j['pt'] as int?) ?? 0,
        completionTokens: (j['ct'] as int?) ?? 0,
        error: (j['error'] as String?) ?? '',
      );
}

class Core extends ChangeNotifier {
  late Prefs prefs;
  final store = ModelStore();
  final engine = EngineClient();
  final hardware = HardwareDetector();
  late final ApiServer server = ApiServer(this);

  bool initializing = true;
  bool modelsScanning = false;
  bool hardwareDetecting = false;
  bool benchmarkRunning = false;
  String benchmarkStage = '';
  double benchmarkProgress = 0.0;

  List<ModelInfo> models = [];
  ModelInfo? loaded;
  bool loading = false;
  String? notice;

  List<ApiKey> keys = [];
  List<LogEntry> logs = [];
  final hours = <int, int>{};

  bool serverOn = false, serverBusy = false;
  String ip = '127.0.0.1';
  final downloads = <DownloadTask>[];
  int? freeDisk;

  double tokps = 0;
  final tokHist = <double>[];
  final memHist = <double>[], battHist = <double>[], cliHist = <double>[], reqHist = <double>[];
  int battery = -1;
  final clients = <String, DateTime>{};
  int _lastReq = 0, _sessionReq = 0, _tick = 0;

  final tab = ValueNotifier<int>(0);
  Timer? _ticker, _persistTimer, _notifyTimer;
  Future<void>? _loading;

  HardwareProfile? get hwProfile => hardware.profile;

  // ------------------------------------------------------------------ init
  Future<void> init() async {
    initializing = true;
    prefs = Prefs(await SharedPreferences.getInstance());
    await store.init();
    keys = prefs.keys;
    if (keys.isEmpty) {
      keys = [newKey('Default')];
      prefs.keys = keys;
    }
    logs = prefs.logsRaw.map((e) => LogEntry.fromJson((e as Map).cast<String, dynamic>())).toList();
    prefs.hours.forEach((k, v) => hours[int.parse(k)] = v as int);
    try {
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'supermobia_server',
          channelName: 'SuperMobia server',
          channelDescription: 'Keeps the local API server running in the background.',
          channelImportance: NotificationChannelImportance.LOW,
          priority: NotificationPriority.LOW,
        ),
        iosNotificationOptions: const IOSNotificationOptions(showNotification: false, playSound: false),
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.nothing(),
          allowWakeLock: true,
          allowWifiLock: true,
        ),
      );
    } catch (e) {
      debugPrint('foreground task init failed: $e');
    }
    await refreshModels();
    await refreshIp();
    // Automatically run hardware detection on startup and apply optimal thread/ctx defaults on first launch
    unawaited(detectHardware(autoConfigureIfFirstLaunch: !prefs.hwAutoConfigured));
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) => _sample());
    _sample();
    initializing = false;
    notifyListeners();
    if (prefs.autoStart) unawaited(startServer());
  }

  // ------------------------------------------------------------------ hardware detection & benchmark
  Future<HardwareProfile> detectHardware({bool autoConfigureIfFirstLaunch = false}) async {
    hardwareDetecting = true;
    notifyListeners();
    try {
      final prof = await hardware.detectAll(
        modelsDirPath: store.dir.path,
        usedByModelsBytes: modelsBytes,
        fallbackFreeBytes: freeDisk,
        defaultCtx: prefs.ctx,
      );
      if (prof.storage.availableBytes > 0) {
        freeDisk = prof.storage.availableBytes;
      }
      if (prof.system.batteryLevel >= 0) {
        battery = prof.system.batteryLevel;
      }
      if (autoConfigureIfFirstLaunch) {
        prefs.threads = prof.aiCapability.recommendedThreads;
        prefs.ctx = prof.aiCapability.recommendedContextLength;
        prefs.hwAutoConfigured = true;
      }
      return prof;
    } finally {
      hardwareDetecting = false;
      notifyListeners();
    }
  }

  Future<BenchmarkResult?> runHardwareBenchmark({ModelInfo? modelToTest}) async {
    if (benchmarkRunning) return null;
    benchmarkRunning = true;
    benchmarkStage = 'Preparing benchmark…';
    benchmarkProgress = 0.05;
    notifyListeners();
    try {
      final res = await hardware.runBenchmark(
        threads: prefs.threads,
        engine: engine,
        loadedModel: loaded,
        candidateModel: modelToTest ?? defaultModel,
        loadModelFn: (m) => loadModel(m, skipPrecheckWarning: true),
        onProgress: (stage, prog) {
          benchmarkStage = stage;
          benchmarkProgress = prog;
          notifyListeners();
        },
      );
      return res;
    } catch (e) {
      notice = 'Benchmark error: $e';
      return null;
    } finally {
      benchmarkRunning = false;
      benchmarkStage = '';
      benchmarkProgress = 0.0;
      notifyListeners();
    }
  }

  ResourceCheckResult? evaluateModelLoad(ModelInfo m) {
    final p = hwProfile;
    if (p == null) return null;
    return hardware.compatibilityEngine.checkBeforeLoad(
      model: m,
      memory: p.memory,
      system: p.system,
    );
  }

  ResourceCheckResult? evaluateModelDownload({int expectedBytes = 0, String quant = 'Q4_K_M'}) {
    final p = hwProfile;
    if (p == null) return null;
    return hardware.compatibilityEngine.checkBeforeDownload(
      expectedBytes: expectedBytes,
      storage: p.storage,
      memory: p.memory,
      system: p.system,
      defaultCtx: prefs.ctx,
      quant: quant,
    );
  }

  void completeOnboarding() {
    prefs.onboarded = true;
    notifyListeners();
  }

  ApiKey newKey(String name) {
    final r = Random.secure();
    const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final secret = 'sk-supermobia-${List.generate(32, (_) => chars[r.nextInt(chars.length)]).join()}';
    return ApiKey('k${DateTime.now().microsecondsSinceEpoch}', name, secret, DateTime.now().millisecondsSinceEpoch);
  }

  void addKey(String name) {
    keys = [...keys, newKey(name.trim().isEmpty ? 'Key ${keys.length + 1}' : name.trim())];
    prefs.keys = keys;
    notifyListeners();
  }

  void deleteKey(ApiKey k) {
    keys = keys.where((e) => e.id != k.id).toList();
    prefs.keys = keys;
    notifyListeners();
  }

  void touchKey(ApiKey k) {
    k.lastUsed = DateTime.now().millisecondsSinceEpoch;
  }

  /// Lets UI code that edits [prefs] directly refresh listeners.
  void notifyListenersPublic() => notifyListeners();

  void dismissNotice() {
    notice = null;
    notifyListeners();
  }

  void say(String msg) {
    notice = msg;
    notifyListeners();
  }

  // ------------------------------------------------------------------ derived
  String get host => prefs.share ? ip : '127.0.0.1';
  String get baseUrl => 'http://$host:${prefs.port}/v1';
  ApiKey get primaryKey => keys.first;
  String get modelLine => loading
      ? 'Loading model…'
      : loaded == null
          ? 'No model loaded'
          : '${loaded!.id} · ${loaded!.quant}';
  int get modelsBytes => models.fold(0, (a, m) => a + m.bytes);
  int get clientsOnline => clients.values.where((t) => DateTime.now().difference(t).inMinutes < 2).length;
  int get totalRequests => prefs.totalReq;

  List<double> hourSeries() {
    final nowH = DateTime.now().millisecondsSinceEpoch ~/ 3600000;
    return [for (var i = 23; i >= 0; i--) (hours[nowH - i] ?? 0).toDouble()];
  }

  // ------------------------------------------------------------------ models
  Future<void> refreshModels() async {
    modelsScanning = true;
    notifyListeners();
    try {
      models = await store.scan(prefs);
      if (loaded != null) {
        final still = models.where((m) => m.file == loaded!.file).firstOrNull;
        loaded = still;
      }
      freeDisk = await store.freeBytes() ?? hwProfile?.storage.availableBytes;
    } finally {
      modelsScanning = false;
      notifyListeners();
    }
  }

  Future<void> setModelCfg(ModelInfo m, {String? id, int? ctx}) {
    final cfg = prefs.modelCfg;
    final c = (cfg[m.file] as Map?)?.cast<String, dynamic>() ?? {};
    if (id != null) c['id'] = sanitizeId(id);
    if (ctx != null) c['ctx'] = ctx;
    cfg[m.file] = c;
    prefs.modelCfg = cfg;
    return refreshModels();
  }

  Future<void> deleteModel(ModelInfo m) async {
    if (loaded?.file == m.file) await unloadModel();
    final f = File(m.path);
    if (f.existsSync()) await f.delete();
    await refreshModels();
  }

  Future<void> loadModel(ModelInfo m, {bool skipPrecheckWarning = false}) async {
    while (_loading != null) {
      try {
        await _loading;
      } catch (_) {}
    }
    if (loaded?.file == m.file) return;

    // Refresh live memory & thermal state and perform pre-load compatibility assessment
    await hardware.refreshDynamic(
      modelsDirPath: store.dir.path,
      usedByModelsBytes: modelsBytes,
      fallbackFreeBytes: freeDisk,
      defaultCtx: prefs.ctx,
    );
    final check = evaluateModelLoad(m);
    if (check != null && !check.canProceed) {
      notice = '${check.title}: ${check.message}';
      notifyListeners();
      throw check.message;
    }
    if (!skipPrecheckWarning && check != null && check.hasWarning) {
      notice = 'Hardware Advisory (${m.id}): ${check.message}';
    }

    final f = _loading = _doLoad(m);
    try {
      await f;
    } finally {
      _loading = null;
    }
  }

  Future<void> _doLoad(ModelInfo m) async {
    loading = true;
    loaded = null;
    notifyListeners();
    try {
      final optimalThreads = prefs.threads.clamp(1, hwProfile?.cpu.availableCores ?? 16);
      await engine.load(m.path, nCtx: m.ctx, threads: optimalThreads);
      loaded = m;
      prefs.lastModel = m.file;
      tokps = 0;
    } catch (e) {
      notice = 'Could not load ${m.id}: $e';
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> unloadModel() async {
    while (_loading != null) {
      try {
        await _loading;
      } catch (_) {}
    }
    await engine.unload();
    loaded = null;
    notifyListeners();
  }

  ModelInfo? get defaultModel {
    if (models.isEmpty) return null;
    return models.where((m) => m.file == prefs.lastModel).firstOrNull ?? models.first;
  }

  /// Resolves the model a request wants, loading/switching if allowed. Throws [ApiError].
  Future<ModelInfo> ensureModel(String? want) async {
    while (_loading != null) {
      try {
        await _loading;
      } catch (_) {}
    }
    want = want?.trim();
    if (models.isEmpty) throw ApiError(503, 'No model is installed on this device. Import or download a GGUF model in the app.', code: 'model_not_found');
    ModelInfo? named;
    if (want != null && want.isNotEmpty) {
      final query = want;
      final sanitized = sanitizeId(query);
      named = models.where((m) => m.id == query || m.file == query || m.id == sanitized).firstOrNull;
    }
    ModelInfo target;
    if (named != null && loaded?.file != named.file && prefs.autoSwitch) {
      target = named;
    } else {
      target = loaded ?? named ?? defaultModel!;
    }
    if (loaded?.file != target.file) {
      try {
        await loadModel(target);
      } catch (e) {
        throw ApiError(500, 'Failed to load model ${target.id}: $e', code: 'model_load_failed');
      }
    }
    return loaded ?? target;
  }

  // ------------------------------------------------------------------ inference
  Future<({String prompt, List<String> stops})> buildPrompt(List<Map<String, String>> msgs) async {
    String? p;
    try {
      p = await engine.template(msgs);
    } catch (_) {}
    if (p != null) return (prompt: p, stops: const <String>[]);
    final b = StringBuffer();
    for (final m in msgs) {
      b.write('<|im_start|>${m['role']}\n${m['content']}<|im_end|>\n');
    }
    b.write('<|im_start|>assistant\n');
    return (prompt: b.toString(), stops: const ['<|im_end|>']);
  }

  Stream<GenEvent> chatStream(
    List<Map<String, String>> msgs, {
    double temp = 0.7,
    double topP = 0.95,
    int topK = 40,
    int maxTokens = 0,
    double repeat = 1.0,
    double freq = 0,
    double pres = 0,
    int seed = 0xFFFFFFFF,
    List<String> stop = const [],
  }) async* {
    final b = await buildPrompt(msgs);
    yield* generate(GenParams(
      prompt: b.prompt,
      maxTokens: maxTokens,
      temp: temp,
      topP: topP,
      topK: topK,
      repeat: repeat,
      freq: freq,
      pres: pres,
      seed: seed,
      stop: [...stop, ...b.stops],
    ));
  }

  Stream<GenEvent> generate(GenParams p) async* {
    await for (final e in engine.generate(p)) {
      if (e is GenDone && e.completionTokens > 2 && e.finish != 'cancelled') {
        tokps = e.tokPerSec;
        tokHist.add(tokps);
        if (tokHist.length > 60) tokHist.removeAt(0);
        _notifySoon();
      }
      yield e;
    }
  }

  // ------------------------------------------------------------------ downloads / import
  void download(String url, {String? name, int expectedBytes = 0}) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      notice = 'Enter a valid http(s) link to a .gguf file.';
      notifyListeners();
      return;
    }
    var file = ModelStore.safeFileName(name ?? (uri.pathSegments.isEmpty ? 'model.gguf' : uri.pathSegments.last));
    if (!file.toLowerCase().endsWith('.gguf')) {
      notice = 'The link must point to a .gguf file.';
      notifyListeners();
      return;
    }

    // Pre-download storage & memory compatibility check via ModelCompatibilityEngine
    final dlCheck = evaluateModelDownload(expectedBytes: expectedBytes);
    if (dlCheck != null && !dlCheck.canProceed) {
      notice = '${dlCheck.title}: ${dlCheck.message}';
      notifyListeners();
      return;
    }
    if (dlCheck != null && dlCheck.hasWarning) {
      notice = dlCheck.message;
    }

    final existing = downloads.where((d) => d.file == file && d.status != 'done' && d.status != 'error').firstOrNull;
    if (existing != null) return;
    final t = DownloadTask(url.trim(), file, store.dir, prefs.hfToken, () {
      notifyListeners();
    });
    downloads.insert(0, t);
    t.run().then((_) => refreshModels());
    notifyListeners();
  }

  void resumeDownload(DownloadTask t) {
    t.run().then((_) => refreshModels());
  }

  Future<void> removeDownload(DownloadTask t) async {
    await t.remove();
    downloads.remove(t);
    notifyListeners();
  }

  Future<String> importPicked(String path) async {
    final name = await store.importFile(path);
    await refreshModels();
    return name;
  }

  // ------------------------------------------------------------------ server
  Future<void> refreshIp() async {
    try {
      final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
      final all = [for (final i in ifs) ...i.addresses.map((a) => a.address)];
      String? pick(bool Function(String) f) => all.where(f).firstOrNull;
      ip = pick((a) => a.startsWith('192.168.')) ??
          pick((a) => a.startsWith('10.')) ??
          pick((a) => RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(a)) ??
          (all.isNotEmpty ? all.first : '127.0.0.1');
    } catch (_) {
      ip = '127.0.0.1';
    }
  }

  Future<void> startServer() async {
    if (serverOn || serverBusy) return;
    serverBusy = true;
    notifyListeners();
    try {
      await refreshIp();
      await server.start(prefs.port, lan: prefs.share);
      serverOn = true;
      await _fgStart();
      final m = defaultModel;
      if (loaded == null && m != null) {
        unawaited(loadModel(m).catchError((_) {}));
      }
    } catch (e) {
      notice = 'Could not start the server on port ${prefs.port}: $e';
    } finally {
      serverBusy = false;
      notifyListeners();
    }
  }

  Future<void> stopServer() async {
    if (!serverOn || serverBusy) return;
    serverBusy = true;
    notifyListeners();
    try {
      await server.stop();
    } finally {
      serverOn = false;
      serverBusy = false;
      await _fgStop();
      notifyListeners();
    }
  }

  Future<void> restartServerIfRunning() async {
    if (!serverOn) return;
    await stopServer();
    await startServer();
  }

  Future<void> _fgStart() async {
    if (!prefs.keepBg) return;
    try {
      final perm = await FlutterForegroundTask.checkNotificationPermission();
      if (perm != NotificationPermission.granted) await FlutterForegroundTask.requestNotificationPermission();
      if (await FlutterForegroundTask.isRunningService) return;
      await FlutterForegroundTask.startService(
        serviceId: 4242,
        notificationTitle: 'SuperMobia is serving',
        notificationText: baseUrl,
      );
    } catch (e) {
      debugPrint('foreground service failed: $e');
    }
  }

  Future<void> _fgStop() async {
    try {
      if (await FlutterForegroundTask.isRunningService) await FlutterForegroundTask.stopService();
    } catch (_) {}
  }

  Future<void> requestBatteryExemption() async {
    try {
      if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
      }
    } catch (e) {
      notice = 'Could not open battery settings: $e';
      notifyListeners();
    }
  }

  // ------------------------------------------------------------------ stats / logs
  void record(LogEntry e) {
    logs.insert(0, e);
    if (logs.length > 500) logs.removeLast();
    prefs.totalReq = prefs.totalReq + 1;
    _sessionReq++;
    final h = e.ts ~/ 3600000;
    hours[h] = (hours[h] ?? 0) + 1;
    clients[e.client] = DateTime.now();
    _persistSoon();
    _notifySoon();
  }

  void clearLogs() {
    logs.clear();
    _persistSoon();
    notifyListeners();
  }

  void _persistSoon() {
    _persistTimer ??= Timer(const Duration(seconds: 3), () {
      _persistTimer = null;
      prefs.logsRaw = logs.take(200).map((e) => e.toJson()).toList();
      final nowH = DateTime.now().millisecondsSinceEpoch ~/ 3600000;
      hours.removeWhere((k, _) => k < nowH - 48);
      prefs.hours = hours.map((k, v) => MapEntry('$k', v));
    });
  }

  void _notifySoon() {
    _notifyTimer ??= Timer(const Duration(milliseconds: 400), () {
      _notifyTimer = null;
      notifyListeners();
    });
  }

  void _push(List<double> l, double v) {
    l.add(v);
    if (l.length > 36) l.removeAt(0);
  }

  Future<void> _sample() async {
    _tick++;
    _push(memHist, ProcessInfo.currentRss / 1e9);
    _push(cliHist, clientsOnline.toDouble());
    _push(reqHist, (_sessionReq - _lastReq).toDouble());
    _lastReq = _sessionReq;
    if (_tick % 6 == 1) {
      try {
        await hardware.refreshDynamic(
          modelsDirPath: store.dir.path,
          usedByModelsBytes: modelsBytes,
          fallbackFreeBytes: freeDisk,
          defaultCtx: prefs.ctx,
        );
        final sys = hwProfile?.system;
        if (sys != null && sys.batteryLevel >= 0) {
          battery = sys.batteryLevel;
          _push(battHist, battery.toDouble());
          if (serverOn && prefs.lowBatt && !sys.batteryCharging && battery >= 0 && battery <= prefs.lowBattPct) {
            notice = 'Server stopped: battery is at $battery%.';
            await stopServer();
          }
        } else {
          final b = Battery();
          battery = await b.batteryLevel;
          _push(battHist, battery.toDouble());
          final st = await b.batteryState;
          final charging = st == BatteryState.charging || st == BatteryState.full;
          if (serverOn && prefs.lowBatt && !charging && battery >= 0 && battery <= prefs.lowBattPct) {
            notice = 'Server stopped: battery is at $battery%.';
            await stopServer();
          }
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}

final core = Core();
