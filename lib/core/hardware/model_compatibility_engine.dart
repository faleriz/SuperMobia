import '../models.dart';
import 'hardware_models.dart';

/// Module: ModelCompatibilityEngine
/// Provides Smart Model Recommendations and pre-flight resource validation:
/// - Recommends compatible local GGUF models based on detected hardware
/// - Checks available RAM before loading a model (accounting for quantization,
///   context length KV cache, and runtime memory overhead)
/// - Checks free storage before downloading a model
/// - Warns about insufficient resources, thermal throttling, and battery constraints
/// - Never guarantees a model will run solely based on parameter count.
class ModelCompatibilityEngine {
  static const int _baseRuntimeOverheadBytes = 320 * 1024 * 1024; // ~320 MB

  /// Estimates total physical RAM required to load and run a GGUF model of [fileBytes]
  /// with context length [ctx] and quantization [quant].
  int estimateRequiredRamBytes({
    required int fileBytes,
    required int ctx,
    String quant = 'Q4_K_M',
  }) {
    final qUp = quant.toUpperCase();
    final double bpp = qUp.contains('Q8')
        ? 1.05
        : (qUp.contains('Q6')
            ? 0.82
            : (qUp.contains('Q5')
                ? 0.68
                : (qUp.contains('F16') || qUp.contains('BF16') ? 2.0 : 0.56)));
    final approxParamsBillions = (fileBytes / 1e9) / bpp;
    final kvCacheBytes = (ctx * approxParamsBillions * 45 * 1024).round();
    return fileBytes + kvCacheBytes + _baseRuntimeOverheadBytes;
  }

