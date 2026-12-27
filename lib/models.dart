class AppUsageItem {
  final String packageName;
  final String appName;
  final int uid;
  final int usageMs;
  final int lastUsedTs;
  final int mobileBytes;
  final int wifiBytes;
  final bool isSystem;
  final bool isFrozen;
  final bool isNetBlocked;
  final int dailyLimitMinutes;

  const AppUsageItem({
    required this.packageName,
    required this.appName,
    required this.uid,
    required this.usageMs,
    required this.lastUsedTs,
    required this.mobileBytes,
    required this.wifiBytes,
    required this.isSystem,
    required this.isFrozen,
    required this.isNetBlocked,
    required this.dailyLimitMinutes,
  });

  int get totalBytes => mobileBytes + wifiBytes;

  // Скрытый фоновый потребитель: экран <1 мин, но трафик >256 КБ
  bool get isBackgroundDrainer => usageMs < 60000 && totalBytes > 256 * 1024;

  factory AppUsageItem.fromMap(Map<dynamic, dynamic> m) {
    return AppUsageItem(
      packageName: (m['pkg'] ?? '').toString(),
      appName: (m['name'] ?? m['pkg'] ?? '').toString(),
      uid: (m['uid'] as num?)?.toInt() ?? 0,
      usageMs: (m['usageMs'] as num?)?.toInt() ?? 0,
      lastUsedTs: (m['lastUsed'] as num?)?.toInt() ?? 0,
      mobileBytes: (m['mobileBytes'] as num?)?.toInt() ?? 0,
      wifiBytes: (m['wifiBytes'] as num?)?.toInt() ?? 0,
      isSystem: m['isSystem'] == true,
      isFrozen: m['isFrozen'] == true,
      isNetBlocked: m['isNetBlocked'] == true,
      dailyLimitMinutes: (m['dailyLimitMinutes'] as num?)?.toInt() ?? 0,
    );
  }
}

class NetSpeedSnapshot {
  final int rxBps;
  final int txBps;
  final String iface;
  final Map<int, int> uidRxBps;
  final Map<int, int> uidTxBps;

  const NetSpeedSnapshot({
    this.rxBps = 0,
    this.txBps = 0,
    this.iface = 'auto',
    this.uidRxBps = const {},
    this.uidTxBps = const {},
  });

  factory NetSpeedSnapshot.fromMap(Map<dynamic, dynamic> m) {
    Map<int, int> parseUidMap(dynamic raw) {
      final out = <int, int>{};
      if (raw is Map) {
        raw.forEach((k, v) {
          final uid = int.tryParse(k.toString()) ?? 0;
          final bps = (v as num?)?.toInt() ?? 0;
          if (uid > 0 && bps > 0) out[uid] = bps;
        });
      }
      return out;
    }

    return NetSpeedSnapshot(
      rxBps: (m['rxBps'] as num?)?.toInt() ?? 0,
      txBps: (m['txBps'] as num?)?.toInt() ?? 0,
      iface: (m['iface'] ?? 'auto').toString(),
      uidRxBps: parseUidMap(m['uidRxBps']),
      uidTxBps: parseUidMap(m['uidTxBps']),
    );
  }
}

class DiagnosticsSnapshot {
  final bool hasRoot;
  final bool hasUsagePerm;
  final bool canExactAlarm;
  final bool hasStoragePerm;
  final bool isDeviceAdmin;
  final bool telegramConfigured;
  final bool stealthEnabled;
  final bool panicActive;
  final int panicAttempts;
  final int selfDestructAtTs;
  final int androidSdk;
  final String deviceModel;

  const DiagnosticsSnapshot({
    this.hasRoot = false,
    this.hasUsagePerm = false,
    this.canExactAlarm = true,
    this.hasStoragePerm = true,
    this.isDeviceAdmin = false,
    this.telegramConfigured = false,
    this.stealthEnabled = false,
    this.panicActive = false,
    this.panicAttempts = 0,
    this.selfDestructAtTs = 0,
    this.androidSdk = 0,
    this.deviceModel = 'Android',
  });

  int get score {
    var ok = 0;
    if (hasRoot) ok++;
    if (hasUsagePerm) ok++;
    if (canExactAlarm) ok++;
    if (hasStoragePerm) ok++;
    if (isDeviceAdmin) ok++;
    if (telegramConfigured) ok++;
    return ok;
  }

  int get maxScore => 6;

