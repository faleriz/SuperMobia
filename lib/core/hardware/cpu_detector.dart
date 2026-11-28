import 'dart:io';

import 'hardware_models.dart';
import 'native_bridge.dart';

/// Module: CPUDetector
/// Detects CPU manufacturer, model, SoC/chipset, architecture, core count,
/// core topology/clusters, frequency ranges, and supported instruction sets.
class CPUDetector {
  Future<CPUInfo> detect({
    Map<String, dynamic>? platformData,
    Map<String, dynamic>? cppData,
  }) async {
    final p = platformData ?? <String, dynamic>{};
    final c = cppData ?? NativeHardwareBridge.probeCpp();

    var manufacturer = (p['manufacturer'] as String?)?.trim() ?? '';
    var model = (p['model'] as String?)?.trim() ?? '';
    var socName = (p['socName'] as String?)?.trim() ?? '';
    var architecture = (p['architecture'] as String?)?.trim() ?? '';
    final availableCores = (p['availableCores'] as int?) ?? Platform.numberOfProcessors;

    // Parse /proc/cpuinfo directly as fallback / enrichment without blocking the UI thread
    final cpuInfoRaw = await NativeHardwareBridge.readFileSafeAsync('/proc/cpuinfo');
    final features = <String>{
      for (final f in ((p['features'] as List?) ?? const []).map((e) => e.toString().toLowerCase()))
        if (f.isNotEmpty) f,
    };
    final coreParts = <String>[];
    String procHardware = '';
    String procModelName = '';

    if (cpuInfoRaw.isNotEmpty) {
      for (final line in cpuInfoRaw.split('\n')) {
        final idx = line.indexOf(':');
        if (idx <= 0) continue;
        final k = line.substring(0, idx).trim().toLowerCase();
        final v = line.substring(idx + 1).trim();
        if (k == 'hardware' && procHardware.isEmpty) procHardware = v;
        if ((k == 'model name' || k == 'processor') && v.length > 2 && RegExp(r'[A-Za-z]').hasMatch(v)) {
          procModelName = v;
        }
        if (k == 'features' || k == 'flags') {
          for (final tok in v.split(RegExp(r'\s+'))) {
            if (tok.isNotEmpty) features.add(tok.toLowerCase());
          }
        }
        if (k == 'cpu part') coreParts.add(v.toLowerCase());
      }
    }

    if (socName.isEmpty || socName == 'Unknown SoC') {
      final pSoc = await NativeHardwareBridge.getProp('ro.soc.model');
      final pBoard = await NativeHardwareBridge.getProp('ro.board.platform');
      socName = [pSoc, procHardware, pBoard].firstWhere((s) => s.isNotEmpty && s.toLowerCase() != 'unknown', orElse: () => 'Not Detected');
    }
    if (manufacturer.isEmpty || manufacturer == 'Unknown') {
      final pMfg = await NativeHardwareBridge.getProp('ro.soc.manufacturer');
      manufacturer = pMfg.isNotEmpty ? pMfg : _inferVendor(socName, procModelName);
    }

    // Parse cluster topology
    final clusters = <CpuClusterInfo>[];
    final rawClusters = (p['clusters'] as List?) ?? const [];
    for (final rc in rawClusters) {
      if (rc is Map) {
        clusters.add(CpuClusterInfo(
          role: (rc['role'] ?? 'Core Cluster').toString(),
          cores: (rc['cores'] as num?)?.toInt() ?? 1,
          coreIds: (rc['coreIds'] ?? '').toString(),
          minFreqMhz: (rc['minFreqMhz'] as num?)?.toInt() ?? 0,
          maxFreqMhz: (rc['maxFreqMhz'] as num?)?.toInt() ?? 0,
          microarch: (rc['microarch'] ?? '').toString(),
        ));
      }
    }

    // Fallback sysfs cluster scan if MethodChannel was not yet invoked
    if (clusters.isEmpty) {
      final buckets = <int, List<int>>{};
      final minByMax = <int, int>{};
      for (var i = 0; i < 32; i++) {
        final maxStr = await NativeHardwareBridge.readFileSafeAsync('/sys/devices/system/cpu/cpu$i/cpufreq/cpuinfo_max_freq');
        final minStr = await NativeHardwareBridge.readFileSafeAsync('/sys/devices/system/cpu/cpu$i/cpufreq/cpuinfo_min_freq');
        final mx = int.tryParse(maxStr) ?? 0;
        final mn = int.tryParse(minStr) ?? 0;
        if (mx > 0) {
          buckets.putIfAbsent(mx, () => []).add(i);
          minByMax[mx] = mn;
        }
      }
      final sorted = buckets.keys.toList()..sort();
      for (var idx = 0; idx < sorted.length; idx++) {
        final mx = sorted[idx];
        final ids = buckets[mx]!;
        final mn = minByMax[mx] ?? 0;
        final role = sorted.length == 1
            ? 'Unified Cluster'
            : (idx == 0 ? 'Efficiency Cluster' : (idx == sorted.length - 1 && sorted.length >= 3 && ids.length <= 2 ? 'Prime Cluster' : 'Performance Cluster'));
        clusters.add(CpuClusterInfo(
          role: role,
          cores: ids.length,
          coreIds: ids.join(','),
          minFreqMhz: mn ~/ 1000,
          maxFreqMhz: mx ~/ 1000,
          microarch: '',
        ));
      }
    }

    int minFreqMhz = (p['minFreqMhz'] as num?)?.toInt() ?? 0;
    int maxFreqMhz = (p['maxFreqMhz'] as num?)?.toInt() ?? 0;
    if (maxFreqMhz == 0 && clusters.isNotEmpty) {
      maxFreqMhz = clusters.map((e) => e.maxFreqMhz).reduce((a, b) => a > b ? a : b);
      final nonZeroMins = clusters.map((e) => e.minFreqMhz).where((v) => v > 0).toList();
      if (nonZeroMins.isNotEmpty) {
        minFreqMhz = nonZeroMins.reduce((a, b) => a < b ? a : b);
      }
    }

    if (architecture.isEmpty) {
      final cppArch = (c['compiledArch'] as String?) ?? '';
      architecture = cppArch.isNotEmpty ? cppArch : (Platform.version.contains('arm64') ? 'ARM64 (arm64-v8a)' : 'ARM64');
    }

    if (model.isEmpty || model == 'Unknown SoC') {
      if (clusters.any((cl) => cl.microarch.isNotEmpty)) {
        model = clusters.map((cl) => cl.microarch).where((s) => s.isNotEmpty).toSet().join(' + ');
      } else if (procModelName.isNotEmpty) {
        model = procModelName;
      } else if (socName.isNotEmpty && socName != 'Not Detected') {
        model = '$socName CPU';
      } else {
        model = 'Not Detected';
      }
    }

    // Decode instruction sets from /proc/cpuinfo features + auxv hwcap + C++ compile flags
    final hwcap = (c['hwcap'] as num?)?.toInt() ?? 0;
    final hwcap2 = (c['hwcap2'] as num?)?.toInt() ?? 0;
    final isArm64 = architecture.toUpperCase().contains('ARM64') || architecture.toLowerCase().contains('aarch64');

    // Linux ARM64 HWCAP bit constants:
    // HWCAP_ASIMD = (1 << 1), HWCAP_FP = (1 << 0), HWCAP_FPHP = (1 << 9),
    // HWCAP_ASIMDHP = (1 << 10), HWCAP_ASIMDDP = (1 << 20), HWCAP_SVE = (1 << 22)
    // HWCAP2_SVE2 = (1 << 1), HWCAP2_I8MM = (1 << 13), HWCAP2_BF16 = (1 << 14)
    final hasNeon = isArm64 ||
        features.contains('asimd') ||
        features.contains('neon') ||
        (isArm64 && (hwcap & (1 << 1)) != 0);
    final hasFp16 = features.contains('fphp') ||
        features.contains('asimdhp') ||
        features.contains('fp16') ||
        (c['compiledFp16'] == 1) ||
        (isArm64 && (hwcap & (1 << 10)) != 0);
    final hasDotProd = features.contains('asimddp') ||
        features.contains('dotprod') ||
        (c['compiledDotprod'] == 1) ||
        (isArm64 && (hwcap & (1 << 20)) != 0);
    final hasI8mm = features.contains('i8mm') ||
        (c['compiledI8mm'] == 1) ||
        (isArm64 && (hwcap2 & (1 << 13)) != 0);
    final hasSve = features.contains('sve') ||
        features.contains('sve2') ||
        (isArm64 && ((hwcap & (1 << 22)) != 0 || (hwcap2 & (1 << 1)) != 0));
    final hasBf16 = features.contains('bf16') ||
        (isArm64 && (hwcap2 & (1 << 14)) != 0);

    final isaList = <String>[
      if (hasNeon) 'NEON / ASIMD',
      if (hasFp16) 'FP16 (Half-Precision)',
      if (hasDotProd) 'DOTPROD (SDOT/UDOT INT8)',
      if (hasI8mm) 'I8MM (INT8 Matrix Multiply)',
      if (hasBf16) 'BF16 (BFloat16)',
      if (hasSve) 'SVE / SVE2',
      if (features.contains('aes') || features.contains('pmull')) 'AES-NI / Crypto',
      if (features.contains('crc32')) 'CRC32',
      if (features.contains('avx2')) 'AVX2',
    ];
    for (final f in features) {
      if (!isaList.any((s) => s.toLowerCase().contains(f)) && isaList.length < 14) {
        isaList.add(f.toUpperCase());
      }
    }

    int perfCores = 0;
    int effCores = 0;
    if (clusters.length >= 2) {
      for (final cl in clusters) {
        if (cl.role.toLowerCase().contains('efficiency')) {
          effCores += cl.cores;
        } else {
          perfCores += cl.cores;
        }
      }
    } else {
      perfCores = (availableCores >= 6) ? (availableCores ~/ 2) : availableCores;
      effCores = (availableCores - perfCores).clamp(0, availableCores);
    }

    final CapabilityStatus status;
    if (!isArm64 && !architecture.contains('x86_64')) {
      status = CapabilityStatus.unsupported;
    } else if (hasNeon && hasDotProd && availableCores >= 4) {
      status = CapabilityStatus.supported;
    } else if (hasNeon) {
      status = CapabilityStatus.partiallySupported;
    } else {
      status = CapabilityStatus.unknown;
    }

    final accel = <String>[
      if (hasNeon) 'ARM NEON SIMD',
      if (hasDotProd) 'ARMv8.2 DotProd',
      if (hasI8mm) 'ARMv8.6 I8MM',
      if (hasFp16) 'FP16 Vector Arithmetic',
      if (hasBf16) 'BF16',
    ];

    final lims = <String>[
      if (maxFreqMhz <= 0) 'Per-core cpufreq sysfs nodes are restricted by SELinux on this kernel.',
      if (socName == 'Not Detected') 'Exact SoC marketing name is not exposed by vendor system properties.',
      if (!hasDotProd && isArm64) 'CPU lacks ARMv8.2 DotProd; quantized INT4/INT8 inference may run slower or require armv8-a baseline.',
      if (!hasI8mm && isArm64) 'I8MM matrix extension not detected; using DotProd/NEON vector paths.',
    ];

    return CPUInfo(
      manufacturer: manufacturer.isEmpty ? 'Not Detected' : manufacturer,
      model: model,
      socName: socName,
      architecture: architecture,
      availableCores: availableCores,
      performanceCores: perfCores > 0 ? perfCores : availableCores,
      efficiencyCores: effCores,
      clusters: clusters,
      minFreqMhz: minFreqMhz,
      maxFreqMhz: maxFreqMhz,
      instructionSets: isaList,
      hasNeon: hasNeon,
      hasFp16: hasFp16,
      hasDotProd: hasDotProd,
      hasI8mm: hasI8mm,
      hasSve: hasSve,
      hasBf16: hasBf16,
      status: status,
      supportedAcceleration: accel.isEmpty ? 'Scalar CPU' : accel.join(' · '),
      limitations: lims.isEmpty ? 'Full CPU topology and ISA extensions detected via Android & NDK APIs.' : lims.join(' '),
    );
  }

  String _inferVendor(String soc, String model) {
    final s = '$soc $model'.toLowerCase();
    if (s.contains('snapdragon') || s.contains('qualcomm') || s.contains('qcom') || s.contains('sm8') || s.contains('sm7') || s.contains('sdm')) {
      return 'Qualcomm';
    }
    if (s.contains('dimensity') || s.contains('mediatek') || s.contains('helio') || s.contains('mt6')) {
      return 'MediaTek';
    }
    if (s.contains('exynos') || s.contains('s5e')) return 'Samsung';
    if (s.contains('tensor') || s.contains('zuma') || s.contains('gs201') || s.contains('gs101')) return 'Google';
    if (s.contains('kirin') || s.contains('hisilicon')) return 'HiSilicon';
    if (s.contains('unisoc') || s.contains('ums')) return 'Unisoc';
    if (s.contains('cortex') || s.contains('arm')) return 'ARM';
    return 'Not Detected';
  }
}
