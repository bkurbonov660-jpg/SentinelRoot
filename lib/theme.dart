import 'package:flutter/material.dart';

// Astral Sentinel — между строгой классикой и спокойным техно-фэнтези
// Глубокий обсидиан, мягкое индиго-свечение, ясные акценты и высокая читаемость
class SColor {
  static const bg = Color(0xFF070910);
  static const bgAura = Color(0xFF0E1426);
  static const panel = Color(0xFF0F1524);
  static const card = Color(0xFF151D31);
  static const cardHigh = Color(0xFF1C2640);
  static const border = Color(0xFF263250);
  static const borderBright = Color(0xFF394B76);

  static const ink = Color(0xFFF3F6FC);
  static const sub = Color(0xFF9AA8C7);
  static const dim = Color(0xFF667698);

  static const cyan = Color(0xFF38BDF8); // Лёд / навигация / фокус
  static const violet = Color(0xFFA78BFA); // Аметист / идентичность / стелс
  static const emerald = Color(0xFF2DD4BF); // Нефрит / защита в норме / Wi-Fi
  static const amber = Color(0xFFFBBF24); // Янтарь / предупреждение / лимиты
  static const crimson = Color(0xFFFB7185); // Рубин / блокировка / очистка / тревога

  // Дневная палитра для максимально реалистичного прикрытия «Календарь»
  static const calBg = Color(0xFFF8FAFC);
  static const calSurface = Color(0xFFFFFFFF);
  static const calBorder = Color(0xFFE2E8F0);
  static const calInk = Color(0xFF0F172A);
  static const calSub = Color(0xFF64748B);
  static const calBlue = Color(0xFF2563EB);
}

class SText {
  static const String fontFamily = 'Roboto';

  static const TextStyle display = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w800,
    color: SColor.ink,
    letterSpacing: -0.6,
    height: 1.15,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle title = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16.5,
    fontWeight: FontWeight.w800,
    color: SColor.ink,
    letterSpacing: -0.25,
    height: 1.25,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: SColor.sub,
    height: 1.38,
  );

  static const TextStyle section = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w800,
    color: SColor.sub,
    letterSpacing: 0.9,
    height: 1.2,
  );

  static const TextStyle metric = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w800,
    color: SColor.ink,
    letterSpacing: -0.35,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  static const TextStyle mono = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12.5,
    fontWeight: FontWeight.w700,
    color: SColor.ink,
    letterSpacing: 0.1,
    fontFeatures: [FontFeature.tabularFigures()],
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