  factory DiagnosticsSnapshot.fromMap(Map<dynamic, dynamic> m) {
    return DiagnosticsSnapshot(
      hasRoot: m['hasRoot'] == true,
      hasUsagePerm: m['hasUsagePerm'] == true,
      canExactAlarm: m['canExactAlarm'] != false,
      hasStoragePerm: m['hasStoragePerm'] != false,
      isDeviceAdmin: m['isDeviceAdmin'] == true,
      telegramConfigured: m['telegramConfigured'] == true,
      stealthEnabled: m['stealthEnabled'] == true,
      panicActive: m['panicActive'] == true,
      panicAttempts: (m['panicAttempts'] as num?)?.toInt() ?? 0,
      selfDestructAtTs: (m['selfDestructAtTs'] as num?)?.toInt() ?? 0,
      androidSdk: (m['androidSdk'] as num?)?.toInt() ?? 0,
      deviceModel: (m['deviceModel'] ?? 'Android').toString(),
    );
  }
}

class UsbGuardStatus {
  final bool permitted;
  final int expiresAtTs;
  final bool stealthCalendarEnabled;
  final int panicAttempts;
  final bool panicActive;
  final int selfDestructAtTs;

  const UsbGuardStatus({
    this.permitted = false,
    this.expiresAtTs = 0,
    this.stealthCalendarEnabled = false,
    this.panicAttempts = 0,
    this.panicActive = false,
    this.selfDestructAtTs = 0,
  });

  factory UsbGuardStatus.fromMap(Map<dynamic, dynamic> m) {
    return UsbGuardStatus(
      permitted: m['permitted'] == true,
      expiresAtTs: (m['expiresAtTs'] as num?)?.toInt() ?? 0,
      stealthCalendarEnabled: m['stealthCalendarEnabled'] == true,
      panicAttempts: (m['panicAttempts'] as num?)?.toInt() ?? 0,
      panicActive: m['panicActive'] == true,
      selfDestructAtTs: (m['selfDestructAtTs'] as num?)?.toInt() ?? 0,
    );
  }
}

class InstalledAppInfo {
  final String packageName;
  final String appName;
  final int uid;
  final bool isSystem;
  final bool isFrozen;

  const InstalledAppInfo({
    required this.packageName,
    required this.appName,
    required this.uid,
    required this.isSystem,
    required this.isFrozen,
  });

  factory InstalledAppInfo.fromMap(Map<dynamic, dynamic> m) {
    return InstalledAppInfo(
      packageName: (m['pkg'] ?? '').toString(),
      appName: (m['name'] ?? m['pkg'] ?? '').toString(),
      uid: (m['uid'] as num?)?.toInt() ?? 0,
      isSystem: m['isSystem'] == true,
      isFrozen: m['isFrozen'] == true,
    );
  }
}

class FsEntryItem {
  final String name;
  final String path;
  final bool isDir;
  final int sizeBytes;
  final int modifiedTs;

  const FsEntryItem({
    required this.name,
    required this.path,
    required this.isDir,
    required this.sizeBytes,
    required this.modifiedTs,
  });

  factory FsEntryItem.fromMap(Map<dynamic, dynamic> m) {
    return FsEntryItem(
      name: (m['name'] ?? '').toString(),
      path: (m['path'] ?? '').toString(),
      isDir: m['isDir'] == true,
      sizeBytes: (m['size'] as num?)?.toInt() ?? 0,
      modifiedTs: (m['modified'] as num?)?.toInt() ?? 0,
    );
  }
}

class PowerEventItem {
  final int offFromTs;
  final int onAtTs;
  final int offDurationMs;
  final int prevActiveDurationMs;
  final int batteryAtOff;

  const PowerEventItem({
    required this.offFromTs,
    required this.onAtTs,
    required this.offDurationMs,
    required this.prevActiveDurationMs,
    required this.batteryAtOff,
  });

  factory PowerEventItem.fromMap(Map<dynamic, dynamic> m) {
    return PowerEventItem(
      offFromTs: (m['offFromTs'] as num?)?.toInt() ?? 0,
      onAtTs: (m['onAtTs'] as num?)?.toInt() ?? 0,
      offDurationMs: (m['offDurationMs'] as num?)?.toInt() ?? 0,
      prevActiveDurationMs: (m['prevActiveMs'] as num?)?.toInt() ?? 0,
      batteryAtOff: (m['battery'] as num?)?.toInt() ?? -1,
    );
  }
}

class PowerStateSnapshot {
  final int bootTimeTs;
  final int currentUptimeMs;
  final int accumulatedActiveMs;
  final int accumulatedOffMs;
  final int firstInstallTs;
  final int lastHeartbeatTs;
  final int batteryPct;
  final bool isCharging;
  final bool hasRoot;
  final bool hasUsagePerm;
  final int ramTotalMb;
  final int ramUsedMb;
  final List<PowerEventItem> history;

