import 'dart:async';
import 'package:flutter/material.dart';
import 'app_state.dart';
import 'decoy_calculator_page.dart';
import 'decoy_calendar_page.dart';
import 'native_bridge.dart';
import 'theme.dart';
import 'ui_kit.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String? _playingSirenId;
  Timer? _stopTimer;

  @override
  void dispose() {
    _stopTimer?.cancel();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _previewSiren(String id) async {
    if (_playingSirenId == id) {
      _stopTimer?.cancel();
      await NativeBridge.stopTestSiren();
      if (mounted) setState(() => _playingSirenId = null);
      return;
    }
    await appState.setSelectedSiren(id);
    final ok = await NativeBridge.startTestSiren(durationMs: 4500, sirenId: id);
    if (!ok) {
      _snack('Не удалось воспроизвести сирену');
      return;
    }
    setState(() => _playingSirenId = id);
    _stopTimer?.cancel();
    _stopTimer = Timer(const Duration(milliseconds: 4500), () {
      if (mounted) setState(() => _playingSirenId = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
          children: [
            // 1. Тема: Тёмный Обсидиан / Тёплый Крем
            TonalCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CalmHeader(
                    title: 'Оформление',
                    subtitle: 'Выберите спокойную тёмную или светлую кремовую тему',
                  ),
                  const SizedBox(height: 12),
                  PillSegmented<bool>(
                    current: appState.isDarkTheme,
                    useGold: true,
                    items: const [
                      (true, 'Обсидиан'),
                      (false, 'Тёплый крем'),
                    ],
                    onChanged: (dark) => appState.setDarkTheme(dark),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 2. Выбор прикрытия: Обычный / Календарь / Калькулятор
            TonalCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CalmHeader(
                    title: 'Маскировка приложения',
                    subtitle: 'В меню останется ровно 1 выбранная иконка',
                    helpExample:
                        '• Календарь: откройте февраль и нажмите 3 раза подряд на 5 число, затем введите PIN.\n\n'
                        '• Калькулятор: наберите свой PIN + PIN (по умолчанию 9058+9058) и нажмите «=» — сразу попадёте внутрь!',
                  ),
                  const SizedBox(height: 12),
                  PillSegmented<String>(
                    current: appState.disguiseMode,
                    items: const [
                      ('none', 'Обычный'),
                      ('calendar', 'Календарь'),
                      ('calculator', 'Калькулятор'),
                    ],
                    onChanged: (mode) async {
                      await appState.setDisguiseMode(mode);
                      final msg = switch (mode) {
                        'calendar' => 'Иконка переключена на «Календарь»',
                        'calculator' => 'Иконка переключена на «Калькулятор»',
                        _ => 'Возвращена иконка SentinelRoot',
                      };
                      _snack(msg);
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).pushReplacement(
                              MaterialPageRoute(builder: (_) => const DecoyCalendarPage()),
                            );
                          },
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            backgroundColor: p.tint,
                            foregroundColor: p.ink,
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.calendar_month_rounded, size: 17),
                          label: const Text('Календарь', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).pushReplacement(
                              MaterialPageRoute(builder: (_) => const DecoyCalculatorPage()),
                            );
                          },
                          style: FilledButton.styleFrom(
                            elevation: 0,
                            backgroundColor: p.gold,
                            foregroundColor: p.onGold,
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.calculate_rounded, size: 17),
                          label: const Text('Калькулятор', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 3. Выбор из 5 лучших сирен с прослушиванием!
            TonalCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CalmHeader(
                    title: 'Звук сирены (5 вариантов)',
                    subtitle: 'Выберите самую громкую и нажмите ▶ для теста на 4.5 сек',
                    helpExample: 'Тест сирены безопасен: приложения не блокируются, GPS не включается, а громкость возвращается обратно.',
                  ),
                  const SizedBox(height: 10),
                  for (final s in kSirenOptions) ...[
                    Builder(builder: (_) {
                      final selected = appState.selectedSiren == s.id;
                      final playing = _playingSirenId == s.id;
                      return TonalCard(
                        color: selected ? (p.isDark ? p.tint : p.tint) : p.bg.withValues(alpha: 0.45),
                        radius: 16,
                        margin: const EdgeInsets.only(bottom: 7),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        onTap: () => appState.setSelectedSiren(s.id),
                        child: Row(
                          children: [
                            Icon(
                              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                              color: selected ? p.goldText : p.sub,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(s.name, style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5)),
                                  Text(s.description, style: SText.caption(p.sub)),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _previewSiren(s.id),
                              icon: Icon(
                                playing ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
                                color: playing ? p.danger : p.primary,
                                size: 28,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 4. Диагностика и помощь
            TonalCard(
              onTap: () => showDiagnosticsSheet(context),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: p.tint, shape: BoxShape.circle),
                    child: Icon(Icons.health_and_safety_rounded, color: p.primary, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Диагностика прав (${appState.diagnostics.score}/${appState.diagnostics.maxScore})',
                            style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 14)),
                        Text('Проверить Root, GPS, статистику и будильники', style: SText.caption(p.sub)),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: p.sub),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
