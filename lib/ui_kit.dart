import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'native_bridge.dart';
import 'theme.dart';

// ── 1. Атмосферный фон (обсидиан + мягкое астральное сияние, RepaintBoundary для 60 FPS) ──
class AstralBackdrop extends StatelessWidget {
  final Widget child;
  const AstralBackdrop({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(-0.75, -0.95),
                  radius: 1.35,
                  colors: [
                    Color(0xFF162044),
                    Color(0xFF0A0F1D),
                    SColor.bg,
                  ],
                  stops: [0.0, 0.48, 1.0],
                ),
              ),
            ),
          ),
        ),
        const Positioned(
          top: -90,
          right: -70,
          child: RepaintBoundary(
            child: IgnorePointer(
              child: SizedBox(
                width: 260,
                height: 260,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        Color(0x28A78BFA),
                        Color(0x00A78BFA),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

// ── 2. Карточка Astral Glass (многослойность вместо тяжёлых рамок) ──
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? accentBorder;
  final double radius;
  final bool glow;
  final VoidCallback? onTap;

  const GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.accentBorder,
    this.radius = 20,
    this.glow = false,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final borderCol = accentBorder ?? SColor.border.withValues(alpha: 0.72);
    final box = Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            SColor.card.withValues(alpha: 0.88),
            SColor.panel.withValues(alpha: 0.94),
          ],
        ),
        border: Border.all(
          color: borderCol,
          width: accentBorder != null ? 1.2 : 1.0,
        ),
        boxShadow: glow && accentBorder != null
            ? [
                BoxShadow(
                  color: accentBorder!.withValues(alpha: 0.22),
                  blurRadius: 22,
                  spreadRadius: -2,
                  offset: const Offset(0, 6),
                ),
              ]
            : const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 14,
                  offset: Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        child: onTap != null
            ? InkWell(
                borderRadius: BorderRadius.circular(radius),
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              )
            : Padding(padding: padding, child: child),
      ),
    );
    return box;
  }
}