  /// Generates smart model recommendations tailored to the detected hardware profile.
  List<RecommendedModelSpec> buildRecommendations({
    required CPUInfo cpu,
    required MemoryInfo memory,
    required StorageInfo storage,
    required AndroidSystemInfo system,
    required int defaultCtx,
  }) {
    const catalog = [
      (
        name: 'Qwen2.5 0.5B Instruct · Q4_K_M',
        params: '0.5B',
        quant: 'Q4_K_M',
        bytes: 490 * 1024 * 1024,
        url: 'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf',
        useCase: 'Ultra-fast edge assistant, low-RAM devices, quick classification & extraction',
      ),
      (
        name: 'Llama 3.2 1B Instruct · Q4_K_M',
        params: '1.2B',
        quant: 'Q4_K_M',
        bytes: 808 * 1024 * 1024,
        url: 'https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf',
        useCase: 'Fast everyday chat, summarization, and low-latency local OpenAI API endpoints',
      ),
      (
        name: 'Gemma 3 1B IT · Q4_K_M',
        params: '1.0B',
        quant: 'Q4_K_M',
        bytes: 806 * 1024 * 1024,
        url: 'https://huggingface.co/unsloth/gemma-3-1b-it-GGUF/resolve/main/gemma-3-1b-it-Q4_K_M.gguf',
        useCase: 'Compact instruction following & structured text generation',
      ),
      (
        name: 'Qwen2.5 1.5B Instruct · Q4_K_M',
        params: '1.5B',
        quant: 'Q4_K_M',
        bytes: 1120 * 1024 * 1024,
        url: 'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf',
        useCase: 'Strong coding, math, and multilingual chat on 4 GB+ devices',
      ),
      (
        name: 'Llama 3.2 3B Instruct · Q4_K_M',
        params: '3.2B',
        quant: 'Q4_K_M',
        bytes: 2020 * 1024 * 1024,
        url: 'https://huggingface.co/bartowski/Llama-3.2-3B-Instruct-GGUF/resolve/main/Llama-3.2-3B-Instruct-Q4_K_M.gguf',
        useCase: 'High-quality reasoning & multi-turn agent workflows on 6 GB+ devices',
      ),
      (
        name: 'Phi-3.5 Mini 3.8B Instruct · Q4_K_M',
        params: '3.8B',
        quant: 'Q4_K_M',
        bytes: 2390 * 1024 * 1024,
        url: 'https://huggingface.co/bartowski/Phi-3.5-mini-instruct-GGUF/resolve/main/Phi-3.5-mini-instruct-Q4_K_M.gguf',
        useCase: 'Advanced logic, code synthesis, and dense reasoning on 6–8 GB+ devices',
      ),
      (
        name: 'Qwen2.5 7B Instruct · Q4_K_M',
        params: '7.6B',
        quant: 'Q4_K_M',
        bytes: 4680 * 1024 * 1024,
        url: 'https://huggingface.co/Qwen/Qwen2.5-7B-Instruct-GGUF/resolve/main/qwen2.5-7b-instruct-q4_k_m.gguf',
        useCase: 'Flagship 8 GB / 12 GB+ phone model for complex coding and deep analysis',
      ),
      (
        name: 'nomic-embed-text v1.5 · Q4_K_M',
        params: '137M',
        quant: 'Q4_K_M',
        bytes: 84 * 1024 * 1024,
        url: 'https://huggingface.co/nomic-ai/nomic-embed-text-v1.5-GGUF/resolve/main/nomic-embed-text-v1.5.Q4_K_M.gguf',
        useCase: 'Dedicated /v1/embeddings vector search & local RAG pipelines',
      ),
    ];

    final out = <RecommendedModelSpec>[];
    final is64 = system.is64Bit || cpu.architecture.contains('64');

    for (final item in catalog) {
      final estRam = estimateRequiredRamBytes(
        fileBytes: item.bytes,
        ctx: defaultCtx,
        quant: item.quant,
      );
      final warnings = <String>[];
      CapabilityStatus status;
      String note;

      if (!is64) {
        status = CapabilityStatus.unsupported;
        note = 'Requires 64-bit ARM64/x86_64 architecture.';
        warnings.add('32-bit OS/ABI cannot address required memory space.');
      } else if (estRam <= memory.recommendedAiBudgetBytes) {
        status = CapabilityStatus.supported;
        note = 'Fits within safe AI RAM budget (${fmtBytes(estRam)} est. vs ${fmtBytes(memory.recommendedAiBudgetBytes)} budget).';
      } else if (estRam <= memory.availableBytes) {
        status = CapabilityStatus.partiallySupported;
        note = 'Exceeds conservative budget (${fmtBytes(estRam)} est.), but fits inside current free RAM (${fmtBytes(memory.availableBytes)}).';
        warnings.add('Close background apps or reduce context length to 2048 to prevent Android LMK termination.');
      } else if (estRam <= (memory.totalBytes * 0.72)) {
        status = CapabilityStatus.partiallySupported;
        note = 'Requires ${fmtBytes(estRam)}, which exceeds currently free RAM (${fmtBytes(memory.availableBytes)}).';
        warnings.add('Free up memory before loading; current available RAM is insufficient.');
      } else {
        status = CapabilityStatus.unsupported;
        note = 'Requires ~${fmtBytes(estRam)} RAM, exceeding device physical capacity (${fmtBytes(memory.totalBytes)}).';
        warnings.add('High risk of out-of-memory crash or OS process kill on this device.');
      }

      if (storage.freeForModelsBytes > 0 && item.bytes > storage.freeForModelsBytes) {
        warnings.add('Insufficient free storage (${fmtBytes(storage.freeForModelsBytes)} available for models, needs ${fmtBytes(item.bytes)}).');
      }
      if (system.isThermalThrottling) {
        warnings.add('Device is currently warm/throttling (${system.thermalStatusLabel}); sustained generation may slow down.');
      }

      out.add(RecommendedModelSpec(
        name: item.name,
        parameterCount: item.params,
        quantization: item.quant,
        format: 'GGUF',
        downloadBytes: item.bytes,
        estimatedRamBytes: estRam,
        url: item.url,
        useCase: item.useCase,
        status: status,
        compatibilityNote: '$note Compatibility is an estimate—actual stability depends on live OS memory pressure and context length.',
        warnings: warnings,
      ));
    }
    return out;
  }

