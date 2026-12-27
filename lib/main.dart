import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'autowipe_page.dart';
import 'decoy_calculator_page.dart';
import 'decoy_calendar_page.dart';
import 'overview_page.dart';
import 'pc_access_page.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'ui_kit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // МГНОВЕННЫЙ ЗАПУСК: читаем только локальные настройки (~15 мс), НИКАКОГО ожидания Root до первого кадра!
  await appState.initFast();
  runApp(const SentinelRootApp());
}

class SentinelRootApp extends StatelessWidget {
  const SentinelRootApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final palette = appState.isDarkTheme ? SPalette.dark : SPalette.light;
        SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: palette.isDark ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: palette.bg,
          systemNavigationBarIconBrightness: palette.isDark ? Brightness.light : Brightness.dark,
        ));

        final base = palette.isDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
        final Widget homeScreen = switch (appState.disguiseMode) {
          'calendar' => const DecoyCalendarPage(),
          'calculator' => const DecoyCalculatorPage(),
          _ => const CalmCommandShell(),
        };

        return SPaletteScope(
          palette: palette,
          child: MaterialApp(
            title: 'SentinelRoot',
            debugShowCheckedModeBanner: false,
            theme: base.copyWith(
              scaffoldBackgroundColor: palette.bg,
              colorScheme: ColorScheme(
                brightness: palette.isDark ? Brightness.dark : Brightness.light,
                primary: palette.primary,
                onPrimary: palette.onPrimary,
                secondary: palette.gold,
                onSecondary: palette.onGold,
                error: palette.danger,
                onError: palette.bg,
                surface: palette.card,
                onSurface: palette.ink,
              ),
              snackBarTheme: SnackBarThemeData(
                backgroundColor: palette.isDark ? palette.tint : palette.dockBg,
                behavior: SnackBarBehavior.floating,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                contentTextStyle: TextStyle(
                  color: palette.isDark ? palette.ink : const Color(0xFFF5F3EE),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            home: homeScreen,
          ),
        );
      },
    );
  }
}

class CalmCommandShell extends StatefulWidget {
  const CalmCommandShell({super.key});

  @override
  State<CalmCommandShell> createState() => _CalmCommandShellState();
}

class _CalmCommandShellState extends State<CalmCommandShell> with WidgetsBindingObserver {
  int _tab = 0;

  static const _tabs = [
    (Icons.space_dashboard_rounded, 'Обзор'),
    (Icons.verified_user_rounded, 'Защита'),
    (Icons.hourglass_bottom_rounded, 'Часовой'),
    (Icons.tune_rounded, 'Ещё'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Запускаем фоновую загрузку телеметрии ПОСЛЕ отрисовки первого кадра
    WidgetsBinding.instance.addPostFrameCallback((_) {
      appState.startBackgroundSync();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      appState.setLifecycleActive(true);
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      appState.setLifecycleActive(false);
    }
  }

  void _openSpeedSheet() {
    showPinnedSheet<void>(
      context,
      title: 'Живая скорость сети',
      subtitle: 'Выберите, какой канал показывать в шапке',
      body: ListenableBuilder(
        listenable: appState,
        builder: (ctx, _) {
          final p = SPaletteScope.of(ctx);
          return ValueListenableBuilder(
            valueListenable: appState.speedNotifier,
            builder: (_, spd, __) => Column(
              children: [
                PillSegmented<String>(
                  current: appState.speedIfaceMode,
                  items: const [('auto', 'Авто'), ('wifi', 'Wi-Fi'), ('mobile', 'Моб')],
                  onChanged: appState.setSpeedIfaceMode,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TonalCard(
                        color: p.tint,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('СКАЧИВАНИЕ', style: SText.label(p.sub)),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(formatSpeed(spd.rxBps), style: SText.metric(p.primary)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TonalCard(
                        color: p.tint,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ОТПРАВКА', style: SText.label(p.sub)),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(formatSpeed(spd.txBps), style: SText.metric(p.info)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
      pinnedFooter: (ctx) => PillButton(
        label: 'Готово',
        onPressed: () => Navigator.of(ctx).pop(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = SPaletteScope.of(context);
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: p.bg,
      // Непрозрачная область снизу — контент при скролле НИКОГДА не уходит под док!
      extendBody: false,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopBar(p),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: [
                  OverviewPage(onSwitchTab: (i) => setState(() => _tab = i)),
                  const PcAccessPage(),
                  const AutoWipePage(),
                  const SettingsPage(),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        color: p.bg,
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomInset > 0 ? bottomInset + 6 : 12),
        child: Container(
          height: 58,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: p.dockBg,
            borderRadius: BorderRadius.circular(30),
          ),
          child: Row(
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _tab = i);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        curve: Curves.easeOut,
                        decoration: ShapeDecoration(
                          color: _tab == i ? p.dockActive : Colors.transparent,
                          shape: const StadiumBorder(),
                        ),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _tabs[i].$1,
                              size: 19,
                              color: _tab == i ? p.dockOnActive : p.dockInactive,
                            ),
                            if (_tab == i) ...[
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  _tabs[i].$2,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.dockOnActive,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(SPalette p) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: appState,
              builder: (_, __) {
                final d = appState.diagnostics;
                return InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => showDiagnosticsSheet(context),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: p.gold,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.shield_rounded, color: p.onGold, size: 19),
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Sentinel',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                height: 1.08,
                              ),
                            ),
                            Text(
                              '${d.hasRoot ? 'Root активен' : 'Проверка прав'} · ${d.score}/${d.maxScore}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: d.hasRoot ? p.primary : p.goldText,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 8),
          ValueListenableBuilder(
            valueListenable: appState.speedNotifier,
            builder: (_, spd, __) => CalmSpeedPill(
              rxBps: spd.rxBps,
              txBps: spd.txBps,
              rxHistory: appState.rxSpeedHistory,
              onTap: _openSpeedSheet,
            ),
          ),
        ],
      ),
    );
  }
}
