import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models.dart';
import 'native_bridge.dart';

// Общая функция расчёта дедлайна (единая логика с Kotlin PulseEngine.computeNextDeadlineMs)
int computeNextTriggerTimestamp({
  required int nowMs,
  required int lastConfirmMs,
  required int intervalHours,
  required bool useExactTime,
  required int triggerHour,
  required int triggerMinute,
}) {
  final safeHours = intervalHours < 1 ? 1 : intervalHours;
  if (!useExactTime) {
    return lastConfirmMs + safeHours * 3600 * 1000;
  }
  final anchor = DateTime.fromMillisecondsSinceEpoch(lastConfirmMs);
  var candidate = DateTime(
    anchor.year,
    anchor.month,
    anchor.day,
    triggerHour.clamp(0, 23),
    triggerMinute.clamp(0, 59),
  );
  final stepHours = safeHours < 24 ? safeHours : 24;
  while (candidate.millisecondsSinceEpoch <= lastConfirmMs) {
    candidate = candidate.add(Duration(hours: stepHours));
  }
  return candidate.millisecondsSinceEpoch;
}

class AppState extends ChangeNotifier {
  SharedPreferences? _prefs;
  String period = 'day';
  bool includeSystemApps = false;
  bool showBackgroundRadar = true;
  bool showPowerHistory = true;
  bool onboardingDismissed = false;
  bool loading = false;

  // Скрытый режим через Календарь
  bool stealthCalendarMode = false;

  // Telegram (НИКАКИХ открытых PIN-кодов в Dart и SharedPreferences!)
  String telegramChatId = '8271593233';
  bool telegramConfigured = false;

  // Настройки Часового
  bool wipeEnabled = false;
  int wipeIntervalHours = 24;
  int lastOwnerConfirmTs = DateTime.now().millisecondsSinceEpoch;
  bool useExactTriggerTime = false;
  int triggerHour = 3;
  int triggerMinute = 0;
  bool silentWipeMode = true;
  bool wipeAppsEnabled = true;
  bool wipeFilesEnabled = true;
  bool factoryResetEnabled = false;
  List<WipeTargetItem> wipeTargets = [];
  List<WipeLogEntry> wipeLogs = [];

  UsbGuardStatus usbStatus = const UsbGuardStatus();
  DiagnosticsSnapshot diagnostics = const DiagnosticsSnapshot();
  AppGuardConfig guardConfig = const AppGuardConfig();

  // Раздельная реактивность для устранения лагов:
  // 1-секундные тики обновляют ТОЛЬКО виджеты скорости и живых таймеров!
  String speedIfaceMode = 'auto';
  final ValueNotifier<NetSpeedSnapshot> speedNotifier =
      ValueNotifier<NetSpeedSnapshot>(const NetSpeedSnapshot());
  final ValueNotifier<int> clockTickNotifier = ValueNotifier<int>(0);
  final List<int> rxSpeedHistory = List<int>.filled(30, 0, growable: true);
  final List<int> txSpeedHistory = List<int>.filled(30, 0, growable: true);

  PowerStateSnapshot power = const PowerStateSnapshot(
    bootTimeTs: 0,
    currentUptimeMs: 0,
    accumulatedActiveMs: 0,
    accumulatedOffMs: 0,
    firstInstallTs: 0,
    lastHeartbeatTs: 0,
    batteryPct: 100,
    isCharging: false,
    hasRoot: false,
    hasUsagePerm: false,
    ramTotalMb: 4096,
    ramUsedMb: 2048,
    history: [],
  );

  List<AppUsageItem> apps = [];
  int totalScreenMs = 0;
  int totalMobileBytes = 0;
  int totalWifiBytes = 0;
  int totalBlockedCount = 0;

  Timer? _pollTimer;
  Timer? _secondTimer;
  bool _lifecycleActive = true;
  bool _speedBusy = false;
  bool _refreshBusy = false;
  int _localTickMs = 0;
  int _lastSyncWallMs = DateTime.now().millisecondsSinceEpoch;

