// Unified data models and status definitions for the SuperAPI Automatic
// Hardware Detection & AI Capability Assessment System.

enum CapabilityStatus {
  supported('Supported'),
  partiallySupported('Partially Supported'),
  unsupported('Unsupported'),
  notDetected('Not Detected'),
  unknown('Unknown');

  final String label;
  const CapabilityStatus(this.label);
}

class CpuClusterInfo {
  final String role;
  final int cores;
  final String coreIds;
  final int minFreqMhz;
  final int maxFreqMhz;
  final String microarch;

  const CpuClusterInfo({
    required this.role,
    required this.cores,
    required this.coreIds,
    required this.minFreqMhz,
    required this.maxFreqMhz,
    required this.microarch,
  });

  String get freqRange {
    if (maxFreqMhz <= 0) return 'Not Detected';
    if (minFreqMhz > 0 && minFreqMhz != maxFreqMhz) {
      return '$minFreqMhz – $maxFreqMhz MHz (${(maxFreqMhz / 1000).toStringAsFixed(2)} GHz)';
    }
    return '$maxFreqMhz MHz (${(maxFreqMhz / 1000).toStringAsFixed(2)} GHz)';
  }

  Map<String, dynamic> toJson() => {
        'role': role,
        'cores': cores,
        'coreIds': coreIds,
        'minFreqMhz': minFreqMhz,
        'maxFreqMhz': maxFreqMhz,
        'microarch': microarch,
      };
}

class CPUInfo {
  final String manufacturer;
  final String model;
  final String socName;
  final String architecture;
  final int availableCores;
  final int performanceCores;
  final int efficiencyCores;
  final List<CpuClusterInfo> clusters;
  final int minFreqMhz;
  final int maxFreqMhz;
  final List<String> instructionSets;
  final bool hasNeon;
  final bool hasFp16;
  final bool hasDotProd;
  final bool hasI8mm;
  final bool hasSve;
  final bool hasBf16;
  final CapabilityStatus status;
  final String supportedAcceleration;
  final String limitations;

  const CPUInfo({
    required this.manufacturer,
    required this.model,
    required this.socName,
    required this.architecture,
    required this.availableCores,
    required this.performanceCores,
    required this.efficiencyCores,
    required this.clusters,
    required this.minFreqMhz,
    required this.maxFreqMhz,
    required this.instructionSets,
    required this.hasNeon,
    required this.hasFp16,
    required this.hasDotProd,
    required this.hasI8mm,
    required this.hasSve,
    required this.hasBf16,
    required this.status,
    required this.supportedAcceleration,
    required this.limitations,
  });

  String get freqSummary {
    if (maxFreqMhz <= 0) return 'Not Detected';
    if (minFreqMhz > 0 && minFreqMhz != maxFreqMhz) {
      return '${(minFreqMhz / 1000).toStringAsFixed(2)} – ${(maxFreqMhz / 1000).toStringAsFixed(2)} GHz';
    }
    return 'Up to ${(maxFreqMhz / 1000).toStringAsFixed(2)} GHz';
  }

  String get topologySummary {
    if (clusters.isEmpty) return '$availableCores cores (uniform/unclustered topology)';
    return clusters.map((c) => '${c.cores}× ${c.microarch.isNotEmpty ? c.microarch : c.role} @ ${(c.maxFreqMhz / 1000).toStringAsFixed(2)} GHz').join(' + ');
  }

  Map<String, dynamic> toJson() => {
        'manufacturer': manufacturer,
        'model': model,
        'socName': socName,
        'architecture': architecture,
        'availableCores': availableCores,
        'performanceCores': performanceCores,
        'efficiencyCores': efficiencyCores,
        'clusters': clusters.map((c) => c.toJson()).toList(),
        'minFreqMhz': minFreqMhz,
        'maxFreqMhz': maxFreqMhz,
        'instructionSets': instructionSets,
        'hasNeon': hasNeon,
        'hasFp16': hasFp16,
        'hasDotProd': hasDotProd,
        'hasI8mm': hasI8mm,
        'hasSve': hasSve,
        'hasBf16': hasBf16,
        'status': status.label,
        'supportedAcceleration': supportedAcceleration,
        'limitations': limitations,
      };
}

class GPUInfo {
  final String manufacturer;
  final String model;
  final String openGlEsVersion;
  final bool vulkanSupported;
  final String vulkanVersion;
  final bool vulkanComputeSupported;
  final bool openClAvailable;
  final int extensionCount;
  final List<String> extensionsSample;
  final String computeCapabilities;
  final List<String> compatibleBackends;
  final CapabilityStatus hardwareStatus;
  final CapabilityStatus runtimeOffloadStatus;
  final String supportedAcceleration;
  final String limitations;

