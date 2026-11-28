import 'dart:io';
import 'dart:math' as math;

import 'hardware_models.dart';
import 'native_bridge.dart';

/// Module: MemoryDetector
/// Detects total physical RAM, currently available RAM, used RAM, memory
/// pressure tier, and realistic recommended AI inference memory budget.
class MemoryDetector {
  Future<MemoryInfo> detect({Map<String, dynamic>? platformData}) async {
    final p = platformData ?? await NativeHardwareBridge.invokeMemory();

    int totalBytes = (p['totalBytes'] as num?)?.toInt() ?? 0;
    int availBytes = (p['availableBytes'] as num?)?.toInt() ?? 0;
    int thresholdBytes = (p['thresholdBytes'] as num?)?.toInt() ?? 0;
    bool isLowMemory = (p['lowMemory'] as bool?) ?? false;
    int swapTotalBytes = (p['swapTotalBytes'] as num?)?.toInt() ?? 0;
    int swapFreeBytes = (p['swapFreeBytes'] as num?)?.toInt() ?? 0;

    // Fallback/cross-check via /proc/meminfo without blocking the UI thread
    if (totalBytes <= 0 || availBytes <= 0) {
      final memRaw = await NativeHardwareBridge.readFileSafeAsync('/proc/meminfo');
      if (memRaw.isNotEmpty) {
        int memFree = 0, memCached = 0;
        for (final line in memRaw.split('\n')) {
          final parts = line.trim().split(RegExp(r'\s+'));
          if (parts.length < 2) continue;
          final kb = int.tryParse(parts[1]) ?? 0;
          switch (parts[0]) {
            case 'MemTotal:':
              if (totalBytes <= 0) totalBytes = kb * 1024;
            case 'MemAvailable:':
              if (availBytes <= 0) availBytes = kb * 1024;
            case 'MemFree:':
              memFree = kb * 1024;
            case 'Cached:':
              memCached = kb * 1024;
            case 'SwapTotal:':
              if (swapTotalBytes <= 0) swapTotalBytes = kb * 1024;
            case 'SwapFree:':
              if (swapFreeBytes <= 0) swapFreeBytes = kb * 1024;
          }
        }
        if (availBytes <= 0 && (memFree + memCached) > 0) {
          availBytes = memFree + (memCached * 3 ~/ 4);
        }
      }
    }

    if (thresholdBytes <= 0 && totalBytes > 0) {
      thresholdBytes = (totalBytes * 0.12).round();
    }

    final usedBytes = math.max(0, totalBytes - availBytes);
    final usedPct = totalBytes > 0 ? (usedBytes / totalBytes) * 100.0 : 0.0;

    if (!isLowMemory && totalBytes > 0 && availBytes <= thresholdBytes) {
      isLowMemory = true;
    }

    final String pressure;
    if (totalBytes <= 0) {
      pressure = 'Unknown';
    } else if (isLowMemory || usedPct >= 88.0 || availBytes < 700 * 1024 * 1024) {
      pressure = 'Critical';
    } else if (usedPct >= 76.0 || availBytes < 1400 * 1024 * 1024) {
      pressure = 'High';
    } else if (usedPct >= 60.0) {
      pressure = 'Moderate';
    } else {
      pressure = 'Low';
    }

    // Calculate realistic memory budget for AI inference:
    // Leave at least max(thresholdBytes + 512MB, 25% of available RAM) for Android OS & UI isolate,
    // and cap at 62% of total physical RAM to avoid Android LMK (Low Memory Killer) termination.
    final osReserve = math.max(thresholdBytes + 512 * 1024 * 1024, (totalBytes * 0.22).round());
    final safeFromAvail = math.max(0, availBytes - 450 * 1024 * 1024);
    final safeFromTotal = math.max(0, totalBytes - osReserve);
    final budgetBytes = totalBytes > 0 ? math.min((availBytes * 0.75).round(), math.min(safeFromAvail, safeFromTotal)) : 0;

    final CapabilityStatus status;
    if (totalBytes <= 0) {
      status = CapabilityStatus.notDetected;
    } else if (totalBytes >= 5.5 * 1e9 && availBytes >= 1.5 * 1e9) {
      status = CapabilityStatus.supported;
    } else if (totalBytes >= 3.2 * 1e9 && availBytes >= 800 * 1e6) {
      status = CapabilityStatus.partiallySupported;
    } else {
      status = CapabilityStatus.unsupported;
    }

    return MemoryInfo(
      totalBytes: totalBytes,
      availableBytes: availBytes,
      usedBytes: usedBytes,
      thresholdBytes: thresholdBytes,
      isLowMemory: isLowMemory,
      swapTotalBytes: swapTotalBytes,
      swapFreeBytes: swapFreeBytes,
      memoryPressure: pressure,
      recommendedAiBudgetBytes: budgetBytes,
      status: status,
      supportedAcceleration: 'mmap Zero-Copy Weight Streaming · Physical RAM Resident KV Cache',
      limitations: 'Android Low Memory Killer (LMK) may terminate background processes if model weights + KV cache exceed available physical RAM (${(availBytes / 1e9).toStringAsFixed(2)} GB currently free; process RSS ${(ProcessInfo.currentRss / 1e6).toStringAsFixed(0)} MB).',
    );
  }
}