  NetSpeedSnapshot get currentSpeed => speedNotifier.value;

  int get liveCurrentUptimeMs =>
      power.currentUptimeMs > 0 ? power.currentUptimeMs + _localTickMs : 0;

  int get liveContinuousActiveMs =>
      power.accumulatedActiveMs + liveCurrentUptimeMs;

  int get nextWipeDeadlineTs => computeNextTriggerTimestamp(
        nowMs: DateTime.now().millisecondsSinceEpoch,
        lastConfirmMs: lastOwnerConfirmTs,
        intervalHours: wipeIntervalHours,
        useExactTime: useExactTriggerTime,
        triggerHour: triggerHour,
        triggerMinute: triggerMinute,
      );

  int get remainingUntilWipeMs {
    final rem = nextWipeDeadlineTs - DateTime.now().millisecondsSinceEpoch;
    return rem > 0 ? rem : 0;
  }

  double get wipeCountdownProgress {
    final total = (nextWipeDeadlineTs - lastOwnerConfirmTs).clamp(1, 365 * 86400 * 1000);
    return (remainingUntilWipeMs / total).clamp(0.0, 1.0);
  }

  bool get hasLargeSilentTarget =>
      silentWipeMode &&
      wipeFilesEnabled &&
      wipeTargets.any((t) => t.kind == 'file' && t.sizeBytes > 500 * 1024 * 1024);

  bool get hasAnySelectedTarget {
    final hasApp = wipeAppsEnabled && wipeTargets.any((t) => t.kind == 'app');
    final hasFile = wipeFilesEnabled && wipeTargets.any((t) => t.kind == 'file');
    return hasApp || hasFile || factoryResetEnabled;
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    showBackgroundRadar = _prefs?.getBool('ui_bg_radar') ?? true;
    showPowerHistory = _prefs?.getBool('ui_pwr_hist') ?? true;
    includeSystemApps = _prefs?.getBool('ui_sys_apps') ?? false;
    onboardingDismissed = _prefs?.getBool('ui_onboarding_done') ?? false;
    stealthCalendarMode = _prefs?.getBool('stealth_calendar_mode') ?? false;
    speedIfaceMode = _prefs?.getString('speed_iface_mode') ?? 'auto';

    wipeEnabled = _prefs?.getBool('wipe_enabled') ?? false;
    wipeIntervalHours = _prefs?.getInt('wipe_hours') ?? 24;
    useExactTriggerTime = _prefs?.getBool('wipe_use_exact_time') ?? false;
    triggerHour = _prefs?.getInt('wipe_trigger_hour') ?? 3;
    triggerMinute = _prefs?.getInt('wipe_trigger_minute') ?? 0;
    silentWipeMode = _prefs?.getBool('wipe_silent_mode') ?? true;
    wipeAppsEnabled = _prefs?.getBool('wipe_apps_enabled') ?? true;
    wipeFilesEnabled = _prefs?.getBool('wipe_files_enabled') ?? true;
    factoryResetEnabled = _prefs?.getBool('wipe_factory_reset') ?? false;
    telegramChatId = _prefs?.getString('tg_chat_id') ?? '8271593233';

    // Удаляем старые небезопасные открытые PIN из SharedPreferences, если остались от v6
    await _prefs?.remove('wipe_owner_pin');
    await _prefs?.remove('wipe_duress_pin');
    await _prefs?.remove('pc_access_pin');
    await _prefs?.remove('tg_bot_token');

    lastOwnerConfirmTs = _prefs?.getInt('wipe_last_confirm') ??
        DateTime.now().millisecondsSinceEpoch;

    final rawTargets = _prefs?.getString('wipe_targets');
    if (rawTargets != null && rawTargets.isNotEmpty) {
      try {
        final list = jsonDecode(rawTargets);
        if (list is List) {
          wipeTargets = list
              .whereType<Map>()
              .map((e) => WipeTargetItem.fromJson(e))
              .toList();
        }
      } catch (_) {}
    }

    await refreshData();
    _startRealtimeTimers();
  }

