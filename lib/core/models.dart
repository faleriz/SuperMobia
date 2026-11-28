import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'prefs.dart';

class ModelInfo {
  ModelInfo({required this.file, required this.path, required this.bytes, required this.id, required this.ctx, required this.modified});
  final String file, path;
  final int bytes;
  String id;
  int ctx;
  final DateTime modified;

  String get format => 'GGUF';
  String get quant {
    final m = RegExp(r'(IQ\d_[A-Z0-9_]+|Q\d_[A-Z0-9_]+|Q\d|BF16|F16|F32)', caseSensitive: false).firstMatch(file);
    return m == null ? 'GGUF' : m.group(1)!.toUpperCase();
  }

  String get size => fmtBytes(bytes);
}

String fmtBytes(num b) {
  if (b >= 1e9) return '${(b / 1e9).toStringAsFixed(1)} GB';
  if (b >= 1e6) return '${(b / 1e6).toStringAsFixed(0)} MB';
  if (b >= 1e3) return '${(b / 1e3).toStringAsFixed(0)} KB';
  return '${b.toInt()} B';
}

String sanitizeId(String s) {
  final r = s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9._-]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return r.isEmpty ? 'model' : r;
}

Future<bool> isGguf(File f) async {
  try {
    final raf = await f.open();
    final head = await raf.read(4);
    await raf.close();
    return head.length == 4 && head[0] == 0x47 && head[1] == 0x47 && head[2] == 0x55 && head[3] == 0x46;
  } catch (_) {
    return false;
  }
}

class ModelStore {
  late Directory dir;

  Future<void> init() async {
    final base = await getApplicationSupportDirectory();
    dir = Directory('${base.path}/models');
    await dir.create(recursive: true);
  }

  Future<List<ModelInfo>> scan(Prefs p) async {
    final cfg = p.modelCfg;
    final out = <ModelInfo>[];
    final used = <String>{};
    final entries = await dir.list().toList();
    final files = entries.whereType<File>().where((f) => f.path.toLowerCase().endsWith('.gguf')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final name = f.uri.pathSegments.last;
      final c = (cfg[name] as Map?)?.cast<String, dynamic>() ?? {};
      var id = (c['id'] as String?) ?? sanitizeId(name.replaceAll(RegExp(r'\.gguf$', caseSensitive: false), ''));
      while (!used.add(id)) {
        id = '$id-2';
      }
      out.add(ModelInfo(
        file: name,
        path: f.path,
        bytes: await f.length(),
        id: id,
        ctx: (c['ctx'] as int?) ?? p.ctx,
        modified: await f.lastModified(),
      ));
    }
    return out;
  }

  /// Moves a picked file into the model folder. Returns the final file name.
  Future<String> importFile(String srcPath) async {
    final src = File(srcPath);
    var name = src.uri.pathSegments.last;
    if (!name.toLowerCase().endsWith('.gguf')) throw 'Only .gguf files are supported.';
    if (!await isGguf(src)) throw 'This file is not a valid GGUF model.';
    name = safeFileName(name);
    final dest = File('${dir.path}/$name');
    if (dest.existsSync()) await dest.delete();
    try {
      await src.rename(dest.path);
    } catch (_) {
      await src.copy(dest.path);
      await src.delete();
    }
    return name;
  }

  static String safeFileName(String n) => n.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');

  Future<int?> freeBytes() async {
    try {
      final r = await Process.run('df', ['-k', dir.path]);
      final lines = (r.stdout as String).trim().split('\n');
      final t = lines.last.trim().split(RegExp(r'\s+'));
      if (t.length < 5) return null;
      return int.parse(t[t.length - 3]) * 1024;
    } catch (_) {
      return null;
    }
  }
}

class DownloadTask {
  DownloadTask(this.url, this.file, this.dir, this.token, this.onChange);
  final String url, file;
  final Directory dir;
  final String token;
  final void Function() onChange;

  int received = 0, total = 0;
  String status = 'queued'; // queued | downloading | paused | done | error
  String? error;
  bool _stop = false;
  HttpClient? _client;
  DateTime _lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

  double get progress => total > 0 ? received / total : 0;
  bool get active => status == 'downloading' || status == 'queued';

  void pause() {
    _stop = true;
    _client?.close(force: true);
  }

  Future<void> remove() async {
    pause();
    final part = File('${dir.path}/$file.part');
    // give the writer a moment to release the file
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (part.existsSync()) await part.delete();
  }

  Future<void> run() async {
    _stop = false;
    status = 'downloading';
    error = null;
    onChange();
    final part = File('${dir.path}/$file.part');
    var start = part.existsSync() ? part.lengthSync() : 0;
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    _client = c;
    RandomAccessFile? raf;
    try {
      final uri = Uri.parse(url);
      final req = await c.getUrl(uri);
      if (token.isNotEmpty && uri.host.endsWith('huggingface.co')) req.headers.set('Authorization', 'Bearer $token');
      if (start > 0) req.headers.set('Range', 'bytes=$start-');
      final res = await req.close();
      if (res.statusCode == 416) {
        start = 0;
        if (part.existsSync()) await part.delete();
        throw 'Server rejected resume, tap resume again to restart the download.';
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        throw 'HTTP ${res.statusCode}: this model needs a Hugging Face token (Settings) and accepted license terms.';
      }
      if (res.statusCode != 200 && res.statusCode != 206) throw 'HTTP ${res.statusCode}';
      final resumed = res.statusCode == 206 && start > 0;
      if (!resumed) start = 0;
      received = start;
      total = res.contentLength >= 0 ? start + res.contentLength : 0;
      raf = await part.open(mode: resumed ? FileMode.append : FileMode.write);
      await for (final chunk in res) {
        await raf.writeFrom(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(_lastNotify).inMilliseconds > 500) {
          _lastNotify = now;
          onChange();
        }
        if (_stop) break;
      }
      await raf.close();
      raf = null;
      if (_stop) {
        status = 'paused';
        return;
      }
      if (!await isGguf(part)) {
        await part.delete();
        throw 'Downloaded file is not a GGUF model.';
      }
      final dest = File('${dir.path}/$file');
      if (dest.existsSync()) await dest.delete();
      await part.rename(dest.path);
      status = 'done';
    } catch (e) {
      if (_stop) {
        status = 'paused';
      } else {
        status = 'error';
        error = '$e';
      }
    } finally {
      try {
        await raf?.close();
      } catch (_) {}
      c.close(force: true);
      _client = null;
      onChange();
    }
  }
}
