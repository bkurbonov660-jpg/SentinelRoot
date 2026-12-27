import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_state.dart';
import 'autowipe_page.dart';
import 'decoy_calendar_page.dart';
import 'pc_access_page.dart';
import 'power_page.dart';
import 'theme.dart';
import 'traffic_page.dart';
import 'ui_kit.dart';
import 'usage_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: SColor.bg,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  await appState.init();
  runApp(const SentinelRootApp());
}

class SentinelRootApp extends StatelessWidget {
  const SentinelRootApp({super.key});

  @override
  Widget build(BuildContext context) {
    final base = ThemeData.dark(useMaterial3: true);
    return MaterialApp(
      title: 'SentinelRoot',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        scaffoldBackgroundColor: SColor.bg,
        textTheme: base.textTheme.apply(
          fontFamily: SText.fontFamily,
          bodyColor: SColor.ink,
          displayColor: SColor.ink,
        ),
        colorScheme: const ColorScheme.dark(
          primary: SColor.cyan,
          onPrimary: SColor.bg,
          secondary: SColor.violet,
          surface: SColor.panel,
          onSurface: SColor.ink,
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: SColor.cardHigh,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: SColor.borderBright),
          ),
          contentTextStyle: const TextStyle(color: SColor.ink, fontFamily: SText.fontFamily),
        ),
      ),
      home: appState.stealthCalendarMode
          ? const DecoyCalendarPage()
          : const AstralCommandShell(),
    );
  }
}

class AstralCommandShell extends StatefulWidget {
  const AstralCommandShell({super.key});

  @override
  State<AstralCommandShell> createState() => _AstralCommandShellState();
}

class _AstralCommandShellState extends State<AstralCommandShell>
    with WidgetsBindingObserver {
  int _tab = 0;

  static const _tabs = [
    (Icons.shield_moon_rounded, 'Обзор'),
    (Icons.radar_rounded, 'Сеть'),
    (Icons.memory_rounded, 'Система'),
    (Icons.hourglass_bottom_rounded, 'Часовой'),
    (Icons.usb_rounded, 'Защита'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      appState.setLifecycleActive(false);
    }
  }

  void _openSpeedSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: SColor.panel,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          border: Border(top: BorderSide(color: SColor.borderBright)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
        child: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: appState,
            builder: (_, __) => ValueListenableBuilder(
              valueListenable: appState.speedNotifier,
              builder: (_, spd, __) => Column(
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
                  const SizedBox(height: 16),
                  const SectionHeader(
                    icon: Icons.speed_rounded,
                    title: 'Живая скорость сети',
                    subtitle: 'Выберите, какой канал измерять в верхнем индикаторе',
                    color: SColor.emerald,
                  ),
                  const SizedBox(height: 14),
                  AstralSegmentedBar<String>(
                    current: appState.speedIfaceMode,
                    items: const [
                      ('auto', 'Авто'),
                      ('wifi', 'Wi-Fi'),
                      ('mobile', 'Мобильный'),
                    ],
                    onChanged: appState.setSpeedIfaceMode,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: GlassCard(
                          padding: const EdgeInsets.all(14),
                          accentBorder: SColor.emerald.withValues(alpha: 0.45),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('СКАЧИВАНИЕ', style: SText.section),
                              const SizedBox(height: 4),
                              Text(
                                formatSpeed(spd.rxBps),
                                style: SText.metric.copyWith(color: SColor.emerald),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GlassCard(
                          padding: const EdgeInsets.all(14),
                          accentBorder: SColor.cyan.withValues(alpha: 0.45),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('ОТПРАВКА', style: SText.section),
                              const SizedBox(height: 4),
                              Text(
                                formatSpeed(spd.txBps),
                                style: SText.metric.copyWith(color: SColor.cyan),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SColor.bg,
      body: AstralBackdrop(
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              Column(
                children: [
                  _buildHeader(),
                  Expanded(
                    child: IndexedStack(
                      index: _tab,
                      children: [
                        UsagePage(onSwitchTab: (i) => setState(() => _tab = i)),
                        const TrafficPage(),
                        const PowerPage(),
                        const AutoWipePage(),
                        const PcAccessPage(),
                      ],
                    ),
                  ),
                ],
              ),
              _buildFloatingDock(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        radius: 18,
        child: Column(
          children: [
            Row(
              children: [
                // Левый блок — бренд + диагностика при нажатии (не перестраивается каждую секунду)
                Expanded(
                  child: ListenableBuilder(
                    listenable: appState,
                    builder: (_, __) {
                      final hasRoot = appState.power.hasRoot;
                      final diagScore = appState.diagnostics.score;
                      final diagMax = appState.diagnostics.maxScore;
                      return Row(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => showDiagnosticsSheet(context),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(11),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [SColor.cyan, SColor.violet],
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.shield_rounded,
                                    color: SColor.bg,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'Sentinel',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: SColor.ink,
                                        letterSpacing: -0.2,
                                        height: 1.05,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 6,
                                          height: 6,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: hasRoot ? SColor.emerald : SColor.amber,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          '${hasRoot ? 'SU' : 'Ограничен'} · $diagScore/$diagMax',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: hasRoot ? SColor.emerald : SColor.amber,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                            tooltip: 'Как работает приложение',
                            onPressed: () => showAppGuideSheet(context),
                            icon: const Icon(
                              Icons.help_outline_rounded,
                              color: SColor.sub,
                              size: 19,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                // Правый блок — ТОЛЬКО скорость перерисовывается каждую секунду!
                ValueListenableBuilder(
                  valueListenable: appState.speedNotifier,
                  builder: (_, spd, __) => SpeedPill(
                    rxBps: spd.rxBps,
                    txBps: spd.txBps,
                    rxHistory: appState.rxSpeedHistory,
                    txHistory: appState.txSpeedHistory,
                    ifaceLabel: appState.speedIfaceMode,
                    onTap: _openSpeedSheet,
                  ),
                ),
              ],
            ),
            ListenableBuilder(
              listenable: appState,
              builder: (_, __) {
                final usb = appState.usbStatus;
                final now = DateTime.now().millisecondsSinceEpoch;
                final usbOpen = usb.permitted && usb.expiresAtTs > now;
                if (!usbOpen) return const SizedBox.shrink();
                return Container(
                  margin: const EdgeInsets.only(top: 7),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: SColor.emerald.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: SColor.emerald.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    '🔓 Доступ с ПК временно открыт до ${formatTimeShort(usb.expiresAtTs)}',
                    style: const TextStyle(
                      color: SColor.emerald,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFloatingDock() {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Positioned(
      left: 14,
      right: 14,
      bottom: bottomInset > 0 ? bottomInset + 6 : 12,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: SColor.panel.withValues(alpha: 0.86),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: SColor.borderBright.withValues(alpha: 0.65)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                for (var i = 0; i < _tabs.length; i++)
                  Expanded(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _tab = i);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 210),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            gradient: _tab == i
                                ? const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [SColor.cyan, SColor.violet],
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _tabs[i].$1,
                                size: 20,
                                color: _tab == i ? SColor.bg : SColor.sub,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _tabs[i].$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: _tab == i ? SColor.bg : SColor.sub,
                                ),
                              ),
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
      ),
    );
  }
}
