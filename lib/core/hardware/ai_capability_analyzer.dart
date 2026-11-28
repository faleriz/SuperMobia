import 'dart:math' as math;

import 'hardware_models.dart';

/// Module: AICapabilityAnalyzer
/// Calculates a realistic AI compatibility profile after hardware detection:
/// - CPU, GPU, and NPU inference compatibility
/// - Suitable model parameter classes and quantization formats
/// - Estimated memory requirements & runtime overhead
/// - Format compatibility for GGUF, ONNX, and TFLite (never assuming every format
///   or backend works when its runtime is not installed).
class AICapabilityAnalyzer {
  AICapabilityProfile analyze({
    required CPUInfo cpu,
    required GPUInfo gpu,
    required MemoryInfo memory,
    required StorageInfo storage,
    required NPUInfo npu,
    required AndroidSystemInfo system,
  }) {
    final is64Bit = system.is64Bit || cpu.architecture.contains('64');
    final budgetGb = memory.budgetGb;
    final totalRamGb = memory.totalGb;

    // 1. CPU Inference Compatibility
    final CapabilityStatus cpuStatus;
    if (!is64Bit) {
      cpuStatus = CapabilityStatus.unsupported;
    } else if (cpu.hasNeon && cpu.hasDotProd && totalRamGb >= 3.5) {
      cpuStatus = CapabilityStatus.supported;
    } else if (cpu.hasNeon && totalRamGb >= 2.0) {
      cpuStatus = CapabilityStatus.partiallySupported;
    } else {
      cpuStatus = CapabilityStatus.unsupported;
    }

    // 2. GPU Inference Compatibility (Hardware vs Active Runtime)
    final CapabilityStatus gpuStatus;
    if (gpu.hardwareStatus == CapabilityStatus.supported) {
      // Hardware supports Vulkan/OpenCL compute, but bundled superapi_llama is compiled for CPU SIMD
      gpuStatus = CapabilityStatus.partiallySupported;
    } else if (gpu.hardwareStatus == CapabilityStatus.partiallySupported) {
      gpuStatus = CapabilityStatus.partiallySupported;
    } else if (gpu.hardwareStatus == CapabilityStatus.notDetected) {
      gpuStatus = CapabilityStatus.notDetected;
    } else {
      gpuStatus = CapabilityStatus.unsupported;
    }

    // 3. NPU Inference Compatibility
    // Never claim NPU support merely because NNAPI is present, and reflect active runtime support
    final CapabilityStatus npuStatus;
    if (npu.dedicatedNpuDetected) {
      npuStatus = CapabilityStatus.unsupported; // Hardware NPU detected, but GGUF llama.cpp runtime does not offload to NPU
    } else {
      npuStatus = CapabilityStatus.notDetected;
    }

    // 4. Optimal Thread Count & Context Length Recommendation
    // On big.LITTLE / DynamIQ ARM SoCs, running LLM threads on performance cores only
    // avoids thread synchronization stalls caused by slow efficiency cores.
    final recommendedThreads = math.max(
      2,
      math.min(8, cpu.performanceCores > 0 ? cpu.performanceCores : (cpu.availableCores ~/ 2).clamp(2, 8)),
    );

    final int recommendedCtx;
    if (budgetGb >= 4.5) {
      recommendedCtx = 8192;
    } else if (budgetGb >= 2.2) {
      recommendedCtx = 4096;
    } else if (budgetGb >= 1.2) {
      recommendedCtx = 2048;
    } else {
      recommendedCtx = 1024;
    }

    // Runtime overhead: llama.cpp compute buffers + vocabulary + thread scratch (~320 MB)
    const runtimeOverheadBytes = 320 * 1024 * 1024;

    // 5. Suitable Model Parameter Tiers & Quantizations
    final String maxParamClass;
    final List<String> suitableQuants;
    if (!is64Bit || totalRamGb < 2.2) {
      maxParamClass = '0.5B (Sub-1B Only)';
      suitableQuants = const ['Q4_0', 'IQ4_XS'];
    } else if (budgetGb >= 5.5 || totalRamGb >= 11.0) {
      maxParamClass = '7B – 8B (Q4_K_M) / 3B – 4B (Q8_0)';
      suitableQuants = const ['Q4_K_M', 'Q5_K_M', 'Q6_K', 'Q8_0', 'Q4_0'];
    } else if (budgetGb >= 3.2 || totalRamGb >= 7.2) {
      maxParamClass = '3B – 4B (Q4_K_M / Q5_K_M)';
      suitableQuants = const ['Q4_K_M', 'Q4_K_S', 'Q5_K_M', 'Q4_0'];
    } else if (budgetGb >= 1.6 || totalRamGb >= 5.2) {
      maxParamClass = '1.5B – 3B (Q4_K_M)';
      suitableQuants = const ['Q4_K_M', 'Q4_K_S', 'Q4_0'];
    } else {
      maxParamClass = '0.5B – 1.5B (Q4_0 / Q4_K_S)';
      suitableQuants = const ['Q4_0', 'Q4_K_S', 'Q4_K_M'];
    }

    final tierAssessments = <ModelTierAssessment>[
      ModelTierAssessment(
        parameterTier: '0.5B – 1.5B Parameters (Compact / Edge)',
        recommendedQuantization: 'Q4_K_M / Q8_0',
        estimatedRamGb: 1.2,
        status: (!is64Bit || totalRamGb < 2.2)
            ? CapabilityStatus.unsupported
            : (budgetGb >= 1.1 ? CapabilityStatus.supported : CapabilityStatus.partiallySupported),
        notes: 'Requires ~0.8–1.4 GB RAM including 4K KV cache and 320 MB runtime compute buffer.',
      ),
      ModelTierAssessment(
        parameterTier: '3B – 4B Parameters (Balanced Mobile LLM)',
        recommendedQuantization: 'Q4_K_M / Q4_K_S',
        estimatedRamGb: 2.6,
        status: !is64Bit
            ? CapabilityStatus.unsupported
            : (budgetGb >= 2.4
                ? CapabilityStatus.supported
                : (totalRamGb >= 5.5 ? CapabilityStatus.partiallySupported : CapabilityStatus.unsupported)),
        notes: 'Requires ~2.3–2.9 GB free RAM. Close background apps on 6 GB devices before loading.',
      ),
      ModelTierAssessment(
        parameterTier: '7B – 8B Parameters (Desktop-Class Mobile)',
        recommendedQuantization: 'Q4_K_M / Q4_0',
        estimatedRamGb: 5.2,
        status: !is64Bit
            ? CapabilityStatus.unsupported
            : (budgetGb >= 4.8
                ? CapabilityStatus.supported
                : (totalRamGb >= 7.5 ? CapabilityStatus.partiallySupported : CapabilityStatus.unsupported)),
        notes: 'Requires ~4.8–5.6 GB free RAM. Realistic on 8 GB+ devices with low background memory pressure.',
      ),
      ModelTierAssessment(
        parameterTier: '13B+ Parameters (Heavy Server Class)',
        recommendedQuantization: 'Q4_K_S / IQ4_XS',
        estimatedRamGb: 8.8,
        status: (is64Bit && budgetGb >= 8.2)
            ? CapabilityStatus.partiallySupported
            : CapabilityStatus.unsupported,
        notes: 'Requires >8.5 GB free contiguous RAM; prone to Android LMK termination and severe thermal throttling on phones.',
      ),
    ];

    // 6. Format & Runtime Compatibility Assessments (GGUF, ONNX, TFLite)
    final formatAssessments = <FormatRuntimeAssessment>[
      FormatRuntimeAssessment(
        format: 'GGUF',
        runtimeName: 'llama.cpp Native FFI Engine (libsuperapi_llama.so)',
        status: cpuStatus,
        runtimeInstalled: true,
        activeBackend: 'ARM64 CPU SIMD (${cpu.supportedAcceleration})',
        notes: 'Fully implemented and active. Supports Q4_0, Q4_K_S, Q4_K_M, Q5_K_M, Q6_K, Q8_0, and F16 GGUF models with mmap streaming.',
      ),
      FormatRuntimeAssessment(
        format: 'ONNX',
        runtimeName: 'ONNX Runtime Mobile (ORT)',
        status: CapabilityStatus.unsupported,
        runtimeInstalled: false,
        activeBackend: 'Not Installed (Hardware supports CPU${gpu.vulkanSupported ? ' / Vulkan' : ''}${npu.nnapiAvailable ? ' / NNAPI' : ''})',
        notes: 'Device hardware can run ONNX models, but ONNX Runtime is not bundled in this SuperAPI build. Only GGUF runtime is active.',
      ),
      FormatRuntimeAssessment(
        format: 'TFLite',
        runtimeName: 'LiteRT / TensorFlow Lite Interpreter',
        status: CapabilityStatus.unsupported,
        runtimeInstalled: false,
        activeBackend: 'Not Installed (Hardware supports XNNPACK${gpu.vulkanSupported ? ' / GPU Delegate' : ''})',
        notes: 'Device hardware supports TFLite delegates, but the TFLite runtime is not bundled in this SuperAPI build. Only GGUF runtime is active.',
      ),
    ];

    // 7. Estimated Throughput Heuristic (clearly marked as Estimated, not Measured!)
    final freqGhz = cpu.maxFreqMhz > 0 ? (cpu.maxFreqMhz / 1000.0) : 2.2;
    final isaMult = (cpu.hasI8mm ? 1.45 : (cpu.hasDotProd ? 1.15 : 0.65));
    final coreFactor = math.min(recommendedThreads, 6) / 4.0;
    final est1B = (14.0 * (freqGhz / 2.4) * isaMult * coreFactor).clamp(3.0, 48.0);
    final est3B = (est1B * 0.42).clamp(1.2, 22.0);

    final overallStatus = cpuStatus;

    return AICapabilityProfile(
      overallStatus: overallStatus,
      cpuInferenceStatus: cpuStatus,
      gpuInferenceStatus: gpuStatus,
      npuInferenceStatus: npuStatus,
      maxRecommendedParameterClass: maxParamClass,
      suitableQuantizations: suitableQuants,
      recommendedThreads: recommendedThreads,
      recommendedContextLength: recommendedCtx,
      estimatedRuntimeOverheadBytes: runtimeOverheadBytes,
      estimatedPeakTokPerSec1B: est1B,
      estimatedPeakTokPerSec3B: est3B,
      formatAssessments: formatAssessments,
      tierAssessments: tierAssessments,
      activeRuntimesAndBackends: [
        'llama.cpp (GGUF · Native C++17 dart:ffi)',
        'CPU Backend: ${cpu.supportedAcceleration}',
        'POSIX mmap() Weight Loader',
      ],
      summary: overallStatus == CapabilityStatus.supported
          ? 'Device is well-suited for local GGUF inference up to $maxParamClass using $recommendedThreads performance threads and a ${budgetGb.toStringAsFixed(2)} GB safe AI RAM budget.'
          : (overallStatus == CapabilityStatus.partiallySupported
              ? 'Device can run compact GGUF models ($maxParamClass) within a ${budgetGb.toStringAsFixed(2)} GB safe RAM budget. Keep context length at $recommendedCtx or lower.'
              : 'Device has severe architecture or memory constraints (${totalRamGb.toStringAsFixed(1)} GB total RAM). Local LLM execution may fail.'),
      limitations: 'Throughput estimates (~${est1B.toStringAsFixed(0)} tok/s on 1B Q4_K_M, ~${est3B.toStringAsFixed(0)} tok/s on 3B Q4_K_M) are analytical projections based on clock speed and ISA extensions. Run the Hardware Performance Benchmark for measured results.',
    );
  }
}
