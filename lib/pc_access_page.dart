import 'dart:async';
import 'package:flutter/material.dart';
import 'app_state.dart';
import 'decoy_calendar_page.dart';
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
  int _section = 0; // 0: App Guard, 1: USB и Стелс, 2: Тревога и GPS
  int _selectedMinutes = 15;
  bool _testingSiren = false;
  Timer? _sirenTimer;
  String? _lastLocationText;
  bool _checkingGps = false;

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    _sirenTimer?.cancel();
    super.dispose();
  }

  Future<void> _grantAccessFlow() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Доступ с ПК на $_selectedMinutes мин.',
      subtitle: 'Введите PC-Access-PIN или PIN владельца',
      accent: SColor.emerald,
    );
    if (pin == null) return;
    final ok = await NativeBridge.grantUsbAccess(
      durationMin: _selectedMinutes,
      pin: pin,
    );
    await appState.refreshData(silent: true);
    if (ok) {
      _snack('USB и MTP временно открыты на $_selectedMinutes мин.');
    } else {
      _snack('Неверный PIN! Попытка зафиксирована.');
    }
  }

  Future<void> _stopPanicFlow() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Сброс тревоги Panic',
      subtitle: 'Введите PIN владельца — всё вернётся в штатный режим',
      accent: SColor.crimson,
    );
    if (pin == null) return;
    final ok = await NativeBridge.stopPanicLockdown(pin);
    await appState.refreshData(silent: true);
    _snack(ok
        ? 'Тревога снята, GPS/звук/приложения возвращены в штатный режим'
        : 'Неверный PIN владельца');
  }

  Future<void> _toggleSirenTest() async {
    if (_testingSiren) {
      _sirenTimer?.cancel();
      await NativeBridge.stopTestSiren();
      if (mounted) setState(() => _testingSiren = false);
      _snack('Тест сирены остановлен');
      return;
    }
    final ok = await NativeBridge.startTestSiren(durationMs: 5000);
    if (!ok) {
      _snack('Не удалось воспроизвести тестовый звук тревоги');
      return;
    }
    setState(() => _testingSiren = true);
    _sirenTimer?.cancel();
    _sirenTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _testingSiren = false);
    });
    _snack('Проверка сирены: 5 сек (громкость вернётся обратно)');
  }

  Future<void> _checkGpsNow() async {
    setState(() => _checkingGps = true);
    final loc = await NativeBridge.getCurrentLocationText();
    if (!mounted) return;
    setState(() {
      _checkingGps = false;
      _lastLocationText = loc;
    });
  }

  Future<void> _pauseGuardFlow(int minutes) async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Пауза App Guard на $minutes мин.',
      subtitle: 'Введите PIN владельца для временного отключения проверок',
      accent: SColor.amber,
    );
    if (pin == null) return;
    final ok = await appState.pauseGuard(minutes, pin);
    _snack(ok ? 'Защита приложений на паузе ($minutes мин.)' : 'Неверный PIN владельца');
  }

  Future<void> _restoreHiddenFlow(HiddenAppRecord rec) async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Вернуть ${rec.appName}',
      subtitle: 'Введите PIN владельца, чтобы включить приложение обратно',
      accent: SColor.emerald,
    );
    if (pin == null) return;
    final ok = await appState.restoreHiddenApp(rec.packageName, pin);
    _snack(ok ? '${rec.appName} снова доступно в меню' : 'Не удалось вернуть (проверьте PIN/Root)');
  }

  Future<void> _clearIntrusionsFlow() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Очистить журнал вторжений',
      subtitle: 'Требуется PIN владельца',
      accent: SColor.amber,
    );
    if (pin == null) return;
    final ok = await appState.clearIntrusionLog(pin);
    _snack(ok ? 'Журнал вторжений очищен' : 'Неверный PIN владельца');
  }

  Future<void> _showPickGuardedAppsSheet() async {
    final installed = await NativeBridge.listAllInstalledApps();
    if (!mounted) return;
    String q = '';
    String pickMode = appState.guardConfig.defaultMode;
    String filterTab = 'user';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final list = installed.where((a) {
            if (filterTab == 'user' && a.isSystem) return false;
            if (filterTab == 'system' && !a.isSystem) return false;
            if (q.trim().isEmpty) return true;
            final qq = q.trim().toLowerCase();
            return a.appName.toLowerCase().contains(qq) ||
                a.packageName.toLowerCase().contains(qq);
          }).toList()
            ..sort((a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));

          return Container(
            decoration: const BoxDecoration(
              color: SColor.panel,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              border: Border(top: BorderSide(color: SColor.borderBright)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  14,
                  16,
                  MediaQuery.of(ctx).viewInsets.bottom + 14,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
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
                      const SizedBox(height: 12),
                      SectionHeader(
                        icon: Icons.app_blocking_rounded,
                        title: 'Защита приложений (${list.length})',
                        subtitle: 'Выберите Instagram, TikTok и любые другие приложения',
                        color: SColor.violet,
                        trailing: IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded, color: SColor.sub),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AstralSegmentedBar<String>(
                        current: filterTab,
                        items: const [
                          ('user', 'Личные'),
                          ('system', 'Системные'),
                          ('all', 'Все'),
                        ],
                        onChanged: (v) => setS(() => filterTab = v),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('После 3 ошибок:', style: TextStyle(color: SColor.sub, fontSize: 12)),
                          ChoiceChip(
                            label: const Text('Отключить и скрыть'),
                            selected: pickMode == 'disable',
                            selectedColor: SColor.violet,
                            backgroundColor: SColor.card,
                            labelStyle: TextStyle(
                              color: pickMode == 'disable' ? SColor.bg : SColor.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                            onSelected: (_) => setS(() => pickMode = 'disable'),
                          ),
                          ChoiceChip(
                            label: const Text('Удалить'),
                            selected: pickMode == 'delete',
                            selectedColor: SColor.crimson,
                            backgroundColor: SColor.card,
                            labelStyle: TextStyle(
                              color: pickMode == 'delete' ? SColor.bg : SColor.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                            onSelected: (_) => setS(() => pickMode = 'delete'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        onChanged: (v) => setS(() => q = v),
                        style: const TextStyle(color: SColor.ink),
                        decoration: InputDecoration(
                          hintText: 'Поиск: Instagram, TikTok…',
                          hintStyle: const TextStyle(color: SColor.dim, fontSize: 12.5),
                          prefixIcon: const Icon(Icons.search_rounded, color: SColor.sub),
                          filled: true,
                          fillColor: SColor.card,
                          contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: list.length,
                          itemBuilder: (_, i) {
                            final a = list[i];
                            final currentList = appState.guardConfig.protectedApps;
                            final exists = currentList.any((x) => x.packageName == a.packageName);
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: AppIconBadge(
                                packageName: a.packageName,
                                appName: a.appName,
                                size: 36,
                              ),
                              title: Text(
                                a.appName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                              ),
                              subtitle: Text(
                                a.packageName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: SColor.dim, fontSize: 11),
                              ),
                              trailing: IconButton(
                                onPressed: () async {
                                  final updated = List<GuardedAppItem>.from(currentList);
                                  if (exists) {
                                    updated.removeWhere((x) => x.packageName == a.packageName);
                                  } else {
                                    updated.add(GuardedAppItem(
                                      packageName: a.packageName,
                                      appName: a.appName,
                                      mode: pickMode,
                                    ));
                                  }
                                  await appState.saveGuard(
                                    enabled: updated.isNotEmpty ? true : appState.guardConfig.enabled,
                                    protectedApps: updated,
                                  );
                                  setS(() {});
                                },
                                icon: Icon(
                                  exists
                                      ? Icons.check_circle_rounded
                                      : Icons.add_circle_outline_rounded,
                                  color: exists ? SColor.emerald : SColor.violet,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 108),
          children: [
            AstralSegmentedBar<int>(
              current: _section,
              activeColor: SColor.cyan,
              items: const [
                (0, 'App Guard'),
                (1, 'USB и Стелс'),
                (2, 'Тревога и GPS'),
              ],
              onChanged: (v) => setState(() => _section = v),
            ),
            const SizedBox(height: 12),
            if (_section == 0) _buildAppGuardTab(),
            if (_section == 1) _buildUsbAndStealthTab(),
            if (_section == 2) _buildAlarmAndGpsTab(),
          ],
        );
      },
    );
  }

  Widget _buildAppGuardTab() {
    final g = appState.guardConfig;
    final now = DateTime.now().millisecondsSinceEpoch;
    final paused = g.isPausedAt(now);

    return Column(
      children: [
        GlassCard(
          accentBorder: g.enabled ? SColor.violet.withValues(alpha: 0.65) : null,
          glow: g.enabled && !paused,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                icon: Icons.app_blocking_rounded,
                title: 'Защита приложений (App Guard)',
                subtitle: 'Пароль на вход в Instagram, TikTok и любые выбранные программы',
                color: SColor.violet,
                trailing: Switch(
                  value: g.enabled,
                  activeThumbColor: SColor.violet,
                  onChanged: (v) async {
                    if (v && g.protectedApps.isEmpty) {
                      _snack('Добавьте хотя бы одно приложение для защиты');
                      await _showPickGuardedAppsSheet();
                      return;
                    }
                    await appState.saveGuard(enabled: v);
                    _snack(v ? 'App Guard включён' : 'App Guard выключен');
                  },
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: SColor.bg.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: SColor.border),
                ),
                child: const Text(
                  '• 1-я ошибка: сразу тревога, включается GPS (нельзя выключить) и локация летит в Telegram.\n'
                  '• 3-я ошибка: приложение удаляется либо полностью отключается и исчезает из меню.',
                  style: TextStyle(color: SColor.sub, fontSize: 11.4, height: 1.4),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Режим по умолчанию после 3 неверных попыток:',
                style: TextStyle(color: SColor.sub, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              AstralSegmentedBar<String>(
                current: g.defaultMode,
                activeColor: g.defaultMode == 'delete' ? SColor.crimson : SColor.violet,
                items: const [
                  ('disable', 'Отключить и скрыть'),
                  ('delete', 'Удалить приложение'),
                ],
                onChanged: (m) => appState.saveGuard(defaultMode: m),
              ),
              const SizedBox(height: 10),
              if (paused)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: SColor.amber.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: SColor.amber.withValues(alpha: 0.45)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.pause_circle_rounded, color: SColor.amber, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'На паузе до ${formatTimeShort(g.pauseUntilTs)}',
                          style: const TextStyle(color: SColor.amber, fontWeight: FontWeight.w700, fontSize: 12),
                        ),
                      ),
                      TextButton(
                        onPressed: appState.resumeGuard,
                        child: const Text('Включить', style: TextStyle(color: SColor.emerald)),
                      ),
                    ],
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _pauseGuardFlow(15),
                      icon: const Icon(Icons.pause_rounded, size: 15, color: SColor.amber),
                      label: const Text('Пауза 15м', style: TextStyle(color: SColor.ink, fontSize: 11.5)),
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: SColor.borderBright)),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _pauseGuardFlow(60),
                      icon: const Icon(Icons.pause_rounded, size: 15, color: SColor.amber),
                      label: const Text('Пауза 1ч', style: TextStyle(color: SColor.ink, fontSize: 11.5)),
                      style: OutlinedButton.styleFrom(side: const BorderSide(color: SColor.borderBright)),
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Список защищённых приложений
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                icon: Icons.lock_rounded,
                title: 'Защищённые приложения (${g.protectedApps.length})',
                subtitle: 'Можно задать свой режим (скрыть или удалить) для каждого',
                color: SColor.cyan,
              ),
              const SizedBox(height: 10),
              if (g.protectedApps.isEmpty)
                const Text(
                  'Пока ничего не добавлено. Нажмите кнопку ниже и выберите Instagram, TikTok или мессенджеры.',
                  style: SText.body,
                )
              else
                for (final item in g.protectedApps)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: SColor.bg.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: SColor.border),
                    ),
                    child: Row(
                      children: [
                        AppIconBadge(packageName: item.packageName, appName: item.appName, size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.appName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: SColor.ink, fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              Text(
                                item.mode == 'delete' ? 'При 3 ошибках: удаление' : 'При 3 ошибках: отключение',
                                style: TextStyle(
                                  color: item.mode == 'delete' ? SColor.crimson : SColor.violet,
                                  fontSize: 10.8,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Сменить режим (удалить / скрыть)',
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
                            item.mode == 'delete'
                                ? Icons.delete_forever_rounded
                                : Icons.visibility_off_rounded,
                            color: item.mode == 'delete' ? SColor.crimson : SColor.violet,
                            size: 19,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Убрать из защиты',
                          onPressed: () {
                            final next = List<GuardedAppItem>.from(g.protectedApps)
                              ..removeWhere((x) => x.packageName == item.packageName);
                            appState.saveGuard(protectedApps: next);
                          },
                          icon: const Icon(Icons.close_rounded, color: SColor.sub, size: 18),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _showPickGuardedAppsSheet,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Добавить приложения под пароль', style: TextStyle(fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(
                    backgroundColor: SColor.violet,
                    foregroundColor: SColor.bg,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Сейф скрытых приложений (быстрое восстановление)
        if (g.hiddenApps.isNotEmpty) ...[
          const SizedBox(height: 12),
          GlassCard(
            accentBorder: SColor.amber.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeader(
                  icon: Icons.inventory_2_rounded,
                  title: 'Сейф скрытых/удалённых (${g.hiddenApps.length})',
                  subtitle: 'Отключённые приложения можно вернуть по PIN владельца',
                  color: SColor.amber,
                ),
                const SizedBox(height: 8),
                for (final h in g.hiddenApps)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      h.action == 'deleted' ? Icons.delete_outline_rounded : Icons.visibility_off_rounded,
                      color: h.action == 'deleted' ? SColor.crimson : SColor.amber,
                      size: 20,
                    ),
                    title: Text(h.appName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    subtitle: Text(
                      '${h.action == 'deleted' ? 'Удалено' : 'Скрыто'} · ${formatTimeShort(h.ts)}',
                      style: const TextStyle(color: SColor.sub, fontSize: 11),
                    ),
                    trailing: h.action == 'deleted'
                        ? const AstralBadge('УДАЛЕНО', SColor.crimson)
                        : TextButton(
                            onPressed: () => _restoreHiddenFlow(h),
                            child: const Text('Вернуть', style: TextStyle(color: SColor.emerald, fontWeight: FontWeight.w800)),
                          ),
                  ),
              ],
            ),
          ),
        ],

        // Журнал вторжений
        if (g.intrusions.isNotEmpty) ...[
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeader(
                  icon: Icons.gpp_bad_rounded,
                  title: 'Журнал вторжений (${g.intrusions.length})',
                  subtitle: 'Кто и когда пытался взломать приложения',
                  color: SColor.crimson,
                  trailing: IconButton(
                    tooltip: 'Очистить журнал (PIN)',
                    onPressed: _clearIntrusionsFlow,
                    icon: const Icon(Icons.delete_sweep_outlined, color: SColor.sub, size: 20),
                  ),
                ),
                const SizedBox(height: 8),
                for (final ev in g.intrusions.take(20))
                  Container(
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: SColor.bg.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: SColor.crimson.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${ev.appName} · попытка ${ev.attempts}/3',
                                style: const TextStyle(color: SColor.ink, fontWeight: FontWeight.w700, fontSize: 12.5),
                              ),
                            ),
                            Text(formatTimeShort(ev.ts), style: const TextStyle(color: SColor.dim, fontSize: 10.5)),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(ev.action, style: const TextStyle(color: SColor.crimson, fontSize: 11.2, fontWeight: FontWeight.w600)),
                        if (ev.coords.isNotEmpty)
                          Text(
                            ev.coords.replaceAll('\n', ' · '),
                            style: const TextStyle(color: SColor.sub, fontSize: 10.5),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildUsbAndStealthTab() {
    const durations = [5, 15, 30, 60];
    final st = appState.usbStatus;
    final now = DateTime.now().millisecondsSinceEpoch;
    final permitted = st.permitted && st.expiresAtTs > now;

    return Column(
      children: [
        GlassCard(
          accentBorder: permitted
              ? SColor.emerald.withValues(alpha: 0.7)
              : SColor.cyan.withValues(alpha: 0.45),
          glow: permitted,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                icon: permitted ? Icons.usb_rounded : Icons.usb_off_rounded,
                title: permitted ? 'USB временно открыт' : 'USB-порт заблокирован',
                subtitle: 'Обычная зарядка от розетки работает спокойно и не вызывает тревогу.',
                color: permitted ? SColor.emerald : SColor.cyan,
                trailing: AstralBadge(
                  permitted ? 'ОТКРЫТ' : 'ЩИТ',
                  permitted ? SColor.emerald : SColor.cyan,
                ),
              ),
              if (permitted) ...[
                const SizedBox(height: 14),
                ValueListenableBuilder<int>(
                  valueListenable: appState.clockTickNotifier,
                  builder: (_, tick, __) {
                    final left = (st.expiresAtTs - tick).clamp(0, 180 * 60 * 1000);
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: SColor.emerald.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: SColor.emerald.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.timer_outlined, color: SColor.emerald, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Закроется через ${formatDuration(left, clockMode: true)}',
                              style: const TextStyle(
                                color: SColor.emerald,
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await NativeBridge.revokeUsbAccess();
                      await appState.refreshData(silent: true);
                      _snack('USB и ADB немедленно заблокированы');
                    },
                    icon: const Icon(Icons.lock_rounded, color: SColor.crimson, size: 18),
                    label: const Text(
                      'Закрыть доступ с ПК прямо сейчас',
                      style: TextStyle(color: SColor.crimson, fontWeight: FontWeight.w800),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: SColor.crimson),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 12),
                AstralSegmentedBar<int>(
                  current: _selectedMinutes,
                  activeColor: SColor.emerald,
                  items: [for (final m in durations) (m, '$m мин')],
                  onChanged: (v) => setState(() => _selectedMinutes = v),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _grantAccessFlow,
                    icon: const Icon(Icons.laptop_mac_rounded, size: 18),
                    label: Text(
                      'Открыть доступ на $_selectedMinutes мин. (PIN)',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: SColor.emerald,
                      foregroundColor: SColor.bg,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          accentBorder: appState.stealthCalendarMode
              ? SColor.violet.withValues(alpha: 0.65)
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                icon: Icons.calendar_month_rounded,
                title: 'Маскировка под «Календарь»',
                subtitle: 'В меню останется ровно 1 светлая иконка Календаря с заметками',
                color: SColor.violet,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: appState.stealthCalendarMode,
                activeThumbColor: SColor.violet,
                title: const Text(
                  'Включить скрытую иконку',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                subtitle: const Text(
                  'Вход: выберите февраль и 3 раза нажмите на 5 число за 3 секунды, затем введите PIN.',
                  style: TextStyle(color: SColor.sub, fontSize: 11.4, height: 1.35),
                ),
                onChanged: (v) async {
                  await appState.setStealthCalendar(v);
                  _snack(v ? 'Маскировка «Календарь» включена' : 'Возвращена иконка SentinelRoot');
                },
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const DecoyCalendarPage()),
                    );
                  },
                  icon: const Icon(Icons.visibility_rounded, size: 17, color: SColor.violet),
                  label: const Text(
                    'Открыть прикрытие «Календарь»',
                    style: TextStyle(color: SColor.ink, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: SColor.borderBright),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAlarmAndGpsTab() {
    final st = appState.usbStatus;
    return Column(
      children: [
        // Проверка звука тревоги (5 сек)
        GlassCard(
          accentBorder: _testingSiren ? SColor.amber : SColor.cyan.withValues(alpha: 0.45),
          glow: _testingSiren,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                icon: Icons.volume_up_rounded,
                title: 'Проверка звука тревоги',
                subtitle: 'Безопасный тест сирены на 5 секунд (приложения не блокируются)',
                color: SColor.amber,
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _toggleSirenTest,
                  icon: Icon(_testingSiren ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 20),
                  label: Text(
                    _testingSiren ? 'Остановить тест сирены' : 'Проверить сирену (5 сек)',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _testingSiren ? SColor.crimson : SColor.amber,
                    foregroundColor: SColor.bg,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // GPS-маяк владельца
        GlassCard(
          accentBorder: SColor.emerald.withValues(alpha: 0.45),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                icon: Icons.gps_fixed_rounded,
                title: 'Геолокация и Маяк владельца',
                subtitle: 'Во время тревоги GPS включается принудительно и каждые 30 сек шлёт координаты в Telegram',
                color: SColor.emerald,
              ),
              if (_lastLocationText != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: SColor.bg.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: SColor.emerald.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    _lastLocationText!,
                    style: const TextStyle(color: SColor.emerald, fontSize: 11.8, height: 1.35),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _checkingGps ? null : _checkGpsNow,
                  icon: Icon(
                    _checkingGps ? Icons.hourglass_top_rounded : Icons.my_location_rounded,
                    size: 17,
                    color: SColor.emerald,
                  ),
                  label: Text(
                    _checkingGps ? 'Определяем координаты…' : 'Проверить GPS-маяк сейчас',
                    style: const TextStyle(color: SColor.ink, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: SColor.emerald),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Анти-саботаж и ручная тревога Panic
        GlassCard(
          accentBorder: st.panicActive ? SColor.crimson : null,
          glow: st.panicActive,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                icon: Icons.crisis_alert_rounded,
                title: 'Тревога Panic Lockdown',
                subtitle: 'Включает GPS (нельзя выключить), сирену и блокирует все приложения до ввода PIN',
                color: st.panicActive ? SColor.crimson : SColor.amber,
                trailing: AstralBadge(
                  st.panicActive ? 'АКТИВНА' : '${st.panicAttempts} / 3',
                  st.panicActive ? SColor.crimson : SColor.emerald,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    Expanded(
                      child: Container(
                        height: 8,
                        margin: EdgeInsets.only(right: i < 2 ? 8 : 0),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          color: i < st.panicAttempts ? SColor.crimson : SColor.cardHigh,
                          boxShadow: i < st.panicAttempts
                              ? [BoxShadow(color: SColor.crimson.withValues(alpha: 0.5), blurRadius: 8)]
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (st.panicActive || st.panicAttempts > 0)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _stopPanicFlow,
                    icon: const Icon(Icons.verified_user_rounded, size: 18),
                    label: const Text(
                      'Снять тревогу и вернуть всё в штатный режим (PIN)',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: st.panicActive ? SColor.crimson : SColor.emerald,
                      foregroundColor: SColor.bg,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                )
              else
                HoldToConfirmButton(
                  label: 'Включить тревогу Panic вручную (удерживайте)',
                  hint: 'Не отпускайте… запуск тревоги',
                  icon: Icons.warning_amber_rounded,
                  color: SColor.crimson,
                  onConfirmed: () async {
                    await NativeBridge.triggerManualPanic(reason: 'ручной запуск владельцем');
                    await appState.refreshData(silent: true);
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
}