  const GPUInfo({
    required this.manufacturer,
    required this.model,
    required this.openGlEsVersion,
    required this.vulkanSupported,
    required this.vulkanVersion,
    required this.vulkanComputeSupported,
    required this.openClAvailable,
    required this.extensionCount,
    required this.extensionsSample,
    required this.computeCapabilities,
    required this.compatibleBackends,
    required this.hardwareStatus,
    required this.runtimeOffloadStatus,
    required this.supportedAcceleration,
    required this.limitations,
  });

  Map<String, dynamic> toJson() => {
        'manufacturer': manufacturer,
        'model': model,
        'openGlEsVersion': openGlEsVersion,
        'vulkanSupported': vulkanSupported,
        'vulkanVersion': vulkanVersion,
        'vulkanComputeSupported': vulkanComputeSupported,
        'openClAvailable': openClAvailable,
        'extensionCount': extensionCount,
        'computeCapabilities': computeCapabilities,
        'compatibleBackends': compatibleBackends,
        'hardwareStatus': hardwareStatus.label,
        'runtimeOffloadStatus': runtimeOffloadStatus.label,
        'supportedAcceleration': supportedAcceleration,
        'limitations': limitations,
      };
}

class MemoryInfo {
  final int totalBytes;
  final int availableBytes;
  final int usedBytes;
  final int thresholdBytes;
  final bool isLowMemory;
  final int swapTotalBytes;
  final int swapFreeBytes;
  final String memoryPressure; // Low | Moderate | High | Critical
  final int recommendedAiBudgetBytes;
  final CapabilityStatus status;
  final String supportedAcceleration;
  final String limitations;

  const MemoryInfo({
    required this.totalBytes,
    required this.availableBytes,
    required this.usedBytes,
    required this.thresholdBytes,
    required this.isLowMemory,
    required this.swapTotalBytes,
    required this.swapFreeBytes,
    required this.memoryPressure,
    required this.recommendedAiBudgetBytes,
    required this.status,
    required this.supportedAcceleration,
    required this.limitations,
  });

  double get totalGb => totalBytes / 1e9;
  double get availableGb => availableBytes / 1e9;
  double get usedGb => usedBytes / 1e9;
  double get budgetGb => recommendedAiBudgetBytes / 1e9;
  double get usedFraction => totalBytes > 0 ? (usedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  Map<String, dynamic> toJson() => {
        'totalBytes': totalBytes,
        'availableBytes': availableBytes,
        'usedBytes': usedBytes,
        'thresholdBytes': thresholdBytes,
        'isLowMemory': isLowMemory,
        'memoryPressure': memoryPressure,
        'recommendedAiBudgetBytes': recommendedAiBudgetBytes,
        'status': status.label,
        'supportedAcceleration': supportedAcceleration,
        'limitations': limitations,
      };
}

class StorageInfo {
  final int totalBytes;
  final int availableBytes;
  final int freeForModelsBytes;
  final int usedByModelsBytes;
  final String storageType;
  final CapabilityStatus status;
  final String supportedAcceleration;
  final String limitations;

  const StorageInfo({
    required this.totalBytes,
    required this.availableBytes,
    required this.freeForModelsBytes,
    required this.usedByModelsBytes,
    required this.storageType,
    required this.status,
    required this.supportedAcceleration,
    required this.limitations,
  });

  double get totalGb => totalBytes / 1e9;
  double get availableGb => availableBytes / 1e9;
  double get freeForModelsGb => freeForModelsBytes / 1e9;

  Map<String, dynamic> toJson() => {
        'totalBytes': totalBytes,
        'availableBytes': availableBytes,
        'freeForModelsBytes': freeForModelsBytes,
        'usedByModelsBytes': usedByModelsBytes,
        'storageType': storageType,
        'status': status.label,
        'supportedAcceleration': supportedAcceleration,
        'limitations': limitations,
      };
}

class NPUDriverDevice {
  final String name;
  final int typeCode; // 1=CPU, 2=GPU, 3=OTHER, 4=ACCELERATOR
  final String version;
  final int featureLevel;

  const NPUDriverDevice({
    required this.name,
    required this.typeCode,
    required this.version,
    required this.featureLevel,
  });

