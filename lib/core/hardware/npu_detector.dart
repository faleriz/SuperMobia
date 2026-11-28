import 'hardware_models.dart';
import 'native_bridge.dart';

/// Module: NPUDetector
/// Detects available NPU / neural accelerator hardware, NNAPI availability,
/// and supported delegates.
/// RULE: Never claim NPU support merely because NNAPI is present.
class NPUDetector {
  Future<NPUInfo> detect({
    Map<String, dynamic>? platformData,
    Map<String, dynamic>? cppData,
    String socName = '',
    bool gpuVulkanSupported = false,
  }) async {
    final p = platformData ?? <String, dynamic>{};
    final c = cppData ?? NativeHardwareBridge.probeCpp();

    final nnapiSupported = (p['nnapiSupported'] as bool?) ?? (c['nnapiAvailable'] == 1);
    final nnapiDeprecated = (p['nnapiDeprecated'] as bool?) ?? false;

    final vendorAccels = <String>[
      for (final v in ((p['vendorAccelerators'] as List?) ?? const [])) v.toString(),
    ];
    final delegates = <String>{
      'XNNPACK (CPU SIMD Delegate)',
      for (final d in ((p['delegates'] as List?) ?? const [])) d.toString(),
      if (gpuVulkanSupported) 'GPU Delegate (Vulkan / OpenGL ES)',
      if (nnapiSupported) 'Android NNAPI Delegate',
    };

    // Parse NDK ANeuralNetworks_getDeviceCount results from C++ probe
    final nnapiDevices = <NPUDriverDevice>[];
    final rawDevs = (c['nnapiDevices'] as List?) ?? const [];
    for (final rd in rawDevs) {
      if (rd is Map) {
        nnapiDevices.add(NPUDriverDevice(
          name: (rd['name'] ?? 'unknown').toString(),
          typeCode: (rd['type'] as num?)?.toInt() ?? 0,
          version: (rd['version'] ?? '').toString(),
          featureLevel: (rd['featureLevel'] as num?)?.toInt() ?? 0,
        ));
      }
    }

    final dedicatedNpuDevs = nnapiDevices.where((d) => d.isDedicatedAccelerator).toList();
    final hasDedicatedHardwareNpu = dedicatedNpuDevs.isNotEmpty || vendorAccels.isNotEmpty;

    String hardwareName;
    if (dedicatedNpuDevs.isNotEmpty) {
      hardwareName = dedicatedNpuDevs.map((d) => d.name).join(', ');
    } else if (vendorAccels.isNotEmpty) {
      hardwareName = vendorAccels.join(', ');
    } else if (nnapiSupported) {
      hardwareName = 'Not Detected (NNAPI Present Without Exposed Dedicated NPU Driver)';
    } else {
      hardwareName = 'Not Detected';
    }

    // Strict adherence: NEVER claim NPU support merely because NNAPI is present!
    final CapabilityStatus hwStatus;
    if (hasDedicatedHardwareNpu) {
      hwStatus = CapabilityStatus.partiallySupported;
    } else {
      hwStatus = CapabilityStatus.notDetected;
    }

    // Current SuperMobia GGUF llama.cpp engine executes on CPU and does not offload to NPU
    const runtimeStatus = CapabilityStatus.unsupported;

    final lims = <String>[
      if (nnapiSupported && !hasDedicatedHardwareNpu)
        'NNAPI is present in the Android OS, but no dedicated hardware NPU accelerator driver is exposed to user-space apps (only generic CPU/GPU/reference drivers). NNAPI presence alone does not indicate NPU hardware.',
      if (nnapiDeprecated)
        'Android 15+ (API 35+) has officially deprecated the legacy NNAPI interface in favor of vendor-specific AI runtimes.',
      'SuperMobia\'s active GGUF (llama.cpp) engine executes quantized tensor operations on ARM64 CPU SIMD and does not offload layers to proprietary vendor NPU drivers.',
    ];

    return NPUInfo(
      hardwareName: hardwareName,
      dedicatedNpuDetected: hasDedicatedHardwareNpu,
      nnapiAvailable: nnapiSupported,
      nnapiDeprecated: nnapiDeprecated,
      nnapiDevices: nnapiDevices,
      vendorAccelerators: vendorAccels,
      supportedDelegates: delegates.toList(),
      hardwareStatus: hwStatus,
      runtimeStatus: runtimeStatus,
      supportedAcceleration: hasDedicatedHardwareNpu
          ? 'Vendor Neural Accelerator Detected (${delegates.join(' · ')})'
          : (nnapiSupported ? 'NNAPI Interface Only (No Dedicated NPU Exposed)' : 'None'),
      limitations: lims.join(' '),
    );
  }
}
