import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'models.dart';
import 'native_bridge.dart';
import 'theme.dart';

// ── 1. Плоская тональная карточка (elevation: 0, borderRadius: 20, БЕЗ рамок и теней) ──
class TonalCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final double radius;
  final VoidCallback? onTap;

  const TonalCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.color,
    this.radius = 20,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    final bg = color ?? p.card;
    final inner = onTap != null
        ? Material(
            color: bg,
            borderRadius: BorderRadius.circular(radius),
            child: InkWell(
              borderRadius: BorderRadius.circular(radius),
              onTap: onTap,
              child: Padding(padding: padding, child: child),
            ),
          )
        : Container(
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(radius),
            ),
            padding: padding,
            child: child,
          );
    return margin != null ? Padding(padding: margin!, child: inner) : inner;
  }
}

// ── 2. Заголовок раздела: 1 строка пояснения + контекстная кнопка «?» ──
class CalmHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? helpTitle;
  final String? helpExample;
  final Widget? trailing;

  const CalmHeader({
    required this.title,
    required this.subtitle,
    this.helpTitle,
    this.helpExample,
    this.trailing,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SText.title(p.ink),
                    ),
                  ),
                  if (helpExample != null) ...[
                    const SizedBox(width: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(99),
                      onTap: () => showCalmHelpSheet(
                        context,
                        title: helpTitle ?? title,
                        example: helpExample!,
                      ),
                      child: Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.tint,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '?',
                          style: TextStyle(
                            color: p.sub,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: SText.caption(p.sub),
              ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing!,
        ],
      ],
    );
  }
}