// ── 3. Понятный заголовок секции с пояснением в 1 строку ──
class SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  final Widget? trailing;

  const SectionHeader({
    required this.icon,
    required this.title,
    this.subtitle,
    this.color = SColor.cyan,
    this.trailing,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: color.withValues(alpha: 0.14),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: SText.title.copyWith(fontSize: 14.5)),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: const TextStyle(color: SColor.sub, fontSize: 11.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

// ── 4. Статусная пилюля (TacticalBadge) ──
class AstralBadge extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const AstralBadge(this.text, this.color, {this.icon, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        border: Border.all(color: color.withValues(alpha: 0.38)),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11.5, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontFamily: SText.fontFamily,
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.15,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

// ── 5. Ленивая иконка приложения (реальная Android-иконка с градиентным фолбэком) ──
class AppIconBadge extends StatefulWidget {
  final String packageName;
  final String appName;
  final double size;

  const AppIconBadge({
    required this.packageName,
    required this.appName,
    this.size = 42,
    super.key,
  });

  @override
  State<AppIconBadge> createState() => _AppIconBadgeState();
}

class _AppIconBadgeState extends State<AppIconBadge> {
  Uint8List? _bytes;

  static const _palettes = [
    [Color(0xFF0EA5E9), Color(0xFF6366F1)],
    [Color(0xFF14B8A6), Color(0xFF0284C7)],
    [Color(0xFF8B5CF6), Color(0xFFEC4899)],
    [Color(0xFFF59E0B), Color(0xFFEF4444)],
    [Color(0xFF10B981), Color(0xFF3B82F6)],
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AppIconBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.packageName != widget.packageName) _load();
  }

  void _load() {
    final cached = NativeBridge.getCachedIcon(widget.packageName);
    if (cached != null) {
      _bytes = cached;
      return;
    }
    _bytes = null;
    NativeBridge.getAppIcon(widget.packageName).then((data) {
      if (mounted && data != null) {
        setState(() => _bytes = data);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.size * 0.28;
    if (_bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: Image.memory(
          _bytes!,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      );
    }
    final hash = widget.packageName.hashCode.abs();
    final pair = _palettes[hash % _palettes.length];
    final letter = widget.appName.isNotEmpty ? widget.appName[0].toUpperCase() : 'A';
    return Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            pair[0].withValues(alpha: 0.28),
            pair[1].withValues(alpha: 0.28),
          ],
        ),
        border: Border.all(color: pair[0].withValues(alpha: 0.48)),
      ),
      child: Text(
        letter,
        style: TextStyle(
          color: SColor.ink,
          fontWeight: FontWeight.w800,
          fontSize: widget.size * 0.42,
        ),
      ),
    );
  }
}

// ── 6. Сегментированный переключатель (для периодов и подвкладок) ──
class AstralSegmentedBar<T> extends StatelessWidget {
  final T current;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  final Color activeColor;

  const AstralSegmentedBar({
    required this.current,
    required this.items,
    required this.onChanged,
    this.activeColor = SColor.cyan,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: SColor.panel.withValues(alpha: 0.92),
        border: Border.all(color: SColor.border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final it in items)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onChanged(it.$1);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 190),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: current == it.$1
                        ? LinearGradient(
                            colors: [
                              activeColor,
                              Color.lerp(activeColor, SColor.violet, 0.35)!,
                            ],
                          )
                        : null,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      it.$2,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: SText.fontFamily,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.25,
                        color: current == it.$1 ? SColor.bg : SColor.sub,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── 7. Кольцевая диаграмма (с оптимизированным shouldRepaint) ──
class AstralRingGauge extends StatelessWidget {
  final List<(double, Color)> segments;
  final String centerTitle;
  final String centerSubtitle;
  final double size;
  final int? selectedIndex;
  final VoidCallback? onTapCenter;

  const AstralRingGauge({
    required this.segments,
    required this.centerTitle,
    required this.centerSubtitle,
    this.size = 138,
    this.selectedIndex,
    this.onTapCenter,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _AstralRingPainter(segments, selectedIndex),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTapCenter,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(centerTitle, style: SText.metric),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      centerSubtitle,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: SColor.sub,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AstralRingPainter extends CustomPainter {
  final List<(double, Color)> segments;
  final int? selectedIndex;
  final String _signature;

  _AstralRingPainter(this.segments, this.selectedIndex)
      : _signature =
            '${selectedIndex ?? -1}:${segments.map((e) => '${e.$1.toStringAsFixed(1)}_${e.$2.toARGB32()}').join(',')}';

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 10;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = SColor.border.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.5
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    final total = segments.fold<double>(0, (p, c) => p + (c.$1 > 0 ? c.$1 : 0));
    if (total <= 0) return;

    var startAngle = -math.pi / 2;
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (seg.$1 <= 0) continue;
      final sweep = (seg.$1 / total) * (2 * math.pi);
      final isDimmed = selectedIndex != null && selectedIndex != i;
      final stroke = selectedIndex == i ? 13.5 : 10.5;
      final paint = Paint()
        ..color = isDimmed ? seg.$2.withValues(alpha: 0.28) : seg.$2
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      final gap = sweep > 0.16 ? 0.055 : 0.01;
      canvas.drawArc(
        rect,
        startAngle + gap / 2,
        math.max(0.02, sweep - gap),
        false,
        paint,
      );
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _AstralRingPainter oldDelegate) =>
      oldDelegate._signature != _signature;
}

// ── 8. Полукруговой индикатор ОЗУ ──
class RamArcGauge extends StatelessWidget {
  final int usedPct;
  final String usedText;
  final String totalText;

  const RamArcGauge({
    required this.usedPct,
    required this.usedText,
    required this.totalText,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final color = usedPct > 85
        ? SColor.crimson
        : (usedPct > 65 ? SColor.amber : SColor.emerald);
    return RepaintBoundary(
      child: SizedBox(
        width: 148,
        height: 98,
        child: CustomPaint(
          painter: _RamArcPainter(usedPct / 100.0, color),
          child: Align(
            alignment: const Alignment(0, 0.72),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$usedPct%',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  '$usedText / $totalText',
                  style: const TextStyle(fontSize: 10, color: SColor.sub, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RamArcPainter extends CustomPainter {
  final double progress;
  final Color color;
  _RamArcPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height - 10);
    final radius = math.min(size.width / 2, size.height) - 12;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..color = SColor.border.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, track);

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi * progress.clamp(0.03, 1.0), false, fill);
  }

  @override
  bool shouldRepaint(covariant _RamArcPainter oldDelegate) =>
      (oldDelegate.progress - progress).abs() > 0.005 || oldDelegate.color != color;
}

// ── 9. Компактный двухканальный SpeedPill с залитым Sparkline ──
class SpeedPill extends StatelessWidget {
  final int rxBps;
  final int txBps;
  final List<int> rxHistory;
  final List<int> txHistory;
  final String ifaceLabel;
  final VoidCallback? onTap;

  const SpeedPill({
    required this.rxBps,
    required this.txBps,
    required this.rxHistory,
    required this.txHistory,
    required this.ifaceLabel,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final modeTitle = switch (ifaceLabel) {
      'wifi' => 'WI-FI',
      'mobile' => 'МОБ',
      _ => 'АВТО',
    };
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: SColor.card.withValues(alpha: 0.9),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: SColor.borderBright.withValues(alpha: 0.65)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.south_rounded, size: 11, color: SColor.emerald),
                  Text(
                    formatSpeedCompact(rxBps),
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: SColor.emerald,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.north_rounded, size: 11, color: SColor.cyan),
                  Text(
                    formatSpeedCompact(txBps),
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: SColor.cyan,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    modeTitle,
                    style: const TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      color: SColor.dim,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: 6),
                  RepaintBoundary(
                    child: SizedBox(
                      width: 82,
                      height: 15,
                      child: CustomPaint(
                        painter: _DualSparkPainter(rxHistory, txHistory),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DualSparkPainter extends CustomPainter {
  final List<int> rx;
  final List<int> tx;
  final int _lastRx;
  final int _lastTx;

  _DualSparkPainter(this.rx, this.tx)
      : _lastRx = rx.isNotEmpty ? rx.last : 0,
        _lastTx = tx.isNotEmpty ? tx.last : 0;

  void _drawSeries(Canvas canvas, Size size, List<int> vals, int maxVal, Color col, bool fillArea) {
    if (vals.length < 2) return;
    final path = Path();
    final step = size.width / (vals.length - 1);
    for (var i = 0; i < vals.length; i++) {
      final norm = (vals[i] / maxVal).clamp(0.04, 1.0);
      final x = i * step;
      final y = size.height - norm * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    if (fillArea) {
      final area = Path.from(path)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [col.withValues(alpha: 0.30), col.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
      canvas.drawPath(area, fillPaint);
    }
    final stroke = Paint()
      ..color = col
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, stroke);
  }

  @override
  void paint(Canvas canvas, Size size) {
    var maxVal = 2048;
    for (final v in rx) {
      if (v > maxVal) maxVal = v;
    }
    for (final v in tx) {
      if (v > maxVal) maxVal = v;
    }
    _drawSeries(canvas, size, tx, maxVal, SColor.cyan.withValues(alpha: 0.8), false);
    _drawSeries(canvas, size, rx, maxVal, SColor.emerald, true);
  }

  @override
  bool shouldRepaint(covariant _DualSparkPainter oldDelegate) =>
      oldDelegate._lastRx != _lastRx || oldDelegate._lastTx != _lastTx;
}

// ── 10. Сплит-бар трафика (Моб vs Wi-Fi) ──
class DualSplitBar extends StatelessWidget {
  final int mobileBytes;
  final int wifiBytes;

  const DualSplitBar({
    required this.mobileBytes,
    required this.wifiBytes,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final total = mobileBytes + wifiBytes;
    if (total <= 0) {
      return Container(
        height: 5,
        decoration: BoxDecoration(
          color: SColor.cardHigh,
          borderRadius: BorderRadius.circular(99),
        ),
      );
    }
    final mobFlex = ((mobileBytes / total) * 100).round().clamp(0, 100);
    final wifiFlex = (100 - mobFlex).clamp(0, 100);
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: 5,
        child: Row(
          children: [
            if (mobFlex > 0)
              Expanded(flex: mobFlex, child: Container(color: SColor.crimson)),
            if (wifiFlex > 0)
              Expanded(flex: wifiFlex, child: Container(color: SColor.emerald)),
          ],
        ),
      ),
    );
  }
}

// ── 11. Кнопка с удержанием (Hold-to-Confirm) для опасных действий ──
class HoldToConfirmButton extends StatefulWidget {
  final String label;
  final String hint;
  final IconData icon;
  final Color color;
  final Duration duration;
  final VoidCallback onConfirmed;

  const HoldToConfirmButton({
    required this.label,
    this.hint = 'Удерживайте 1.5 сек для подтверждения',
    required this.icon,
    this.color = SColor.crimson,
    this.duration = const Duration(milliseconds: 1400),
    required this.onConfirmed,
    super.key,
  });

  @override
  State<HoldToConfirmButton> createState() => _HoldToConfirmButtonState();
}

class _HoldToConfirmButtonState extends State<HoldToConfirmButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  bool _triggered = false;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: widget.duration)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_triggered) {
          _triggered = true;
          HapticFeedback.heavyImpact();
          widget.onConfirmed();
          Future.delayed(const Duration(milliseconds: 250), () {
            if (mounted) {
              _ctl.reset();
              _triggered = false;
            }
          });
        }
      });
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        _ctl.forward();
      },
      onTapUp: (_) {
        if (!_triggered) _ctl.reverse();
      },
      onTapCancel: () {
        if (!_triggered) _ctl.reverse();
      },
      child: AnimatedBuilder(
        animation: _ctl,
        builder: (context, _) {
          return Container(
            width: double.infinity,
            height: 50,
            decoration: BoxDecoration(
              color: widget.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: widget.color.withValues(alpha: 0.65)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Stack(
                children: [
                  FractionallySizedBox(
                    widthFactor: _ctl.value,
                    heightFactor: 1,
                    child: Container(color: widget.color.withValues(alpha: 0.55)),
                  ),
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(widget.icon, size: 18, color: SColor.ink),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _ctl.value > 0.05 ? widget.hint : widget.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: SColor.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── 12. Встроенная цифровая PIN-клавиатура (Numpad Modal без системной клавиатуры) ──
Future<String?> showPinNumpadModal(
  BuildContext context, {
  required String title,
  String subtitle = 'Введите защитный код (от 4 цифр)',
  int minLength = 4,
  int maxLength = 8,
  Color accent = SColor.cyan,
}) async {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _PinNumpadSheet(
      title: title,
      subtitle: subtitle,
      minLength: minLength,
      maxLength: maxLength,
      accent: accent,
    ),
  );
}

class _PinNumpadSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final int minLength;
  final int maxLength;
  final Color accent;

  const _PinNumpadSheet({
    required this.title,
    required this.subtitle,
    required this.minLength,
    required this.maxLength,
    required this.accent,
  });

  @override
  State<_PinNumpadSheet> createState() => _PinNumpadSheetState();
}

class _PinNumpadSheetState extends State<_PinNumpadSheet> {
  String _pin = '';

  void _press(String d) {
    if (_pin.length >= widget.maxLength) return;
    HapticFeedback.lightImpact();
    setState(() => _pin += d);
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _submit() {
    if (_pin.length < widget.minLength) return;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(_pin);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: SColor.panel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: SColor.borderBright)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: SColor.borderBright,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(height: 16),
            Text(widget.title, style: SText.title, textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text(widget.subtitle, style: SText.body, textAlign: TextAlign.center),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < math.max(4, _pin.length); i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    width: i < _pin.length ? 15 : 13,
                    height: i < _pin.length ? 15 : 13,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length ? widget.accent : Colors.transparent,
                      border: Border.all(
                        color: i < _pin.length ? widget.accent : SColor.borderBright,
                        width: 1.8,
                      ),
                      boxShadow: i < _pin.length
                          ? [
                              BoxShadow(
                                color: widget.accent.withValues(alpha: 0.45),
                                blurRadius: 8,
                              ),
                            ]
                          : null,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            for (final row in [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final d in row) _key(d, () => _press(d)),
                  ],
                ),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _iconKey(Icons.backspace_outlined, SColor.sub, _backspace),
                _key('0', () => _press('0')),
                _iconKey(
                  Icons.check_rounded,
                  _pin.length >= widget.minLength ? widget.accent : SColor.dim,
                  _pin.length >= widget.minLength ? _submit : null,
                  filled: _pin.length >= widget.minLength,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _key(String label, VoidCallback onTap) {
    return SizedBox(
      width: 72,
      height: 58,
      child: Material(
        color: SColor.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Center(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: SColor.ink,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconKey(IconData icon, Color color, VoidCallback? onTap, {bool filled = false}) {
    return SizedBox(
      width: 72,
      height: 58,
      child: Material(
        color: filled ? color.withValues(alpha: 0.22) : SColor.card.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Center(child: Icon(icon, color: color, size: 24)),
        ),
      ),
    );
  }
}

// ── 13. Шторка диагностики системы (Health Check) ──
Future<void> showDiagnosticsSheet(BuildContext context) async {
  await appState.refreshData(silent: true);
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => ListenableBuilder(
      listenable: appState,
      builder: (_, __) {
        final d = appState.diagnostics;
        final items = <(String, String, bool, Future<void> Function())>[
          (
            'Root-доступ (su)',
            d.hasRoot
                ? 'Активен — доступен файрвол, заморозка и защита USB'
                : 'Не обнаружен — часть Root-функций будет недоступна',
            d.hasRoot,
            () async {
              await appState.grantRootPermissions();
            },
          ),
          (
            'Статистика экранного времени',
            d.hasUsagePerm
                ? 'Разрешена — учёт времени и лимиты работают'
                : 'Нет доступа — включите для графиков использования',
            d.hasUsagePerm,
            () async {
              await NativeBridge.openUsageSettings();
            },
          ),
          (
            'Точные будильники (Android 12+)',
            d.canExactAlarm
                ? 'Разрешены — «Часовой» срабатывает секунда в секунду'
                : 'Ограничены — система может задерживать таймеры',
            d.canExactAlarm,
            () async {
              await NativeBridge.openAlarmSettings();
            },
          ),
          (
            'Доступ ко всем файлам',
            d.hasStoragePerm
                ? 'Активен — проводник и тихий wipe видят файлы'
                : 'Нет доступа — выдайте для работы с папками',
            d.hasStoragePerm,
            () async {
              await NativeBridge.openStorageSettings();
            },
          ),
          (
            'Администратор устройства',
            d.isDeviceAdmin
                ? 'Включён — попытки отключения фиксируются'
                : 'Выключен — защита от удаления слабее',
            d.isDeviceAdmin,
            () async {
              await NativeBridge.openDeviceAdminSettings();
            },
          ),
          (
            'Telegram-оповещения',
            d.telegramConfigured
                ? 'Настроены — пре-варнинги и тревоги будут доходить'
                : 'Укажите Bot Token во вкладке «Часовой → Отчёты»',
            d.telegramConfigured,
            () async {
              Navigator.of(ctx).pop();
            },
          ),
        ];

        return Container(
          decoration: const BoxDecoration(
            color: SColor.panel,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: SColor.borderBright)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: SColor.borderBright,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Icons.health_and_safety_rounded, color: SColor.emerald, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Диагностика системы (${d.score}/${d.maxScore})',
                          style: SText.title,
                        ),
                      ),
                      AstralBadge(d.deviceModel, SColor.cyan),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Здесь видно, какие системные права выданы и всё ли готово к защите.',
                    style: SText.body,
                  ),
                  const SizedBox(height: 14),
                  for (final it in items)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: SColor.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: it.$3
                              ? SColor.emerald.withValues(alpha: 0.35)
                              : SColor.amber.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            it.$3 ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                            color: it.$3 ? SColor.emerald : SColor.amber,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  it.$1,
                                  style: const TextStyle(
                                    color: SColor.ink,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  it.$2,
                                  style: const TextStyle(color: SColor.sub, fontSize: 11.2),
                                ),
                              ],
                            ),
                          ),
                          if (!it.$3)
                            TextButton(
                              onPressed: () async {
                                await it.$4();
                                await appState.refreshData(silent: true);
                              },
                              child: const Text('Включить', style: TextStyle(color: SColor.cyan)),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        await appState.grantRootPermissions();
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(content: Text('Запрос выдачи прав через Root выполнен')),
                          );
                        }
                      },
                      icon: const Icon(Icons.bolt_rounded, size: 18),
                      label: const Text('Выдать все права автоматически (Root)'),
                      style: FilledButton.styleFrom(
                        backgroundColor: SColor.cyan,
                        foregroundColor: SColor.bg,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

// ── 14. Шторка простого гида «Что это и как пользоваться» ──
Future<void> showAppGuideSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      decoration: const BoxDecoration(
        color: SColor.panel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: SColor.borderBright)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SColor.borderBright,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: SColor.violet, size: 22),
                  SizedBox(width: 8),
                  Text('Как работает SentinelRoot', style: SText.title),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Простыми словами — 5 разделов, которые полностью контролируют ваш телефон:',
                style: SText.body,
              ),
              const SizedBox(height: 14),
              const _GuideRow(Icons.shield_moon_rounded, SColor.cyan, '1. Обзор',
                  'Показывает, какие приложения съедают время экрана. Нажмите на любое, чтобы поставить лимит, заморозить или выключить интернет.'),
              const _GuideRow(Icons.radar_rounded, SColor.emerald, '2. Сеть',
                  'Живая скорость интернета, расход Wi-Fi и мобильной сети, плюс радар приложений, которые качают трафик в фоне.'),
              const _GuideRow(Icons.memory_rounded, SColor.violet, '3. Система',
                  'Сколько телефон работает без перезагрузки, когда выключался, нагрузка ОЗУ и очистка системного кэша.'),
              const _GuideRow(Icons.hourglass_bottom_rounded, SColor.amber, '4. Часовой',
                  'Таймер безопасности: если не подтвердить, что вы рядом, выбранные файлы и приложения тихо перезапишутся или удалятся.'),
              const _GuideRow(Icons.usb_rounded, SColor.crimson, '5. Защита',
                  'Блокировка подключения к ПК (зарядка от розетки не считается тревогой!), режим «Календарь» и журнал тревоги.'),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: FilledButton.styleFrom(
                    backgroundColor: SColor.cyan,
                    foregroundColor: SColor.bg,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Всё понятно', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _GuideRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String desc;
  const _GuideRow(this.icon, this.color, this.title, this.desc);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: SColor.ink, fontWeight: FontWeight.w700, fontSize: 13.5)),
                const SizedBox(height: 2),
                Text(desc, style: const TextStyle(color: SColor.sub, fontSize: 12, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