  void dismissOnboarding() {
    onboardingDismissed = true;
    _prefs?.setBool('ui_onboarding_done', true);
    notifyListeners();
  }

  void resetOnboarding() {
    onboardingDismissed = false;
    _prefs?.setBool('ui_onboarding_done', false);
    notifyListeners();
  }

  void _startRealtimeTimers() {
    _secondTimer?.cancel();
    _secondTimer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (!_lifecycleActive) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      _localTickMs = now - _lastSyncWallMs;
      clockTickNotifier.value = now;

      if (_speedBusy) return;
      _speedBusy = true;
      try {
        final spd = await NativeBridge.getNetSpeed(ifaceMode: speedIfaceMode);
        if (rxSpeedHistory.length >= 30) rxSpeedHistory.removeAt(0);
        if (txSpeedHistory.length >= 30) txSpeedHistory.removeAt(0);
        rxSpeedHistory.add(spd.rxBps);
        txSpeedHistory.add(spd.txBps);
        speedNotifier.value = spd;
      } finally {
        _speedBusy = false;
      }
    });

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!_lifecycleActive) return;
      refreshData(silent: true);
    });
  }

  void setLifecycleActive(bool active) {
    _lifecycleActive = active;
    if (active) {
      refreshData(silent: true);
      _startRealtimeTimers();
    } else {
      _secondTimer?.cancel();
      _pollTimer?.cancel();
    }
  }

  void cycleSpeedIfaceMode() {
    final next = switch (speedIfaceMode) {
      'auto' => 'wifi',
      'wifi' => 'mobile',
      _ => 'auto',
    };
    setSpeedIfaceMode(next);
  }

  void setSpeedIfaceMode(String mode) {
    if (speedIfaceMode == mode) return;
    speedIfaceMode = mode;
    rxSpeedHistory
      ..clear()
      ..addAll(List<int>.filled(30, 0));
    txSpeedHistory
      ..clear()
      ..addAll(List<int>.filled(30, 0));
    _prefs?.setString('speed_iface_mode', mode);
    speedNotifier.value = NetSpeedSnapshot(iface: mode);
    notifyListeners();
  }

  Future<void> setStealthCalendar(bool v) async {
    stealthCalendarMode = v;
    await _prefs?.setBool('stealth_calendar_mode', v);
    await NativeBridge.setStealthCalendarMode(v);
    await refreshData(silent: true);
  }

  Future<void> setPeriod(String p) async {
    if (period == p) return;
    period = p;
    notifyListeners();
    await refreshData();
  }

  void toggleSystemApps(bool v) {
    includeSystemApps = v;
    _prefs?.setBool('ui_sys_apps', v);
    notifyListeners();
  }

  void toggleBackgroundRadar() {
    showBackgroundRadar = !showBackgroundRadar;
    _prefs?.setBool('ui_bg_radar', showBackgroundRadar);
    notifyListeners();
  }

  void togglePowerHistory() {
    showPowerHistory = !showPowerHistory;
    _prefs?.setBool('ui_pwr_hist', showPowerHistory);
    notifyListeners();
  }

  Future<void> refreshData({bool silent = false}) async {
    if (_refreshBusy) return;
    _refreshBusy = true;
    if (!silent) {
      loading = true;
      notifyListeners();
    }
    try {
      final results = await Future.wait<dynamic>([
        NativeBridge.getDashboard(period: period),
        NativeBridge.getUsbStatus(),
        NativeBridge.getDiagnostics(),
        NativeBridge.getGuardConfig(),
      ]);
      final data = results[0] as Map<String, dynamic>;
      usbStatus = results[1] as UsbGuardStatus;
      diagnostics = results[2] as DiagnosticsSnapshot;
      guardConfig = results[3] as AppGuardConfig;

      if (data.isNotEmpty) {
        if (data['power'] is Map) {
          power = PowerStateSnapshot.fromMap(data['power'] as Map);
        }
        final rawApps = data['apps'];
        if (rawApps is List) {
          apps = rawApps
              .whereType<Map>()
              .map((e) => AppUsageItem.fromMap(e))
              .toList();
          totalBlockedCount = apps.where((a) => a.isNetBlocked).length;
        }
        totalScreenMs = (data['totalScreenMs'] as num?)?.toInt() ?? 0;
        totalMobileBytes = (data['totalMobileBytes'] as num?)?.toInt() ?? 0;
        totalWifiBytes = (data['totalWifiBytes'] as num?)?.toInt() ?? 0;

        if (data['wipe'] is Map) {
          final wm = data['wipe'] as Map;
          if (wm['enabled'] is bool) wipeEnabled = wm['enabled'] as bool;
          if (wm['intervalHours'] is num) {
            wipeIntervalHours = (wm['intervalHours'] as num).toInt();
          }
          if (wm['lastConfirmTs'] is num) {
            lastOwnerConfirmTs = (wm['lastConfirmTs'] as num).toInt();
          }
          if (wm['useExactTime'] is bool) {
            useExactTriggerTime = wm['useExactTime'] as bool;
          }
          if (wm['triggerHour'] is num) {
            triggerHour = (wm['triggerHour'] as num).toInt();
          }
          if (wm['triggerMinute'] is num) {
            triggerMinute = (wm['triggerMinute'] as num).toInt();
          }
          if (wm['silent'] is bool) silentWipeMode = wm['silent'] as bool;
          if (wm['wipeAppsEnabled'] is bool) {
            wipeAppsEnabled = wm['wipeAppsEnabled'] as bool;
          }
          if (wm['wipeFilesEnabled'] is bool) {
            wipeFilesEnabled = wm['wipeFilesEnabled'] as bool;
          }
          if (wm['factoryResetEnabled'] is bool) {
            factoryResetEnabled = wm['factoryResetEnabled'] as bool;
          }
          if (wm['telegramChatId'] is String && (wm['telegramChatId'] as String).isNotEmpty) {
            telegramChatId = wm['telegramChatId'] as String;
          }
          telegramConfigured = wm['telegramConfigured'] == true || diagnostics.telegramConfigured;
          if (wm['targets'] is List) {
            wipeTargets = (wm['targets'] as List)
                .whereType<Map>()
                .map((e) => WipeTargetItem.fromJson(e))
                .toList();
          }
          if (wm['logs'] is List) {
            wipeLogs = (wm['logs'] as List)
                .whereType<Map>()
                .map((e) => WipeLogEntry.fromJson(e))
                .toList();
          }
        }
        _lastSyncWallMs = DateTime.now().millisecondsSinceEpoch;
        _localTickMs = 0;
      }
    } finally {
      _refreshBusy = false;
      loading = false;
      notifyListeners();
    }
  }

  Future<bool> grantRootPermissions() async {
    final ok = await NativeBridge.requestRootAndPermissions();
    await refreshData();
    return ok;
  }

  Future<void> toggleFirewallForApp(AppUsageItem item) async {
    await NativeBridge.toggleAppFirewall(item.uid, item.packageName, !item.isNetBlocked);
    await refreshData(silent: true);
  }

  Future<void> toggleFreezeForApp(String pkg, bool freeze) async {
    await NativeBridge.toggleAppFreeze(pkg, freeze);
    await refreshData(silent: true);
  }

  Future<void> killAndCleanApp(String pkg) async {
    await NativeBridge.forceStopAndClearCache(pkg);
    await refreshData(silent: true);
  }

  Future<String> boostRamAndPurgeCaches() async {
    final msg = await NativeBridge.purgeSystemRamAndCaches();
    await refreshData(silent: true);
    return msg;
  }

  Future<void> setDailyLimitForApp(String pkg, int minutes) async {
    await NativeBridge.setAppDailyLimit(pkg, minutes);
    await refreshData(silent: true);
  }

  Future<void> _persistWipeSettings({
    String? newOwnerPin,
    String? newDuressPin,
    String? newPcPin,
    String? newTelegramToken,
    bool clearTelegramToken = false,
  }) async {
    await _prefs?.setBool('wipe_enabled', wipeEnabled);
    await _prefs?.setInt('wipe_hours', wipeIntervalHours);
    await _prefs?.setInt('wipe_last_confirm', lastOwnerConfirmTs);
    await _prefs?.setBool('wipe_use_exact_time', useExactTriggerTime);
    await _prefs?.setInt('wipe_trigger_hour', triggerHour);
    await _prefs?.setInt('wipe_trigger_minute', triggerMinute);
    await _prefs?.setBool('wipe_silent_mode', silentWipeMode);
    await _prefs?.setBool('wipe_apps_enabled', wipeAppsEnabled);
    await _prefs?.setBool('wipe_files_enabled', wipeFilesEnabled);
    await _prefs?.setBool('wipe_factory_reset', factoryResetEnabled);
    await _prefs?.setString('tg_chat_id', telegramChatId);
    await _prefs?.setString(
      'wipe_targets',
      jsonEncode(wipeTargets.map((e) => e.toJson()).toList()),
    );

    final payload = <String, dynamic>{
      'enabled': wipeEnabled,
      'intervalHours': wipeIntervalHours,
      'lastConfirmTs': lastOwnerConfirmTs,
      'useExactTime': useExactTriggerTime,
      'triggerHour': triggerHour,
      'triggerMinute': triggerMinute,
      'silent': silentWipeMode,
      'wipeAppsEnabled': wipeAppsEnabled,
      'wipeFilesEnabled': wipeFilesEnabled,
      'factoryResetEnabled': factoryResetEnabled,
      'telegramChatId': telegramChatId,
      'targets': wipeTargets.map((e) => e.toJson()).toList(),
    };
    if (newOwnerPin != null && newOwnerPin.trim().length >= 4) {
      payload['newOwnerPin'] = newOwnerPin.trim();
    }
    if (newDuressPin != null && newDuressPin.trim().length >= 4) {
      payload['newDuressPin'] = newDuressPin.trim();
    }
    if (newPcPin != null && newPcPin.trim().length >= 4) {
      payload['newPcPin'] = newPcPin.trim();
    }
    if (clearTelegramToken) {
      payload['telegramBotToken'] = '';
      payload['clearTelegramToken'] = true;
    } else if (newTelegramToken != null && newTelegramToken.trim().isNotEmpty) {
      payload['telegramBotToken'] = newTelegramToken.trim();
    }

    await NativeBridge.saveAutoWipeConfig(payload);
    notifyListeners();
  }

  Future<bool> setWipeEnabled(bool v) async {
    if (v && !hasAnySelectedTarget) return false;
    wipeEnabled = v;
    if (v) lastOwnerConfirmTs = DateTime.now().millisecondsSinceEpoch;
    await _persistWipeSettings();
    return true;
  }

  Future<void> setWipeIntervalHours(int hours) async {
    wipeIntervalHours = hours;
    await _persistWipeSettings();
  }

  Future<void> setExactTriggerTime({
    required bool enabled,
    int? hour,
    int? minute,
  }) async {
    useExactTriggerTime = enabled;
    if (hour != null) triggerHour = hour.clamp(0, 23);
    if (minute != null) triggerMinute = minute.clamp(0, 59);
    await _persistWipeSettings();
  }

  Future<void> setSilentWipeMode(bool v) async {
    silentWipeMode = v;
    await _persistWipeSettings();
  }

  Future<void> setTargetCategoryFlags({
    bool? appsFlag,
    bool? filesFlag,
    bool? factoryResetFlag,
  }) async {
    if (appsFlag != null) wipeAppsEnabled = appsFlag;
    if (filesFlag != null) wipeFilesEnabled = filesFlag;
    if (factoryResetFlag != null) factoryResetEnabled = factoryResetFlag;
    if (!hasAnySelectedTarget) wipeEnabled = false;
    await _persistWipeSettings();
  }

  Future<void> updateSecuritySettings({
    String? newOwnerPin,
    String? newDuressPin,
    String? newPcPin,
    String? tgChat,
    String? newTgToken,
    bool clearTgToken = false,
  }) async {
    if (tgChat != null && tgChat.trim().isNotEmpty) {
      telegramChatId = tgChat.trim();
    }
    await _persistWipeSettings(
      newOwnerPin: newOwnerPin,
      newDuressPin: newDuressPin,
      newPcPin: newPcPin,
      newTelegramToken: newTgToken,
      clearTelegramToken: clearTgToken,
    );
    await refreshData(silent: true);
  }

  Future<void> confirmOwnerPresent() async {
    lastOwnerConfirmTs = DateTime.now().millisecondsSinceEpoch;
    await NativeBridge.confirmOwnerCheckIn();
    await _persistWipeSettings();
    await refreshData(silent: true);
  }

  // Строгая проверка PIN ТОЛЬКО через нативный PBKDF2 (без открытых строк в Dart!)
  Future<String> verifyPinCentralized(String enteredPin, {bool triggerSideEffects = true}) async {
    final clean = enteredPin.trim();
    if (clean.isEmpty) return 'WRONG';
    final res = await NativeBridge.verifyPin(clean);
    if (res == 'DURESS') {
      if (triggerSideEffects) await triggerWipeNow();
      return 'DURESS';
    }
    if (res == 'OWNER') {
      if (triggerSideEffects) await confirmOwnerPresent();
      return 'OWNER';
    }
    return 'WRONG';
  }

  Future<void> addWipeTarget(WipeTargetItem item) async {
    final idx = wipeTargets.indexWhere((x) => x.target == item.target && x.kind == item.kind);
    if (idx >= 0) {
      wipeTargets[idx] = item;
    } else {
      wipeTargets.add(item);
    }
    await _persistWipeSettings();
  }

  Future<void> removeWipeTarget(String id) async {
    wipeTargets.removeWhere((x) => x.id == id);
    if (!hasAnySelectedTarget) wipeEnabled = false;
    await _persistWipeSettings();
  }

  Future<void> triggerWipeNow() async {
    await NativeBridge.executeWipeNow();
    await refreshData();
  }

  Future<bool> clearWipeLogs(String pin) async {
    final ok = await NativeBridge.clearWipeLogs(pin);
    if (ok) await refreshData(silent: true);
    return ok;
  }

  Future<void> saveGuard({
    bool? enabled,
    String? defaultMode,
    List<GuardedAppItem>? protectedApps,
  }) async {
    final nextEnabled = enabled ?? guardConfig.enabled;
    final nextMode = defaultMode ?? guardConfig.defaultMode;
    final nextList = protectedApps ?? guardConfig.protectedApps;
    guardConfig = AppGuardConfig(
      enabled: nextEnabled,
      defaultMode: nextMode,
      pauseUntilTs: guardConfig.pauseUntilTs,
      protectedApps: nextList,
      hiddenApps: guardConfig.hiddenApps,
      intrusions: guardConfig.intrusions,
    );
    notifyListeners();
    await NativeBridge.saveGuardConfig(
      enabled: nextEnabled,
      defaultMode: nextMode,
      protectedApps: nextList,
    );
    await refreshData(silent: true);
  }

  Future<bool> pauseGuard(int minutes, String pin) async {
    final ok = await NativeBridge.pauseAppGuard(minutes, pin);
    if (ok) await refreshData(silent: true);
    return ok;
  }

  Future<void> resumeGuard() async {
    await NativeBridge.resumeAppGuard();
    await refreshData(silent: true);
  }

  Future<bool> restoreHiddenApp(String pkg, String pin) async {
    final ok = await NativeBridge.restoreHiddenApp(pkg, pin);
    if (ok) await refreshData(silent: true);
    return ok;
  }

  Future<bool> clearIntrusionLog(String pin) async {
    final ok = await NativeBridge.clearIntrusionLog(pin);
    if (ok) await refreshData(silent: true);
    return ok;
  }

  @override
  void dispose() {
    _secondTimer?.cancel();
    _pollTimer?.cancel();
    speedNotifier.dispose();
    clockTickNotifier.dispose();
    super.dispose();
  }
}

final AppState appState = AppState();
