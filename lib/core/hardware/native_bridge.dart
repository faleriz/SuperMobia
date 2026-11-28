import 'dart:io';

import 'package:flutter/services.dart';
import 'package:superapi_llama/superapi_llama.dart';

/// Coordinates native Android MethodChannel ('supermobia/hardware'),
/// native C++ FFI hardware probes ('LlamaNativeHardware'), and direct
/// Linux/Android /proc & /sys filesystem inspection.
class NativeHardwareBridge {
  static const _channel = MethodChannel('supermobia/hardware');

  static Future<Map<String, dynamic>> invokeAll() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('detectAll');
      return res ?? <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Future<Map<String, dynamic>> invokeMemory() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('detectMemory');
      return res ?? <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Future<Map<String, dynamic>> invokeThermalAndBattery() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('detectThermalAndBattery');
      return res ?? <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Future<Map<String, dynamic>> invokeStorage() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('detectStorage');
      return res ?? <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Map<String, dynamic> probeCpp() {
    return LlamaNativeHardware.probe() ?? <String, dynamic>{};
  }

  static String readFileSafe(String path) {
    try {
      final f = File(path);
      if (f.existsSync()) return f.readAsStringSync().trim();
    } catch (_) {}
    return '';
  }

  static Future<String> readFileSafeAsync(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) return (await f.readAsString()).trim();
    } catch (_) {}
    return '';
  }

  static Future<String> getProp(String key) async {
    try {
      final r = await Process.run('getprop', [key]);
      if (r.exitCode == 0) return (r.stdout as String).trim();
    } catch (_) {}
    return '';
  }
}
