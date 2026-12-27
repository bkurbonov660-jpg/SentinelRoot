import 'dart:convert';
import 'package:flutter/services.dart';
import 'models.dart';

class NativeBridge {
  static const MethodChannel _ch = MethodChannel('sentinelroot/native');

  // Кэш иконок приложений в памяти, чтобы не дёргать платформенный канал при каждом скролле
  static final Map<String, Uint8List?> _iconMemCache = {};
  static final Set<String> _iconInFlight = {};

  static Future<Map<String, dynamic>> getDashboard({String period = 'day'}) async {
    try {
      final raw = await _ch.invokeMethod<String>('getDashboard', {'period': period});
      if (raw == null || raw.isEmpty) return <String, dynamic>{};
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return <String, dynamic>{};
  }

  static Future<DiagnosticsSnapshot> getDiagnostics() async {
    try {
      final raw = await _ch.invokeMethod<String>('getDiagnostics');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return DiagnosticsSnapshot.fromMap(decoded);
      }
    } catch (_) {}
    return const DiagnosticsSnapshot();
  }

  static Uint8List? getCachedIcon(String pkg) => _iconMemCache[pkg];

  static Future<Uint8List?> getAppIcon(String pkg) async {
    if (pkg.isEmpty) return null;
    if (_iconMemCache.containsKey(pkg)) return _iconMemCache[pkg];
    if (_iconInFlight.contains(pkg) || _iconInFlight.length >= 3) return null;
    _iconInFlight.add(pkg);
    try {
      final b64 = await _ch.invokeMethod<String>('getAppIcon', {'pkg': pkg});
      if (b64 != null && b64.isNotEmpty) {
        final bytes = base64Decode(b64);
        if (_iconMemCache.length > 160) {
          _iconMemCache.remove(_iconMemCache.keys.first);
        }
        _iconMemCache[pkg] = bytes;
        return bytes;
      }
      _iconMemCache[pkg] = null;
    } catch (_) {
      _iconMemCache[pkg] = null;
    } finally {
      _iconInFlight.remove(pkg);
    }
    return null;
  }