  String get typeLabel {
    switch (typeCode) {
      case 4:
        return name == 'nnapi-reference' ? 'Reference Fallback' : 'Dedicated NPU / Accelerator';
      case 2:
        return 'GPU Driver';
      case 1:
        return 'CPU Driver';
      default:
        return 'Other / Vendor Driver';
    }
  }

  bool get isDedicatedAccelerator => typeCode == 4 && name != 'nnapi-reference';

  Map<String, dynamic> toJson() => {
        'name': name,
        'typeCode': typeCode,
        'typeLabel': typeLabel,
        'version': version,
        'featureLevel': featureLevel,
      };
}

class NPUInfo {
  final String hardwareName;
  final bool dedicatedNpuDetected;
  final bool nnapiAvailable;
  final bool nnapiDeprecated;
  final List<NPUDriverDevice> nnapiDevices;
  final List<String> vendorAccelerators;
  final List<String> supportedDelegates;
  final CapabilityStatus hardwareStatus;
  final CapabilityStatus runtimeStatus;
  final String supportedAcceleration;
  final String limitations;

  const NPUInfo({
    required this.hardwareName,
    required this.dedicatedNpuDetected,
    required this.nnapiAvailable,
    required this.nnapiDeprecated,
    required this.nnapiDevices,
    required this.vendorAccelerators,
    required this.supportedDelegates,
    required this.hardwareStatus,
    required this.runtimeStatus,
    required this.supportedAcceleration,
    required this.limitations,
  });

  Map<String, dynamic> toJson() => {
        'hardwareName': hardwareName,
        'dedicatedNpuDetected': dedicatedNpuDetected,
        'nnapiAvailable': nnapiAvailable,
        'nnapiDeprecated': nnapiDeprecated,
        'nnapiDevices': nnapiDevices.map((d) => d.toJson()).toList(),
        'vendorAccelerators': vendorAccelerators,
        'supportedDelegates': supportedDelegates,
        'hardwareStatus': hardwareStatus.label,
        'runtimeStatus': runtimeStatus.label,
        'supportedAcceleration': supportedAcceleration,
        'limitations': limitations,
      };
}

class AndroidSystemInfo {
  final String androidVersion;
  final int apiLevel;
  final String securityPatch;
  final String manufacturer;
  final String brand;
  final String model;
  final String deviceCodename;
  final String buildArchitecture;
  final List<String> supportedAbis;
  final List<String> supported64BitAbis;
  final int batteryLevel;
  final bool batteryCharging;
  final String batteryStatus;
  final double batteryTempC;
  final int batteryVoltageMv;
  final int thermalStatusCode;
  final String thermalStatusLabel;
  final CapabilityStatus status;
  final String limitations;

  const AndroidSystemInfo({
    required this.androidVersion,
    required this.apiLevel,
    required this.securityPatch,
    required this.manufacturer,
    required this.brand,
    required this.model,
    required this.deviceCodename,
    required this.buildArchitecture,
    required this.supportedAbis,
    required this.supported64BitAbis,
    required this.batteryLevel,
    required this.batteryCharging,
    required this.batteryStatus,
    required this.batteryTempC,
    required this.batteryVoltageMv,
    required this.thermalStatusCode,
    required this.thermalStatusLabel,
    required this.status,
    required this.limitations,
  });

  bool get is64Bit => supported64BitAbis.isNotEmpty || buildArchitecture.contains('64') || buildArchitecture.contains('aarch64');
  bool get isThermalThrottling => thermalStatusCode >= 2 || batteryTempC >= 41.0;

  Map<String, dynamic> toJson() => {
        'androidVersion': androidVersion,
        'apiLevel': apiLevel,
        'manufacturer': manufacturer,
        'brand': brand,
        'model': model,
        'deviceCodename': deviceCodename,
        'buildArchitecture': buildArchitecture,
        'supportedAbis': supportedAbis,
        'batteryLevel': batteryLevel,
        'batteryCharging': batteryCharging,
        'batteryStatus': batteryStatus,
        'batteryTempC': batteryTempC,
        'thermalStatusCode': thermalStatusCode,
        'thermalStatusLabel': thermalStatusLabel,
        'status': status.label,
        'limitations': limitations,
      };
}

class FormatRuntimeAssessment {
  final String format; // GGUF | ONNX | TFLite
  final String runtimeName;
  final CapabilityStatus status;
  final bool runtimeInstalled;
  final String activeBackend;
  final String notes;

  const FormatRuntimeAssessment({
    required this.format,
    required this.runtimeName,
    required this.status,
    required this.runtimeInstalled,
    required this.activeBackend,
    required this.notes,
  });

