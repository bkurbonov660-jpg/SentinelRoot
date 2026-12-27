import 'package:flutter/material.dart';
import 'app_state.dart';
import 'models.dart';
import 'theme.dart';
import 'ui_kit.dart';

class UsagePage extends StatefulWidget {
  final ValueChanged<int> onSwitchTab;
  const UsagePage({required this.onSwitchTab, super.key});

  @override
  State<UsagePage> createState() => _UsagePageState();
}

class _UsagePageState extends State<UsagePage> {
  String _search = '';
  String _sortBy = 'time'; // 'time' | 'traffic' | 'name'
  String? _expandedPkg;
  int? _selectedRingIdx;

  static const List<Color> _ringColors = [
    SColor.cyan,
    SColor.emerald,
    SColor.violet,
    SColor.amber,
    SColor.crimson,
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final filtered = appState.apps.where((a) {
          if (!appState.includeSystemApps && a.isSystem && a.usageMs < 60000) {
            return false;
          }
          if (_search.trim().isEmpty) return true;
          final q = _search.trim().toLowerCase();
          return a.appName.toLowerCase().contains(q) ||
              a.packageName.toLowerCase().contains(q);
        }).toList();

        switch (_sortBy) {
          case 'traffic':
            filtered.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
            break;
          case 'name':
            filtered.sort((a, b) => a.appName.toLowerCase().compareTo(b.appName.toLowerCase()));
            break;
          default:
            filtered.sort((a, b) => b.usageMs.compareTo(a.usageMs));
        }

        final top5 = List<AppUsageItem>.from(appState.apps)
          ..removeWhere((a) => !appState.includeSystemApps && a.isSystem && a.usageMs < 60000)
          ..sort((a, b) => b.usageMs.compareTo(a.usageMs));
        final topList = top5.take(5).toList();
        final ringSegments = <(double, Color)>[
          for (var i = 0; i < topList.length; i++)
            (topList[i].usageMs.toDouble(), _ringColors[i % _ringColors.length]),
        ];

        final activeSel = (_selectedRingIdx != null && _selectedRingIdx! < topList.length)
            ? topList[_selectedRingIdx!]
            : null;
        final centerTitle = activeSel != null
            ? formatDuration(activeSel.usageMs)
            : formatDuration(appState.totalScreenMs);
        final centerSub = activeSel != null
            ? activeSel.appName.toUpperCase()
            : 'ЭКРАННОЕ ВРЕМЯ';

        final d = appState.diagnostics;
        final needSetup = d.score < d.maxScore;

        return RefreshIndicator(
          color: SColor.cyan,
          backgroundColor: SColor.panel,
          onRefresh: () => appState.refreshData(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // 1. Понятный Hero-блок статуса («что это и что происходит»)
                    _buildHeroStatusCard(),
                    const SizedBox(height: 12),

                    // 2. Пошаговая карточка «Что сделать» (можно скрыть)
                    if (!appState.onboardingDismissed && needSetup) ...[
                      _buildQuickChecklistCard(d),
                      const SizedBox(height: 12),
                    ],

                    // 3. Переключатель периода
                    AstralSegmentedBar<String>(
                      current: appState.period,
                      items: const [
                        ('day', 'Сутки'),
                        ('month', '30 дней'),
                        ('year', 'Год'),
                      ],
                      onChanged: (p) => appState.setPeriod(p),
                    ),
                    const SizedBox(height: 12),

                    // 4. Интерактивная диаграмма активности
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(
                            icon: Icons.donut_large_rounded,
                            title: 'Время экрана по приложениям',
                            subtitle: 'Нажмите на строку справа, чтобы выделить приложение',
                            color: SColor.cyan,
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              AstralRingGauge(
                                segments: ringSegments.isEmpty
                                    ? [(1.0, SColor.border)]
                                    : ringSegments,
                                centerTitle: centerTitle,
                                centerSubtitle: centerSub,
                                size: 136,
                                selectedIndex: _selectedRingIdx,
                                onTapCenter: () => setState(() => _selectedRingIdx = null),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: topList.isEmpty
                                    ? const Text(
                                        'Пока нет данных за этот период. Проверьте разрешение статистики.',
                                        style: SText.body,
                                      )
                                    : Column(
                                        children: [
                                          for (var i = 0; i < topList.length; i++)
                                            InkWell(
                                              borderRadius: BorderRadius.circular(10),
                                              onTap: () => setState(() {
                                                _selectedRingIdx =
                                                    _selectedRingIdx == i ? null : i;
                                              }),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: _selectedRingIdx == i
                                                      ? _ringColors[i % _ringColors.length]
                                                          .withValues(alpha: 0.14)
                                                      : Colors.transparent,
                                                  borderRadius: BorderRadius.circular(10),
                                                ),
                                                child: Row(
                                                  children: [
                                                    Container(
                                                      width: 9,
                                                      height: 9,
                                                      decoration: BoxDecoration(
                                                        color: _ringColors[i % _ringColors.length],
                                                        shape: BoxShape.circle,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        topList[i].appName,
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight: FontWeight.w600,
                                                          color: SColor.ink,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Text(
                                                      formatDuration(topList[i].usageMs),
                                                      style: const TextStyle(
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.w700,
                                                        color: SColor.sub,
                                                        fontFeatures: [FontFeature.tabularFigures()],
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

                    // 5. Поиск + сортировка + системные
                    TextField(
                      onChanged: (v) => setState(() => _search = v),
                      style: const TextStyle(color: SColor.ink, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: 'Найти приложение по названию или пакету…',
                        hintStyle: const TextStyle(color: SColor.dim, fontSize: 12.5),
                        prefixIcon: const Icon(Icons.search_rounded, color: SColor.sub, size: 19),
                        filled: true,
                        fillColor: SColor.panel,
                        contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 14),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: SColor.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: SColor.cyan),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _sortChip('time', 'По времени', Icons.schedule_rounded),
                          const SizedBox(width: 6),
                          _sortChip('traffic', 'По трафику', Icons.swap_vert_rounded),
                          const SizedBox(width: 6),
                          _sortChip('name', 'По имени', Icons.sort_by_alpha_rounded),
                          const SizedBox(width: 8),
                          FilterChip(
                            label: const Text('Системные'),
                            selected: appState.includeSystemApps,
                            selectedColor: SColor.violet.withValues(alpha: 0.24),
                            checkmarkColor: SColor.violet,
                            backgroundColor: SColor.panel,
                            side: const BorderSide(color: SColor.border),
                            labelStyle: TextStyle(
                              color: appState.includeSystemApps ? SColor.violet : SColor.sub,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                            onSelected: (v) => appState.toggleSystemApps(v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Нажмите на карточку приложения, чтобы задать лимит, заморозить или закрыть интернет.',
                      style: const TextStyle(color: SColor.dim, fontSize: 11.2),
                    ),
                  ]),
                ),
              ),

              // 6. Виртуализированный список (0 лагов даже при 300+ приложениях)
              if (filtered.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(
                      child: Text('Ничего не найдено', style: SText.body),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 108),
                  sliver: SliverList.builder(
                    itemCount: filtered.length,
                    itemBuilder: (_, i) => _buildAppRow(filtered[i]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeroStatusCard() {
    final usb = appState.usbStatus;
    final now = DateTime.now().millisecondsSinceEpoch;
    final usbOpen = usb.permitted && usb.expiresAtTs > now;
    final panic = usb.panicActive;
    final sdActive = usb.selfDestructAtTs > now;

    final Color accent = panic || sdActive
        ? SColor.crimson
        : (appState.wipeEnabled ? SColor.violet : SColor.emerald);

    final String headline = panic
        ? 'Активна тревога Panic Lockdown'
        : sdActive
            ? 'Запущен таймер самоуничтожения!'
            : 'Устройство под контролем Sentinel';

    final String subtitle = panic
        ? 'Перейдите в раздел «Защита», чтобы остановить сирену по PIN владельца.'
        : sdActive
            ? 'Перейдите в «Часовой», чтобы отменить очистку по PIN владельца.'
            : 'Контроль экранного времени, трафика, USB и автоочистки в одном центре.';

    return GlassCard(
      accentBorder: accent.withValues(alpha: 0.65),
      glow: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.16),
                  border: Border.all(color: accent.withValues(alpha: 0.5)),
                ),
                child: Icon(
                  panic || sdActive ? Icons.warning_rounded : Icons.verified_user_rounded,
                  color: accent,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(headline, style: SText.title),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(color: SColor.sub, fontSize: 11.8, height: 1.3)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _miniStat(
                Icons.usb_off_rounded,
                usbOpen ? 'ПК открыт' : 'USB закрыт',
                usbOpen ? SColor.amber : SColor.emerald,
                () => widget.onSwitchTab(4),
              ),
              _miniStat(
                Icons.hourglass_bottom_rounded,
                appState.wipeEnabled ? 'Часовой вкл.' : 'Часовой выкл.',
                appState.wipeEnabled ? SColor.violet : SColor.sub,
                () => widget.onSwitchTab(3),
              ),
              _miniStat(
                Icons.shield_rounded,
                'Firewall: ${appState.totalBlockedCount}',
                appState.totalBlockedCount > 0 ? SColor.crimson : SColor.cyan,
                () => widget.onSwitchTab(1),
              ),
              _miniStat(
                Icons.health_and_safety_rounded,
                'Права ${appState.diagnostics.score}/${appState.diagnostics.maxScore}',
                appState.diagnostics.score >= 5 ? SColor.emerald : SColor.amber,
                () => showDiagnosticsSheet(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _miniStat(IconData icon, String label, Color col, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: col.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: col.withValues(alpha: 0.36)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13.5, color: col),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: col,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickChecklistCard(DiagnosticsSnapshot d) {
    return GlassCard(
      padding: const EdgeInsets.all(14),
      accentBorder: SColor.amber.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_fix_high_rounded, color: SColor.amber, size: 18),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Быстрая настройка (рекомендуем)',
                  style: TextStyle(color: SColor.ink, fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              TextButton(
                onPressed: appState.dismissOnboarding,
                child: const Text('Скрыть', style: TextStyle(color: SColor.sub, fontSize: 11.5)),
              ),
            ],
          ),
          const Text(
            'Чтобы все графики, таймеры и уведомления работали без сбоев, включите недостающие права:',
            style: TextStyle(color: SColor.sub, fontSize: 11.5, height: 1.3),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    await appState.grantRootPermissions();
                  },
                  icon: const Icon(Icons.bolt_rounded, size: 16),
                  label: const Text('Выдать через Root', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  style: FilledButton.styleFrom(
                    backgroundColor: SColor.cyan,
                    foregroundColor: SColor.bg,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => showDiagnosticsSheet(context),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: SColor.borderBright),
                  foregroundColor: SColor.ink,
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: Text(
                  '${d.score}/${d.maxScore}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sortChip(String id, String label, IconData icon) {
    final selected = _sortBy == id;
    return ChoiceChip(
      avatar: Icon(icon, size: 14, color: selected ? SColor.bg : SColor.sub),
      label: Text(label),
      selected: selected,
      selectedColor: SColor.cyan,
      backgroundColor: SColor.panel,
      side: BorderSide(color: selected ? SColor.cyan : SColor.border),
      labelStyle: TextStyle(
        color: selected ? SColor.bg : SColor.ink,
        fontWeight: FontWeight.w700,
        fontSize: 11.5,
      ),
      onSelected: (_) => setState(() => _sortBy = id),
    );
  }

  Widget _buildAppRow(AppUsageItem item) {
    final maxMs = appState.totalScreenMs > 0 ? appState.totalScreenMs : 1;
    final ratio = (item.usageMs / maxMs).clamp(0.02, 1.0);
    final expanded = _expandedPkg == item.packageName;
    final hrs = (item.usageMs / 3600000).toStringAsFixed(1);

    return GlassCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.zero,
      radius: 17,
      accentBorder: item.isFrozen
          ? SColor.crimson.withValues(alpha: 0.7)
          : (item.isNetBlocked ? SColor.amber.withValues(alpha: 0.65) : null),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: () => setState(() => _expandedPkg = expanded ? null : item.packageName),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AppIconBadge(
                        packageName: item.packageName,
                        appName: item.appName,
                        size: 42,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    item.appName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: SColor.ink,
                                    ),
                                  ),
                                ),
                                ValueListenableBuilder(
                                  valueListenable: appState.speedNotifier,
                                  builder: (_, spd, __) {
                                    final rx = spd.uidRxBps[item.uid] ?? 0;
                                    if (rx <= 0) return const SizedBox.shrink();
                                    return Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: Text(
                                        '↓${formatSpeedCompact(rx)}',
                                        style: const TextStyle(
                                          color: SColor.emerald,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.packageName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: SColor.dim, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            formatDuration(item.usageMs),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: SColor.cyan,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          Text(
                            '$hrs ч · ${formatDataSize(item.totalBytes)}',
                            style: const TextStyle(color: SColor.sub, fontSize: 10.5),
                          ),
                        ],
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: SColor.dim,
                        size: 20,
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 4.5,
                      color: item.isFrozen ? SColor.crimson : SColor.cyan,
                      backgroundColor: SColor.cardHigh,
                    ),
                  ),
                  if (item.dailyLimitMinutes > 0 || item.isNetBlocked || item.isFrozen) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (item.dailyLimitMinutes > 0)
                          AstralBadge(
                            'Лимит ${item.dailyLimitMinutes} мин/д',
                            SColor.amber,
                            icon: Icons.timer_rounded,
                          ),
                        if (item.isNetBlocked)
                          const AstralBadge(
                            'Интернет закрыт',
                            SColor.crimson,
                            icon: Icons.wifi_off_rounded,
                          ),
                        if (item.isFrozen)
                          const AstralBadge(
                            'Заморожено',
                            SColor.crimson,
                            icon: Icons.ac_unit_rounded,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (expanded)
            Container(
              padding: const EdgeInsets.fromLTRB(13, 10, 13, 13),
              decoration: BoxDecoration(
                color: SColor.bg.withValues(alpha: 0.48),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(17)),
                border: const Border(top: BorderSide(color: SColor.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Дневной лимит (по достижении приложение заморозится):',
                    style: TextStyle(color: SColor.sub, fontSize: 11.2, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final m in [0, 15, 30, 60, 120])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(m == 0 ? 'Без лимита' : '$m мин'),
                              selected: item.dailyLimitMinutes == m,
                              selectedColor: SColor.cyan,
                              backgroundColor: SColor.card,
                              labelStyle: TextStyle(
                                color: item.dailyLimitMinutes == m ? SColor.bg : SColor.ink,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                              onSelected: (_) =>
                                  appState.setDailyLimitForApp(item.packageName, m),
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
                      OutlinedButton.icon(
                        onPressed: () => appState.toggleFirewallForApp(item),
                        icon: Icon(
                          item.isNetBlocked ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                          size: 16,
                          color: item.isNetBlocked ? SColor.emerald : SColor.amber,
                        ),
                        label: Text(
                          item.isNetBlocked ? 'Открыть сеть' : 'Блок сети',
                          style: const TextStyle(color: SColor.ink, fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(side: const BorderSide(color: SColor.borderBright)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            appState.toggleFreezeForApp(item.packageName, !item.isFrozen),
                        icon: Icon(
                          item.isFrozen ? Icons.play_arrow_rounded : Icons.ac_unit_rounded,
                          size: 16,
                          color: item.isFrozen ? SColor.emerald : SColor.crimson,
                        ),
                        label: Text(
                          item.isFrozen ? 'Разморозить' : 'Заморозить',
                          style: const TextStyle(color: SColor.ink, fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(side: const BorderSide(color: SColor.borderBright)),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await appState.killAndCleanApp(item.packageName);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Кэш ${item.appName} очищен, процесс остановлен')),
                            );
                          }
                        },
                        icon: const Icon(Icons.cleaning_services_rounded, size: 16, color: SColor.cyan),
                        label: const Text('Стоп + Кэш', style: TextStyle(color: SColor.ink, fontSize: 12)),
                        style: OutlinedButton.styleFrom(side: const BorderSide(color: SColor.borderBright)),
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
}