  const PowerStateSnapshot({
    required this.bootTimeTs,
    required this.currentUptimeMs,
    required this.accumulatedActiveMs,
    required this.accumulatedOffMs,
    required this.firstInstallTs,
    required this.lastHeartbeatTs,
    required this.batteryPct,
    required this.isCharging,
    required this.hasRoot,
    required this.hasUsagePerm,
    required this.ramTotalMb,
    required this.ramUsedMb,
    required this.history,
  });

  int get ramUsagePct =>
      ramTotalMb > 0 ? ((ramUsedMb * 100) ~/ ramTotalMb).clamp(0, 100) : 0;

  factory PowerStateSnapshot.fromMap(Map<dynamic, dynamic> m) {
    final rawHist = m['history'];
    final hist = <PowerEventItem>[];
    if (rawHist is List) {
      for (final x in rawHist) {
        if (x is Map) hist.add(PowerEventItem.fromMap(x));
      }
    }
    return PowerStateSnapshot(
      bootTimeTs: (m['bootTimeTs'] as num?)?.toInt() ?? 0,
      currentUptimeMs: (m['currentUptimeMs'] as num?)?.toInt() ?? 0,
      accumulatedActiveMs: (m['accumulatedActiveMs'] as num?)?.toInt() ?? 0,
      accumulatedOffMs: (m['accumulatedOffMs'] as num?)?.toInt() ?? 0,
      firstInstallTs: (m['firstInstallTs'] as num?)?.toInt() ?? 0,
      lastHeartbeatTs: (m['lastHeartbeatTs'] as num?)?.toInt() ?? 0,
      batteryPct: (m['batteryPct'] as num?)?.toInt() ?? 100,
      isCharging: m['isCharging'] == true,
      hasRoot: m['hasRoot'] == true,
      hasUsagePerm: m['hasUsagePerm'] == true,
      ramTotalMb: (m['ramTotalMb'] as num?)?.toInt() ?? 4096,
      ramUsedMb: (m['ramUsedMb'] as num?)?.toInt() ?? 2048,
      history: hist,
    );
  }
}

class WipeTargetItem {
  final String id;
  final String kind; // 'app' or 'file'
  final String mode; // 'delete' or 'freeze'
  final String label;
  final String target;
  final int sizeBytes;