  Map<String, dynamic> toJson() => {
        'format': format,
        'runtimeName': runtimeName,
        'status': status.label,
        'runtimeInstalled': runtimeInstalled,
        'activeBackend': activeBackend,
        'notes': notes,
      };
}

class ModelTierAssessment {
  final String parameterTier; // e.g. "0.5B – 1.5B", "3B – 4B", "7B – 8B", "13B+"
  final String recommendedQuantization;
  final double estimatedRamGb;
  final CapabilityStatus status;
  final String notes;

  const ModelTierAssessment({
    required this.parameterTier,
    required this.recommendedQuantization,
    required this.estimatedRamGb,
    required this.status,
    required this.notes,
  });

  Map<String, dynamic> toJson() => {
        'parameterTier': parameterTier,
        'recommendedQuantization': recommendedQuantization,
        'estimatedRamGb': estimatedRamGb,
        'status': status.label,
        'notes': notes,
      };
}

class AICapabilityProfile {
  final CapabilityStatus overallStatus;
  final CapabilityStatus cpuInferenceStatus;
  final CapabilityStatus gpuInferenceStatus;
  final CapabilityStatus npuInferenceStatus;
  final String maxRecommendedParameterClass;
  final List<String> suitableQuantizations;
  final int recommendedThreads;
  final int recommendedContextLength;
  final int estimatedRuntimeOverheadBytes;
  final double estimatedPeakTokPerSec1B;
  final double estimatedPeakTokPerSec3B;
  final List<FormatRuntimeAssessment> formatAssessments;
  final List<ModelTierAssessment> tierAssessments;
  final List<String> activeRuntimesAndBackends;
  final String summary;
  final String limitations;

  const AICapabilityProfile({
    required this.overallStatus,
    required this.cpuInferenceStatus,
    required this.gpuInferenceStatus,
    required this.npuInferenceStatus,
    required this.maxRecommendedParameterClass,
    required this.suitableQuantizations,
    required this.recommendedThreads,
    required this.recommendedContextLength,
    required this.estimatedRuntimeOverheadBytes,
    required this.estimatedPeakTokPerSec1B,
    required this.estimatedPeakTokPerSec3B,
    required this.formatAssessments,
    required this.tierAssessments,
    required this.activeRuntimesAndBackends,
    required this.summary,
    required this.limitations,
  });

  Map<String, dynamic> toJson() => {
        'overallStatus': overallStatus.label,
        'cpuInferenceStatus': cpuInferenceStatus.label,
        'gpuInferenceStatus': gpuInferenceStatus.label,
        'npuInferenceStatus': npuInferenceStatus.label,
        'maxRecommendedParameterClass': maxRecommendedParameterClass,
        'suitableQuantizations': suitableQuantizations,
        'recommendedThreads': recommendedThreads,
        'recommendedContextLength': recommendedContextLength,
        'estimatedRuntimeOverheadBytes': estimatedRuntimeOverheadBytes,
        'estimatedPeakTokPerSec1B': estimatedPeakTokPerSec1B,
        'estimatedPeakTokPerSec3B': estimatedPeakTokPerSec3B,
        'formatAssessments': formatAssessments.map((f) => f.toJson()).toList(),
        'tierAssessments': tierAssessments.map((t) => t.toJson()).toList(),
        'activeRuntimesAndBackends': activeRuntimesAndBackends,
        'summary': summary,
        'limitations': limitations,
      };
}

class RecommendedModelSpec {
  final String name;
  final String parameterCount;
  final String quantization;
  final String format;
  final int downloadBytes;
  final int estimatedRamBytes;
  final String url;
  final String useCase;
  final CapabilityStatus status;
  final String compatibilityNote;
  final List<String> warnings;

  const RecommendedModelSpec({
    required this.name,
    required this.parameterCount,
    required this.quantization,
    required this.format,
    required this.downloadBytes,
    required this.estimatedRamBytes,
    required this.url,
    required this.useCase,
    required this.status,
    required this.compatibilityNote,
    required this.warnings,
  });

  double get downloadGb => downloadBytes / 1e9;
  double get estimatedRamGb => estimatedRamBytes / 1e9;
}

class ResourceCheckResult {
  final bool canProceed;
  final bool hasWarning;
  final CapabilityStatus status;
  final int requiredBytes;
  final int availableBytes;
  final String title;
  final String message;
  final List<String> warnings;