  static Future<NetSpeedSnapshot> getNetSpeed({String ifaceMode = 'auto'}) async {
    try {
      final raw = await _ch.invokeMethod<String>('getNetSpeed', {'ifaceMode': ifaceMode});
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return NetSpeedSnapshot.fromMap(decoded);
      }
    } catch (_) {}
    return const NetSpeedSnapshot();
  }

  static Future<String> verifyPin(String pin) async {
    try {
      return (await _ch.invokeMethod<String>('verifyPin', {'pin': pin})) ?? 'WRONG';
    } catch (_) {
      return 'WRONG';
    }
  }

  static Future<bool> scheduleSelfDestruct(int delayMs) async {
    try {
      return (await _ch.invokeMethod<bool>('scheduleSelfDestruct', {'delayMs': delayMs})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> cancelSelfDestruct(String pin) async {
    try {
      return (await _ch.invokeMethod<bool>('cancelSelfDestruct', {'pin': pin})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<UsbGuardStatus> getUsbStatus() async {
    try {
      final raw = await _ch.invokeMethod<String>('getUsbStatus');
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw);
        if (m is Map) return UsbGuardStatus.fromMap(m);
      }
    } catch (_) {}
    return const UsbGuardStatus();
  }

  static Future<bool> grantUsbAccess({required int durationMin, required String pin}) async {
    try {
      return (await _ch.invokeMethod<bool>('grantUsbAccess', {
            'durationMin': durationMin,
            'pin': pin,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> revokeUsbAccess() async {
    try {
      return (await _ch.invokeMethod<bool>('revokeUsbAccess')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setStealthCalendarMode(bool enabled) async {
    try {
      return (await _ch.invokeMethod<bool>('setStealthCalendarMode', {'enabled': enabled})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> stopPanicLockdown(String pin) async {
    try {
      return (await _ch.invokeMethod<bool>('stopPanicLockdown', {'pin': pin})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<(bool, String)> triggerTestTelegramAlert() async {
    try {
      final raw = await _ch.invokeMethod<dynamic>('triggerTestTelegramAlert');
      if (raw is String && raw.isNotEmpty) {
        final m = jsonDecode(raw);
        if (m is Map) {
          return (m['ok'] == true, (m['message'] ?? '').toString());
        }
      }
      if (raw is bool) {
        return (raw, raw ? 'Отправлено' : 'Ошибка отправки');
      }
    } catch (e) {
      return (false, 'Ошибка: $e');
    }
    return (false, 'Нет ответа от сервиса');
  }

  static Future<bool> requestRootAndPermissions() async {
    try {
      return (await _ch.invokeMethod<bool>('requestRootAndPermissions')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openUsageSettings() async {
    try {
      return (await _ch.invokeMethod<bool>('openUsageSettings')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openAlarmSettings() async {
    try {
      return (await _ch.invokeMethod<bool>('openAlarmSettings')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openStorageSettings() async {
    try {
      return (await _ch.invokeMethod<bool>('openStorageSettings')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openDeviceAdminSettings() async {
    try {
      return (await _ch.invokeMethod<bool>('openDeviceAdminSettings')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<InstalledAppInfo>> listAllInstalledApps() async {
    try {
      final raw = await _ch.invokeMethod<String>('listInstalledApps');
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw);
      if (list is List) {
        return list.whereType<Map>().map((e) => InstalledAppInfo.fromMap(e)).toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<List<FsEntryItem>> listDirectory(String dirPath) async {
    try {
      final raw = await _ch.invokeMethod<String>('listDirectory', {'path': dirPath});
      if (raw == null || raw.isEmpty) return const [];
      final list = jsonDecode(raw);
      if (list is List) {
        return list.whereType<Map>().map((e) => FsEntryItem.fromMap(e)).toList();
      }
    } catch (_) {}
    return const [];
  }

  static Future<bool> toggleAppFirewall(int uid, String pkg, bool block) async {
    try {
      return (await _ch.invokeMethod<bool>('toggleAppFirewall', {
            'uid': uid,
            'pkg': pkg,
            'block': block,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> toggleAppFreeze(String pkg, bool freeze) async {
    try {
      return (await _ch.invokeMethod<bool>('toggleAppFreeze', {
            'pkg': pkg,
            'freeze': freeze,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> forceStopAndClearCache(String pkg) async {
    try {
      return (await _ch.invokeMethod<bool>('forceStopAndClearCache', {'pkg': pkg})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String> purgeSystemRamAndCaches() async {
    try {
      return (await _ch.invokeMethod<String>('purgeSystemRamAndCaches')) ?? 'Выполнено';
    } catch (_) {
      return 'Ошибка очистки';
    }
  }

  static Future<bool> setAppDailyLimit(String pkg, int minutes) async {
    try {
      return (await _ch.invokeMethod<bool>('setAppDailyLimit', {
            'pkg': pkg,
            'minutes': minutes,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> saveAutoWipeConfig(Map<String, dynamic> config) async {
    try {
      final payload = jsonEncode(config);
      return (await _ch.invokeMethod<bool>('saveAutoWipeConfig', payload)) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> confirmOwnerCheckIn() async {
    try {
      return (await _ch.invokeMethod<bool>('confirmOwnerCheckIn')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> executeWipeNow() async {
    try {
      final raw = await _ch.invokeMethod<String>('executeWipeNow');
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw);
        if (m is Map) return Map<String, dynamic>.from(m);
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  static Future<bool> clearWipeLogs(String pin) async {
    try {
      return (await _ch.invokeMethod<bool>('clearWipeLogs', {'pin': pin})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> pickSystemFile() async {
    try {
      return await _ch.invokeMethod<String>('pickFilePath');
    } catch (_) {
      return null;
    }
  }

  static Future<String?> pickSystemFolder() async {
    try {
      return await _ch.invokeMethod<String>('pickFolderPath');
    } catch (_) {
      return null;
    }
  }

  static Future<AppGuardConfig> getGuardConfig() async {
    try {
      final raw = await _ch.invokeMethod<String>('getGuardConfig');
      if (raw != null && raw.isNotEmpty) {
        final m = jsonDecode(raw);
        if (m is Map) return AppGuardConfig.fromMap(m);
      }
    } catch (_) {}
    return const AppGuardConfig();
  }

  static Future<bool> saveGuardConfig({
    required bool enabled,
    required String defaultMode,
    required List<GuardedAppItem> protectedApps,
  }) async {
    try {
      final payload = jsonEncode({
        'enabled': enabled,
        'defaultMode': defaultMode,
        'protectedApps': protectedApps.map((e) => e.toJson()).toList(),
      });
      return (await _ch.invokeMethod<bool>('saveGuardConfig', payload)) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> pauseAppGuard(int minutes, String pin) async {
    try {
      return (await _ch.invokeMethod<bool>('pauseAppGuard', {
            'minutes': minutes,
            'pin': pin,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> resumeAppGuard() async {
    try {
      return (await _ch.invokeMethod<bool>('resumeAppGuard')) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> restoreHiddenApp(String pkg, String pin) async {
    try {
      return (await _ch.invokeMethod<bool>('restoreHiddenApp', {
            'pkg': pkg,
            'pin': pin,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> clearIntrusionLog(String pin) async {
    try {
      return (await _ch.invokeMethod<bool>('clearIntrusionLog', {'pin': pin})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> startTestSiren({int durationMs = 4500, String? sirenId}) async {
    try {
      return (await _ch.invokeMethod<bool>('startTestSiren', {
            'durationMs': durationMs,
            if (sirenId != null) 'sirenId': sirenId,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> stopTestSiren() async {
    try {
      await _ch.invokeMethod<bool>('stopTestSiren');
    } catch (_) {}
  }

  static Future<bool> setDisguiseMode(String mode) async {
    try {
      return (await _ch.invokeMethod<bool>('setDisguiseMode', {'mode': mode})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> setSelectedSiren(String sirenId) async {
    try {
      return (await _ch.invokeMethod<bool>('setSelectedSiren', {'sirenId': sirenId})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String> getSelectedSiren() async {
    try {
      return (await _ch.invokeMethod<String>('getSelectedSiren')) ?? 'classic';
    } catch (_) {
      return 'classic';
    }
  }

  static Future<bool> hideAppManually(String pkg, String label) async {
    try {
      return (await _ch.invokeMethod<bool>('hideAppManually', {
            'pkg': pkg,
            'label': label,
          })) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> triggerManualPanic({String reason = 'ручная активация тревоги'}) async {
    try {
      return (await _ch.invokeMethod<bool>('triggerManualPanic', {'reason': reason})) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String> getCurrentLocationText() async {
    try {
      return (await _ch.invokeMethod<String>('getCurrentLocationText')) ?? 'недоступно';
    } catch (_) {
      return 'недоступно';
    }
  }
}
