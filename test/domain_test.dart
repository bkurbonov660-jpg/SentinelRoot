import 'package:flutter_test/flutter_test.dart';
import 'package:sentinelroot/app_state.dart';
import 'package:sentinelroot/decoy_calculator_page.dart';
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
    expect(next3am < laterNow, true);
  });

  test('evaluateMathExpression handles precedence, parens, scientific ops & secret formula', () {
    expect(evaluateMathExpression('2+2*3'), 8);
    expect(evaluateMathExpression('(2+2)*3'), 12);
    expect(evaluateMathExpression('9058+9058'), 18116);
    expect(evaluateMathExpression('sqrt(81)'), 9);
    expect(evaluateMathExpression('2^5'), 32);
    expect(evaluateMathExpression('10÷0'), null);
  });

  test('CalendarNote round-trips extended fields cleanly', () {
    const note = CalendarNote(
      id: '42',
      dateKey: '2026-12-27',
      time: '09:30',
      endTime: '10:30',
      title: 'Встреча',
      note: 'Офис',
      category: 'work',
      repeat: 'weekly',
    );
    final parsed = CalendarNote.fromJson(note.toJson());
    expect(parsed.endTime, '10:30');
    expect(parsed.category, 'work');
    expect(parsed.repeat, 'weekly');
  });

  test('AppGuardConfig parses protected apps, hidden vault, and intrusions', () {
    final cfg = AppGuardConfig.fromMap({
      'enabled': true,
      'defaultMode': 'delete',
      'pauseUntilTs': 0,
      'protectedApps': [
        {'pkg': 'com.instagram.android', 'label': 'Instagram', 'mode': 'disable'},
      ],
      'hiddenApps': [
        {'pkg': 'com.instagram.android', 'label': 'Instagram', 'action': 'manual_hidden', 'ts': 1000},
      ],
      'intrusions': [
        {
          'ts': 2000,
          'pkg': 'com.instagram.android',
          'label': 'Instagram',
          'attempts': 1,
          'coords': '38.559772, 68.787038',
          'action': 'тревога + GPS',
        },
      ],
    });
    expect(cfg.enabled, true);
    expect(cfg.hiddenApps.first.action, 'manual_hidden');
    expect(cfg.intrusions.first.attempts, 1);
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
  });
}
