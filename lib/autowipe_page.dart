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
  int _section = 0; // 0: Таймер, 1: Цели, 2: Отчёты

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _verifyOwnerPin() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Подтвердить присутствие',
      subtitle: 'Введите PIN владельца — таймер начнётся заново',
    );
    if (pin == null) return;
    final res = await appState.verifyPinCentralized(pin);
    if (res == 'OWNER') {
      _snack('Таймер сброшен на ${appState.wipeIntervalHours} ч.');
    } else if (res == 'DURESS') {
      _snack('Принято');
    } else {
      _snack('Неверный PIN');
    }
  }

  Future<void> _cancelSelfDestruct() async {
    final pin = await showPinNumpadModal(
      context,
      title: 'Отмена самоуничтожения',
      subtitle: 'Введите PIN владельца, чтобы остановить отсчёт',
    );
    if (pin == null) return;
    final ok = await NativeBridge.cancelSelfDestruct(pin);
    await appState.refreshData(silent: true);
    _snack(ok ? 'Таймер самоуничтожения отменён' : 'Неверный PIN владельца');
  }

  Future<void> _openFileExplorer() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FileExplorerSheet(
        onSelectPath: (path, label, isDir, sizeBytes) {
          appState.addWipeTarget(WipeTargetItem(
            id: 'file:$path',
            kind: 'file',
            mode: 'delete',
            label: label,
            target: path,
            sizeBytes: sizeBytes,
          ));
          _snack('Добавлено: $label');
        },
      ),
    );
  }

  Future<void> _openAppTargetPicker() async {
    final installed = await NativeBridge.listAllInstalledApps();
    if (!mounted) return;
    String q = '';
    String mode = 'delete';

    await showPinnedSheet<void>(
      context,
      title: 'Выбрать приложения для очистки',
      subtitle: 'Отметьте, какие удалить или заморозить по таймеру',
      body: StatefulBuilder(
        builder: (ctx, setS) {
          final p = SPaletteScope.of(ctx);
          final list = installed.where((a) {
            if (q.trim().isEmpty) return !a.isSystem;
            final qq = q.trim().toLowerCase();
            return a.appName.toLowerCase().contains(qq) || a.packageName.toLowerCase().contains(qq);
          }).toList()
            ..sort((a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));

          return Column(
            children: [
              PillSegmented<String>(
                current: mode,
                useGold: true,
                items: const [('delete', 'Удалить'), ('freeze', 'Заморозить')],
                onChanged: (v) => setS(() => mode = v),
              ),
              const SizedBox(height: 8),
              TextField(
                onChanged: (v) => setS(() => q = v),
                style: TextStyle(color: p.ink),
                decoration: InputDecoration(
                  hintText: 'Поиск приложения…',
                  filled: true,
                  fillColor: p.tint,
                  prefixIcon: Icon(Icons.search_rounded, color: p.sub),
                  contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 14),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(99), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 8),
              for (final a in list.take(80))
                Builder(builder: (_) {
                  final exists = appState.wipeTargets.any((x) => x.kind == 'app' && x.target == a.packageName);
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: AppBadgeIcon(packageName: a.packageName, appName: a.appName, size: 34),
                    title: Text(a.appName, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5)),
                    subtitle: Text(a.packageName, maxLines: 1, overflow: TextOverflow.ellipsis, style: SText.caption(p.sub)),
                    trailing: IconButton(
                      onPressed: () {
                        if (exists) {
                          appState.removeWipeTarget('app:${a.packageName}');
                        } else {
                          appState.addWipeTarget(WipeTargetItem(
                            id: 'app:${a.packageName}',
                            kind: 'app',
                            mode: mode,
                            label: a.appName,
                            target: a.packageName,
                          ));
                        }
                        setS(() {});
                      },
                      icon: Icon(
                        exists ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                        color: exists ? p.primary : p.danger,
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

  Future<void> _showSecurityModal() async {
    final ownerCtl = TextEditingController();
    final duressCtl = TextEditingController();
    final pcCtl = TextEditingController();
    final chatCtl = TextEditingController(text: appState.telegramChatId);
    final tokenCtl = TextEditingController();

    try {
      await showPinnedSheet<void>(
        context,
        title: 'PIN-коды и Telegram',
        subtitle: 'Оставьте поля PIN пустыми, если не хотите менять',
        body: Builder(builder: (ctx) {
          final p = SPaletteScope.of(ctx);
          InputDecoration dec(String label) => InputDecoration(
                labelText: label,
                filled: true,
                fillColor: p.tint,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              );
          return Column(
            children: [
              TextField(controller: ownerCtl, obscureText: true, keyboardType: TextInputType.number, decoration: dec('Новый PIN владельца (мин. 4 цифры)')),
              const SizedBox(height: 8),
              TextField(controller: duressCtl, obscureText: true, keyboardType: TextInputType.number, decoration: dec('Новый Duress PIN')),
              const SizedBox(height: 8),
              TextField(controller: pcCtl, obscureText: true, keyboardType: TextInputType.number, decoration: dec('Новый PC-Access-PIN (для USB)')),
              const SizedBox(height: 8),
              TextField(controller: chatCtl, keyboardType: TextInputType.number, decoration: dec('Telegram Chat ID')),
              const SizedBox(height: 8),
              TextField(
                controller: tokenCtl,
                obscureText: true,
                decoration: dec(appState.telegramConfigured ? 'Новый Bot Token (уже задан)' : 'Telegram Bot Token (@BotFather)'),
              ),
            ],
          );
        }),
        pinnedFooter: (ctx) => PillButton(
          label: 'Сохранить',
          onPressed: () async {
            Navigator.of(ctx).pop();
            await appState.updateSecuritySettings(
              newOwnerPin: ownerCtl.text,
              newDuressPin: duressCtl.text,
              newPcPin: pcCtl.text,
              tgChat: chatCtl.text,
              newTgToken: tokenCtl.text,
            );
            _snack('Настройки сохранены (PBKDF2)');
          },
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
        final p = SPaletteScope.of(context);
        final sdTs = appState.usbStatus.selfDestructAtTs;
        final sdActive = sdTs > DateTime.now().millisecondsSinceEpoch;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
          children: [
            if (sdActive)
              TonalCard(
                color: p.danger,
                margin: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ValueListenableBuilder<int>(
                      valueListenable: appState.clockTickNotifier,
                      builder: (_, nowTick, __) {
                        final left = (sdTs - nowTick).clamp(0, 86400 * 1000);
                        return Text(
                          'Самоуничтожение через ${formatDuration(left, clockMode: true)}',
                          style: SText.title(p.bg),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    PillButton(
                      label: 'Отменить по PIN владельца',
                      bg: p.bg,
                      fg: p.ink,
                      onPressed: _cancelSelfDestruct,
                    ),
                  ],
                ),
              ),
            PillSegmented<int>(
              current: _section,
              items: const [(0, 'Таймер'), (1, 'Цели'), (2, 'Отчёты')],
              onChanged: (v) => setState(() => _section = v),
            ),
            const SizedBox(height: 12),
            if (_section == 0) _buildTimerTab(p),
            if (_section == 1) _buildTargetsTab(p),
            if (_section == 2) _buildReportsTab(p),
          ],
        );
      },
    );
  }

  Widget _buildTimerTab(SPalette p) {
    return Column(
      children: [
        TonalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CalmHeader(
                title: 'Таймер Часового',
                subtitle: 'Автоматически срабатывает, если долго нет подтверждения от вас',
                helpExample: 'Например, вы ставите 24 часа. Раз в сутки нажимаете «Я владелец» и вводите PIN. Если этого не сделать — выбранные файлы и программы тихо очистятся.',
                trailing: Switch(
                  value: appState.wipeEnabled,
                  activeThumbColor: p.primary,
                  onChanged: (v) async {
                    final ok = await appState.setWipeEnabled(v);
                    if (!ok) {
                      _snack('Сначала добавьте цель во вкладке «Цели»');
                      setState(() => _section = 1);
                    }
                  },
                ),
              ),
              const SizedBox(height: 12),
              ValueListenableBuilder<int>(
                valueListenable: appState.clockTickNotifier,
                builder: (_, __, ___) {
                  final rem = appState.remainingUntilWipeMs;
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      appState.wipeEnabled ? formatDuration(rem, clockMode: true) : 'Пауза',
                      style: SText.hero(appState.wipeEnabled ? p.goldText : p.sub),
                    ),
                  );
                },
              ),
              const SizedBox(height: 4),
              Text('Отметка: ${formatTimeShort(appState.lastOwnerConfirmTs)}', style: SText.caption(p.sub)),
              const SizedBox(height: 14),
              PillButton(
                label: 'Я владелец — сбросить таймер',
                icon: Icons.verified_user_rounded,
                onPressed: _verifyOwnerPin,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TonalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const CalmHeader(
                title: 'Интервал',
                subtitle: 'Через сколько часов сработает проверка',
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final h in [1, 6, 12, 24, 48, 72])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text('$h ч'),
                          selected: appState.wipeIntervalHours == h,
                          selectedColor: p.gold,
                          backgroundColor: p.tint,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          labelStyle: TextStyle(
                            color: appState.wipeIntervalHours == h ? p.onGold : p.ink,
                            fontWeight: FontWeight.w800,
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
                  Expanded(child: Text('Точное время суток', style: SText.body(p.ink))),
                  FilledButton.icon(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay(hour: appState.triggerHour, minute: appState.triggerMinute),
                      );
                      if (picked != null) {
                        await appState.setExactTriggerTime(enabled: true, hour: picked.hour, minute: picked.minute);
                      }
                    },
                    style: FilledButton.styleFrom(
                      elevation: 0,
                      backgroundColor: p.tint,
                      foregroundColor: p.ink,
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.access_time_rounded, size: 16),
                    label: Text('${pad2(appState.triggerHour)}:${pad2(appState.triggerMinute)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTargetsTab(SPalette p) {
    final apps = appState.wipeTargets.where((t) => t.kind == 'app').toList();
    final files = appState.wipeTargets.where((t) => t.kind == 'file').toList();

    return Column(
      children: [
        TonalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CalmHeader(
                title: 'Что очистить',
                subtitle: 'Тихий режим перезаписывает содержимое, оставляя файл на месте',
                trailing: Switch(
                  value: appState.silentWipeMode,
                  activeThumbColor: p.primary,
                  onChanged: appState.setSilentWipeMode,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: PillButton(
                      label: 'Приложение',
                      icon: Icons.apps_rounded,
                      bg: p.tint,
                      fg: p.ink,
                      onPressed: _openAppTargetPicker,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PillButton(
                      label: 'Файл / папка',
                      icon: Icons.folder_rounded,
                      bg: p.tint,
                      fg: p.ink,
                      onPressed: _openFileExplorer,
                    ),
                  ),
                ],
              ),
              if (apps.isNotEmpty || files.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final t in [...apps, ...files])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: TonalCard(
                      color: p.tint,
                      radius: 14,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        children: [
                          Icon(t.kind == 'app' ? Icons.apps_rounded : Icons.folder_rounded, size: 18, color: p.goldText),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(t.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13)),
                                Text(t.target, maxLines: 1, overflow: TextOverflow.ellipsis, style: SText.caption(p.sub)),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => appState.removeWipeTarget(t.id),
                            icon: Icon(Icons.close_rounded, size: 18, color: p.sub),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 12),
              HoldPillButton(
                label: 'Запустить очистку сейчас',
                icon: Icons.local_fire_department_rounded,
                onConfirmed: () async {
                  if (!appState.hasAnySelectedTarget) {
                    _snack('Список целей пуст');
                    return;
                  }
                  final pin = await showPinNumpadModal(context, title: 'Подтверждение очистки');
                  if (pin == null) return;
                  final res = await appState.verifyPinCentralized(pin, triggerSideEffects: false);
                  if (res == 'OWNER' || res == 'DURESS') {
                    await appState.triggerWipeNow();
                    _snack('Протокол выполнен');
                  } else {
                    _snack('Неверный PIN');
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReportsTab(SPalette p) {
    return Column(
      children: [
        TonalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CalmHeader(
                title: 'Telegram и PIN-коды',
                subtitle: appState.telegramConfigured
                    ? 'Подключено · Chat ID: ${appState.telegramChatId}'
                    : 'Укажите Bot Token от @BotFather для отчётов и GPS-маяка',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: PillButton(
                      label: 'Настроить',
                      bg: p.tint,
                      fg: p.ink,
                      onPressed: _showSecurityModal,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PillButton(
                      label: 'Тест связи',
                      bg: p.primary,
                      fg: p.onPrimary,
                      onPressed: () async {
                        final (ok, msg) = await NativeBridge.triggerTestTelegramAlert();
                        _snack(ok ? 'Тест отправлен в Telegram' : msg);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TonalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CalmHeader(
                title: 'Журнал (${appState.wipeLogs.length})',
                subtitle: 'Свежие операции показываются сверху',
              ),
              const SizedBox(height: 10),
              if (appState.wipeLogs.isEmpty)
                Text('Журнал пока пуст.', style: SText.body(p.sub))
              else
                for (final log in appState.wipeLogs.take(25))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: TonalCard(
                      color: p.tint,
                      radius: 14,
                      padding: const EdgeInsets.all(11),
                      child: Row(
                        children: [
                          Icon(log.ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: log.ok ? p.primary : p.danger, size: 18),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(log.target, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 12.5)),
                                Text('${formatTimeShort(log.ts)} · ${log.details}', style: SText.caption(p.sub)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
