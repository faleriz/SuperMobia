import '../engine.dart';
import '../models.dart';
import 'ai_capability_analyzer.dart';
import 'android_system_detector.dart';
import 'cpu_detector.dart';
import 'gpu_detector.dart';
import 'hardware_benchmark.dart';
import 'hardware_models.dart';
import 'memory_detector.dart';
import 'model_compatibility_engine.dart';
import 'native_bridge.dart';
import 'npu_detector.dart';
import 'storage_detector.dart';

export 'ai_capability_analyzer.dart';
export 'android_system_detector.dart';
export 'cpu_detector.dart';
export 'gpu_detector.dart';
export 'hardware_benchmark.dart';
export 'hardware_models.dart';
export 'memory_detector.dart';
export 'model_compatibility_engine.dart';
export 'npu_detector.dart';
export 'storage_detector.dart';

/// Module: HardwareDetector
/// Orchestrates automatic hardware detection across all subsystem detectors
/// (CPUDetector, GPUDetector, MemoryDetector, StorageDetector, NPUDetector,
/// AndroidSystemDetector), runs AICapabilityAnalyzer and ModelCompatibilityEngine,
/// and exposes a unified HardwareProfile to the SuperAPI Model Engine.
class HardwareDetector {
  final CPUDetector cpuDetector = CPUDetector();
  final GPUDetector gpuDetector = GPUDetector();
  final MemoryDetector memoryDetector = MemoryDetector();
  final StorageDetector storageDetector = StorageDetector();
  final NPUDetector npuDetector = NPUDetector();
  final AndroidSystemDetector systemDetector = AndroidSystemDetector();
  final AICapabilityAnalyzer capabilityAnalyzer = AICapabilityAnalyzer();
  final ModelCompatibilityEngine compatibilityEngine = ModelCompatibilityEngine();
  final HardwareBenchmark benchmark = HardwareBenchmark();

  HardwareProfile? profile;
  bool detecting = false;

  /// Performs a full hardware scan across native Android APIs, NDK C++ FFI probes,
  /// and kernel sysfs/procfs telemetry. Never crashes if a specification is unavailable.
  Future<HardwareProfile> detectAll({
    String? modelsDirPath,
    int usedByModelsBytes = 0,
    int? fallbackFreeBytes,
    int defaultCtx = 4096,
  }) async {
    detecting = true;
    try {
      final allPlatform = await NativeHardwareBridge.invokeAll();
      final cppProbe = NativeHardwareBridge.probeCpp();

      final cpuMap = (allPlatform['cpu'] as Map?)?.cast<String, dynamic>();
      final gpuMap = (allPlatform['gpu'] as Map?)?.cast<String, dynamic>();
      final memMap = (allPlatform['memory'] as Map?)?.cast<String, dynamic>();
      final stoMap = (allPlatform['storage'] as Map?)?.cast<String, dynamic>();
      final npuMap = (allPlatform['npu'] as Map?)?.cast<String, dynamic>();
      final sysMap = (allPlatform['system'] as Map?)?.cast<String, dynamic>();

      final results = await Future.wait<Object>([
        cpuDetector.detect(platformData: cpuMap, cppData: cppProbe),
        gpuDetector.detect(platformData: gpuMap, cppData: cppProbe),
        memoryDetector.detect(platformData: memMap),
        storageDetector.detect(
          platformData: stoMap,
          modelsDirPath: modelsDirPath,
          usedByModelsBytes: usedByModelsBytes,
          fallbackFreeBytes: fallbackFreeBytes,
        ),
        systemDetector.detect(platformData: sysMap),
      ]);

      final cpu = results[0] as CPUInfo;
      final gpu = results[1] as GPUInfo;
      final memory = results[2] as MemoryInfo;
      final storage = results[3] as StorageInfo;
      final system = results[4] as AndroidSystemInfo;

      final npu = await npuDetector.detect(
        platformData: npuMap,
        cppData: cppProbe,
        socName: cpu.socName,
        gpuVulkanSupported: gpu.vulkanSupported,
      );

      final aiCap = capabilityAnalyzer.analyze(
        cpu: cpu,
        gpu: gpu,
        memory: memory,
        storage: storage,
        npu: npu,
        system: system,
      );

      final recs = compatibilityEngine.buildRecommendations(
        cpu: cpu,
        memory: memory,
        storage: storage,
        system: system,
        defaultCtx: defaultCtx,
      );

      final built = HardwareProfile(
        detectedAt: DateTime.now(),
        cpu: cpu,
        gpu: gpu,
        memory: memory,
        storage: storage,
        npu: npu,
        system: system,
        aiCapability: aiCap,
        recommendations: recs,
        lastBenchmark: profile?.lastBenchmark,
      );
      profile = built;
      return built;
    } finally {
      detecting = false;
    }
  }

