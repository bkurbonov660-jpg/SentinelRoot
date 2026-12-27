import 'dart:async';
import 'package:flutter/material.dart';
import 'app_state.dart';
import 'models.dart';
import 'native_bridge.dart';
import 'theme.dart';
import 'ui_kit.dart';

class PcAccessPage extends StatefulWidget {
  const PcAccessPage({super.key});

  @override
  State<PcAccessPage> createState() => _PcAccessPageState();
}

class _PcAccessPageState extends State<PcAccessPage> {
  int _section = 0; // 0: App Guard, 1: Скрытые, 2: USB, 3: Тревога
  int _usbMinutes = 15;
  bool _testingSiren = false;
  Timer? _sirenTimer;
  String? _lastCoords;
  bool _loadingGps = false;

  @override
  void dispose() {
    _sirenTimer?.cancel();
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickAppsSheet({required bool forHiding}) async {
    final installed = await NativeBridge.listAllInstalledApps();
    if (!mounted) return;
    String q = '';
    String mode = appState.guardConfig.defaultMode;
    String tab = 'user';

    await showPinnedSheet<void>(
      context,
      title: forHiding ? 'Скрыть приложение' : 'Защитить паролем',
      subtitle: forHiding
          ? 'Выбранное приложение сразу исчезнет с рабочего стола'
          : 'Выберите Instagram, TikTok или любые другие программы',
      body: StatefulBuilder(
        builder: (ctx, setS) {
          final p = SPaletteScope.of(ctx);
          final list = installed.where((a) {
            if (tab == 'user' && a.isSystem) return false;
            if (tab == 'system' && !a.isSystem) return false;
            if (q.trim().isEmpty) return true;
            final qq = q.trim().toLowerCase();
            return a.appName.toLowerCase().contains(qq) || a.packageName.toLowerCase().contains(qq);
          }).toList()
            ..sort((a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PillSegmented<String>(
                current: tab,
                items: const [('user', 'Личные'), ('system', 'Системные'), ('all', 'Все')],
                onChanged: (v) => setS(() => tab = v),
              ),
              if (!forHiding) ...[
                const SizedBox(height: 8),
                PillSegmented<String>(
                  current: mode,
                  useGold: true,
                  items: const [('disable', 'Скрыть (3 ош.)'), ('delete', 'Удалить (3 ош.)')],
                  onChanged: (v) => setS(() => mode = v),
                ),
              ],
              const SizedBox(height: 8),
              TextField(
                onChanged: (v) => setS(() => q = v),
                style: TextStyle(color: p.ink, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Поиск: Instagram, TikTok…',
                  hintStyle: TextStyle(color: p.sub, fontSize: 12.5),
                  prefixIcon: Icon(Icons.search_rounded, color: p.sub, size: 18),
                  filled: true,
                  fillColor: p.tint,
                  contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 14),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 8),
              for (final a in list.take(80))
                Builder(builder: (_) {
                  final guarded = appState.guardConfig.protectedApps.any((x) => x.packageName == a.packageName);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: AppBadgeIcon(packageName: a.packageName, appName: a.appName, size: 36),
                    title: Text(a.appName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5)),
                    subtitle: Text(a.packageName, maxLines: 1, overflow: TextOverflow.ellipsis, style: SText.caption(p.sub)),
                    trailing: forHiding
                        ? FilledButton(
                            onPressed: () async {
                              final ok = await appState.hideAppManually(a.packageName, a.appName);
                              _snack(ok ? '${a.appName} скрыто в сейф' : 'Не удалось скрыть (нужен Root)');
                              if (ctx.mounted) Navigator.of(ctx).pop();
                            },
                            style: FilledButton.styleFrom(
                              elevation: 0,
                              backgroundColor: p.gold,
                              foregroundColor: p.onGold,
                              shape: const StadiumBorder(),
                            ),
                            child: const Text('Скрыть', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                          )
                        : IconButton(
                            onPressed: () async {
                              final next = List<GuardedAppItem>.from(appState.guardConfig.protectedApps);
                              if (guarded) {
                                next.removeWhere((x) => x.packageName == a.packageName);
                              } else {
                                next.add(GuardedAppItem(packageName: a.packageName, appName: a.appName, mode: mode));
                              }
                              await appState.saveGuard(
                                enabled: next.isNotEmpty ? true : appState.guardConfig.enabled,
                                protectedApps: next,
                              );
                              setS(() {});
                            },
                            icon: Icon(
                              guarded ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                              color: guarded ? p.primary : p.goldText,
                            ),
                          ),
                  );
                }),
            ],
          );
        },
      ),
      pinnedFooter: (ctx) => PillButton(
        label: 'Готово',
        onPressed: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  Future<void> _restoreHiddenFlow(HiddenAppRecord rec) async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Вернуть ${rec.appName}',
      subtitle: 'Введите PIN владельца, чтобы снова показать приложение',
    );
    if (pin == null) return;
    final ok = await appState.restoreHiddenApp(rec.packageName, pin);
    _snack(ok ? '${rec.appName} снова на рабочем столе' : 'Не удалось вернуть (проверьте PIN или Root)');
  }

  Future<void> _grantUsbFlow() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Доступ с ПК на $_usbMinutes мин.',
      subtitle: 'Введите PC-Access-PIN или PIN владельца',
    );
    if (pin == null) return;
    final ok = await NativeBridge.grantUsbAccess(durationMin: _usbMinutes, pin: pin);
    await appState.refreshData(silent: true);
    _snack(ok ? 'USB открыт на $_usbMinutes мин.' : 'Неверный PIN');
  }

  Future<void> _stopPanicFlow() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Сброс тревоги',
      subtitle: 'Введите PIN владельца — всё вернётся в штатный режим',
    );
    if (pin == null) return;
    final ok = await NativeBridge.stopPanicLockdown(pin);
    await appState.refreshData(silent: true);
    _snack(ok ? 'Тревога снята, телефон работает штатно' : 'Неверный PIN владельца');
  }

  Future<void> _toggleSirenTest() async {
    if (_testingSiren) {
      _sirenTimer?.cancel();
      await NativeBridge.stopTestSiren();
      if (mounted) setState(() => _testingSiren = false);
      return;
    }
    final ok = await NativeBridge.startTestSiren(durationMs: 4500, sirenId: appState.selectedSiren);
    if (!ok) {
      _snack('Не удалось включить тестовый сигнал');
      return;
    }
    setState(() => _testingSiren = true);
    _sirenTimer?.cancel();
    _sirenTimer = Timer(const Duration(milliseconds: 4500), () {
      if (mounted) setState(() => _testingSiren = false);
    });
  }

  Future<void> _checkGps() async {
    setState(() => _loadingGps = true);
    final res = await NativeBridge.getCurrentLocationText();
    if (!mounted) return;
    setState(() {
      _loadingGps = false;
      _lastCoords = res;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final p = SPaletteScope.of(context);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
          children: [
            PillSegmented<int>(
              current: _section,
              items: const [
                (0, 'App Guard'),
                (1, 'Скрытые'),
                (2, 'USB'),
                (3, 'Тревога'),
              ],
              onChanged: (v) => setState(() => _section = v),
            ),
            const SizedBox(height: 12),
            if (_section == 0) _buildGuardTab(p),
            if (_section == 1) _buildHiddenTab(p),
            if (_section == 2) _buildUsbTab(p),
            if (_section == 3) _buildAlarmTab(p),
          ],
        );
      },
    );
  }

  Widget _buildGuardTab(SPalette p) {
    final g = appState.guardConfig;
    final paused = g.isPausedAt(DateTime.now().millisecondsSinceEpoch);

    return Column(
      children: [
        TonalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CalmHeader(
                title: 'Пароль на приложения',
                subtitle: '1-я ошибка: тревога + GPS в Telegram · 3-я: скрытие или удаление',
                helpExample:
                    'Пример: вы добавили Instagram и TikTok. Кто-то открывает Instagram и вводит неверный пароль.\n'
                    '• С 1-го раза сразу звучит тревога, включается GPS и координаты уходят вам в Telegram.\n'
                    '• После 3 ошибок приложение либо удаляется, либо полностью скрывается из меню.',
                trailing: Switch(
                  value: g.enabled,
                  activeThumbColor: p.primary,
                  onChanged: (v) async {
                    if (v && g.protectedApps.isEmpty) {
                      await _pickAppsSheet(forHiding: false);
                      return;
                    }
                    await appState.saveGuard(enabled: v);
                  },
                ),
              ),
              const SizedBox(height: 12),
              PillSegmented<String>(
                current: g.defaultMode,
                useGold: true,
                items: const [
                  ('disable', 'Отключить и скрыть'),
                  ('delete', 'Удалить'),
                ],
                onChanged: (m) => appState.saveGuard(defaultMode: m),
              ),
              if (paused) ...[
                const SizedBox(height: 10),
                TonalCard(
                  color: p.tint,
                  radius: 14,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'На паузе до ${formatTimeShort(g.pauseUntilTs)}',
                          style: TextStyle(color: p.goldText, fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                      ),
                      TextButton(
                        onPressed: appState.resumeGuard,
                        child: Text('Включить', style: TextStyle(color: p.primary, fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (g.protectedApps.isEmpty)
          EmptyStepsCard(
            title: 'Защитите важные приложения',
            steps: const [
              'Нажмите кнопку ниже и выберите Instagram, TikTok или банк.',
              'Выберите режим после 3 ошибок: скрыть или удалить.',
              'При попытке взлома GPS включится сам и пришлёт локацию.',
            ],
            buttonLabel: 'Добавить приложения',
            onAction: () => _pickAppsSheet(forHiding: false),
          )
        else
          TonalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Под защитой (${g.protectedApps.length})', style: SText.title(p.ink)),
                const SizedBox(height: 8),
                for (final item in g.protectedApps)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        AppBadgeIcon(packageName: item.packageName, appName: item.appName, size: 36),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.appName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5)),
                              Text(
                                item.mode == 'delete' ? '3 ошибки → удалить' : '3 ошибки → скрыть',
                                style: TextStyle(color: item.mode == 'delete' ? p.danger : p.goldText, fontSize: 11.5, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            final next = g.protectedApps.map((x) {
                              if (x.packageName != item.packageName) return x;
                              return GuardedAppItem(
                                packageName: x.packageName,
                                appName: x.appName,
                                mode: x.mode == 'delete' ? 'disable' : 'delete',
                              );
                            }).toList();
                            appState.saveGuard(protectedApps: next);
                          },
                          icon: Icon(
                            item.mode == 'delete' ? Icons.delete_outline_rounded : Icons.visibility_off_rounded,
                            color: item.mode == 'delete' ? p.danger : p.goldText,
                          ),
                        ),
                        IconButton(
                          onPressed: () {
                            final next = List<GuardedAppItem>.from(g.protectedApps)
                              ..removeWhere((x) => x.packageName == item.packageName);
                            appState.saveGuard(protectedApps: next);
                          },
                          icon: Icon(Icons.close_rounded, color: p.sub, size: 18),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                PillButton(
                  label: 'Добавить ещё',
                  bg: p.tint,
                  fg: p.ink,
                  onPressed: () => _pickAppsSheet(forHiding: false),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildHiddenTab(SPalette p) {
    final hidden = appState.guardConfig.hiddenApps;
    return Column(
      children: [
        TonalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CalmHeader(
                title: 'Скрытые приложения',
                subtitle: 'Прячет любое приложение — его больше нет в меню телефона',
                helpExample:
                    'Приложение не удаляется, а отключается через Root: исчезают иконка и уведомления. Вернуть обратно можно здесь в 1 нажатие по PIN владельца.',
              ),
              const SizedBox(height: 12),
              PillButton(
                label: 'Скрыть приложение сейчас',
                icon: Icons.visibility_off_rounded,
                bg: p.gold,
                fg: p.onGold,
                onPressed: () => _pickAppsSheet(forHiding: true),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (hidden.isEmpty)
          EmptyStepsCard(
            title: 'Сейф пока пуст',
            steps: const [
              'Нажмите «Скрыть приложение сейчас».',
              'Выберите любую программу из списка.',
              'Чтобы вернуть её, введите PIN владельца здесь.',
            ],
            buttonLabel: 'Выбрать приложение',
            onAction: () => _pickAppsSheet(forHiding: true),
          )
        else
          TonalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('В сейфе (${hidden.length})', style: SText.title(p.ink)),
                const SizedBox(height: 8),
                for (final h in hidden)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(color: p.tint, borderRadius: BorderRadius.circular(12)),
                          child: Icon(
                            h.action == 'deleted' ? Icons.delete_outline_rounded : Icons.visibility_off_rounded,
                            color: h.action == 'deleted' ? p.danger : p.goldText,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(h.appName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5)),
                              Text(
                                '${h.action == 'deleted' ? 'Удалено' : 'Скрыто'} · ${formatTimeShort(h.ts)}',
                                style: SText.caption(p.sub),
                              ),
                            ],
                          ),
                        ),
                        if (h.action != 'deleted')
                          FilledButton(
                            onPressed: () => _restoreHiddenFlow(h),
                            style: FilledButton.styleFrom(
                              elevation: 0,
                              backgroundColor: p.primary,
                              foregroundColor: p.onPrimary,
                              shape: const StadiumBorder(),
                            ),
                            child: const Text('Вернуть', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12)),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildUsbTab(SPalette p) {
    final st = appState.usbStatus;
    final open = st.permitted && st.expiresAtTs > DateTime.now().millisecondsSinceEpoch;
    return TonalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CalmHeader(
            title: open ? 'USB временно открыт' : 'USB-порт закрыт',
            subtitle: 'Обычная зарядка от розетки работает спокойно и без тревоги',
            helpExample: 'Если кто-то подключит кабель к компьютеру без разрешения, телефон заблокирует передачу файлов и пришлёт уведомление в Telegram.',
          ),
          const SizedBox(height: 12),
          if (open) ...[
            ValueListenableBuilder<int>(
              valueListenable: appState.clockTickNotifier,
              builder: (_, tick, __) {
                final left = (st.expiresAtTs - tick).clamp(0, 180 * 60 * 1000);
                return Text(
                  formatDuration(left, clockMode: true),
                  style: SText.hero(p.primary),
                );
              },
            ),
            const SizedBox(height: 12),
            PillButton(
              label: 'Закрыть доступ с ПК сейчас',
              bg: p.danger,
              fg: p.bg,
              onPressed: () async {
                await NativeBridge.revokeUsbAccess();
                await appState.refreshData(silent: true);
                _snack('USB заблокирован');
              },
            ),
          ] else ...[
            PillSegmented<int>(
              current: _usbMinutes,
              items: const [(5, '5м'), (15, '15м'), (30, '30м'), (60, '60м')],
              onChanged: (v) => setState(() => _usbMinutes = v),
            ),
            const SizedBox(height: 12),
            PillButton(
              label: 'Открыть доступ на $_usbMinutes мин. (PIN)',
              icon: Icons.laptop_mac_rounded,
              onPressed: _grantUsbFlow,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAlarmTab(SPalette p) {
    final st = appState.usbStatus;
    final intrusions = appState.guardConfig.intrusions;

    return Column(
      children: [
        TonalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CalmHeader(
                title: 'Тревога и GPS-маяк',
                subtitle: 'Сирена, блокировка всех приложений и координаты каждые 30 сек',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: PillButton(
                      label: _testingSiren ? 'Стоп тест' : 'Тест сирены',
                      icon: _testingSiren ? Icons.stop_rounded : Icons.volume_up_rounded,
                      bg: _testingSiren ? p.danger : p.gold,
                      fg: _testingSiren ? p.bg : p.onGold,
                      onPressed: _toggleSirenTest,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PillButton(
                      label: _loadingGps ? 'Поиск…' : 'Тест GPS',
                      icon: Icons.my_location_rounded,
                      bg: p.tint,
                      fg: p.ink,
                      onPressed: _loadingGps ? null : _checkGps,
                    ),
                  ),
                ],
              ),
              if (_lastCoords != null) ...[
                const SizedBox(height: 10),
                TonalCard(
                  color: p.tint,
                  radius: 14,
                  padding: const EdgeInsets.all(11),
                  child: Text(_lastCoords!, style: SText.caption(p.primary)),
                ),
              ],
              const SizedBox(height: 12),
              if (st.panicActive || st.panicAttempts > 0)
                PillButton(
                  label: 'Снять тревогу (PIN владельца)',
                  bg: p.primary,
                  fg: p.onPrimary,
                  onPressed: _stopPanicFlow,
                )
              else
                HoldPillButton(
                  label: 'Включить тревогу (удерживайте)',
                  icon: Icons.warning_amber_rounded,
                  onConfirmed: () async {
                    await NativeBridge.triggerManualPanic(reason: 'ручной запуск владельцем');
                    await appState.refreshData(silent: true);
                  },
                ),
            ],
          ),
        ),
        if (intrusions.isNotEmpty) ...[
          const SizedBox(height: 12),
          TonalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CalmHeader(
                  title: 'Журнал вторжений (${intrusions.length})',
                  subtitle: 'Неверные попытки входа и координаты',
                ),
                const SizedBox(height: 10),
                for (final ev in intrusions.take(15))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TonalCard(
                      color: p.tint,
                      radius: 14,
                      padding: const EdgeInsets.all(11),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${ev.appName} · ${ev.attempts}/3 · ${formatTimeShort(ev.ts)}',
                            style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 12.5),
                          ),
                          Text(ev.action, style: TextStyle(color: p.danger, fontSize: 11.5, fontWeight: FontWeight.w600)),
                          if (ev.coords.isNotEmpty)
                            Text(ev.coords.replaceAll('\n', ' · '), style: SText.caption(p.sub)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
