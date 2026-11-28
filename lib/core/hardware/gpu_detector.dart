import 'hardware_models.dart';
import 'native_bridge.dart';

/// Module: GPUDetector
/// Detects GPU manufacturer, model/renderer, OpenGL ES version, Vulkan version
/// & compute capability, supported graphics extensions, and compatible backends.
class GPUDetector {
  Future<GPUInfo> detect({
    Map<String, dynamic>? platformData,
    Map<String, dynamic>? cppData,
  }) async {
    final p = platformData ?? <String, dynamic>{};
    final c = cppData ?? NativeHardwareBridge.probeCpp();

    var vendor = (p['vendor'] as String?)?.trim() ?? '';
    var renderer = (p['renderer'] as String?)?.trim() ?? '';
    var glVersion = (p['glVersion'] as String?)?.trim() ?? '';
    final vulkanSupported = (p['vulkanSupported'] as bool?) ?? (c['vulkanLib'] == 1);
    var vulkanVersion = (p['vulkanVersion'] as String?)?.trim() ?? (vulkanSupported ? '1.1+' : 'Not Supported');
    final vulkanLevel = (p['vulkanLevel'] as num?)?.toInt() ?? -1;
    final vulkanCompute = (p['vulkanCompute'] as bool?) ?? vulkanSupported;
    final openClAvailable = (p['openClAvailable'] as bool?) ?? (c['openclLib'] == 1);
    final extCount = (p['extensionCount'] as num?)?.toInt() ?? 0;
    final extSample = ((p['extensionsSample'] as List?) ?? const []).map((e) => e.toString()).toList();

    if (vendor.isEmpty || vendor == 'Unknown') {
      if (renderer.toLowerCase().contains('adreno')) {
        vendor = 'Qualcomm';
      } else if (renderer.toLowerCase().contains('mali') || renderer.toLowerCase().contains('immortalis')) {
        vendor = 'ARM';
      } else if (renderer.toLowerCase().contains('powervr')) {
        vendor = 'Imagination Technologies';
      } else if (renderer.toLowerCase().contains('xclipse')) {
        vendor = 'Samsung / AMD';
      } else {
        vendor = 'Not Detected';
      }
    }

    if (renderer.isEmpty || renderer == 'Unknown') {
      renderer = 'Not Detected';
    }
    if (glVersion.isEmpty || glVersion == 'Unknown') {
      glVersion = 'Not Detected';
    }

    final gles31Plus = glVersion.contains('3.1') || glVersion.contains('3.2');
    final computeCaps = <String>[
      if (vulkanSupported) 'Vulkan $vulkanVersion${vulkanLevel >= 0 ? ' (Level $vulkanLevel)' : ''}',
      if (vulkanCompute) 'Vulkan Compute Shaders',
      if (openClAvailable) 'OpenCL Shared Library (libOpenCL.so)',
      if (gles31Plus) 'OpenGL ES 3.1+ Compute Shaders',
      if (extSample.any((e) => e.contains('shader_framebuffer_fetch') || e.contains('fp16') || e.contains('half_float')))
        'FP16 Shader Arithmetic',
    ];

    final backends = <String>[
      if (vulkanSupported) 'Vulkan Backend (Hardware Ready)',
      if (openClAvailable) 'OpenCL Backend (Hardware Ready)',
      if (gles31Plus) 'OpenGL ES Compute (Hardware Ready)',
    ];

    final CapabilityStatus hwStatus;
    if (vulkanSupported && (vulkanCompute || openClAvailable)) {
      hwStatus = CapabilityStatus.supported;
    } else if (vulkanSupported || gles31Plus || openClAvailable) {
      hwStatus = CapabilityStatus.partiallySupported;
    } else if (renderer == 'Not Detected') {
      hwStatus = CapabilityStatus.notDetected;
    } else {
      hwStatus = CapabilityStatus.unsupported;
    }

    // SuperMobia's bundled llama.cpp binary is built with CPU ARMv8.2+dotprod backend.
    // We report GPU hardware capability honestly while explicitly noting runtime status.
    const runtimeStatus = CapabilityStatus.partiallySupported;

    final lims = <String>[
      'Bundled superapi_llama native engine is compiled for ARM64 CPU SIMD (NEON/DotProd) to maximize stability across Android vendor drivers; GPU layer offload is not active in this runtime.',
      if (!openClAvailable) 'Vendor libOpenCL.so is either absent or restricted by Android SELinux linker namespace.',
    ];

    return GPUInfo(
      manufacturer: vendor,
      model: renderer,
      openGlEsVersion: glVersion,
      vulkanSupported: vulkanSupported,
      vulkanVersion: vulkanVersion,
      vulkanComputeSupported: vulkanCompute,
      openClAvailable: openClAvailable,
      extensionCount: extCount,
      extensionsSample: extSample,
      computeCapabilities: computeCaps.isEmpty ? 'Standard Raster Graphics Only' : computeCaps.join(' · '),
      compatibleBackends: backends.isEmpty ? const ['None Detected'] : backends,
      hardwareStatus: hwStatus,
      runtimeOffloadStatus: hwStatus == CapabilityStatus.supported ? runtimeStatus : CapabilityStatus.unsupported,
      supportedAcceleration: backends.isEmpty ? 'None' : backends.join(' · '),
      limitations: lims.join(' '),
    );
  }
}