  /// Fast refresh of dynamic telemetry (RAM, Storage, Battery, Thermal Status)
  /// without re-creating the EGL context.
  Future<HardwareProfile?> refreshDynamic({
    String? modelsDirPath,
    int usedByModelsBytes = 0,
    int? fallbackFreeBytes,
    int defaultCtx = 4096,
  }) async {
    final cur = profile;
    if (cur == null) {
      return detectAll(
        modelsDirPath: modelsDirPath,
        usedByModelsBytes: usedByModelsBytes,
        fallbackFreeBytes: fallbackFreeBytes,
        defaultCtx: defaultCtx,
      );
    }
    try {
      final mem = await memoryDetector.detect();
      final sto = await storageDetector.detect(
        modelsDirPath: modelsDirPath,
        usedByModelsBytes: usedByModelsBytes,
        fallbackFreeBytes: fallbackFreeBytes,
      );
      final tbMap = await NativeHardwareBridge.invokeThermalAndBattery();
      final sys = AndroidSystemInfo(
        androidVersion: cur.system.androidVersion,
        apiLevel: cur.system.apiLevel,
        securityPatch: cur.system.securityPatch,
        manufacturer: cur.system.manufacturer,
        brand: cur.system.brand,
        model: cur.system.model,
        deviceCodename: cur.system.deviceCodename,
        buildArchitecture: cur.system.buildArchitecture,
        supportedAbis: cur.system.supportedAbis,
        supported64BitAbis: cur.system.supported64BitAbis,
        batteryLevel: (tbMap['batteryLevel'] as num?)?.toInt() ?? cur.system.batteryLevel,
        batteryCharging: (tbMap['batteryCharging'] as bool?) ?? cur.system.batteryCharging,
        batteryStatus: (tbMap['batteryStatus'] as String?) ?? cur.system.batteryStatus,
        batteryTempC: (tbMap['batteryTempC'] as num?)?.toDouble() ?? cur.system.batteryTempC,
        batteryVoltageMv: (tbMap['batteryVoltageMv'] as num?)?.toInt() ?? cur.system.batteryVoltageMv,
        thermalStatusCode: (tbMap['thermalStatusCode'] as num?)?.toInt() ?? cur.system.thermalStatusCode,
        thermalStatusLabel: (tbMap['thermalStatusLabel'] as String?) ?? cur.system.thermalStatusLabel,
        status: cur.system.status,
        limitations: cur.system.limitations,
      );
      final aiCap = capabilityAnalyzer.analyze(
        cpu: cur.cpu,
        gpu: cur.gpu,
        memory: mem,
        storage: sto,
        npu: cur.npu,
        system: sys,
      );
      final recs = compatibilityEngine.buildRecommendations(
        cpu: cur.cpu,
        memory: mem,
        storage: sto,
        system: sys,
        defaultCtx: defaultCtx,
      );
      final updated = cur.copyWith(
        memory: mem,
        storage: sto,
        system: sys,
        aiCapability: aiCap,
        recommendations: recs,
      );
      profile = updated;
      return updated;
    } catch (_) {
      return cur;
    }
  }

  /// Executes the optional Hardware Performance Benchmark and attaches the
  /// measured results to [profile].
  Future<BenchmarkResult> runBenchmark({
    required int threads,
    required EngineClient engine,
    ModelInfo? loadedModel,
    ModelInfo? candidateModel,
    required Future<void> Function(ModelInfo) loadModelFn,
    void Function(String stage, double progress)? onProgress,
  }) async {
    final res = await benchmark.run(
      threads: threads,
      engine: engine,
      loadedModel: loadedModel,
      candidateModel: candidateModel,
      loadModelFn: loadModelFn,
      onProgress: onProgress,
    );
    if (profile != null) {
      profile = profile!.copyWith(lastBenchmark: res);
    }
    return res;
  }
}