  const WipeTargetItem({
    required this.id,
    required this.kind,
    this.mode = 'delete',
    required this.label,
    required this.target,
    this.sizeBytes = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'mode': mode,
        'label': label,
        'target': target,
        'sizeBytes': sizeBytes,
      };

  factory WipeTargetItem.fromJson(Map<dynamic, dynamic> m) {
    return WipeTargetItem(
      id: (m['id'] ?? '').toString(),
      kind: (m['kind'] ?? 'file').toString(),
      mode: (m['mode'] ?? 'delete').toString(),
      label: (m['label'] ?? '').toString(),
      target: (m['target'] ?? '').toString(),
      sizeBytes: (m['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }
}

class WipeLogEntry {
  final int ts;
  final String target;
  final String kind;
  final bool ok;
  final String details;

  const WipeLogEntry({
    required this.ts,
    required this.target,
    required this.kind,
    required this.ok,
    required this.details,
  });

  factory WipeLogEntry.fromJson(Map<dynamic, dynamic> m) {
    return WipeLogEntry(
      ts: (m['ts'] as num?)?.toInt() ?? 0,
      target: (m['target'] ?? '').toString(),
      kind: (m['kind'] ?? '').toString(),
      ok: m['ok'] == true,
      details: (m['details'] ?? '').toString(),
    );
  }
}

class SirenOption {
  final String id;
  final String name;
  final String description;
  const SirenOption(this.id, this.name, this.description);
}

class CalendarNote {
  final String id;
  final String dateKey; // yyyy-mm-dd
  final String time;
  final String endTime;
  final String title;
  final String note;
  final String category; // 'work' | 'personal' | 'health' | 'important'
  final String repeat; // 'none' | 'daily' | 'weekly' | 'monthly'

  const CalendarNote({
    required this.id,
    required this.dateKey,
    required this.time,
    this.endTime = '',
    required this.title,
    required this.note,
    this.category = 'personal',
    this.repeat = 'none',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'dateKey': dateKey,
        'time': time,
        'endTime': endTime,
        'title': title,
        'note': note,
        'category': category,
        'repeat': repeat,
      };

  factory CalendarNote.fromJson(Map<dynamic, dynamic> m) {
    return CalendarNote(
      id: (m['id'] ?? '').toString(),
      dateKey: (m['dateKey'] ?? '').toString(),
      time: (m['time'] ?? '10:00').toString(),
      endTime: (m['endTime'] ?? '').toString(),
      title: (m['title'] ?? '').toString(),
      note: (m['note'] ?? '').toString(),
      category: (m['category'] ?? 'personal').toString(),
      repeat: (m['repeat'] ?? 'none').toString(),
    );
  }
}

class GuardedAppItem {
  final String packageName;
  final String appName;
  final String mode; // 'disable' | 'delete'

  const GuardedAppItem({
    required this.packageName,
    required this.appName,
    this.mode = 'disable',
  });

  Map<String, dynamic> toJson() => {
        'pkg': packageName,
        'label': appName,
        'mode': mode,
      };

  factory GuardedAppItem.fromJson(Map<dynamic, dynamic> m) {
    return GuardedAppItem(
      packageName: (m['pkg'] ?? '').toString(),
      appName: (m['label'] ?? m['pkg'] ?? '').toString(),
      mode: (m['mode'] ?? 'disable').toString() == 'delete' ? 'delete' : 'disable',
    );
  }
}

class HiddenAppRecord {
  final String packageName;
  final String appName;
  final String action; // 'disabled' | 'deleted'
  final int ts;

  const HiddenAppRecord({
    required this.packageName,
    required this.appName,
    required this.action,
    required this.ts,
  });

  factory HiddenAppRecord.fromJson(Map<dynamic, dynamic> m) {
    return HiddenAppRecord(
      packageName: (m['pkg'] ?? '').toString(),
      appName: (m['label'] ?? m['pkg'] ?? '').toString(),
      action: (m['action'] ?? 'disabled').toString(),
      ts: (m['ts'] as num?)?.toInt() ?? 0,
    );
  }
}

class IntrusionEntry {
  final int ts;
  final String packageName;
  final String appName;
  final int attempts;
  final String coords;
  final String action;

  const IntrusionEntry({
    required this.ts,
    required this.packageName,
    required this.appName,
    required this.attempts,
    required this.coords,
    required this.action,
  });

  factory IntrusionEntry.fromJson(Map<dynamic, dynamic> m) {
    return IntrusionEntry(
      ts: (m['ts'] as num?)?.toInt() ?? 0,
      packageName: (m['pkg'] ?? '').toString(),
      appName: (m['label'] ?? m['pkg'] ?? '').toString(),
      attempts: (m['attempts'] as num?)?.toInt() ?? 0,
      coords: (m['coords'] ?? '').toString(),
      action: (m['action'] ?? '').toString(),
    );
  }
}

class AppGuardConfig {
  final bool enabled;
  final String defaultMode; // 'disable' | 'delete'
  final int pauseUntilTs;
  final List<GuardedAppItem> protectedApps;
  final List<HiddenAppRecord> hiddenApps;
  final List<IntrusionEntry> intrusions;

  const AppGuardConfig({
    this.enabled = false,
    this.defaultMode = 'disable',
    this.pauseUntilTs = 0,
    this.protectedApps = const [],
    this.hiddenApps = const [],
    this.intrusions = const [],
  });

  bool isPausedAt(int nowMs) => pauseUntilTs > nowMs;

  factory AppGuardConfig.fromMap(Map<dynamic, dynamic> m) {
    final pList = <GuardedAppItem>[];
    if (m['protectedApps'] is List) {
      for (final x in m['protectedApps'] as List) {
        if (x is Map) pList.add(GuardedAppItem.fromJson(x));
      }
    }
    final hList = <HiddenAppRecord>[];
    if (m['hiddenApps'] is List) {
      for (final x in m['hiddenApps'] as List) {
        if (x is Map) hList.add(HiddenAppRecord.fromJson(x));
      }
    }
    final iList = <IntrusionEntry>[];
    if (m['intrusions'] is List) {
      for (final x in m['intrusions'] as List) {
        if (x is Map) iList.add(IntrusionEntry.fromJson(x));
      }
    }
    return AppGuardConfig(
      enabled: m['enabled'] == true,
      defaultMode: (m['defaultMode'] ?? 'disable').toString() == 'delete' ? 'delete' : 'disable',
      pauseUntilTs: (m['pauseUntilTs'] as num?)?.toInt() ?? 0,
      protectedApps: pList,
      hiddenApps: hList,
      intrusions: iList,
    );
  }
}
