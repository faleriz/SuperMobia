import 'dart:io';

import 'package:battery_plus/battery_plus.dart';

import 'hardware_models.dart';
import 'native_bridge.dart';

/// Module: AndroidSystemDetector
/// Detects Android version, API level, device manufacturer, device model,
/// build architecture, ABI support, battery status, and thermal status.
class AndroidSystemDetector {
  Future<AndroidSystemInfo> detect({Map<String, dynamic>? platformData}) async {
    final p = platformData ?? <String, dynamic>{};

    var androidVer = (p['androidVersion'] as String?)?.trim() ?? '';
    var apiLevel = (p['sdkInt'] as num?)?.toInt() ?? 0;
    final securityPatch = (p['securityPatch'] as String?)?.trim() ?? '';
    var manufacturer = (p['manufacturer'] as String?)?.trim() ?? '';
    var brand = (p['brand'] as String?)?.trim() ?? '';
    var model = (p['model'] as String?)?.trim() ?? '';
    var deviceCodename = (p['device'] as String?)?.trim() ?? '';
    var buildArch = (p['buildArch'] as String?)?.trim() ?? '';

    final supportedAbis = ((p['supportedAbis'] as List?) ?? const []).map((e) => e.toString()).toList();
    final supported64BitAbis = ((p['supported64BitAbis'] as List?) ?? const []).map((e) => e.toString()).toList();

    // Fallbacks via getprop if MethodChannel was not yet invoked
    if (androidVer.isEmpty || androidVer == 'Unknown') {
      androidVer = await NativeHardwareBridge.getProp('ro.build.version.release');
      if (androidVer.isEmpty) androidVer = Platform.operatingSystemVersion;
    }
    if (apiLevel <= 0) {
      apiLevel = int.tryParse(await NativeHardwareBridge.getProp('ro.build.version.sdk')) ?? 0;
    }
    if (manufacturer.isEmpty || manufacturer == 'Unknown') {
      manufacturer = await NativeHardwareBridge.getProp('ro.product.manufacturer');
    }
    if (brand.isEmpty || brand == 'Unknown') {
      brand = await NativeHardwareBridge.getProp('ro.product.brand');
    }
    if (model.isEmpty || model == 'Unknown') {
      model = await NativeHardwareBridge.getProp('ro.product.model');
    }
    if (deviceCodename.isEmpty || deviceCodename == 'Unknown') {
      deviceCodename = await NativeHardwareBridge.getProp('ro.product.device');
    }
    if (buildArch.isEmpty || buildArch == 'Unknown') {
      try {
        final r = await Process.run('uname', ['-m']);
        if (r.exitCode == 0) buildArch = (r.stdout as String).trim();
      } catch (_) {}
      if (buildArch.isEmpty) buildArch = 'aarch64';
    }
    if (supportedAbis.isEmpty) {
      final abiProp = await NativeHardwareBridge.getProp('ro.product.cpu.abilist');
      if (abiProp.isNotEmpty) {
        supportedAbis.addAll(abiProp.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty));
      } else if (buildArch.contains('64') || buildArch.contains('aarch64')) {
        supportedAbis.addAll(const ['arm64-v8a', 'armeabi-v7a', 'armeabi']);
      }
    }
    if (supported64BitAbis.isEmpty && supportedAbis.any((a) => a.contains('64'))) {
      supported64BitAbis.addAll(supportedAbis.where((a) => a.contains('64')));
    }

    int batteryLevel = (p['batteryLevel'] as num?)?.toInt() ?? -1;
    bool batteryCharging = (p['batteryCharging'] as bool?) ?? false;
    String batteryStatus = (p['batteryStatus'] as String?)?.trim() ?? 'Unknown';
    final double batteryTempC = (p['batteryTempC'] as num?)?.toDouble() ?? 0.0;
    final int batteryVoltageMv = (p['batteryVoltageMv'] as num?)?.toInt() ?? 0;
    final int thermalStatusCode = (p['thermalStatusCode'] as num?)?.toInt() ?? -1;
    String thermalStatusLabel = (p['thermalStatusLabel'] as String?)?.trim() ?? 'Not Detected';

    if (batteryLevel < 0) {
      try {
        final b = Battery();
        batteryLevel = await b.batteryLevel;
        final st = await b.batteryState;
        batteryCharging = st == BatteryState.charging || st == BatteryState.full;
        batteryStatus = batteryCharging ? 'Charging' : 'Discharging';
      } catch (_) {}
    }

    if (thermalStatusLabel.isEmpty || thermalStatusLabel == 'Not Detected') {
      if (batteryTempC > 0) {
        if (batteryTempC >= 43.0) {
          thermalStatusLabel = 'High Temperature (${batteryTempC.toStringAsFixed(1)} °C)';
        } else if (batteryTempC >= 39.0) {
          thermalStatusLabel = 'Warm (${batteryTempC.toStringAsFixed(1)} °C)';
        } else {
          thermalStatusLabel = 'Nominal (${batteryTempC.toStringAsFixed(1)} °C)';
        }
      } else {
        thermalStatusLabel = 'Not Detected';
      }
    }

    final is64 = supported64BitAbis.isNotEmpty || buildArch.contains('64') || buildArch.contains('aarch64');
    final CapabilityStatus status;
    if (!is64) {
      status = CapabilityStatus.unsupported;
    } else if (apiLevel >= 29 || apiLevel == 0) {
      status = CapabilityStatus.supported;
    } else if (apiLevel >= 26) {
      status = CapabilityStatus.partiallySupported;
    } else {
      status = CapabilityStatus.unsupported;
    }

    final lims = <String>[
      if (thermalStatusCode < 0)
        'PowerManager.getCurrentThermalStatus() requires Android 10+ (API 29+); falling back to battery sensor telemetry where accessible.',
      if (apiLevel > 0 && apiLevel < 31)
        'Android 12+ (API 31+) Build.SOC_MODEL API is unavailable on API $apiLevel; SoC details are inferred from system properties and /proc/cpuinfo.',
    ];

    return AndroidSystemInfo(
      androidVersion: androidVer.isEmpty ? 'Unknown' : androidVer,
      apiLevel: apiLevel,
      securityPatch: securityPatch,
      manufacturer: manufacturer.isEmpty ? 'Not Detected' : manufacturer,
      brand: brand.isEmpty ? 'Not Detected' : brand,
      model: model.isEmpty ? 'Android Device' : model,
      deviceCodename: deviceCodename.isEmpty ? 'Not Detected' : deviceCodename,
      buildArchitecture: buildArch,
      supportedAbis: supportedAbis,
      supported64BitAbis: supported64BitAbis,
      batteryLevel: batteryLevel,
      batteryCharging: batteryCharging,
      batteryStatus: batteryStatus,
      batteryTempC: batteryTempC,
      batteryVoltageMv: batteryVoltageMv,
      thermalStatusCode: thermalStatusCode,
      thermalStatusLabel: thermalStatusLabel,
      status: status,
      limitations: lims.isEmpty ? 'All Android platform, ABI, battery, and thermal sensors responded normally.' : lims.join(' '),
    );
  }
}
