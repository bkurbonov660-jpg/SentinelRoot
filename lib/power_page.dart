import 'package:flutter/material.dart';
import 'app_state.dart';
import 'theme.dart';
import 'ui_kit.dart';

class PowerPage extends StatelessWidget {
  const PowerPage({super.key});

  Widget _kvRow(String label, String val, {Color color = SColor.ink}) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: SColor.sub, fontSize: 12.2)),
          ),
          Text(
            val,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 12.2,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final p = appState.power;
        final d = appState.diagnostics;
        final lastOff = p.history.isNotEmpty ? p.history.first : null;

        return RefreshIndicator(
          color: SColor.cyan,
          backgroundColor: SColor.panel,
          onRefresh: () => appState.refreshData(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 108),
            children: [
              // 1. Герой-блок непрерывной работы
              GlassCard(
                accentBorder: SColor.cyan.withValues(alpha: 0.45),
                glow: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SectionHeader(
                      icon: Icons.bolt_rounded,
                      title: 'Время работы телефона',
                      subtitle: 'Накапливается даже после перезагрузок и разрядки',
                      color: SColor.cyan,
                      trailing: AstralBadge(
                        '${p.isCharging ? '⚡ ' : ''}${p.batteryPct}%',
                        p.isCharging ? SColor.emerald : SColor.cyan,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ValueListenableBuilder<int>(
                      valueListenable: appState.clockTickNotifier,
                      builder: (_, __, ___) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              formatDuration(appState.liveContinuousActiveMs, clockMode: true),
                              style: SText.display.copyWith(fontSize: 34, color: SColor.cyan),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Текущая сессия: ${formatDuration(appState.liveCurrentUptimeMs, clockMode: true)}',
                            style: const TextStyle(
                              color: SColor.ink,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _kvRow('Включён с', formatTimestamp(p.bootTimeTs), color: SColor.emerald),
                    _kvRow('До последней перезагрузки', formatDuration(p.accumulatedActiveMs)),
                    _kvRow('Всего был выключен', formatDuration(p.accumulatedOffMs), color: SColor.amber),
                    if (lastOff != null) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(color: SColor.border, height: 1),
                      ),
                      _kvRow('Последнее отключение', formatTimestamp(lastOff.offFromTs), color: SColor.crimson),
                      _kvRow('Включился снова', formatTimestamp(lastOff.onAtTs), color: SColor.emerald),
                      _kvRow('Простой', formatDuration(lastOff.offDurationMs), color: SColor.amber),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 2. Полукруговой индикатор ОЗУ + честная очистка
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeader(
                      icon: Icons.memory_rounded,
                      title: 'Оперативная память (ОЗУ)',
                      subtitle: 'Сбрасывает кэш приложений и буферы памяти через Root',
                      color: SColor.emerald,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        RamArcGauge(
                          usedPct: p.ramUsagePct,
                          usedText: '${p.ramUsedMb} МБ',
                          totalText: '${p.ramTotalMb} МБ',
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.ramUsagePct > 85
                                    ? 'Высокая нагрузка'
                                    : (p.ramUsagePct > 65 ? 'Средняя нагрузка' : 'Память в норме'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                  color: SColor.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Свободно примерно ${(p.ramTotalMb - p.ramUsedMb).clamp(0, p.ramTotalMb)} МБ. Очистка кэша безопасна и не удаляет ваши файлы.',
                                style: const TextStyle(color: SColor.sub, fontSize: 11.5, height: 1.35),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () async {
                          final msg = await appState.boostRamAndPurgeCaches();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                          }
                        },
                        icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                        label: const Text(
                          'Очистить кэши и буферы ОЗУ',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.8),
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
                ),
              ),
              const SizedBox(height: 12),

              // 3. Карточка диагностики прав (новая идея!)
              GlassCard(
                onTap: () => showDiagnosticsSheet(context),
                accentBorder: SColor.violet.withValues(alpha: 0.45),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: SColor.violet.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.health_and_safety_rounded, color: SColor.violet, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Диагностика и системные права (${d.score}/${d.maxScore})',
                            style: const TextStyle(color: SColor.ink, fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                          Text(
                            '${d.deviceModel} · Android API ${d.androidSdk > 0 ? d.androidSdk : '—'}',
                            style: const TextStyle(color: SColor.sub, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: SColor.sub),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // 4. История выключений
              GlassCard(
                padding: const EdgeInsets.all(14),
                onTap: appState.togglePowerHistory,
                child: Row(
                  children: [
                    const Icon(Icons.history_rounded, color: SColor.cyan, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Журнал выключений и разрядок (${p.history.length})',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: SColor.ink),
                      ),
                    ),
                    Icon(
                      appState.showPowerHistory ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      color: SColor.sub,
                    ),
                  ],
                ),
              ),
              if (appState.showPowerHistory) ...[
                const SizedBox(height: 8),
                if (p.history.isEmpty)
                  const GlassCard(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Сторожевой процесс отмечает контрольную точку раз в минуту. После первой перезагрузки или разрядки здесь появится точный интервал простоя.',
                      style: SText.body,
                    ),
                  )
                else
                  for (final ev in p.history)
                    GlassCard(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(13),
                      radius: 15,
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: SColor.crimson,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Выключен: ${formatDuration(ev.offDurationMs)}',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: SColor.ink),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${formatTimeShort(ev.offFromTs)} → ${formatTimeShort(ev.onAtTs)}',
                                  style: const TextStyle(color: SColor.sub, fontSize: 11.5),
                                ),
                              ],
                            ),
                          ),
                          if (ev.batteryAtOff >= 0)
                            AstralBadge('${ev.batteryAtOff}%', SColor.amber),
                        ],
                      ),
                    ),
              ],
            ],
          ),
        );
      },
    );
  }
}
