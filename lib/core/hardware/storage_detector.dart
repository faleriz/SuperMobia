import 'dart:io';

import 'hardware_models.dart';
import 'native_bridge.dart';

/// Module: StorageDetector
/// Detects total internal storage, available storage, free space for model
/// downloads, and underlying flash storage type where accessible.
class StorageDetector {
  Future<StorageInfo> detect({
    Map<String, dynamic>? platformData,
    String? modelsDirPath,
    int usedByModelsBytes = 0,
    int? fallbackFreeBytes,
  }) async {
    final p = platformData ?? await NativeHardwareBridge.invokeStorage();

    int totalBytes = (p['totalBytes'] as num?)?.toInt() ?? 0;
    int availBytes = (p['availableBytes'] as num?)?.toInt() ?? (fallbackFreeBytes ?? 0);
    String storageType = (p['storageType'] as String?)?.trim() ?? 'Not Detected';

    // Fallback via `df -k` on models directory or /data
    if (totalBytes <= 0 || availBytes <= 0) {
      try {
        final target = modelsDirPath ?? Directory.current.path;
        final r = await Process.run('df', ['-k', target]);
        if (r.exitCode == 0) {
          final lines = (r.stdout as String).trim().split('\n');
          if (lines.length >= 2) {
            final cols = lines.last.trim().split(RegExp(r'\s+'));
            if (cols.length >= 4) {
              final totKb = int.tryParse(cols[1]) ?? 0;
              final availKb = int.tryParse(cols[3]) ?? int.tryParse(cols[cols.length - 3]) ?? 0;
              if (totalBytes <= 0 && totKb > 0) totalBytes = totKb * 1024;
              if (availBytes <= 0 && availKb > 0) availBytes = availKb * 1024;
            }
          }
        }
      } catch (_) {}
    }

    if (storageType.isEmpty || storageType == 'Not Detected') {
      final mounts = await NativeHardwareBridge.readFileSafeAsync('/proc/mounts');
      if (mounts.contains(' /data f2fs')) {
        storageType = 'Flash Storage (F2FS)';
      } else if (mounts.contains(' /data ext4')) {
        storageType = 'Flash Storage (EXT4)';
      } else {
        storageType = 'Not Detected';
      }
    }

    // Reserve 512 MB safety buffer so model downloads never completely fill user storage
    const safetyBuffer = 512 * 1024 * 1024;
    final freeForModels = availBytes > safetyBuffer ? (availBytes - safetyBuffer) : availBytes;

    final CapabilityStatus status;
    if (availBytes <= 0 && totalBytes <= 0) {
      status = CapabilityStatus.notDetected;
    } else if (freeForModels >= 2.5 * 1e9) {
      status = CapabilityStatus.supported;
    } else if (freeForModels >= 800 * 1e6) {
      status = CapabilityStatus.partiallySupported;
    } else {
      status = CapabilityStatus.unsupported;
    }

    return StorageInfo(
      totalBytes: totalBytes,
      availableBytes: availBytes,
      freeForModelsBytes: freeForModels,
      usedByModelsBytes: usedByModelsBytes,
      storageType: storageType,
      status: status,
      supportedAcceleration: 'POSIX mmap() On-Demand Paging',
      limitations: storageType == 'Not Detected'
          ? 'Hardware block-device sysfs nodes (/sys/class/block) are restricted by Android SELinux; storage capacity is verified via StatFs.'
          : 'Detected $storageType via kernel mount/block metadata; 512 MB safety headroom is reserved during downloads.',
    );
  }
}
