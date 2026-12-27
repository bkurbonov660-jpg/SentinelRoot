import 'package:flutter/material.dart';
import 'app_state.dart';
import 'models.dart';
import 'theme.dart';
import 'ui_kit.dart';

class TrafficPage extends StatefulWidget {
  const TrafficPage({super.key});

  @override
  State<TrafficPage> createState() => _TrafficPageState();
}

class _TrafficPageState extends State<TrafficPage> {
  String _filter = 'all'; // 'all' | 'bg' | 'blocked' | 'live'

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final totalBytes = appState.totalMobileBytes + appState.totalWifiBytes;
        final drainers = appState.apps.where((a) => a.isBackgroundDrainer).toList()
          ..sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
        final liveSpeed = appState.currentSpeed;

        final items = List<AppUsageItem>.from(appState.apps).where((a) {
          if (_filter == 'bg') return a.isBackgroundDrainer;
          if (_filter == 'blocked') return a.isNetBlocked;
          if (_filter == 'live') {
            return (liveSpeed.uidRxBps[a.uid] ?? 0) > 0 ||
                (liveSpeed.uidTxBps[a.uid] ?? 0) > 0;
          }
          if (!appState.includeSystemApps && a.isSystem && a.totalBytes < 50 * 1024 && !a.isNetBlocked) {
            return false;
          }
          return true;
        }).toList()
          ..sort((a, b) => b.totalBytes.compareTo(a.totalBytes));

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

