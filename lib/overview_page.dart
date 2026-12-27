import 'package:flutter/material.dart';
import 'app_state.dart';
import 'models.dart';
import 'theme.dart';
import 'ui_kit.dart';

class OverviewPage extends StatefulWidget {
  final ValueChanged<int> onSwitchTab;
  const OverviewPage({required this.onSwitchTab, super.key});

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  int _subTab = 0; // 0: Экран, 1: Сеть, 2: Система
  String _search = '';
  String _netFilter = 'all'; // 'all' | 'bg' | 'blocked'
  String? _expandedPkg;
  int? _selRing;

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        return RefreshIndicator(
          color: p.primary,
          backgroundColor: p.card,
          onRefresh: () => appState.refreshData(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _buildHeroCard(p),
                    const SizedBox(height: 12),
                    PillSegmented<int>(
                      current: _subTab,
                      items: const [
                        (0, 'Экран'),
                        (1, 'Сеть'),
                        (2, 'Система'),
                      ],
                      onChanged: (v) => setState(() => _subTab = v),
                    ),
                    const SizedBox(height: 12),
                    if (_subTab == 0) ..._buildUsageHeader(p),
                    if (_subTab == 1) ..._buildNetHeader(p),
                    if (_subTab == 2) ..._buildSystemTab(p),
                  ]),
                ),
              ),
              if (_subTab == 0) _buildUsageSliver(p),
              if (_subTab == 1) _buildNetSliver(p),
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeroCard(SPalette p) {
    final usb = appState.usbStatus;
    final now = DateTime.now().millisecondsSinceEpoch;
    final panic = usb.panicActive;
    final sdActive = usb.selfDestructAtTs > now;
    final usbOpen = usb.permitted && usb.expiresAtTs > now;

    final statusColor = panic || sdActive ? p.danger : (appState.guardConfig.enabled ? p.primary : p.goldText);
    final statusTitle = panic
        ? 'Активна тревога'
        : sdActive
            ? 'Таймер очистки запущен'
            : 'Телефон под защитой';
    final statusDesc = panic
        ? 'GPS включён, приложения закрыты. Откройте «Защита → Тревога».'
        : sdActive
            ? 'Откройте «Часовой», чтобы отменить по PIN владельца.'
            : 'Скрытых: ${appState.guardConfig.hiddenApps.length} · Под паролем: ${appState.guardConfig.protectedApps.length} · Сеть закрыта: ${appState.totalBlockedCount}';

    return TonalCard(
      color: p.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PillBadge(
                panic ? 'ТРЕВОГА' : (appState.power.hasRoot ? 'ЩИТ ГОТОВ' : 'НУЖЕН ROOT'),
                bg: panic ? p.danger : (appState.power.hasRoot ? p.primary : p.gold),
                fg: panic ? p.bg : (appState.power.hasRoot ? p.onPrimary : p.onGold),
              ),
              const Spacer(),
              Text(
                '${appState.power.batteryPct}%${appState.power.isCharging ? ' ⚡' : ''}',
                style: TextStyle(color: p.sub, fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _subTab == 1
                  ? formatDataSize(appState.totalMobileBytes + appState.totalWifiBytes)
                  : _subTab == 2
                      ? formatDuration(appState.liveContinuousActiveMs, clockMode: true)
                      : formatDuration(appState.totalScreenMs),
              style: SText.hero(p.ink),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            _subTab == 1
                ? 'Всего трафика за выбранный период'
                : _subTab == 2
                    ? 'Время работы устройства с учётом перезагрузок'
                    : statusTitle,
            style: TextStyle(color: statusColor, fontSize: 13, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(statusDesc, style: SText.caption(p.sub)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => widget.onSwitchTab(1),
                child: PillBadge(
                  usbOpen ? 'ПК открыт' : 'USB закрыт',
                  bg: p.tint,
                  fg: usbOpen ? p.goldText : p.ink,
                  icon: Icons.usb_rounded,
                ),
              ),
              InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => widget.onSwitchTab(2),
                child: PillBadge(
                  appState.wipeEnabled ? 'Часовой вкл' : 'Часовой выкл',
                  bg: p.tint,
                  fg: appState.wipeEnabled ? p.goldText : p.sub,
                  icon: Icons.hourglass_bottom_rounded,
                ),
              ),
              InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => showDiagnosticsSheet(context),
                child: PillBadge(
                  'Права ${appState.diagnostics.score}/${appState.diagnostics.maxScore}',
                  bg: p.tint,
                  fg: appState.diagnostics.score >= 5 ? p.primary : p.goldText,
                  icon: Icons.health_and_safety_rounded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildUsageHeader(SPalette p) {
    final ringColors = [p.primary, p.gold, p.info, p.danger, p.sub];
    final top = List<AppUsageItem>.from(appState.apps)
      ..removeWhere((a) => !appState.includeSystemApps && a.isSystem && a.usageMs < 60000)
      ..sort((a, b) => b.usageMs.compareTo(a.usageMs));
    final top5 = top.take(5).toList();
    final sel = (_selRing != null && _selRing! < top5.length) ? top5[_selRing!] : null;

    return [
      PillSegmented<String>(
        current: appState.period,
        useGold: true,
        items: const [('day', 'Сутки'), ('month', '30 дней'), ('year', 'Год')],
        onChanged: (v) => appState.setPeriod(v),
      ),
      const SizedBox(height: 12),
      TonalCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CalmHeader(
              title: 'Экранное время',
              subtitle: 'Нажмите на приложение справа, чтобы выделить его долю',
              helpExample: 'Здесь видно, в каких программах телефон провёл больше всего времени. Например, если YouTube занял 3 часа — вы можете нажать на него в списке ниже и поставить лимит 60 мин/день.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                CalmRingGauge(
                  segments: top5.isEmpty
                      ? [(1.0, p.tint)]
                      : [for (var i = 0; i < top5.length; i++) (top5[i].usageMs.toDouble(), ringColors[i])],
                  centerTitle: sel != null ? formatDuration(sel.usageMs) : formatDuration(appState.totalScreenMs),
                  centerSubtitle: sel != null ? sel.appName : 'ВСЕГО',
                  selectedIndex: _selRing,
                  onTapCenter: () => setState(() => _selRing = null),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: top5.isEmpty
                      ? Text('Данных пока нет — включите доступ к статистике.', style: SText.caption(p.sub))
                      : Column(
                          children: [
                            for (var i = 0; i < top5.length; i++)
                              InkWell(
                                borderRadius: BorderRadius.circular(10),
                                onTap: () => setState(() => _selRing = _selRing == i ? null : i),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(color: ringColors[i], shape: BoxShape.circle),
                                      ),
                                      const SizedBox(width: 7),
                                      Expanded(
                                        child: Text(
                                          top5[i].appName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: p.ink,
                                            fontSize: 12,
                                            fontWeight: _selRing == i ? FontWeight.w800 : FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        formatDuration(top5[i].usageMs),
                                        style: TextStyle(
                                          color: p.sub,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const [FontFeature.tabularFigures()],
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
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              style: TextStyle(color: p.ink, fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'Поиск приложения…',
                hintStyle: TextStyle(color: p.sub, fontSize: 13),
                prefixIcon: Icon(Icons.search_rounded, color: p.sub, size: 19),
                filled: true,
                fillColor: p.card,
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(99),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('Системные'),
            selected: appState.includeSystemApps,
            selectedColor: p.gold,
            backgroundColor: p.card,
            checkmarkColor: p.onGold,
            side: BorderSide.none,
            shape: const StadiumBorder(),
            labelStyle: TextStyle(
              color: appState.includeSystemApps ? p.onGold : p.sub,
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
            ),
            onSelected: appState.toggleSystemApps,
          ),
        ],
      ),
    ];
  }

  Widget _buildUsageSliver(SPalette p) {
    final list = appState.apps.where((a) {
      if (!appState.includeSystemApps && a.isSystem && a.usageMs < 60000) return false;
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return a.appName.toLowerCase().contains(q) || a.packageName.toLowerCase().contains(q);
    }).toList()
      ..sort((a, b) => b.usageMs.compareTo(a.usageMs));

    if (list.isEmpty) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverToBoxAdapter(
          child: EmptyStepsCard(
            title: 'Пока пусто',
            steps: const [
              'Нажмите кнопку ниже и откройте «Статистика экрана».',
              'Разрешите доступ для SentinelRoot.',
              'Вернитесь сюда — список и графики появятся сами.',
            ],
            buttonLabel: 'Открыть диагностику прав',
            onAction: () => showDiagnosticsSheet(context),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.builder(
        itemCount: list.length,
        itemBuilder: (_, i) => _appUsageTile(list[i], p),
      ),
    );
  }

  Widget _appUsageTile(AppUsageItem item, SPalette p) {
    final expanded = _expandedPkg == item.packageName;
    final maxMs = appState.totalScreenMs > 0 ? appState.totalScreenMs : 1;
    final ratio = (item.usageMs / maxMs).clamp(0.02, 1.0);

    return TonalCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: EdgeInsets.zero,
      radius: 20,
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => setState(() => _expandedPkg = expanded ? null : item.packageName),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                children: [
                  Row(
                    children: [
                      AppBadgeIcon(packageName: item.packageName, appName: item.appName, size: 40),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.appName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            Text(
                              '${formatDataSize(item.totalBytes)}${item.isFrozen ? ' · Скрыто' : ''}${item.isNetBlocked ? ' · Без сети' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: SText.caption(p.sub),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            formatDuration(item.usageMs),
                            style: TextStyle(
                              color: p.ink,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          if (item.dailyLimitMinutes > 0)
                            Text('Лимит ${item.dailyLimitMinutes}м', style: TextStyle(color: p.goldText, fontSize: 10.5, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 4,
                      color: item.isFrozen ? p.danger : p.primary,
                      backgroundColor: p.tint,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(13, 10, 13, 13),
              decoration: BoxDecoration(
                color: p.tint,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Лимит на день:', style: SText.caption(p.sub)),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final m in [0, 15, 30, 60, 120])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(m == 0 ? 'Нет' : '$m мин'),
                              selected: item.dailyLimitMinutes == m,
                              selectedColor: p.gold,
                              backgroundColor: p.card,
                              side: BorderSide.none,
                              shape: const StadiumBorder(),
                              labelStyle: TextStyle(
                                color: item.dailyLimitMinutes == m ? p.onGold : p.ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5,
                              ),
                              onSelected: (_) => appState.setDailyLimitForApp(item.packageName, m),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ActionChip(
                        avatar: Icon(item.isNetBlocked ? Icons.wifi_rounded : Icons.wifi_off_rounded, size: 15, color: item.isNetBlocked ? p.primary : p.danger),
                        label: Text(item.isNetBlocked ? 'Вкл. сеть' : 'Блок сети'),
                        backgroundColor: p.card,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        onPressed: () => appState.toggleFirewallForApp(item),
                      ),
                      ActionChip(
                        avatar: Icon(Icons.visibility_off_rounded, size: 15, color: p.goldText),
                        label: const Text('Скрыть'),
                        backgroundColor: p.card,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        onPressed: () async {
                          final ok = await appState.hideAppManually(item.packageName, item.appName);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(ok ? '${item.appName} скрыто в сейф' : 'Нужен Root для скрытия')),
                            );
                          }
                        },
                      ),
                      ActionChip(
                        avatar: Icon(Icons.cleaning_services_rounded, size: 15, color: p.info),
                        label: const Text('Стоп + Кэш'),
                        backgroundColor: p.card,
                        side: BorderSide.none,
                        shape: const StadiumBorder(),
                        onPressed: () async {
                          await appState.killAndCleanApp(item.packageName);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Кэш ${item.appName} очищен')),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildNetHeader(SPalette p) {
    final drainers = appState.apps.where((a) => a.isBackgroundDrainer).length;
    return [
      TonalCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CalmHeader(
              title: 'Расход и блокировка сети',
              subtitle: 'Видно, кто тратит Wi-Fi и мобильный интернет в фоне',
              helpExample: 'Если приложение не открывали, а оно скачало мегабайты — оно появится в фильтре «Фон». Нажмите на значок Wi-Fi, чтобы полностью закрыть ему интернет.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TonalCard(
                    color: p.tint,
                    padding: const EdgeInsets.all(12),
                    radius: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('МОБИЛЬНАЯ', style: SText.label(p.sub)),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(formatDataSize(appState.totalMobileBytes), style: SText.metric(p.danger)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TonalCard(
                    color: p.tint,
                    padding: const EdgeInsets.all(12),
                    radius: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('WI-FI', style: SText.label(p.sub)),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(formatDataSize(appState.totalWifiBytes), style: SText.metric(p.primary)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            PillSegmented<String>(
              current: _netFilter,
              items: [
                ('all', 'Все'),
                ('bg', 'Фон ($drainers)'),
                ('blocked', 'Блок (${appState.totalBlockedCount})'),
              ],
              onChanged: (v) => setState(() => _netFilter = v),
            ),
          ],
        ),
      ),
    ];
  }

  Widget _buildNetSliver(SPalette p) {
    final items = appState.apps.where((a) {
      if (_netFilter == 'bg') return a.isBackgroundDrainer;
      if (_netFilter == 'blocked') return a.isNetBlocked;
      if (!appState.includeSystemApps && a.isSystem && a.totalBytes < 50 * 1024 && !a.isNetBlocked) return false;
      return true;
    }).toList()
      ..sort((a, b) => b.totalBytes.compareTo(a.totalBytes));

    if (items.isEmpty) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverToBoxAdapter(
          child: TonalCard(
            child: Text('В этом фильтре сейчас нет приложений.', style: SText.body(p.sub)),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.builder(
        itemCount: items.length,
        itemBuilder: (_, i) {
          final a = items[i];
          return TonalCard(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                AppBadgeIcon(packageName: a.packageName, appName: a.appName, size: 38),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                      const SizedBox(height: 5),
                      TrafficSplitBar(mobileBytes: a.mobileBytes, wifiBytes: a.wifiBytes),
                      const SizedBox(height: 4),
                      Text(
                        'Моб ${formatDataSize(a.mobileBytes)} · Wi-Fi ${formatDataSize(a.wifiBytes)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SText.caption(p.sub),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  onPressed: () => appState.toggleFirewallForApp(a),
                  icon: Icon(
                    a.isNetBlocked ? Icons.wifi_off_rounded : Icons.wifi_rounded,
                    color: a.isNetBlocked ? p.danger : p.primary,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildSystemTab(SPalette p) {
    final pwr = appState.power;
    return [
      TonalCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CalmHeader(
              title: 'Оперативная память (ОЗУ)',
              subtitle: 'Сбрасывает кэши и буферы памяти безопасно через Root',
              helpExample: 'Если телефон начал задумываться — нажмите кнопку очистки. Ваши фото, переписки и аккаунты не трогаются.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${pwr.ramUsagePct}%',
                    style: SText.hero(pwr.ramUsagePct > 85 ? p.danger : p.primary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Занято ${pwr.ramUsedMb} из ${pwr.ramTotalMb} МБ',
                        style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (pwr.ramUsagePct / 100.0).clamp(0.03, 1.0),
                          minHeight: 7,
                          color: pwr.ramUsagePct > 85 ? p.danger : p.primary,
                          backgroundColor: p.tint,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            PillButton(
              label: 'Очистить кэш и буферы ОЗУ',
              icon: Icons.cleaning_services_rounded,
              bg: p.primary,
              fg: p.onPrimary,
              onPressed: () async {
                final msg = await appState.boostRamAndPurgeCaches();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                }
              },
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
              title: 'История выключений',
              subtitle: 'Когда телефон отключался или полностью разряжался',
            ),
            const SizedBox(height: 10),
            if (pwr.history.isEmpty)
              Text('Перезагрузок пока не зафиксировано.', style: SText.body(p.sub))
            else
              for (final ev in pwr.history.take(12))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Выключен: ${formatDuration(ev.offDurationMs)}',
                              style: TextStyle(color: p.ink, fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                            Text(
                              '${formatTimeShort(ev.offFromTs)} → ${formatTimeShort(ev.onAtTs)}',
                              style: SText.caption(p.sub),
                            ),
                          ],
                        ),
                      ),
                      if (ev.batteryAtOff >= 0)
                        PillBadge('${ev.batteryAtOff}%', bg: p.tint, fg: p.goldText),
                    ],
                  ),
                ),
          ],
        ),
      ),
    ];
  }
}