  /// Pre-flight check before loading an installed model into RAM.
  ResourceCheckResult checkBeforeLoad({
    required ModelInfo model,
    required MemoryInfo memory,
    required AndroidSystemInfo system,
  }) {
    final estRam = estimateRequiredRamBytes(
      fileBytes: model.bytes,
      ctx: model.ctx,
      quant: model.quant,
    );
    final warnings = <String>[];

    if (!system.is64Bit) {
      return ResourceCheckResult(
        canProceed: false,
        hasWarning: true,
        status: CapabilityStatus.unsupported,
        requiredBytes: estRam,
        availableBytes: memory.availableBytes,
        title: 'Unsupported 32-bit Architecture',
        message: 'SuperMobia requires a 64-bit ARM64/x86_64 environment to map GGUF tensors into memory.',
        warnings: const ['32-bit ABI detected.'],
      );
    }

    if (memory.isLowMemory || memory.memoryPressure == 'Critical') {
      warnings.add('System reports critical memory pressure (${fmtBytes(memory.availableBytes)} free).');
    }
    if (estRam > memory.availableBytes && memory.availableBytes > 0) {
      warnings.add(
        'Estimated footprint (${fmtBytes(estRam)} = ${model.size} weights + KV cache @ ctx ${model.ctx} + 320 MB runtime overhead) exceeds currently available RAM (${fmtBytes(memory.availableBytes)}).',
      );
    } else if (estRam > memory.recommendedAiBudgetBytes && memory.recommendedAiBudgetBytes > 0) {
      warnings.add(
        'Estimated footprint (${fmtBytes(estRam)}) exceeds recommended safe AI budget (${fmtBytes(memory.recommendedAiBudgetBytes)}). Consider lowering context length from ${model.ctx} to 2048.',
      );
    }

    if (system.isThermalThrottling) {
      warnings.add('Thermal warning: device thermal status is ${system.thermalStatusLabel} (${system.batteryTempC.toStringAsFixed(1)} °C). Inference speed may throttle.');
    }
    if (!system.batteryCharging && system.batteryLevel >= 1 && system.batteryLevel <= 20) {
      warnings.add('Battery is low (${system.batteryLevel}%) and discharging. Heavy LLM inference draws significant power.');
    }

    final status = (memory.availableBytes > 0 && estRam > memory.availableBytes)
        ? CapabilityStatus.unsupported
        : (warnings.isNotEmpty ? CapabilityStatus.partiallySupported : CapabilityStatus.supported);

    return ResourceCheckResult(
      canProceed: true,
      hasWarning: warnings.isNotEmpty,
      status: status,
      requiredBytes: estRam,
      availableBytes: memory.availableBytes,
      title: warnings.isEmpty ? 'Compatible with Available Resources' : 'Resource & Thermal Advisory',
      message: warnings.isEmpty
          ? 'Estimated RAM footprint is ${fmtBytes(estRam)} (${fmtBytes(memory.availableBytes)} currently available).'
          : warnings.join(' '),
      warnings: warnings,
    );
  }

  /// Pre-flight check before downloading a model file to internal storage.
  ResourceCheckResult checkBeforeDownload({
    required int expectedBytes,
    required StorageInfo storage,
    required MemoryInfo memory,
    required AndroidSystemInfo system,
    int defaultCtx = 4096,
    String quant = 'Q4_K_M',
  }) {
    final warnings = <String>[];
    final availDisk = storage.availableBytes;
    final requiredDisk = expectedBytes > 0 ? (expectedBytes + 256 * 1024 * 1024) : (512 * 1024 * 1024);

    if (availDisk > 0 && requiredDisk > availDisk) {
      return ResourceCheckResult(
        canProceed: false,
        hasWarning: true,
        status: CapabilityStatus.unsupported,
        requiredBytes: requiredDisk,
        availableBytes: availDisk,
        title: 'Insufficient Storage Space',
        message: 'Downloading this model requires ${fmtBytes(requiredDisk)} including safety headroom, but only ${fmtBytes(availDisk)} is available on internal storage.',
        warnings: ['Free up at least ${fmtBytes(requiredDisk - availDisk)} before downloading.'],
      );
    }

    if (expectedBytes > 0) {
      final estRam = estimateRequiredRamBytes(fileBytes: expectedBytes, ctx: defaultCtx, quant: quant);
      if (memory.totalBytes > 0 && estRam > memory.totalBytes * 0.78) {
        warnings.add('This model requires ~${fmtBytes(estRam)} RAM to run, which may exceed your device\'s ${fmtBytes(memory.totalBytes)} total RAM.');
      } else if (memory.availableBytes > 0 && estRam > memory.availableBytes) {
        warnings.add('This model needs ~${fmtBytes(estRam)} RAM at runtime (${fmtBytes(memory.availableBytes)} currently free).');
      }
    }

    if (!system.batteryCharging && system.batteryLevel >= 1 && system.batteryLevel <= 15) {
      warnings.add('Battery is at ${system.batteryLevel}%. Connect a charger before large downloads.');
    }

    return ResourceCheckResult(
      canProceed: true,
      hasWarning: warnings.isNotEmpty,
      status: warnings.isEmpty ? CapabilityStatus.supported : CapabilityStatus.partiallySupported,
      requiredBytes: requiredDisk,
      availableBytes: availDisk,
      title: warnings.isEmpty ? 'Storage Available' : 'Download Resource Advisory',
      message: warnings.isEmpty
          ? '${fmtBytes(storage.freeForModelsBytes)} free space available for model downloads.'
          : warnings.join(' '),
      warnings: warnings,
    );
  }
}