                    // Баланс трафика
                    GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SectionHeader(
                            icon: Icons.radar_rounded,
                            title: 'Трафик и файрвол',
                            subtitle: 'Показывает, кто тратит мобильный и Wi-Fi интернет',
                            color: SColor.emerald,
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              AstralRingGauge(
                                segments: [
                                  (appState.totalMobileBytes.toDouble(), SColor.crimson),
                                  (appState.totalWifiBytes.toDouble(), SColor.emerald),
                                ],
                                centerTitle: formatDataSize(totalBytes),
                                centerSubtitle: 'ВСЕГО СЕТИ',
                                size: 132,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    AstralBadge(
                                      'Мобильная: ${formatDataSize(appState.totalMobileBytes)}',
                                      SColor.crimson,
                                      icon: Icons.cell_tower_rounded,
                                    ),
                                    const SizedBox(height: 7),
                                    AstralBadge(
                                      'Wi-Fi: ${formatDataSize(appState.totalWifiBytes)}',
                                      SColor.emerald,
                                      icon: Icons.wifi_rounded,
                                    ),
                                    const SizedBox(height: 7),
                                    AstralBadge(
                                      'Заблокировано: ${appState.totalBlockedCount}',
                                      SColor.amber,
                                      icon: Icons.shield_rounded,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Канал для верхнего индикатора скорости:',
                            style: TextStyle(color: SColor.sub, fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          AstralSegmentedBar<String>(
                            current: appState.speedIfaceMode,
                            activeColor: SColor.emerald,
                            items: const [
                              ('auto', 'Авто'),
                              ('wifi', 'Wi-Fi'),
                              ('mobile', 'Мобильный'),
                            ],
                            onChanged: appState.setSpeedIfaceMode,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Радар скрытого трафика
                    GlassCard(
                      accentBorder: drainers.isNotEmpty ? SColor.amber.withValues(alpha: 0.6) : null,
                      padding: const EdgeInsets.all(14),
                      onTap: appState.toggleBackgroundRadar,
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: SColor.amber.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: const Icon(Icons.visibility_off_rounded, color: SColor.amber, size: 19),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Скрытая фоновая активность (${drainers.length})',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: SColor.ink),
                                ),
                                const Text(
                                  'Качают интернет почти без открытия экрана',
                                  style: TextStyle(color: SColor.sub, fontSize: 11.2),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            appState.showBackgroundRadar
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            color: SColor.sub,
                          ),
                        ],
                      ),
                    ),
                    if (appState.showBackgroundRadar && drainers.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      for (final d in drainers.take(8))
                        GlassCard(
                          margin: const EdgeInsets.only(bottom: 7),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          radius: 14,
                          accentBorder: SColor.amber.withValues(alpha: 0.35),
                          child: Row(
                            children: [
                              AppIconBadge(packageName: d.packageName, appName: d.appName, size: 34),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d.appName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: SColor.ink),
                                    ),
                                    Text(
                                      'Фон: ${formatDataSize(d.totalBytes)}',
                                      style: const TextStyle(color: SColor.amber, fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => appState.toggleFirewallForApp(d),
                                tooltip: d.isNetBlocked ? 'Разрешить интернет' : 'Заблокировать интернет',
                                icon: Icon(
                                  d.isNetBlocked ? Icons.wifi_off_rounded : Icons.wifi_rounded,
                                  color: d.isNetBlocked ? SColor.crimson : SColor.cyan,
                                  size: 20,
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => appState.killAndCleanApp(d.packageName),
                                tooltip: 'Остановить и очистить кэш',
                                icon: const Icon(Icons.stop_circle_outlined, color: SColor.crimson, size: 20),
                              ),
                            ],
                          ),
                        ),
                    ],
                    const SizedBox(height: 12),

                    // Фильтры списка
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _filterChip('all', 'Все (${items.length})'),
                          const SizedBox(width: 6),
                          _filterChip('bg', 'Скрытый фон (${drainers.length})'),
                          const SizedBox(width: 6),
                          _filterChip('blocked', 'Заблокированы (${appState.totalBlockedCount})'),
                          const SizedBox(width: 6),
                          _filterChip('live', 'Активны сейчас'),
                        ],
                      ),
                    ),
                  ]),
                ),
              ),
              if (items.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Center(
                      child: Text('В этом фильтре пока пусто', style: SText.body),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 108),
                  sliver: SliverList.builder(
                    itemCount: items.length,
                    itemBuilder: (_, i) => _buildNetCard(items[i]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _filterChip(String id, String label) {
    final active = _filter == id;
    return ChoiceChip(
      label: Text(label),
      selected: active,
      selectedColor: SColor.emerald,
      backgroundColor: SColor.panel,
      side: BorderSide(color: active ? SColor.emerald : SColor.border),
      labelStyle: TextStyle(
        color: active ? SColor.bg : SColor.ink,
        fontWeight: FontWeight.w700,
        fontSize: 11.5,
      ),
      onSelected: (_) => setState(() => _filter = id),
    );
  }

  Widget _buildNetCard(AppUsageItem a) {
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      radius: 16,
      accentBorder: a.isNetBlocked ? SColor.crimson.withValues(alpha: 0.65) : null,
      child: Row(
        children: [
          AppIconBadge(packageName: a.packageName, appName: a.appName, size: 38),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        a.appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: SColor.ink),
                      ),
                    ),
                    ValueListenableBuilder(
                      valueListenable: appState.speedNotifier,
                      builder: (_, spd, __) {
                        final rx = spd.uidRxBps[a.uid] ?? 0;
                        final tx = spd.uidTxBps[a.uid] ?? 0;
                        if (rx <= 0 && tx <= 0) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            '↓${formatSpeedCompact(rx)}${tx > 0 ? ' ↑${formatSpeedCompact(tx)}' : ''}',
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
                const SizedBox(height: 5),
                DualSplitBar(mobileBytes: a.mobileBytes, wifiBytes: a.wifiBytes),
                const SizedBox(height: 4),
                Text(
                  'Моб: ${formatDataSize(a.mobileBytes)} · Wi-Fi: ${formatDataSize(a.wifiBytes)}',
                  style: const TextStyle(color: SColor.sub, fontSize: 10.8),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatDataSize(a.totalBytes),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  color: SColor.ink,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 32),
                onPressed: () => appState.toggleFirewallForApp(a),
                icon: Icon(
                  a.isNetBlocked ? Icons.wifi_off_rounded : Icons.wifi_rounded,
                  color: a.isNetBlocked ? SColor.crimson : SColor.cyan,
                  size: 20,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
