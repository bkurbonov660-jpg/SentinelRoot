import 'package:flutter_test/flutter_test.dart';
import 'package:sentinelroot/app_state.dart';
import 'package:sentinelroot/models.dart';
import 'package:sentinelroot/theme.dart';

void main() {
  test('formatSpeed and formatSpeedCompact format B/s, KB/s, and MB/s', () {
    expect(formatSpeed(0), '0 B/s');
    expect(formatSpeed(1024), '1.00 KB/s');
    expect(formatSpeed(1048576), '1.00 MB/s');
    expect(formatSpeedCompact(0), '0 Б/с');
    expect(formatSpeedCompact(2048), '2 КБ/с');
    expect(formatSpeedCompact(2 * 1024 * 1024), '2.0 МБ/с');
  });

  test('computeNextTriggerTimestamp anchors to lastConfirmMs consistently with Kotlin', () {
    final confirm = DateTime(2026, 10, 29, 2, 15).millisecondsSinceEpoch;
    final laterNow = DateTime(2026, 10, 30, 12, 0).millisecondsSinceEpoch;

    final next3am = computeNextTriggerTimestamp(
      nowMs: laterNow,
      lastConfirmMs: confirm,
      intervalHours: 24,
      useExactTime: true,
      triggerHour: 3,
      triggerMinute: 0,
    );
    final dt = DateTime.fromMillisecondsSinceEpoch(next3am);
    expect(dt.year, 2026);
    expect(dt.month, 10);
    expect(dt.day, 29);
    expect(dt.hour, 3);
    expect(dt.minute, 0);
    // Должен быть просрочен относительно laterNow (не перескакивать вперёд!)
    expect(next3am < laterNow, true);
  });

  test('AppUsageItem detects hidden background drainer accurately', () {
    final item = AppUsageItem.fromMap({
      'pkg': 'com.tracker.bg',
      'name': 'BgService',
      'uid': 10210,
      'usageMs': 5000,
      'mobileBytes': 500000,
      'wifiBytes': 200000,
      'isSystem': false,
      'isFrozen': false,
      'isNetBlocked': false,
      'dailyLimitMinutes': 0,
    });
    expect(item.isBackgroundDrainer, true);
  });

  test('DiagnosticsSnapshot calculates score accurately', () {
    final d = DiagnosticsSnapshot.fromMap({
      'hasRoot': true,
      'hasUsagePerm': true,
      'canExactAlarm': false,
      'hasStoragePerm': true,
      'isDeviceAdmin': false,
      'telegramConfigured': true,
      'androidSdk': 34,
      'deviceModel': 'Pixel',
    });
    expect(d.score, 4);
    expect(d.maxScore, 6);
    expect(d.androidSdk, 34);
  });

  test('NetSpeedSnapshot parses both uidRxBps and uidTxBps', () {
    final s = NetSpeedSnapshot.fromMap({
      'rxBps': 5000,
      'txBps': 1200,
      'iface': 'wlan0',
      'uidRxBps': {'10100': 4000},
      'uidTxBps': {'10100': 900},
    });
    expect(s.uidRxBps[10100], 4000);
    expect(s.uidTxBps[10100], 900);
  });

  test('CalendarNote round-trips JSON cleanly', () {
    const note = CalendarNote(
      id: '1',
      dateKey: '2026-12-27',
      time: '09:30',
      title: 'Встреча',
      note: 'Офис',
    );
    final parsed = CalendarNote.fromJson(note.toJson());
    expect(parsed.dateKey, '2026-12-27');
    expect(parsed.time, '09:30');
    expect(parsed.title, 'Встреча');
    expect(parsed.note, 'Офис');
  });

  test('AppGuardConfig parses protected apps, hidden vault, and intrusions', () {
    final cfg = AppGuardConfig.fromMap({
      'enabled': true,
      'defaultMode': 'delete',
      'pauseUntilTs': 0,
      'protectedApps': [
        {'pkg': 'com.instagram.android', 'label': 'Instagram', 'mode': 'disable'},
        {'pkg': 'com.zhiliaoapp.musically', 'label': 'TikTok', 'mode': 'delete'},
      ],
      'hiddenApps': [
        {'pkg': 'com.instagram.android', 'label': 'Instagram', 'action': 'disabled', 'ts': 1000},
      ],
      'intrusions': [
        {
          'ts': 2000,
          'pkg': 'com.instagram.android',
          'label': 'Instagram',
          'attempts': 3,
          'coords': '38.559772, 68.787038',
          'action': 'отключено и скрыто',
        },
      ],
    });
    expect(cfg.enabled, true);
    expect(cfg.defaultMode, 'delete');
    expect(cfg.protectedApps.length, 2);
    expect(cfg.protectedApps.first.mode, 'disable');
    expect(cfg.protectedApps.last.mode, 'delete');
    expect(cfg.hiddenApps.length, 1);
    expect(cfg.intrusions.first.attempts, 3);
  });
}