// ── 3. Капсульный бейдж ──
class PillBadge extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  final IconData? icon;

  const PillBadge(this.text, {required this.bg, required this.fg, this.icon, super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: ShapeDecoration(color: bg, shape: const StadiumBorder()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── 4. Капсульный сегмент-переключатель (плоский, без рамок) ──
class PillSegmented<T> extends StatelessWidget {
  final T current;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  final bool useGold;

  const PillSegmented({
    required this.current,
    required this.items,
    required this.onChanged,
    this.useGold = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    final activeBg = useGold ? p.gold : p.primary;
    final activeFg = useGold ? p.onGold : p.onPrimary;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        color: p.tint,
        shape: const StadiumBorder(),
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
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    color: current == it.$1 ? activeBg : Colors.transparent,
                    shape: const StadiumBorder(),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      it.$2,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: current == it.$1 ? activeFg : p.sub,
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

// ── 5. Капсульная основная и второстепенная кнопка ──
class PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? bg;
  final Color? fg;
  final double height;

  const PillButton({
    required this.label,
    this.icon,
    this.onPressed,
    this.bg,
    this.fg,
    this.height = 48,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    final fill = bg ?? p.primary;
    final textCol = fg ?? p.onPrimary;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          elevation: 0,
          backgroundColor: fill,
          foregroundColor: textCol,
          disabledBackgroundColor: p.tint,
          disabledForegroundColor: p.sub,
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 6. Пошаговый пустой экран (1–2–3) ──
class EmptyStepsCard extends StatelessWidget {
  final String title;
  final List<String> steps;
  final String buttonLabel;
  final VoidCallback onAction;
  final IconData icon;

  const EmptyStepsCard({
    required this.title,
    required this.steps,
    required this.buttonLabel,
    required this.onAction,
    this.icon = Icons.auto_awesome_rounded,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    return TonalCard(
      color: p.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: p.tint, shape: BoxShape.circle),
                child: Icon(icon, size: 18, color: p.goldText),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: SText.title(p.ink))),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: p.gold, shape: BoxShape.circle),
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(color: p.onGold, fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(steps[i], style: SText.body(p.sub)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          PillButton(
            label: buttonLabel,
            bg: p.primary,
            fg: p.onPrimary,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}

// ── 7. Шторка (BottomSheet) с закреплённой снизу главной кнопкой! ──
Future<T?> showPinnedSheet<T>(
  BuildContext context, {
  required Widget body,
  required Widget Function(BuildContext ctx) pinnedFooter,
  String? title,
  String? subtitle,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final p = SPaletteScope.of(ctx);
      final bottomPad = MediaQuery.of(ctx).padding.bottom;
      final kb = MediaQuery.of(ctx).viewInsets.bottom;
      return Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        padding: EdgeInsets.fromLTRB(20, 12, 20, kb + (bottomPad > 0 ? bottomPad : 14)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.tint,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            if (title != null) ...[
              const SizedBox(height: 14),
              Text(title, style: SText.title(p.ink)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle, style: SText.caption(p.sub)),
              ],
            ],
            const SizedBox(height: 12),
            Flexible(child: SingleChildScrollView(child: body)),
            const SizedBox(height: 12),
            pinnedFooter(ctx),
          ],
        ),
      );
    },
  );
}

// ── 8. Простая контекстная справка «?» ──
Future<void> showCalmHelpSheet(
  BuildContext context, {
  required String title,
  required String example,
}) {
  return showPinnedSheet<void>(
    context,
    title: title,
    subtitle: 'Объясняем простыми словами',
    body: Builder(builder: (ctx) {
      final p = SPaletteScope.of(ctx);
      return TonalCard(
        color: p.tint,
        padding: const EdgeInsets.all(14),
        child: Text(example, style: SText.body(p.ink)),
      );
    }),
    pinnedFooter: (ctx) => PillButton(
      label: 'Понятно',
      onPressed: () => Navigator.of(ctx).pop(),
    ),
  );
}

// ── 9. Быстрая ленивая иконка приложения (не тормозит скролл) ──
class AppBadgeIcon extends StatefulWidget {
  final String packageName;
  final String appName;
  final double size;

  const AppBadgeIcon({
    required this.packageName,
    required this.appName,
    this.size = 40,
    super.key,
  });

  @override
  State<AppBadgeIcon> createState() => _AppBadgeIconState();
}

class _AppBadgeIconState extends State<AppBadgeIcon> {
  Uint8List? _bytes;

  static const _tones = [
    Color(0xFF39E5A5),
    Color(0xFFF5C84C),
    Color(0xFF72B8FF),
    Color(0xFFFF827A),
    Color(0xFF0A6B4A),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant AppBadgeIcon oldWidget) {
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
      if (mounted && data != null) setState(() => _bytes = data);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    if (_bytes != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.size * 0.28),
        child: Image.memory(
          _bytes!,
          width: widget.size,
          height: widget.size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
        ),
      );
    }
    final accent = _tones[widget.packageName.hashCode.abs() % _tones.length];
    final letter = widget.appName.isNotEmpty ? widget.appName[0].toUpperCase() : 'A';
    return Container(
      width: widget.size,
      height: widget.size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.tint,
        borderRadius: BorderRadius.circular(widget.size * 0.28),
      ),
      child: Text(
        letter,
        style: TextStyle(
          color: p.isDark ? accent : p.ink,
          fontWeight: FontWeight.w800,
          fontSize: widget.size * 0.42,
        ),
      ),
    );
  }
}

// ── 10. Компактный плоский индикатор скорости с мини-графиком ──
class CalmSpeedPill extends StatelessWidget {
  final int rxBps;
  final int txBps;
  final List<int> rxHistory;
  final VoidCallback? onTap;

  const CalmSpeedPill({
    required this.rxBps,
    required this.txBps,
    required this.rxHistory,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    return Material(
      color: p.tint,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                child: SizedBox(
                  width: 34,
                  height: 14,
                  child: CustomPaint(
                    painter: _MiniSparkPainter(rxHistory, p.primary),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '↓ ${formatSpeedCompact(rxBps)}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: p.primary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    '↑ ${formatSpeedCompact(txBps)}',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: p.sub,
                      fontFeatures: const [FontFeature.tabularFigures()],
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

class _MiniSparkPainter extends CustomPainter {
  final List<int> values;
  final Color color;
  final int _last;
  _MiniSparkPainter(this.values, this.color)
      : _last = values.isNotEmpty ? values.last : 0;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    var maxVal = 2048;
    for (final v in values) {
      if (v > maxVal) maxVal = v;
    }
    final path = Path();
    final step = size.width / (values.length - 1);
    for (var i = 0; i < values.length; i++) {
      final norm = (values[i] / maxVal).clamp(0.08, 1.0);
      final x = i * step;
      final y = size.height - norm * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _MiniSparkPainter oldDelegate) =>
      oldDelegate._last != _last || oldDelegate.color != color;
}

// ── 11. Плоская кольцевая диаграмма ──
class CalmRingGauge extends StatelessWidget {
  final List<(double, Color)> segments;
  final String centerTitle;
  final String centerSubtitle;
  final double size;
  final int? selectedIndex;
  final VoidCallback? onTapCenter;

  const CalmRingGauge({
    required this.segments,
    required this.centerTitle,
    required this.centerSubtitle,
    this.size = 126,
    this.selectedIndex,
    this.onTapCenter,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _CalmRingPainter(segments, p.tint, selectedIndex),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTapCenter,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(centerTitle, style: SText.metric(p.ink)),
                    ),
                    Text(
                      centerSubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: p.sub,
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

class _CalmRingPainter extends CustomPainter {
  final List<(double, Color)> segments;
  final Color trackColor;
  final int? selectedIndex;
  final String _sig;

  _CalmRingPainter(this.segments, this.trackColor, this.selectedIndex)
      : _sig =
            '${trackColor.toARGB32()}:${selectedIndex ?? -1}:${segments.map((e) => '${e.$1.toStringAsFixed(0)}_${e.$2.toARGB32()}').join(',')}';

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 9;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10,
    );

    final total = segments.fold<double>(0, (p, c) => p + (c.$1 > 0 ? c.$1 : 0));
    if (total <= 0) return;

    var start = -math.pi / 2;
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      if (seg.$1 <= 0) continue;
      final sweep = (seg.$1 / total) * (2 * math.pi);
      final dimmed = selectedIndex != null && selectedIndex != i;
      canvas.drawArc(
        rect,
        start + (sweep > 0.14 ? 0.03 : 0.0),
        math.max(0.02, sweep - (sweep > 0.14 ? 0.06 : 0.0)),
        false,
        Paint()
          ..color = dimmed ? seg.$2.withValues(alpha: 0.25) : seg.$2
          ..style = PaintingStyle.stroke
          ..strokeWidth = selectedIndex == i ? 12.5 : 10
          ..strokeCap = StrokeCap.round,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _CalmRingPainter oldDelegate) =>
      oldDelegate._sig != _sig;
}

// ── 12. Сплит-бар трафика (Моб vs Wi-Fi) ──
class TrafficSplitBar extends StatelessWidget {
  final int mobileBytes;
  final int wifiBytes;

  const TrafficSplitBar({required this.mobileBytes, required this.wifiBytes, super.key});

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    final total = mobileBytes + wifiBytes;
    if (total <= 0) {
      return Container(
        height: 5,
        decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(99)),
      );
    }
    final mob = ((mobileBytes / total) * 100).round().clamp(0, 100);
    final wifi = (100 - mob).clamp(0, 100);
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: SizedBox(
        height: 5,
        child: Row(
          children: [
            if (mob > 0) Expanded(flex: mob, child: Container(color: p.danger)),
            if (wifi > 0) Expanded(flex: wifi, child: Container(color: p.primary)),
          ],
        ),
      ),
    );
  }
}

// ── 13. Кнопка с удержанием (Hold-to-Confirm, капсула) ──
class HoldPillButton extends StatefulWidget {
  final String label;
  final String holdHint;
  final IconData icon;
  final Color? color;
  final VoidCallback onConfirmed;

  const HoldPillButton({
    required this.label,
    this.holdHint = 'Удерживайте до конца…',
    required this.icon,
    this.color,
    required this.onConfirmed,
    super.key,
  });

  @override
  State<HoldPillButton> createState() => _HoldPillButtonState();
}

class _HoldPillButtonState extends State<HoldPillButton> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _ctl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && !_done) {
          _done = true;
          HapticFeedback.heavyImpact();
          widget.onConfirmed();
          Future.delayed(const Duration(milliseconds: 220), () {
            if (mounted) {
              _ctl.reset();
              _done = false;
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
    final p = SPaletteScope.of(context);
    final col = widget.color ?? p.danger;
    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        _ctl.forward();
      },
      onTapUp: (_) {
        if (!_done) _ctl.reverse();
      },
      onTapCancel: () {
        if (!_done) _ctl.reverse();
      },
      child: AnimatedBuilder(
        animation: _ctl,
        builder: (_, __) => Container(
          width: double.infinity,
          height: 50,
          decoration: ShapeDecoration(color: p.tint, shape: const StadiumBorder()),
          child: ClipPath(
            clipper: const ShapeBorderClipper(shape: StadiumBorder()),
            child: Stack(
              children: [
                FractionallySizedBox(
                  widthFactor: _ctl.value,
                  heightFactor: 1,
                  child: Container(color: col),
                ),
                Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.icon,
                        size: 18,
                        color: _ctl.value > 0.5 ? p.bg : col,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          _ctl.value > 0.06 ? widget.holdHint : widget.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: _ctl.value > 0.5 ? p.bg : p.ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── 14. Плоский PIN Numpad Modal с закреплённой снизу кнопкой ──
Future<String?> showPinNumpadModal(
  BuildContext context, {
  required String title,
  String subtitle = 'Введите защитный код (минимум 4 цифры)',
  int minLength = 4,
  int maxLength = 8,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _CalmPinSheet(
      title: title,
      subtitle: subtitle,
      minLength: minLength,
      maxLength: maxLength,
    ),
  );
}

class _CalmPinSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final int minLength;
  final int maxLength;
  const _CalmPinSheet({
    required this.title,
    required this.subtitle,
    required this.minLength,
    required this.maxLength,
  });

  @override
  State<_CalmPinSheet> createState() => _CalmPinSheetState();
}

class _CalmPinSheetState extends State<_CalmPinSheet> {
  String _pin = '';

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    final bottom = MediaQuery.of(context).padding.bottom;
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottom > 0 ? bottom + 10 : 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(99)),
          ),
          const SizedBox(height: 16),
          Text(widget.title, style: SText.title(p.ink), textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(widget.subtitle, style: SText.caption(p.sub), textAlign: TextAlign.center),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < math.max(4, _pin.length); i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < _pin.length ? p.gold : p.tint,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          for (final row in [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
            ['⌫', '0', 'C'],
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  for (final k in row)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Material(
                          color: k == '⌫' || k == 'C' ? p.bg : p.tint,
                          shape: const StadiumBorder(),
                          child: InkWell(
                            customBorder: const StadiumBorder(),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() {
                                if (k == '⌫') {
                                  if (_pin.isNotEmpty) _pin = _pin.substring(0, _pin.length - 1);
                                } else if (k == 'C') {
                                  _pin = '';
                                } else if (_pin.length < widget.maxLength) {
                                  _pin += k;
                                }
                              });
                            },
                            child: SizedBox(
                              height: 54,
                              child: Center(
                                child: k == '⌫'
                                    ? Icon(Icons.backspace_outlined, color: p.sub, size: 20)
                                    : Text(
                                        k,
                                        style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                          color: k == 'C' ? p.sub : p.ink,
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          PillButton(
            label: 'Подтвердить',
            bg: p.gold,
            fg: p.onGold,
            onPressed: _pin.length >= widget.minLength
                ? () {
                    HapticFeedback.mediumImpact();
                    Navigator.of(context).pop(_pin);
                  }
                : null,
          ),
        ],
      ),
    );
  }
}

// ── 15. Шторка диагностики с закреплённой снизу кнопкой ──
Future<void> showDiagnosticsSheet(BuildContext context) async {
  unawaitedIfNeeded(appState.refreshData(silent: true));
  if (!context.mounted) return;
  await showPinnedSheet<void>(
    context,
    title: 'Проверка прав и системы',
    subtitle: 'Что нужно включить, чтобы всё работало быстро и без сбоев',
    body: ListenableBuilder(
      listenable: appState,
      builder: (ctx, _) {
        final p = SPaletteScope.of(ctx);
        final d = appState.diagnostics;
        final items = <(String, String, bool, Future<void> Function())>[
          ('Root-доступ (su)', 'Блокировка сети, скрытие приложений, USB и GPS', d.hasRoot, () async {
            await appState.grantRootPermissions();
          }),
          ('Статистика экрана', 'Учёт времени и App Guard (защита Instagram/TikTok)', d.hasUsagePerm, () async {
            await NativeBridge.openUsageSettings();
          }),
          ('Точные будильники', 'Чтобы «Часовой» срабатывал ровно в срок', d.canExactAlarm, () async {
            await NativeBridge.openAlarmSettings();
          }),
          ('Доступ к файлам', 'Проводник и тихая перезапись папок', d.hasStoragePerm, () async {
            await NativeBridge.openStorageSettings();
          }),
          ('Администратор устройства', 'Фиксация попыток удалить или отключить защиту', d.isDeviceAdmin, () async {
            await NativeBridge.openDeviceAdminSettings();
          }),
          ('Telegram-бот', 'Укажите токен в «Часовой → Отчёты» для алертов', d.telegramConfigured, () async {
            Navigator.of(ctx).pop();
          }),
        ];
        return Column(
          children: [
            for (final it in items)
              TonalCard(
                color: p.tint,
                radius: 16,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      it.$3 ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      color: it.$3 ? p.primary : p.goldText,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(it.$1, style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5)),
                          Text(it.$2, style: SText.caption(p.sub)),
                        ],
                      ),
                    ),
                    if (!it.$3)
                      TextButton(
                        onPressed: () async {
                          await it.$4();
                          await appState.refreshData(silent: true);
                        },
                        child: Text('Вкл', style: TextStyle(color: p.info, fontWeight: FontWeight.w800)),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
    pinnedFooter: (ctx) {
      final p = SPaletteScope.of(ctx);
      return PillButton(
        label: 'Выдать все права через Root',
        icon: Icons.bolt_rounded,
        bg: p.primary,
        fg: p.onPrimary,
        onPressed: () async {
          await appState.grantRootPermissions();
          if (ctx.mounted) {
            ScaffoldMessenger.of(ctx).showSnackBar(
              const SnackBar(content: Text('Права запрошены через Root')),
            );
          }
        },
      );
    },
  );
}

void unawaitedIfNeeded(Future<void> f) {
  f.catchError((_) {});
}

// ── 16. Каталог 5 лучших сирен ──
const List<SirenOption> kSirenOptions = [
  SirenOption('classic', 'Полиция / Классика', 'Чистая двухтональная сирена 880 ↔ 1480 Гц'),
  SirenOption('pulsar', 'Радар-Пульсар', 'Быстрые тревожные импульсы высокой заметности'),
  SirenOption('airraid', 'Воздушная тревога', 'Глубокий нарастающий горн для улицы'),
  SirenOption('strobe', 'Резкий бипер', 'Пронзительный сигнал 2250/2950 Гц сквозь шум'),
  SirenOption('combo', 'Комбо-удар', 'Чередование горна и свиста — лучший выбор'),
];
