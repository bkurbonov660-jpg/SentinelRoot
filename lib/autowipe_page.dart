import 'package:flutter/material.dart';
import 'app_state.dart';
import 'file_explorer_sheet.dart';
import 'models.dart';
import 'native_bridge.dart';
import 'theme.dart';
import 'ui_kit.dart';

class AutoWipePage extends StatefulWidget {
  const AutoWipePage({super.key});

  @override
  State<AutoWipePage> createState() => _AutoWipePageState();
}

class _AutoWipePageState extends State<AutoWipePage> {
  int _section = 0; // 0: Таймер, 1: Цели, 2: Отчёты и PIN

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _showPickAllAppsSheet() async {
    final installed = await NativeBridge.listAllInstalledApps();
    if (!mounted) return;
    String q = '';
    String filterTab = 'user';
    String actionMode = 'delete';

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
                        icon: Icons.apps_rounded,
                        title: 'Выбор приложений (${list.length})',
                        subtitle: 'Отметьте, что удалить или заморозить по таймеру',
                        color: SColor.crimson,
                        trailing: IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded, color: SColor.sub),
                        ),
                      ),
                      const SizedBox(height: 10),
                      AstralSegmentedBar<String>(
                        current: filterTab,
                        items: [
                          ('user', 'Личные'),
                          ('system', 'Системные'),
                          ('all', 'Все (${installed.length})'),
                        ],
                        onChanged: (v) => setS(() => filterTab = v),
                      ),
                      const SizedBox(height: 8),
                      // Wrap вместо Row — исключает overflow на узких экранах!
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('Действие:', style: TextStyle(color: SColor.sub, fontSize: 12)),
                          ChoiceChip(
                            label: const Text('Удалить'),
                            selected: actionMode == 'delete',
                            selectedColor: SColor.crimson,
                            backgroundColor: SColor.card,
                            labelStyle: TextStyle(
                              color: actionMode == 'delete' ? SColor.bg : SColor.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                            onSelected: (_) => setS(() => actionMode = 'delete'),
                          ),
                          ChoiceChip(
                            label: const Text('Заморозить'),
                            selected: actionMode == 'freeze',
                            selectedColor: SColor.emerald,
                            backgroundColor: SColor.card,
                            labelStyle: TextStyle(
                              color: actionMode == 'freeze' ? SColor.bg : SColor.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                            onSelected: (_) => setS(() => actionMode = 'freeze'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        onChanged: (v) => setS(() => q = v),
                        style: const TextStyle(color: SColor.ink),
                        decoration: InputDecoration(
                          hintText: 'Поиск по названию или пакету…',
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
                            final already = appState.wipeTargets
                                .any((x) => x.kind == 'app' && x.target == a.packageName);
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
                                onPressed: () {
                                  if (already) {
                                    appState.removeWipeTarget('app:${a.packageName}');
                                  } else {
                                    appState.addWipeTarget(
                                      WipeTargetItem(
                                        id: 'app:${a.packageName}',
                                        kind: 'app',
                                        mode: actionMode,
                                        label: a.appName,
                                        target: a.packageName,
                                      ),
                                    );
                                  }
                                  setS(() {});
                                },
                                icon: Icon(
                                  already
                                      ? Icons.check_circle_rounded
                                      : Icons.add_circle_outline_rounded,
                                  color: already ? SColor.emerald : SColor.crimson,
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

  Future<void> _openFileExplorer() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FileExplorerSheet(
        onSelectPath: (path, label, isDir, sizeBytes) {
          appState.addWipeTarget(
            WipeTargetItem(
              id: 'file:$path',
              kind: 'file',
              mode: 'delete',
              label: label,
              target: path,
              sizeBytes: sizeBytes,
            ),
          );
          _snack('Добавлено в список целей: $label');
        },
      ),
    );
  }

  Future<void> _confirmFactoryResetToggle(bool enable) async {
    if (!enable) {
      await appState.setTargetCategoryFlags(factoryResetFlag: false);
      return;
    }
    final ctl = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: SColor.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: SColor.crimson),
          ),
          title: const Text('Полный сброс устройства', style: SText.title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'При срабатывании таймера будут стёрты ВСЕ данные: фото, контакты, сообщения и приложения.\n\nВведите слово СБРОС для подтверждения:',
                style: TextStyle(color: SColor.crimson, fontSize: 12.5, height: 1.38),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctl,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(color: SColor.ink, fontWeight: FontWeight.w800),
                decoration: InputDecoration(
                  hintText: 'СБРОС',
                  filled: true,
                  fillColor: SColor.card,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () async {
                if (ctl.text.trim() == 'СБРОС') {
                  Navigator.of(ctx).pop();
                  await appState.setTargetCategoryFlags(factoryResetFlag: true);
                  _snack('Полный сброс добавлен в цели Часового');
                } else {
                  _snack('Нужно ввести точную фразу: СБРОС');
                }
              },
              style: FilledButton.styleFrom(backgroundColor: SColor.crimson, foregroundColor: SColor.bg),
              child: const Text('Включить'),
            ),
          ],
        ),
      );
    } finally {
      ctl.dispose();
    }
  }

  Future<void> _verifyPinFlow() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Проверка PIN владельца',
      subtitle: 'Сбрасывает таймер Часового и счётчик тревоги',
      accent: SColor.emerald,
    );
    if (pin == null) return;
    final res = await appState.verifyPinCentralized(pin);
    if (res == 'DURESS') {
      _snack('Принято');
    } else if (res == 'OWNER') {
      _snack('Подтверждено! Таймер сброшен на ${appState.wipeIntervalHours} ч.');
    } else {
      _snack('Неверный PIN');
    }
  }

  Future<void> _cancelSelfDestructFlow() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Отмена самоуничтожения',
      subtitle: 'Введите PIN владельца, чтобы остановить таймер',
      accent: SColor.crimson,
    );
    if (pin == null) return;
    final ok = await NativeBridge.cancelSelfDestruct(pin);
    await appState.refreshData(silent: true);
    _snack(ok ? 'Самоуничтожение отменено' : 'Неверный PIN владельца');
  }

  Future<void> _clearLogsFlow() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Очистка журнала',
      subtitle: 'Требуется PIN владельца',
      accent: SColor.amber,
    );
    if (pin == null) return;
    final ok = await appState.clearWipeLogs(pin);
    _snack(ok ? 'Журнал очищен' : 'Неверный PIN владельца');
  }

  Future<void> _showTelegramAndPinConfigModal() async {
    final ownerCtl = TextEditingController();
    final duressCtl = TextEditingController();
    final pcCtl = TextEditingController();
    final chatCtl = TextEditingController(text: appState.telegramChatId);
    final tokenCtl = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: SColor.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: SColor.borderBright),
          ),
          title: const Text('PIN-коды и Telegram', style: SText.title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Оставьте поля PIN пустыми, если не хотите их менять. Все коды хранятся только как PBKDF2-хеши.',
                  style: TextStyle(color: SColor.sub, fontSize: 11.5, height: 1.35),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ownerCtl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Новый PIN владельца (мин. 4 цифры)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: duressCtl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Новый Duress PIN (принуждение)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pcCtl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Новый PC-Access-PIN (для USB)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: chatCtl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Telegram Chat ID'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: tokenCtl,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: appState.telegramConfigured
                        ? 'Новый Bot Token (уже задан)'
                        : 'Telegram Bot Token (от @BotFather)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.of(ctx).pop();
                await appState.updateSecuritySettings(
                  newOwnerPin: ownerCtl.text,
                  newDuressPin: duressCtl.text,
                  newPcPin: pcCtl.text,
                  tgChat: chatCtl.text,
                  newTgToken: tokenCtl.text,
                );
                _snack('Настройки безопасности сохранены (PBKDF2)');
              },
              style: FilledButton.styleFrom(backgroundColor: SColor.cyan, foregroundColor: SColor.bg),
              child: const Text('Сохранить'),
            ),
          ],
        ),
      );
    } finally {
      ownerCtl.dispose();
      duressCtl.dispose();
      pcCtl.dispose();
      chatCtl.dispose();
      tokenCtl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final sdTs = appState.usbStatus.selfDestructAtTs;
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final sdActive = sdTs > nowMs;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 108),
          children: [
            if (sdActive)
              GlassCard(
                margin: const EdgeInsets.only(bottom: 12),
                accentBorder: SColor.crimson,
                glow: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ValueListenableBuilder<int>(
                      valueListenable: appState.clockTickNotifier,
                      builder: (_, nowTick, __) {
                        final left = (sdTs - nowTick).clamp(0, 86400 * 1000);
                        return Row(
                          children: [
                            const Icon(Icons.warning_rounded, color: SColor.crimson, size: 22),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Самоуничтожение через ${formatDuration(left, clockMode: true)}',
                                style: const TextStyle(
                                  color: SColor.ink,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _cancelSelfDestructFlow,
                        icon: const Icon(Icons.shield_rounded, size: 18),
                        label: const Text('Отменить по PIN владельца'),
                        style: FilledButton.styleFrom(
                          backgroundColor: SColor.crimson,
                          foregroundColor: SColor.bg,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            // Чистое разделение на 3 подвкладки вместо гигантской простыни!
            AstralSegmentedBar<int>(
              current: _section,
              activeColor: SColor.violet,
              items: const [
                (0, 'Таймер'),
                (1, 'Цели'),
                (2, 'Отчёты и PIN'),
              ],
              onChanged: (v) => setState(() => _section = v),
            ),
            const SizedBox(height: 12),

            if (_section == 0) _buildTimerTab(),
            if (_section == 1) _buildTargetsTab(),
            if (_section == 2) _buildReportsTab(),
          ],
        );
      },
    );
  }

  Widget _buildTimerTab() {
    const intervals = <int>[1, 6, 12, 24, 48, 72];
    return Column(
      children: [
        GlassCard(
          accentBorder: appState.wipeEnabled
              ? SColor.crimson.withValues(alpha: 0.7)
              : SColor.border,
          glow: appState.wipeEnabled,
          child: Column(
            children: [
              ValueListenableBuilder<int>(
                valueListenable: appState.clockTickNotifier,
                builder: (_, __, ___) {
                  final remMs = appState.remainingUntilWipeMs;
                  final pct = appState.wipeCountdownProgress;
                  return Row(
                    children: [
                      AstralRingGauge(
                        segments: [
                          (pct, appState.wipeEnabled ? SColor.emerald : SColor.dim),
                          ((1.0 - pct).clamp(0.0, 1.0), SColor.crimson.withValues(alpha: 0.32)),
                        ],
                        centerTitle: appState.wipeEnabled
                            ? formatDuration(remMs, clockMode: true)
                            : 'ПАУЗА',
                        centerSubtitle: 'ДО ОЧИСТКИ',
                        size: 132,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Expanded(
                                  child: Text('Таймер Часового', style: SText.title),
                                ),
                                Switch(
                                  value: appState.wipeEnabled,
                                  activeThumbColor: SColor.crimson,
                                  onChanged: (v) async {
                                    final ok = await appState.setWipeEnabled(v);
                                    if (!ok) {
                                      _snack('Сначала выберите хотя бы одну цель во вкладке «Цели»');
                                      setState(() => _section = 1);
                                    }
                                  },
                                ),
                              ],
                            ),
                            Text(
                              appState.wipeEnabled
                                  ? 'Если не подтвердить присутствие — сработает автоочистка.'
                                  : 'Выключен. Настройте цели и активируйте переключатель.',
                              style: const TextStyle(color: SColor.sub, fontSize: 11.8, height: 1.32),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Последняя отметка: ${formatTimeShort(appState.lastOwnerConfirmTs)}',
                              style: const TextStyle(color: SColor.dim, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _verifyPinFlow,
                  icon: const Icon(Icons.dialpad_rounded, size: 18),
                  label: const Text(
                    'Я владелец — сбросить таймер (PIN)',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: SColor.emerald,
                    foregroundColor: SColor.bg,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                icon: Icons.schedule_rounded,
                title: 'Интервал и расписание',
                subtitle: 'Как часто нужно подтверждать, что телефон у вас',
                color: SColor.cyan,
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final h in intervals)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(h == 24 ? '24 ч' : '$h ч'),
                          selected: appState.wipeIntervalHours == h,
                          selectedColor: SColor.cyan,
                          backgroundColor: SColor.card,
                          labelStyle: TextStyle(
                            color: appState.wipeIntervalHours == h ? SColor.bg : SColor.ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                          onSelected: (_) => appState.setWipeIntervalHours(h),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Checkbox(
                    value: appState.useExactTriggerTime,
                    activeColor: SColor.cyan,
                    onChanged: (v) => appState.setExactTriggerTime(enabled: v ?? false),
                  ),
                  const Expanded(
                    child: Text(
                      'Точное время суток',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: SColor.ink),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(
                          hour: appState.triggerHour,
                          minute: appState.triggerMinute,
                        ),
                      );
                      if (picked != null) {
                        await appState.setExactTriggerTime(
                          enabled: true,
                          hour: picked.hour,
                          minute: picked.minute,
                        );
                      }
                    },
                    icon: const Icon(Icons.access_time_rounded, size: 16, color: SColor.cyan),
                    label: Text(
                      '${pad2(appState.triggerHour)}:${pad2(appState.triggerMinute)}',
                      style: SText.mono,
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: SColor.borderBright),
                      backgroundColor: SColor.card,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTargetsTab() {
    final appTargets = appState.wipeTargets.where((t) => t.kind == 'app').toList();
    final fileTargets = appState.wipeTargets.where((t) => t.kind == 'file').toList();

    return Column(
      children: [
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                icon: Icons.layers_clear_rounded,
                title: 'Цели очистки',
                subtitle: 'Отметьте, что именно обработает Часовой при срабатывании',
                color: SColor.crimson,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: appState.silentWipeMode,
                activeThumbColor: SColor.emerald,
                title: const Text(
                  'Тихий режим (перезапись)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: SColor.ink),
                ),
                subtitle: const Text(
                  'Файлы остаются на месте с тем же размером и датой, но внутри случайные данные (64 КБ блоки).',
                  style: TextStyle(fontSize: 11.2, color: SColor.sub),
                ),
                onChanged: (v) => appState.setSilentWipeMode(v),
              ),
              if (appState.hasLargeSilentTarget)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: SColor.amber.withValues(alpha: 0.12),
                    border: Border.all(color: SColor.amber.withValues(alpha: 0.55)),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    '⚠️ Среди целей есть файлы >500 МБ — тихая перезапись займёт несколько минут.',
                    style: TextStyle(color: SColor.amber, fontSize: 11.5),
                  ),
                ),
              const Divider(color: SColor.border),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: appState.wipeAppsEnabled,
                activeColor: SColor.cyan,
                title: Text(
                  'Приложения (${appTargets.length})',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                onChanged: (v) => appState.setTargetCategoryFlags(appsFlag: v ?? false),
              ),
              if (appState.wipeAppsEnabled) ...[
                for (final t in appTargets)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: AppIconBadge(packageName: t.target, appName: t.label, size: 32),
                    title: Text(t.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    subtitle: Text(
                      '${t.mode == 'freeze' ? 'Заморозка' : 'Удаление'} · ${t.target}',
                      style: const TextStyle(color: SColor.dim, fontSize: 11),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: SColor.sub),
                      onPressed: () => appState.removeWipeTarget(t.id),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _showPickAllAppsSheet,
                    icon: const Icon(Icons.add_circle_outline_rounded, size: 16, color: SColor.cyan),
                    label: const Text('Добавить приложение'),
                  ),
                ),
              ],
              const Divider(color: SColor.border),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: appState.wipeFilesEnabled,
                activeColor: SColor.cyan,
                title: Text(
                  'Файлы и папки (${fileTargets.length})',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                onChanged: (v) => appState.setTargetCategoryFlags(filesFlag: v ?? false),
              ),
              if (appState.wipeFilesEnabled) ...[
                for (final t in fileTargets)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.folder_zip_rounded, color: SColor.cyan, size: 20),
                    title: Text(t.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    subtitle: Text(
                      '${t.sizeBytes > 0 ? '${formatDataSize(t.sizeBytes)} · ' : ''}${t.target}',
                      style: const TextStyle(color: SColor.dim, fontSize: 11),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: SColor.sub),
                      onPressed: () => appState.removeWipeTarget(t.id),
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _openFileExplorer,
                    icon: const Icon(Icons.create_new_folder_outlined, size: 16, color: SColor.emerald),
                    label: const Text('Добавить папку или файл'),
                  ),
                ),
              ],
              const Divider(color: SColor.border),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: appState.factoryResetEnabled,
                activeColor: SColor.crimson,
                title: const Text(
                  'Полный сброс устройства (Factory Reset)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: SColor.crimson),
                ),
                subtitle: const Text(
                  'Опасно: сотрёт абсолютно все данные с телефона',
                  style: TextStyle(fontSize: 11.2, color: SColor.amber),
                ),
                onChanged: (v) => _confirmFactoryResetToggle(v ?? false),
              ),
              const SizedBox(height: 12),
              HoldToConfirmButton(
                label: 'Запустить очистку целей сейчас (удерживайте)',
                hint: 'Не отпускайте… идёт подтверждение',
                icon: Icons.local_fire_department_rounded,
                color: SColor.crimson,
                onConfirmed: () async {
                  if (!appState.hasAnySelectedTarget) {
                    _snack('Нет выбранных целей');
                    return;
                  }
                  final pin = await showPinNumpadModal(
                    context,
                    title: 'Подтверждение очистки',
                    subtitle: 'Введите PIN владельца для запуска прямо сейчас',
                    accent: SColor.crimson,
                  );
                  if (pin == null) return;
                  final res = await appState.verifyPinCentralized(pin, triggerSideEffects: false);
                  if (res == 'OWNER' || res == 'DURESS') {
                    await appState.triggerWipeNow();
                    _snack('Протокол очистки выполнен');
                  } else {
                    _snack('Неверный PIN — очистка отменена');
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReportsTab() {
    return Column(
      children: [
        GlassCard(
          accentBorder: appState.telegramConfigured
              ? SColor.emerald.withValues(alpha: 0.45)
              : SColor.amber.withValues(alpha: 0.45),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                icon: Icons.send_rounded,
                title: 'Telegram-отчёты и PIN-коды',
                subtitle: appState.telegramConfigured
                    ? 'Канал настроен · Chat ID: ${appState.telegramChatId}'
                    : 'Укажите свой Bot Token от @BotFather для отправки отчётов',
                color: appState.telegramConfigured ? SColor.emerald : SColor.amber,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _showTelegramAndPinConfigModal,
                      icon: const Icon(Icons.tune_rounded, size: 17, color: SColor.cyan),
                      label: const Text('Настроить PIN и Bot', style: TextStyle(color: SColor.ink, fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: SColor.borderBright),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        final (ok, msg) = await NativeBridge.triggerTestTelegramAlert();
                        _snack(ok ? 'Тестовый отчёт доставлен' : msg);
                      },
                      icon: const Icon(Icons.notifications_active_outlined, size: 17),
                      label: const Text('Тест связи', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      style: FilledButton.styleFrom(
                        backgroundColor: SColor.emerald,
                        foregroundColor: SColor.bg,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(
                icon: Icons.receipt_long_rounded,
                title: 'Журнал операций (${appState.wipeLogs.length})',
                subtitle: 'Новые записи отображаются сверху (максимум 100)',
                color: SColor.cyan,
                trailing: appState.wipeLogs.isNotEmpty
                    ? IconButton(
                        tooltip: 'Очистить журнал (PIN)',
                        onPressed: _clearLogsFlow,
                        icon: const Icon(Icons.delete_sweep_outlined, color: SColor.sub, size: 20),
                      )
                    : null,
              ),
              const SizedBox(height: 10),
              if (appState.wipeLogs.isEmpty)
                const Text('Журнал пока пуст — очистка ещё не запускалась.', style: SText.body)
              else
                for (final log in appState.wipeLogs.take(40))
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: SColor.bg.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: log.ok
                            ? SColor.emerald.withValues(alpha: 0.25)
                            : SColor.crimson.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          log.ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                          color: log.ok ? SColor.emerald : SColor.crimson,
                          size: 18,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                log.target,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: SColor.ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.2,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${formatTimeShort(log.ts)} · ${log.details}',
                                style: const TextStyle(color: SColor.sub, fontSize: 11),
                              ),
                            ],
                          ),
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
}