  const ResourceCheckResult({
    required this.canProceed,
    required this.hasWarning,
    required this.status,
    required this.requiredBytes,
    required this.availableBytes,
    required this.title,
    required this.message,
    required this.warnings,
  });
}

class BenchmarkResult {
  final DateTime timestamp;
  final int threadsUsed;
  final double cpuInt8Gops;
  final double cpuFp32Gflops;
  final double memoryBandwidthGbps;
  final int availableRamBytesDuringRun;
  final bool includedModelInference;
  final String? testedModelId;
  final double? modelLoadTimeMs;
  final double? timeToFirstTokenMs;
  final double? tokenGenPerSec;
  final double? perTokenLatencyMs;
  final String initialThermalStatus;
  final String peakThermalStatus;
  final double initialTempC;
  final double peakTempC;
  final bool thermalThrottlingDetected;
  final double sustainedSpeedRetentionPct;
  final String notes;

  const BenchmarkResult({
    required this.timestamp,
    required this.threadsUsed,
    required this.cpuInt8Gops,
    required this.cpuFp32Gflops,
    required this.memoryBandwidthGbps,
    required this.availableRamBytesDuringRun,
    required this.includedModelInference,
    this.testedModelId,
    this.modelLoadTimeMs,
    this.timeToFirstTokenMs,
    this.tokenGenPerSec,
    this.perTokenLatencyMs,
    required this.initialThermalStatus,
    required this.peakThermalStatus,
    required this.initialTempC,
    required this.peakTempC,
    required this.thermalThrottlingDetected,
    required this.sustainedSpeedRetentionPct,
    required this.notes,
  });

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.millisecondsSinceEpoch,
        'threadsUsed': threadsUsed,
        'cpuInt8Gops': cpuInt8Gops,
        'cpuFp32Gflops': cpuFp32Gflops,
        'memoryBandwidthGbps': memoryBandwidthGbps,
        'availableRamBytesDuringRun': availableRamBytesDuringRun,
        'includedModelInference': includedModelInference,
        'testedModelId': testedModelId,
        'modelLoadTimeMs': modelLoadTimeMs,
        'timeToFirstTokenMs': timeToFirstTokenMs,
        'tokenGenPerSec': tokenGenPerSec,
        'perTokenLatencyMs': perTokenLatencyMs,
        'initialThermalStatus': initialThermalStatus,
        'peakThermalStatus': peakThermalStatus,
        'initialTempC': initialTempC,
        'peakTempC': peakTempC,
        'thermalThrottlingDetected': thermalThrottlingDetected,
        'sustainedSpeedRetentionPct': sustainedSpeedRetentionPct,
        'notes': notes,
      };
}

class HardwareProfile {
  final DateTime detectedAt;
  final CPUInfo cpu;
  final GPUInfo gpu;
  final MemoryInfo memory;
  final StorageInfo storage;
  final NPUInfo npu;
  final AndroidSystemInfo system;
  final AICapabilityProfile aiCapability;
  final List<RecommendedModelSpec> recommendations;
  final BenchmarkResult? lastBenchmark;

  const HardwareProfile({
    required this.detectedAt,
    required this.cpu,
    required this.gpu,
    required this.memory,
    required this.storage,
    required this.npu,
    required this.system,
    required this.aiCapability,
    required this.recommendations,
    this.lastBenchmark,
  });

  HardwareProfile copyWith({
    MemoryInfo? memory,
    StorageInfo? storage,
    AndroidSystemInfo? system,
    AICapabilityProfile? aiCapability,
    List<RecommendedModelSpec>? recommendations,
    BenchmarkResult? lastBenchmark,
  }) =>
      HardwareProfile(
        detectedAt: DateTime.now(),
        cpu: cpu,
        gpu: gpu,
        memory: memory ?? this.memory,
        storage: storage ?? this.storage,
        npu: npu,
        system: system ?? this.system,
        aiCapability: aiCapability ?? this.aiCapability,
        recommendations: recommendations ?? this.recommendations,
        lastBenchmark: lastBenchmark ?? this.lastBenchmark,
      );

  Map<String, dynamic> toJson() => {
        'detectedAt': detectedAt.toIso8601String(),
        'cpu': cpu.toJson(),
        'gpu': gpu.toJson(),
        'memory': memory.toJson(),
        'storage': storage.toJson(),
        'npu': npu.toJson(),
        'system': system.toJson(),
        'aiCapability': aiCapability.toJson(),
        'lastBenchmark': lastBenchmark?.toJson(),
      };
}
