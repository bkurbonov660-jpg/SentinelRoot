import 'package:flutter/material.dart';

// Modern Calm Fintech Minimalism:
// Obsidian Dark + Warm Editorial Cream
// Borderless Tonal Surfaces (elevation: 0, no borders, no shadows) + Capsule buttons
class SPalette {
  final bool isDark;
  final Color bg;
  final Color card;
  final Color tint;
  final Color ink;
  final Color sub;
  final Color primary;
  final Color onPrimary;
  final Color gold;
  final Color onGold;
  final Color goldText;
  final Color info;
  final Color danger;
  final Color dockBg;
  final Color dockActive;
  final Color dockOnActive;
  final Color dockInactive;

  const SPalette({
    required this.isDark,
    required this.bg,
    required this.card,
    required this.tint,
    required this.ink,
    required this.sub,
    required this.primary,
    required this.onPrimary,
    required this.gold,
    required this.onGold,
    required this.goldText,
    required this.info,
    required this.danger,
    required this.dockBg,
    required this.dockActive,
    required this.dockOnActive,
    required this.dockInactive,
  });

  static const dark = SPalette(
    isDark: true,
    bg: Color(0xFF09090B),
    card: Color(0xFF141418),
    tint: Color(0xFF1E1E24),
    ink: Color(0xFFF5F3EE),
    sub: Color(0xFF9E9B93),
    primary: Color(0xFF39E5A5),
    onPrimary: Color(0xFF042216),
    gold: Color(0xFFF5C84C),
    onGold: Color(0xFF241900),
    goldText: Color(0xFFF5C84C),
    info: Color(0xFF72B8FF),
    danger: Color(0xFFFF827A),
    dockBg: Color(0xFF141418),
    dockActive: Color(0xFFF5C84C),
    dockOnActive: Color(0xFF241900),
    dockInactive: Color(0xFF9E9B93),
  );

  static const light = SPalette(
    isDark: false,
    bg: Color(0xFFF4F1EA),
    card: Color(0xFFFFFFFF),
    tint: Color(0xFFECE8DF),
    ink: Color(0xFF111113),
    sub: Color(0xFF52504A),
    primary: Color(0xFF0A6B4A),
    onPrimary: Color(0xFFFFFFFF),
    gold: Color(0xFFF2BE2C),
    onGold: Color(0xFF1F1600),
    goldText: Color(0xFF7D5600),
    info: Color(0xFF1D4ED8),
    danger: Color(0xFFB3261E),
    dockBg: Color(0xFF151518),
    dockActive: Color(0xFFF2BE2C),
    dockOnActive: Color(0xFF1F1600),
    dockInactive: Color(0xFFB4B0A8),
  );
}

class SPaletteScope extends InheritedWidget {
  final SPalette palette;
  const SPaletteScope({required this.palette, required super.child, super.key});

  static SPalette of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<SPaletteScope>();
    return scope?.palette ?? SPalette.dark;
  }

  @override
  bool updateShouldNotify(covariant SPaletteScope oldWidget) =>
      oldWidget.palette.isDark != palette.isDark;
}

class SText {
  static const String fontFamily = 'Roboto';

  static TextStyle hero(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 30,
        fontWeight: FontWeight.w800,
        color: color,
        letterSpacing: -0.7,
        height: 1.12,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle title(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 16,
        fontWeight: FontWeight.w800,
        color: color,
        letterSpacing: -0.25,
        height: 1.25,
      );

  static TextStyle body(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        color: color,
        height: 1.38,
      );

  static TextStyle caption(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: color,
        height: 1.3,
      );

  static TextStyle label(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: color,
        letterSpacing: 0.4,
        height: 1.2,
      );

  static TextStyle metric(Color color) => TextStyle(
        fontFamily: fontFamily,
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: color,
        letterSpacing: -0.4,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

String pad2(int n) => n.toString().padLeft(2, '0');

String formatDuration(int ms, {bool clockMode = false}) {
  if (ms <= 0) return clockMode ? '00:00:00' : '0 мин';
  final totalSec = ms ~/ 1000;
  final days = totalSec ~/ 86400;
  final hours = (totalSec % 86400) ~/ 3600;
  final mins = (totalSec % 3600) ~/ 60;
  final secs = totalSec % 60;
  if (clockMode) {
    if (days > 0) return '${days}д ${pad2(hours)}:${pad2(mins)}:${pad2(secs)}';
    return '${pad2(hours)}:${pad2(mins)}:${pad2(secs)}';
  }
  final parts = <String>[];
  if (days > 0) parts.add('$days д');
  if (hours > 0) parts.add('$hours ч');
  if (mins > 0 || parts.isEmpty) parts.add('$mins мин');
  return parts.join(' ');
}

String formatDataSize(int bytes) {
  if (bytes <= 0) return '0 Б';
  const kb = 1024.0;
  const mb = kb * 1024.0;
  const gb = mb * 1024.0;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} ГБ';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} МБ';
  if (bytes >= kb) return '${(bytes / kb).toStringAsFixed(0)} КБ';
  return '$bytes Б';
}

String formatSpeed(int bytesPerSec) {
  if (bytesPerSec <= 0) return '0 B/s';
  const kb = 1024.0;
  const mb = kb * 1024.0;
  if (bytesPerSec >= mb) return '${(bytesPerSec / mb).toStringAsFixed(2)} MB/s';
  if (bytesPerSec >= kb) return '${(bytesPerSec / kb).toStringAsFixed(2)} KB/s';
  return '$bytesPerSec B/s';
}

String formatSpeedCompact(int bytesPerSec) {
  if (bytesPerSec <= 0) return '0 Б/с';
  const kb = 1024.0;
  const mb = kb * 1024.0;
  if (bytesPerSec >= mb) return '${(bytesPerSec / mb).toStringAsFixed(1)} МБ/с';
  if (bytesPerSec >= kb) return '${(bytesPerSec / kb).toStringAsFixed(0)} КБ/с';
  return '$bytesPerSec Б/с';
}

String formatTimestamp(int ts) {
  if (ts <= 0) return '—';
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${pad2(d.day)}.${pad2(d.month)}.${d.year} ${pad2(d.hour)}:${pad2(d.minute)}:${pad2(d.second)}';
}

String formatTimeShort(int ts) {
  if (ts <= 0) return '—';
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  return '${pad2(d.day)}.${pad2(d.month)} ${pad2(d.hour)}:${pad2(d.minute)}';
}

String dateKeyFromDate(DateTime d) =>
    '${d.year}-${pad2(d.month)}-${pad2(d.day)}';
