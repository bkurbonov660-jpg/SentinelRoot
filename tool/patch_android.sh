#!/bin/bash
set -e
APP=android/app
M=$APP/src/main/AndroidManifest.xml

sed -i 's#android:label="[^"]*"#android:label="SentinelRoot"#' "$M"

if [ -f "$APP/build.gradle.kts" ]; then
  F=$APP/build.gradle.kts
  if ! grep -q 'import java.util.Properties' "$F"; then
    sed -i '1i import java.util.Properties\nimport java.io.FileInputStream' "$F"
  fi
  if ! grep -q 'sentinelRelease' "$F"; then
    sed -i 's|^android {|android {\n    signingConfigs {\n        create("sentinelRelease") {\n            val kp = Properties()\n            kp.load(FileInputStream(rootProject.file("key.properties")))\n            keyAlias = kp.getProperty("keyAlias")\n            keyPassword = kp.getProperty("keyPassword")\n            storeFile = file(kp.getProperty("storeFile"))\n            storePassword = kp.getProperty("storePassword")\n        }\n    }|' "$F"
  fi
  sed -i 's|signingConfigs.getByName("debug")|signingConfigs.getByName("sentinelRelease")\n            isMinifyEnabled = false\n            isShrinkResources = false|g' "$F"
elif [ -f "$APP/build.gradle" ]; then
  F=$APP/build.gradle
  if ! grep -q 'sentinelRelease' "$F"; then
    sed -i 's|^android {|android {\n    signingConfigs {\n        sentinelRelease {\n            def kp = new java.util.Properties()\n            kp.load(new java.io.FileInputStream(rootProject.file("key.properties")))\n            keyAlias kp.getProperty("keyAlias")\n            keyPassword kp.getProperty("keyPassword")\n            storeFile file(kp.getProperty("storeFile"))\n            storePassword kp.getProperty("storePassword")\n        }\n    }|' "$F"
  fi
  sed -i 's|signingConfig signingConfigs.debug|signingConfig signingConfigs.sentinelRelease\n            minifyEnabled false\n            shrinkResources false|g' "$F"
fi

MA=$(find "$APP/src/main" \( -name 'MainActivity.kt' -o -name 'MainActivity.java' \) | head -n 1)
KDIR=$(dirname "$MA")
PKG=$(grep -m1 -E '^package ' "$MA" | sed -E 's/^package[[:space:]]+([A-Za-z0-9_.]+).*/\1/')
[ -n "$PKG" ] || PKG=com.sentinel.sentinelroot
rm -f "$KDIR/MainActivity.java" "$KDIR/MainActivity.kt"

# Создаём XML политики DeviceAdmin
mkdir -p "$APP/src/main/res/xml"
cat > "$APP/src/main/res/xml/device_admin_policies.xml" << 'EOF_ADMIN_XML'
<?xml version="1.0" encoding="utf-8"?>
<device-admin xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-policies>
        <wipe-data />
        <force-lock />
    </uses-policies>
</device-admin>
EOF_ADMIN_XML

# ── МОДУЛЬ 1: TelegramNotifier.kt ──
cat > "$KDIR/TelegramNotifier.kt" << 'EOF_KT_TG'
package __PKG__

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.provider.Settings
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object TelegramNotifier {
    private const val DEFAULT_CHAT_ID = "8271593233"

    private fun isAirplaneModeOn(ctx: Context): Boolean {
        return try {
            Settings.Global.getInt(ctx.contentResolver, Settings.Global.AIRPLANE_MODE_ON, 0) != 0
        } catch (_: Exception) {
            false
        }
    }

    private fun hasActiveNetwork(ctx: Context): Boolean {
        return try {
            val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return false
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val net = cm.activeNetwork ?: return false
                val caps = cm.getNetworkCapabilities(net) ?: return false
                caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            } else {
                @Suppress("DEPRECATION")
                val info = cm.activeNetworkInfo
                @Suppress("DEPRECATION")
                info != null && info.isConnected
            }
        } catch (_: Exception) {
            false
        }
    }

    fun isConfigured(ctx: Context): Boolean {
        val cfg = PulseEngine.readWipeJson(ctx)
        val chatId = cfg.optString("telegramChatId", "").trim()
        val token = cfg.optString("telegramBotToken", "").trim()
        return chatId.isNotEmpty() && token.contains(":") && token.length > 20
    }

    fun sendAlert(ctx: Context, text: String): Pair<Boolean, String> {
        val cfg = PulseEngine.readWipeJson(ctx)
        val chatId = cfg.optString("telegramChatId", DEFAULT_CHAT_ID).trim().ifEmpty { DEFAULT_CHAT_ID }
        val token = cfg.optString("telegramBotToken", "").trim()
        if (token.isEmpty() || !token.contains(":")) {
            val msg = "Bot Token не настроен (укажите в разделе Часовой -> Отчёты)"
            PulseEngine.logError("TelegramNotifier: $msg")
            return Pair(false, msg)
        }
        if (isAirplaneModeOn(ctx) || !hasActiveNetwork(ctx)) {
            val msg = "Нет подключения к интернету или включён авиарежим"
            PulseEngine.logError("TelegramNotifier: $msg")
            return Pair(false, msg)
        }
        var conn: HttpURLConnection? = null
        return try {
            val url = URL("https://api.telegram.org/bot$token/sendMessage")
            conn = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = "POST"
                connectTimeout = 6000
                readTimeout = 6000
                doOutput = true
                setRequestProperty("Content-Type", "application/json; charset=UTF-8")
            }
            val body = JSONObject().apply {
                put("chat_id", chatId)
                put("text", text)
            }.toString()

            OutputStreamWriter(conn.outputStream, Charsets.UTF_8).use { it.write(body) }
            val code = conn.responseCode
            if (code in 200..299) {
                Pair(true, "Отправлено")
            } else {
                val errBody = try {
                    conn.errorStream?.bufferedReader()?.use { it.readText() } ?: ""
                } catch (_: Exception) {
                    ""
                }
                val errMsg = "HTTP $code: ${errBody.take(180)}"
                PulseEngine.logError("TelegramNotifier failed: $errMsg")
                Pair(false, errMsg)
            }
        } catch (e: Exception) {
            val errMsg = e.message ?: "Ошибка сети"
            PulseEngine.logError("TelegramNotifier sendAlert error: $errMsg")
            Pair(false, errMsg)
        } finally {
            try {
                conn?.disconnect()
            } catch (_: Exception) {}
        }
    }

    fun sendPreWipeWarning(ctx: Context, targets: List<String>, minutesLeft: Int): Boolean {
        val (pct, charging) = PulseEngine.getBatteryStatus(ctx)
        val chgStr = if (charging) "(заряжается)" else "(от батареи)"
        val listStr = if (targets.isEmpty()) "полный сброс / по правилам" else targets.joinToString(", ")
        val msg = buildString {
            appendLine("⚠️ SENTINELROOT · ПРЕДУПРЕЖДЕНИЕ")
            appendLine("Через $minutesLeft мин. будет выполнена очистка по таймеру.")
            appendLine("Цели: $listStr")
            appendLine("Устройство: ${Build.MODEL}")
            appendLine("Батарея: $pct% $chgStr")
            append("Чтобы отменить — откройте приложение и подтвердите присутствие.")
        }
        return sendAlert(ctx, msg).first
    }

    fun sendWipeReport(ctx: Context, resultJson: String): Boolean {
        return try {
            val obj = JSONObject(resultJson)
            val mode = obj.optString("lastMode", "timer")
            val logs = obj.optJSONArray("lastRunLogs")
            var okCount = 0
            var totalCount = 0
            val detailsBuilder = StringBuilder()
            if (logs != null) {
                totalCount = logs.length()
                for (i in 0 until logs.length()) {
                    val item = logs.optJSONObject(i) ?: continue
                    val ok = item.optBoolean("ok", false)
                    val label = item.optString("target", "цель")
                    val det = item.optString("details", "")
                    if (ok) {
                        okCount++
                        detailsBuilder.appendLine("  ✅ $label — обработано")
                    } else {
                        detailsBuilder.appendLine("  ❌ $label — ошибка: $det")
                    }
                }
            }
            val (totalMb, usedMb) = PulseEngine.getRamInfoMb(ctx)
            val freeMb = (totalMb - usedMb).coerceAtLeast(0)
            val tsStr = SimpleDateFormat("dd.MM.yyyy HH:mm:ss", Locale.getDefault()).format(Date())
            val msg = buildString {
                appendLine("🔴 SENTINELROOT · ОЧИСТКА ВЫПОЛНЕНА")
                appendLine("Время: $tsStr")
                appendLine("Режим: $mode")
                appendLine("Успешно: $okCount из $totalCount")
                if (detailsBuilder.isNotEmpty()) {
                    appendLine("Подробности:")
                    append(detailsBuilder.toString())
                }
                append("Свободно ОЗУ: $freeMb МБ")
            }
            sendAlert(ctx, msg).first
        } catch (e: Exception) {
            PulseEngine.logError("TelegramNotifier sendWipeReport error: ${e.message}")
            false
        }
    }

    fun sendPanicAlert(ctx: Context, attempts: Int, reason: String = "превышен лимит попыток"): Boolean {
        val msg = buildString {
            appendLine("🚨 SENTINELROOT · ТРЕВОГА")
            appendLine("Причина: $reason")
            appendLine("Попыток вмешательства: $attempts")
            appendLine("Устройство: ${Build.MODEL}")
            append("Телефон переводится в режим Panic Lockdown с сиреной.")
        }
        return sendAlert(ctx, msg).first
    }

    fun sendUsbAlert(ctx: Context, details: String = "Обнаружено USB-подключение для передачи данных"): Boolean {
        val msg = buildString {
            appendLine("🔌 SENTINELROOT · USB-ПОДКЛЮЧЕНИЕ")
            appendLine(details)
            append("Передача данных заблокирована. Требуется разрешение владельца.")
        }
        return sendAlert(ctx, msg).first
    }
}
EOF_KT_TG

# ── МОДУЛЬ 10: SpeedMonitor.kt (кэширование UID, сброс при смене режима, Rx+Tx по приложениям) ──
cat > "$KDIR/SpeedMonitor.kt" << 'EOF_KT_SPEED'
package __PKG__

import android.content.Context
import android.net.TrafficStats
import org.json.JSONObject
import java.io.File

data class NetSpeed(
    val rxBps: Long,
    val txBps: Long,
    val iface: String,
    val uidRxBps: Map<Int, Long>,
    val uidTxBps: Map<Int, Long>
)

object SpeedMonitor {
    private var lastMode: String = ""
    private var lastRx: Long = -1L
    private var lastTx: Long = -1L
    private var lastTimeMs: Long = 0L
    private val lastUidRx = HashMap<Int, Long>()
    private val lastUidTx = HashMap<Int, Long>()

    // Кэшируем список UID приложений на 60 секунд, чтобы не грузить PackageManager каждую секунду
    private var cachedUids: List<Int> = emptyList()
    private var cachedUidsAtMs: Long = 0L

    private fun getTrackedUids(ctx: Context, nowMs: Long): List<Int> {
        if (cachedUids.isEmpty() || nowMs - cachedUidsAtMs > 60_000L) {
            try {
                val apps = ctx.packageManager.getInstalledApplications(0)
                cachedUids = apps.map { it.uid }.distinct().filter { it >= 1000 }
                cachedUidsAtMs = nowMs
            } catch (_: Exception) {}
        }
        return cachedUids
    }

    private fun matchesTrackedIface(name: String, mode: String): Boolean {
        val clean = name.lowercase()
        return when (mode) {
            "wifi" -> clean.startsWith("wlan")
            "mobile" -> clean.startsWith("rmnet") || clean.startsWith("ccmni") || clean.startsWith("pdp")
            else -> clean.startsWith("wlan") ||
                    clean.startsWith("rmnet") ||
                    clean.startsWith("eth") ||
                    clean.startsWith("ccmni") ||
                    clean.startsWith("pdp")
        }
    }

    @Synchronized
    fun read(ctx: Context, ifaceMode: String = "auto"): NetSpeed {
        val now = System.currentTimeMillis()
        // Сбрасываем базовые счётчики при смене интерфейса, чтобы не было ложных скачков скорости
        if (lastMode != ifaceMode) {
            lastMode = ifaceMode
            lastRx = -1L
            lastTx = -1L
            lastTimeMs = 0L
        }

        var curRx = 0L
        var curTx = 0L
        var activeIface = ifaceMode
        var readFromProc = false

        try {
            val procFile = File("/proc/net/dev")
            if (procFile.exists() && procFile.canRead()) {
                val lines = procFile.readLines()
                for (line in lines.drop(2)) {
                    val parts = line.trim().split(Regex("\\s+"))
                    if (parts.size >= 10) {
                        val rawIface = parts[0].removeSuffix(":")
                        if (matchesTrackedIface(rawIface, ifaceMode)) {
                            readFromProc = true
                            val rx = parts[1].toLongOrNull() ?: 0L
                            val tx = parts[9].toLongOrNull() ?: 0L
                            curRx += rx
                            curTx += tx
                            if (rx > 0 || tx > 0) activeIface = rawIface
                        }
                    }
                }
            }
        } catch (_: Exception) {}

        if (!readFromProc || (curRx <= 0L && curTx <= 0L)) {
            val mobRx = TrafficStats.getMobileRxBytes().coerceAtLeast(0L)
            val mobTx = TrafficStats.getMobileTxBytes().coerceAtLeast(0L)
            val totRx = TrafficStats.getTotalRxBytes().coerceAtLeast(0L)
            val totTx = TrafficStats.getTotalTxBytes().coerceAtLeast(0L)
            when (ifaceMode) {
                "mobile" -> {
                    curRx = mobRx
                    curTx = mobTx
                    activeIface = "mobile"
                }
                "wifi" -> {
                    curRx = (totRx - mobRx).coerceAtLeast(0L)
                    curTx = (totTx - mobTx).coerceAtLeast(0L)
                    activeIface = "wifi"
                }
                else -> {
                    curRx = totRx
                    curTx = totTx
                    activeIface = "auto"
                }
            }
        }

        val dtMs = if (lastTimeMs > 0L) (now - lastTimeMs) else 0L
        var rxBps = 0L
        var txBps = 0L

        if (lastRx >= 0L && dtMs in 150..5000) {
            rxBps = ((curRx - lastRx).coerceAtLeast(0L) * 1000L) / dtMs
            txBps = ((curTx - lastTx).coerceAtLeast(0L) * 1000L) / dtMs
        }

        val uidRxMap = HashMap<Int, Long>()
        val uidTxMap = HashMap<Int, Long>()
        val uids = getTrackedUids(ctx, now)
        for (uid in uids) {
            val uRx = TrafficStats.getUidRxBytes(uid).coerceAtLeast(0L)
            val uTx = TrafficStats.getUidTxBytes(uid).coerceAtLeast(0L)
            val prevRx = lastUidRx[uid]
            val prevTx = lastUidTx[uid]
            if (dtMs in 150..3500) {
                if (prevRx != null && uRx > prevRx) {
                    val bps = ((uRx - prevRx) * 1000L) / dtMs
                    if (bps > 0L) uidRxMap[uid] = bps
                }
                if (prevTx != null && uTx > prevTx) {
                    val bps = ((uTx - prevTx) * 1000L) / dtMs
                    if (bps > 0L) uidTxMap[uid] = bps
                }
            }
            lastUidRx[uid] = uRx
            lastUidTx[uid] = uTx
        }

        lastRx = curRx
        lastTx = curTx
        lastTimeMs = now

        return NetSpeed(
            rxBps = rxBps,
            txBps = txBps,
            iface = activeIface,
            uidRxBps = uidRxMap,
            uidTxBps = uidTxMap
        )
    }

    fun readJson(ctx: Context, ifaceMode: String = "auto"): String {
        val s = read(ctx, ifaceMode)
        val uidsRxObj = JSONObject()
        val uidsTxObj = JSONObject()
        for ((k, v) in s.uidRxBps) uidsRxObj.put(k.toString(), v)
        for ((k, v) in s.uidTxBps) uidsTxObj.put(k.toString(), v)
        return JSONObject().apply {
            put("rxBps", s.rxBps)
            put("txBps", s.txBps)
            put("iface", s.iface)
            put("uidRxBps", uidsRxObj)
            put("uidTxBps", uidsTxObj)
        }.toString()
    }
}
EOF_KT_SPEED

# ── MainActivity.kt ──
cat > "$KDIR/MainActivity.kt" << 'EOF_KT_MAIN'
package __PKG__

import android.app.Activity
import android.app.admin.DevicePolicyManager
import android.content.ComponentName
import android.content.Intent
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val reqPickFile = 8801
    private val reqPickFolder = 8802
    private var pendingPick: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Thread {
            try {
                PulseEngine.initAndHeartbeat(applicationContext)
                AppGuardEngine.ensureServiceRunningIfNeeded(applicationContext)
            } catch (e: Exception) {
                PulseEngine.logError("MainActivity init error: ${e.message}")
            }
        }.start()
    }

    override fun onDestroy() {
        pendingPick?.success(null)
        pendingPick = null
        super.onDestroy()
    }

    private fun runBg(result: MethodChannel.Result, block: () -> Any?) {
        Thread {
            try {
                val value = block()
                runOnUiThread {
                    try {
                        result.success(value)
                    } catch (_: Exception) {}
                }
            } catch (e: Exception) {
                PulseEngine.logError("MethodChannel bg error: ${e.message}")
                runOnUiThread {
                    try {
                        result.error("native_error", e.message ?: "unknown", null)
                    } catch (_: Exception) {}
                }
            }
        }.start()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sentinelroot/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getDashboard" -> {
                        val args = call.arguments as? Map<*, *>
                        val period = args?.get("period") as? String ?: "day"
                        runBg(result) { PulseEngine.buildDashboardJson(applicationContext, period) }
                    }
                    "getDiagnostics" -> {
                        runBg(result) { PulseEngine.getDiagnosticsJson(applicationContext) }
                    }
                    "getAppIcon" -> {
                        val args = call.arguments as? Map<*, *>
                        val pkg = args?.get("pkg") as? String ?: ""
                        runBg(result) { PulseEngine.getAppIconBase64(applicationContext, pkg) }
                    }
                    "getNetSpeed" -> {
                        val args = call.arguments as? Map<*, *>
                        val ifaceMode = args?.get("ifaceMode") as? String ?: "auto"
                        runBg(result) { SpeedMonitor.readJson(applicationContext, ifaceMode) }
                    }
                    "verifyPin" -> {
                        val args = call.arguments as? Map<*, *>
                        val pin = args?.get("pin") as? String ?: ""
                        runBg(result) { PulseEngine.verifyPin(applicationContext, pin).name }
                    }
                    "scheduleSelfDestruct" -> {
                        val args = call.arguments as? Map<*, *>
                        val delayMs = (args?.get("delayMs") as? Number)?.toLong() ?: (25L * 60_000L)
                        runBg(result) { PulseEngine.scheduleSelfDestruct(applicationContext, delayMs) }
                    }
                    "cancelSelfDestruct" -> {
                        val args = call.arguments as? Map<*, *>
                        val pin = args?.get("pin") as? String ?: ""
                        runBg(result) { PulseEngine.cancelSelfDestruct(applicationContext, pin) }
                    }
                    "getUsbStatus" -> {
                        runBg(result) { PulseEngine.getUsbStatusJson(applicationContext) }
                    }
                    "grantUsbAccess" -> {
                        val args = call.arguments as? Map<*, *>
                        val durationMin = (args?.get("durationMin") as? Number)?.toInt() ?: 15
                        val pin = args?.get("pin") as? String ?: ""
                        runBg(result) { PulseEngine.grantUsbAccess(applicationContext, durationMin, pin) }
                    }
                    "revokeUsbAccess" -> {
                        runBg(result) {
                            PulseEngine.revokeUsbAccess(applicationContext, notifyTelegram = false)
                            true
                        }
                    }
                    "setStealthCalendarMode" -> {
                        val args = call.arguments as? Map<*, *>
                        val enabled = args?.get("enabled") as? Boolean ?: false
                        runBg(result) { PulseEngine.setStealthCalendarMode(applicationContext, enabled) }
                    }
                    "stopPanicLockdown" -> {
                        val args = call.arguments as? Map<*, *>
                        val pin = args?.get("pin") as? String ?: ""
                        runBg(result) { PulseEngine.stopPanicLockdown(applicationContext, pin) }
                    }
                    "triggerTestTelegramAlert" -> {
                        runBg(result) {
                            val (ok, msg) = TelegramNotifier.sendAlert(
                                applicationContext,
                                "✅ SENTINELROOT · ТЕСТ СВЯЗИ\nКанал оповещений владельца активен."
                            )
                            org.json.JSONObject().apply {
                                put("ok", ok)
                                put("message", msg)
                            }.toString()
                        }
                    }
                    "requestRootAndPermissions" -> {
                        runBg(result) { PulseEngine.grantSelfPermissionsViaRoot(applicationContext) }
                    }
                    "openUsageSettings" -> {
                        result.success(openIntentSafe(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)))
                    }
                    "openAlarmSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            result.success(
                                openIntentSafe(
                                    Intent(
                                        Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                        Uri.parse("package:$packageName")
                                    )
                                )
                            )
                        } else {
                            result.success(true)
                        }
                    }
                    "openStorageSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                            result.success(
                                openIntentSafe(
                                    Intent(
                                        Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
                                        Uri.parse("package:$packageName")
                                    )
                                )
                            )
                        } else {
                            result.success(true)
                        }
                    }
                    "openDeviceAdminSettings" -> {
                        val comp = ComponentName(this, SentinelDeviceAdminReceiver::class.java)
                        val i = Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN).apply {
                            putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, comp)
                            putExtra(
                                DevicePolicyManager.EXTRA_ADD_EXPLANATION,
                                "Позволяет фиксировать попытки отключения защиты и выполнять сброс по таймеру."
                            )
                        }
                        result.success(openIntentSafe(i))
                    }
                    "listInstalledApps" -> {
                        runBg(result) { PulseEngine.listInstalledAppsJson(applicationContext) }
                    }
                    "getGuardConfig" -> {
                        runBg(result) { AppGuardEngine.getGuardStatusJson(applicationContext) }
                    }
                    "saveGuardConfig" -> {
                        val payload = call.arguments as? String ?: "{}"
                        runBg(result) { AppGuardEngine.saveGuardConfig(applicationContext, payload) }
                    }
                    "pauseAppGuard" -> {
                        val args = call.arguments as? Map<*, *>
                        val minutes = (args?.get("minutes") as? Number)?.toInt() ?: 15
                        val pin = args?.get("pin") as? String ?: ""
                        runBg(result) { AppGuardEngine.pauseGuard(applicationContext, minutes, pin) }
                    }
                    "resumeAppGuard" -> {
                        runBg(result) {
                            AppGuardEngine.resumeGuard(applicationContext)
                            true
                        }
                    }
                    "restoreHiddenApp" -> {
                        val args = call.arguments as? Map<*, *>
                        val pkg = args?.get("pkg") as? String ?: ""
                        val pin = args?.get("pin") as? String ?: ""
                        runBg(result) { AppGuardEngine.restoreHiddenApp(applicationContext, pkg, pin) }
                    }
                    "clearIntrusionLog" -> {
                        val args = call.arguments as? Map<*, *>
                        val pin = args?.get("pin") as? String ?: ""
                        runBg(result) { AppGuardEngine.clearIntrusionLog(applicationContext, pin) }
                    }
                    "setDisguiseMode" -> {
                        val args = call.arguments as? Map<*, *>
                        val mode = args?.get("mode") as? String ?: "none"
                        runBg(result) { PulseEngine.setDisguiseMode(applicationContext, mode) }
                    }
                    "setSelectedSiren" -> {
                        val args = call.arguments as? Map<*, *>
                        val sirenId = args?.get("sirenId") as? String ?: "classic"
                        runBg(result) { PulseEngine.setSelectedSiren(applicationContext, sirenId) }
                    }
                    "getSelectedSiren" -> {
                        runBg(result) { PulseEngine.getSelectedSiren(applicationContext) }
                    }
                    "hideAppManually" -> {
                        val args = call.arguments as? Map<*, *>
                        val pkg = args?.get("pkg") as? String ?: ""
                        val label = args?.get("label") as? String ?: pkg
                        runBg(result) { AppGuardEngine.hideAppManually(applicationContext, pkg, label) }
                    }
                    "startTestSiren" -> {
                        val args = call.arguments as? Map<*, *>
                        val durationMs = (args?.get("durationMs") as? Number)?.toLong() ?: 4500L
                        val sirenId = args?.get("sirenId") as? String
                        runBg(result) { SirenTester.startTest(applicationContext, durationMs, sirenId) }
                    }
                    "stopTestSiren" -> {
                        runBg(result) {
                            SirenTester.stopTest(applicationContext)
                            true
                        }
                    }
                    "triggerManualPanic" -> {
                        val args = call.arguments as? Map<*, *>
                        val reason = args?.get("reason") as? String ?: "ручная активация тревоги"
                        runBg(result) {
                            PulseEngine.triggerPanicLockdown(applicationContext, 3, reason)
                            true
                        }
                    }
                    "getCurrentLocationText" -> {
                        runBg(result) {
                            LocationBeacon.forceEnableGps(applicationContext)
                            LocationBeacon.getFormattedLocation(applicationContext)
                        }
                    }
                    "listDirectory" -> {
                        val args = call.arguments as? Map<*, *>
                        val path = args?.get("path") as? String ?: "/storage/emulated/0"
                        runBg(result) { PulseEngine.listDirectoryJson(path) }
                    }
                    "toggleAppFirewall" -> {
                        val args = call.arguments as? Map<*, *>
                        val uid = (args?.get("uid") as? Number)?.toInt() ?: 0
                        val pkg = args?.get("pkg") as? String ?: ""
                        val block = args?.get("block") as? Boolean ?: false
                        runBg(result) { PulseEngine.setAppFirewall(applicationContext, uid, pkg, block) }
                    }
                    "toggleAppFreeze" -> {
                        val args = call.arguments as? Map<*, *>
                        val pkg = args?.get("pkg") as? String ?: ""
                        val freeze = args?.get("freeze") as? Boolean ?: false
                        runBg(result) { PulseEngine.setAppFrozen(applicationContext, pkg, freeze) }
                    }
                    "forceStopAndClearCache" -> {
                        val args = call.arguments as? Map<*, *>
                        val pkg = args?.get("pkg") as? String ?: ""
                        runBg(result) { PulseEngine.forceStopAndClearCache(pkg) }
                    }
                    "purgeSystemRamAndCaches" -> {
                        runBg(result) { PulseEngine.purgeSystemRamAndCaches(applicationContext) }
                    }
                    "setAppDailyLimit" -> {
                        val args = call.arguments as? Map<*, *>
                        val pkg = args?.get("pkg") as? String ?: ""
                        val mins = (args?.get("minutes") as? Number)?.toInt() ?: 0
                        runBg(result) { PulseEngine.setAppDailyLimit(applicationContext, pkg, mins) }
                    }
                    "saveAutoWipeConfig" -> {
                        val payload = call.arguments as? String ?: "{}"
                        runBg(result) { PulseEngine.saveWipeConfig(applicationContext, payload) }
                    }
                    "confirmOwnerCheckIn" -> {
                        runBg(result) { PulseEngine.confirmOwnerCheckIn(applicationContext) }
                    }
                    "executeWipeNow" -> {
                        runBg(result) { PulseEngine.executeWipeTargets(applicationContext, mode = "manual") }
                    }
                    "clearWipeLogs" -> {
                        val args = call.arguments as? Map<*, *>
                        val pin = args?.get("pin") as? String ?: ""
                        runBg(result) { PulseEngine.clearWipeLogs(applicationContext, pin) }
                    }
                    "pickFilePath" -> {
                        if (pendingPick != null) {
                            result.error("busy", "Busy", null)
                        } else {
                            try {
                                pendingPick = result
                                val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "*/*"
                                }
                                @Suppress("DEPRECATION")
                                startActivityForResult(i, reqPickFile)
                            } catch (e: Exception) {
                                pendingPick = null
                                result.success(null)
                            }
                        }
                    }
                    "pickFolderPath" -> {
                        if (pendingPick != null) {
                            result.error("busy", "Busy", null)
                        } else {
                            try {
                                pendingPick = result
                                val i = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                                @Suppress("DEPRECATION")
                                startActivityForResult(i, reqPickFolder)
                            } catch (e: Exception) {
                                pendingPick = null
                                result.success(null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun openIntentSafe(intent: Intent): Boolean {
        return try {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun resolveSafPath(uri: Uri, isTree: Boolean): String? {
        try {
            if ("file".equals(uri.scheme, ignoreCase = true)) {
                return uri.path
            }
            val docId = if (isTree) {
                DocumentsContract.getTreeDocumentId(uri)
            } else {
                DocumentsContract.getDocumentId(uri)
            }
            if (docId.startsWith("raw:")) {
                return docId.removePrefix("raw:")
            }
            val split = docId.split(":", limit = 2)
            if (split.size == 2) {
                val type = split[0]
                val rel = split[1]
                when {
                    type.equals("primary", ignoreCase = true) -> {
                        return if (rel.isEmpty()) "/storage/emulated/0" else "/storage/emulated/0/$rel"
                    }
                    type.equals("home", ignoreCase = true) -> {
                        return if (rel.isEmpty()) "/storage/emulated/0/Documents" else "/storage/emulated/0/Documents/$rel"
                    }
                    type.matches(Regex("^[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}$")) -> {
                        return if (rel.isEmpty()) "/storage/$type" else "/storage/$type/$rel"
                    }
                }
            }
            if (!isTree) {
                val c: Cursor? = contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.DATA), null, null, null)
                c?.use {
                    if (it.moveToFirst()) {
                        val idx = it.getColumnIndex(MediaStore.MediaColumns.DATA)
                        if (idx >= 0) {
                            val data = it.getString(idx)
                            if (!data.isNullOrEmpty()) return data
                        }
                    }
                }
            }
        } catch (_: Exception) {}
        return null
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == reqPickFile || requestCode == reqPickFolder) {
            val r = pendingPick
            pendingPick = null
            if (r == null) return
            val uri: Uri? = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null) {
                r.success(null)
                return
            }
            val resolved = resolveSafPath(uri, isTree = (requestCode == reqPickFolder))
            r.success(resolved)
        }
    }
}
EOF_KT_MAIN

# ── PulseEngine.kt + Receivers + Services ──
cat > "$KDIR/PulseEngine.kt" << 'EOF_KT_ENGINE'
package __PKG__

import android.app.ActivityManager
import android.app.AlarmManager
import android.app.AppOpsManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.admin.DeviceAdminReceiver
import android.app.admin.DevicePolicyManager
import android.app.usage.NetworkStats
import android.app.usage.NetworkStatsManager
import android.app.usage.UsageStatsManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.ConnectivityManager
import android.net.TrafficStats
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Environment
import android.os.IBinder
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock
import android.util.Base64
import android.util.LruCache
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.security.SecureRandom
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec

enum class PinResult { OWNER, DURESS, WRONG }

object PulseEngine {
    private const val ROOT_STATE_PATH = "/data/local/tmp/sentinelroot_power_state.json"
    private const val SELFDESTRUCT_ROOT_PATH = "/data/local/tmp/sentinelroot_selfdestruct.json"
    private const val PANIC_ROOT_PATH = "/data/local/tmp/panic.state"
    private const val LOCAL_PANIC_NAME = "panic.state"
    private const val ERROR_LOG_PATH = "sentinelroot_errors.log"
    private const val LOCAL_STATE_NAME = "sentinelroot_power_state.json"
    private const val WIPE_STATE_NAME = "sentinelroot_wipe_state.json"
    private const val RULES_STATE_NAME = "sentinelroot_rules_state.json"
    private const val SEC_PREFS = "sentinelroot_sec_prefs"
    private const val MAX_WIPE_LOGS = 100

    private val CRITICAL_SYSTEM_PKGS = setOf(
        "android",
        "com.android.systemui",
        "com.android.settings",
        "com.android.phone",
        "com.android.shell",
        "com.google.android.gms"
    )

    private var cachedHasRoot: Boolean = false
    private var cachedRootAtMs: Long = 0L
    private var lastErrorLogFile: File? = null
    private val iconCache = LruCache<String, String>(120)

    fun logError(msg: String) {
        try {
            val ts = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())
            val line = "[$ts] $msg\n"
            val f = lastErrorLogFile ?: File("/data/local/tmp/sentinelroot_errors.log")
            if (f.exists() && f.length() > 256 * 1024L) {
                f.writeText(line)
            } else {
                f.appendText(line)
            }
        } catch (_: Exception) {}
    }

    // Безопасный вызов su без pipe-deadlock: читаем stdout и stderr в отдельных потоках ДО waitFor
    fun runSu(cmd: String, timeoutSec: Long = 8L): Pair<Boolean, String> {
        return try {
            val proc = Runtime.getRuntime().exec(arrayOf("su", "-c", cmd))
            val outBuf = StringBuilder()
            val errBuf = StringBuilder()
            val tOut = Thread {
                try {
                    proc.inputStream.bufferedReader().use { r ->
                        val buf = CharArray(4096)
                        while (true) {
                            val n = r.read(buf)
                            if (n <= 0) break
                            if (outBuf.length < 131072) outBuf.append(buf, 0, n)
                        }
                    }
                } catch (_: Exception) {}
            }
            val tErr = Thread {
                try {
                    proc.errorStream.bufferedReader().use { r ->
                        val buf = CharArray(4096)
                        while (true) {
                            val n = r.read(buf)
                            if (n <= 0) break
                            if (errBuf.length < 65536) errBuf.append(buf, 0, n)
                        }
                    }
                } catch (_: Exception) {}
            }
            tOut.isDaemon = true
            tErr.isDaemon = true
            tOut.start()
            tErr.start()

            val completed = proc.waitFor(timeoutSec, TimeUnit.SECONDS)
            if (!completed) {
                proc.destroyForcibly()
                logError("runSu timeout (${timeoutSec}s): ${cmd.take(120)}")
                return Pair(false, "timeout")
            }
            tOut.join(1000)
            tErr.join(1000)
            val combined = (outBuf.toString() + "\n" + errBuf.toString()).trim()
            Pair(proc.exitValue() == 0, combined)
        } catch (e: Exception) {
            logError("runSu exception: ${e.message}")
            Pair(false, e.message ?: "no_root")
        }
    }

    fun hasRootAccess(force: Boolean = false): Boolean {
        val now = System.currentTimeMillis()
        if (!force && cachedRootAtMs > 0L && now - cachedRootAtMs < 30_000L) {
            return cachedHasRoot
        }
        val (ok, out) = runSu("id", timeoutSec = 4L)
        cachedHasRoot = ok && out.contains("uid=0")
        cachedRootAtMs = now
        return cachedHasRoot
    }

    // PBKDF2-хеширование (10000 итераций, соль 16 случайных байт) + constant-time сравнение
    fun hashPinPbkdf2(pin: String, saltBytes: ByteArray? = null): String {
        val salt = saltBytes ?: ByteArray(16).also { SecureRandom().nextBytes(it) }
        val spec = PBEKeySpec(pin.toCharArray(), salt, 10000, 256)
        val skf = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
        val hash = skf.generateSecret(spec).encoded
        val saltHex = salt.joinToString("") { "%02x".format(it) }
        val hashHex = hash.joinToString("") { "%02x".format(it) }
        return "$saltHex:$hashHex"
    }

    private fun hexToBytes(hex: String): ByteArray? {
        if (hex.isEmpty() || hex.length % 2 != 0) return null
        return try {
            ByteArray(hex.length / 2) { i ->
                hex.substring(i * 2, i * 2 + 2).toInt(16).toByte()
            }
        } catch (_: Exception) {
            null
        }
    }

    fun verifyPinPbkdf2(pin: String, stored: String): Boolean {
        val parts = stored.split(":")
        if (parts.size != 2) return false
        val salt = hexToBytes(parts[0]) ?: return false
        val expectedHash = hexToBytes(parts[1]) ?: return false
        return try {
            val spec = PBEKeySpec(pin.toCharArray(), salt, 10000, 256)
            val skf = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
            val actualHash = skf.generateSecret(spec).encoded
            MessageDigest.isEqual(actualHash, expectedHash)
        } catch (_: Exception) {
            false
        }
    }

    private fun ensurePinHashesInitialized(ctx: Context) {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        val ed = sp.edit()
        var changed = false
        if (!sp.contains("owner_pin_hash")) {
            ed.putString("owner_pin_hash", hashPinPbkdf2("9058"))
            changed = true
        }
        if (!sp.contains("duress_pin_hash")) {
            ed.putString("duress_pin_hash", hashPinPbkdf2("9999"))
            changed = true
        }
        if (!sp.contains("pc_pin_hash")) {
            ed.putString("pc_pin_hash", hashPinPbkdf2("9058"))
            changed = true
        }
        if (changed) ed.apply()
    }

    fun verifyPin(ctx: Context, pin: String): PinResult {
        ensurePinHashesInitialized(ctx)
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        val clean = pin.trim()
        if (clean.isEmpty()) return PinResult.WRONG
        val ownerHash = sp.getString("owner_pin_hash", "") ?: ""
        val duressHash = sp.getString("duress_pin_hash", "") ?: ""
        if (duressHash.isNotEmpty() && verifyPinPbkdf2(clean, duressHash)) {
            return PinResult.DURESS
        }
        if (ownerHash.isNotEmpty() && verifyPinPbkdf2(clean, ownerHash)) {
            resetPanicCounter(ctx)
            return PinResult.OWNER
        }
        return PinResult.WRONG
    }

    fun verifyPcPin(ctx: Context, pin: String): Boolean {
        ensurePinHashesInitialized(ctx)
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        val clean = pin.trim()
        if (clean.isEmpty()) return false
        val pcHash = sp.getString("pc_pin_hash", "") ?: ""
        val ownerHash = sp.getString("owner_pin_hash", "") ?: ""
        return (pcHash.isNotEmpty() && verifyPinPbkdf2(clean, pcHash)) ||
                (ownerHash.isNotEmpty() && verifyPinPbkdf2(clean, ownerHash))
    }

    // МОДУЛЬ 5: Тихий Wipe (перезапись случайными данными блоками по 64 КБ + точный размер + mtime)
    fun silentWipeFile(file: File): Boolean {
        val safePath = file.absolutePath.replace("'", "'\\''")
        return try {
            if (file.exists() && file.isFile && file.canWrite()) {
                val origSize = file.length()
                val origMtime = file.lastModified()
                if (origSize > 0L) {
                    val rng = SecureRandom()
                    val buf = ByteArray(65536)
                    FileOutputStream(file, false).use { fos ->
                        var remaining = origSize
                        while (remaining > 0L) {
                            val toWrite = minOf(remaining, buf.size.toLong()).toInt()
                            rng.nextBytes(buf)
                            fos.write(buf, 0, toWrite)
                            remaining -= toWrite
                        }
                        fos.flush()
                        try {
                            fos.fd.sync()
                        } catch (_: Exception) {}
                    }
                }
                file.setLastModified(origMtime)
                true
            } else {
                silentWipeFileRoot(safePath)
            }
        } catch (e: Exception) {
            logError("silentWipeFile fallback to root for ${file.absolutePath}: ${e.message}")
            silentWipeFileRoot(safePath)
        }
    }

    private fun silentWipeFileRoot(safePath: String): Boolean {
        val script = """
            if [ ! -f '$safePath' ]; then exit 1; fi
            SZ=${'$'}(stat -c %s '$safePath' 2>/dev/null || wc -c < '$safePath' 2>/dev/null || echo 0)
            MT=${'$'}(stat -c %Y '$safePath' 2>/dev/null || echo "")
            FULL=${'$'}((SZ / 65536))
            REM=${'$'}((SZ % 65536))
            if [ "${'$'}FULL" -gt 0 ]; then
              dd if=/dev/urandom of='$safePath' bs=65536 count=${'$'}FULL conv=notrunc 2>/dev/null || exit 1
            fi
            if [ "${'$'}REM" -gt 0 ]; then
              OFFSET=${'$'}((FULL * 65536))
              dd if=/dev/urandom of='$safePath' bs=1 seek=${'$'}OFFSET count=${'$'}REM conv=notrunc 2>/dev/null || exit 1
            fi
            sync
            if [ -n "${'$'}MT" ]; then
              touch -d "@${'$'}MT" '$safePath' 2>/dev/null || true
            fi
            exit 0
        """.trimIndent()
        val (ok, _) = runSu(script, timeoutSec = 120L)
        return ok
    }

    fun silentWipeDirectory(dir: File): Boolean {
        val files = try {
            if (dir.exists()) dir.listFiles() else null
        } catch (_: Exception) {
            null
        }
        if (files != null) {
            var allOk = true
            for (child in files) {
                if (child.name == ".nomedia") continue
                if (child.isDirectory) {
                    if (!silentWipeDirectory(child)) allOk = false
                } else {
                    if (!silentWipeFile(child)) allOk = false
                }
            }
            return allOk
        }
        val safeDir = dir.absolutePath.replace("'", "'\\''")
        val (okList, out) = runSu("find '$safeDir' -type f ! -name '.nomedia' 2>/dev/null", timeoutSec = 15L)
        if (!okList || out.isEmpty()) return false
        var allOk = true
        for (line in out.lines()) {
            val path = line.trim()
            if (path.isEmpty()) continue
            if (!silentWipeFileRoot(path.replace("'", "'\\''"))) allOk = false
        }
        return allOk
    }

    private fun scheduleExactOrFallback(am: AlarmManager, triggerAtMs: Long, pi: PendingIntent) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (am.canScheduleExactAlarms()) {
                    am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
                } else {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
                }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
            } else {
                am.set(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
            }
        } catch (e: Exception) {
            logError("Alarm schedule fallback error: ${e.message}")
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
                } else {
                    am.set(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)
                }
            } catch (_: Exception) {}
        }
    }

    // МОДУЛЬ 4: Отложенное самоуничтожение через 25 минут
    fun scheduleSelfDestruct(ctx: Context, delayMs: Long = 25L * 60_000L): Boolean {
        val targetTs = System.currentTimeMillis() + delayMs
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        sp.edit().putLong("self_destruct_at", targetTs).apply()
        val marker = JSONObject().apply {
            put("selfDestructAt", targetTs)
            put("scheduledAt", System.currentTimeMillis())
        }.toString()
        writeAtomicFile(File(ctx.filesDir, "selfdestruct.json"), marker)
        try {
            val safe = marker.replace("'", "")
            runSu("echo '$safe' > $SELFDESTRUCT_ROOT_PATH 2>/dev/null || true", timeoutSec = 3L)
        } catch (_: Exception) {}
        return try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val i = Intent(ctx, SelfDestructReceiver::class.java).apply {
                action = "sentinelroot.SELFDESTRUCT_TICK"
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val pi = PendingIntent.getBroadcast(ctx, 9944, i, flags)
            scheduleExactOrFallback(am, targetTs, pi)
            true
        } catch (e: Exception) {
            logError("scheduleSelfDestruct alarm error: ${e.message}")
            false
        }
    }

    fun getSelfDestructAt(ctx: Context): Long {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        var ts = sp.getLong("self_destruct_at", 0L)
        if (ts <= 0L) {
            for (f in listOf(File(ctx.filesDir, "selfdestruct.json"), File(SELFDESTRUCT_ROOT_PATH))) {
                try {
                    if (f.exists()) {
                        ts = JSONObject(f.readText()).optLong("selfDestructAt", 0L)
                        if (ts > 0L) break
                    }
                } catch (_: Exception) {}
            }
        }
        return ts
    }

    fun cancelSelfDestruct(ctx: Context, pin: String): Boolean {
        if (verifyPin(ctx, pin) != PinResult.OWNER) return false
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        sp.edit().putLong("self_destruct_at", 0L).apply()
        try { File(ctx.filesDir, "selfdestruct.json").delete() } catch (_: Exception) {}
        runSu("rm -f $SELFDESTRUCT_ROOT_PATH 2>/dev/null || true", timeoutSec = 3L)
        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val i = Intent(ctx, SelfDestructReceiver::class.java).apply {
                action = "sentinelroot.SELFDESTRUCT_TICK"
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val pi = PendingIntent.getBroadcast(ctx, 9944, i, flags)
            am.cancel(pi)
        } catch (_: Exception) {}
        return true
    }

    // МОДУЛЬ 7 и 9: Блокировка USB / ADB / MTP
    fun applyUsbLockdown(ctx: Context) {
        val cmds = listOf(
            "setprop sys.usb.config none",
            "settings put global adb_enabled 0",
            "settings put global adb_wifi_enabled 0",
            "settings put global development_settings_enabled 0",
            "stop adbd"
        ).joinToString("; ")
        runSu(cmds)
    }

    private fun hasListeningAdbPort(): Boolean {
        val targets = setOf("15B3", "13AD") // 5555, 5037
        val files = listOf("/proc/net/tcp", "/proc/net/tcp6")
        val content = StringBuilder()
        var readAny = false
        for (p in files) {
            try {
                val f = File(p)
                if (f.exists() && f.canRead()) {
                    content.append(f.readText()).append('\n')
                    readAny = true
                }
            } catch (_: Exception) {}
        }
        if (!readAny && hasRootAccess()) {
            val (ok, out) = runSu("cat /proc/net/tcp /proc/net/tcp6 2>/dev/null", timeoutSec = 3L)
            if (ok) content.append(out)
        }
        for (line in content.toString().lines()) {
            val parts = line.trim().split(Regex("\\s+"))
            if (parts.size < 4) continue
            val state = parts[3]
            if (state != "0A") continue // Только состояние LISTEN
            val localPort = parts[1].substringAfter(":", "").uppercase()
            if (localPort in targets) return true
        }
        return false
    }

    fun checkAdbPortsAndEnforce(ctx: Context) {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        val exp = sp.getLong("usb_perm_expires_at", 0L)
        if (exp > System.currentTimeMillis()) return
        if (hasListeningAdbPort()) {
            applyUsbLockdown(ctx)
            Thread {
                TelegramNotifier.sendUsbAlert(ctx, "Обнаружен открытый порт отладки ADB (5555/5037).")
            }.start()
            recordTamperAttemptWithCooldown(ctx, "Открытый порт ADB (5555/5037)")
        }
    }

    fun isUsbDataConnected(ctx: Context, intent: Intent?): Boolean {
        val action = intent?.action ?: ""
        if (action == "android.hardware.usb.action.USB_STATE") {
            val nonNull = intent ?: return false
            return nonNull.getBooleanExtra("connected", false) &&
                    !nonNull.getBooleanExtra("host_connected", false)
        }
        if (action == "android.hardware.usb.action.USB_DEVICE_ATTACHED") {
            return true
        }
        // Для ACTION_POWER_CONNECTED проверяем, что это именно USB, а не обычная розетка (AC)
        val batIntent = try {
            ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        } catch (_: Exception) {
            null
        }
        val plugged = batIntent?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0
        return plugged == BatteryManager.BATTERY_PLUGGED_USB
    }

    fun grantUsbAccess(ctx: Context, durationMin: Int, pin: String): Boolean {
        if (!verifyPcPin(ctx, pin)) {
            recordTamperAttemptWithCooldown(ctx, "Неверный PC-Access-PIN", cooldownMs = 3_000L)
            return false
        }
        val expiresAt = System.currentTimeMillis() + durationMin.coerceIn(1, 180) * 60_000L
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        sp.edit().putLong("usb_perm_expires_at", expiresAt).apply()

        val cmds = listOf(
            "setprop sys.usb.config mtp,adb",
            "settings put global development_settings_enabled 1",
            "settings put global adb_enabled 1",
            "start adbd"
        ).joinToString("; ")
        runSu(cmds)

        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val i = Intent(ctx, UsbGuardReceiver::class.java).apply {
                action = "sentinelroot.USB_REVOKE_TICK"
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val pi = PendingIntent.getBroadcast(ctx, 9955, i, flags)
            scheduleExactOrFallback(am, expiresAt, pi)
        } catch (_: Exception) {}
        return true
    }

    fun revokeUsbAccess(ctx: Context, notifyTelegram: Boolean = true) {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        sp.edit().putLong("usb_perm_expires_at", 0L).apply()
        applyUsbLockdown(ctx)
        if (notifyTelegram) {
            val hhmm = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date())
            Thread {
                TelegramNotifier.sendAlert(ctx, "🔒 USB-доступ закрыт автоматически в $hhmm.")
            }.start()
        }
    }

    private fun isPanicMarkerPresent(ctx: Context): Boolean {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        return sp.getBoolean("panic_active", false) ||
                File(ctx.filesDir, LOCAL_PANIC_NAME).exists() ||
                File(PANIC_ROOT_PATH).exists()
    }

    fun getUsbStatusJson(ctx: Context): String {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        val exp = sp.getLong("usb_perm_expires_at", 0L)
        val now = System.currentTimeMillis()
        val permitted = exp > now
        val stealth = sp.getBoolean("stealth_calendar_enabled", false)
        val panicCount = sp.getInt("panic_counter", 0)
        val panicActive = isPanicMarkerPresent(ctx)
        val sdAt = getSelfDestructAt(ctx)
        return JSONObject().apply {
            put("permitted", permitted)
            put("expiresAtTs", exp)
            put("stealthCalendarEnabled", stealth)
            put("panicAttempts", panicCount)
            put("panicActive", panicActive)
            put("selfDestructAtTs", sdAt)
        }.toString()
    }

    private val VALID_SIRENS = setOf("classic", "pulsar", "airraid", "strobe", "combo")

    fun setSelectedSiren(ctx: Context, sirenId: String): Boolean {
        val clean = if (sirenId in VALID_SIRENS) sirenId else "classic"
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        sp.edit().putString("selected_siren", clean).apply()
        return true
    }

    fun getSelectedSiren(ctx: Context): String {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        val raw = sp.getString("selected_siren", "classic") ?: "classic"
        return if (raw in VALID_SIRENS) raw else "classic"
    }

    fun resolveSirenAssetPath(ctx: Context, sirenId: String? = null): String {
        val id = if (sirenId != null && sirenId in VALID_SIRENS) sirenId else getSelectedSiren(ctx)
        return "flutter_assets/assets/sirens/siren_$id.wav"
    }

    // Безопасное переключение между 3 alias: MainAlias, CalendarAlias, CalculatorAlias (всегда ровно 1 иконка!)
    fun setDisguiseMode(ctx: Context, mode: String): Boolean {
        val clean = when (mode) {
            "calendar" -> "calendar"
            "calculator" -> "calculator"
            else -> "none"
        }
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        sp.edit()
            .putString("disguise_mode", clean)
            .putBoolean("stealth_calendar_enabled", clean == "calendar")
            .apply()
        return try {
            val pm = ctx.packageManager
            val mainAlias = ComponentName(ctx, "${ctx.packageName}.MainAlias")
            val calAlias = ComponentName(ctx, "${ctx.packageName}.CalendarAlias")
            val calcAlias = ComponentName(ctx, "${ctx.packageName}.CalculatorAlias")

            val target = when (clean) {
                "calendar" -> calAlias
                "calculator" -> calcAlias
                else -> mainAlias
            }
            pm.setComponentEnabledSetting(
                target,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )
            for (other in listOf(mainAlias, calAlias, calcAlias)) {
                if (other != target) {
                    pm.setComponentEnabledSetting(
                        other,
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                }
            }
            true
        } catch (e: Exception) {
            logError("setDisguiseMode error: ${e.message}")
            false
        }
    }

    fun setStealthCalendarMode(ctx: Context, enabled: Boolean): Boolean {
        return setDisguiseMode(ctx, if (enabled) "calendar" else "none")
    }

    // МОДУЛЬ 8: Счётчик попыток с cooldown (чтобы дребезг кабеля не запускал Panic мгновенно)
    fun recordTamperAttemptWithCooldown(ctx: Context, reason: String, cooldownMs: Long = 30_000L) {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val lastAt = sp.getLong("last_tamper_ts", 0L)
        if (cooldownMs > 0L && now - lastAt < cooldownMs) return

        val count = sp.getInt("panic_counter", 0) + 1
        val hist = try {
            JSONArray(sp.getString("panic_history", "[]") ?: "[]")
        } catch (_: Exception) {
            JSONArray()
        }
        hist.put(JSONObject().apply {
            put("ts", now)
            put("reason", reason)
        })
        while (hist.length() > 30) hist.remove(0)
        sp.edit()
            .putLong("last_tamper_ts", now)
            .putInt("panic_counter", count)
            .putString("panic_history", hist.toString())
            .apply()
        if (count >= 3) {
            triggerPanicLockdown(ctx, count, reason)
        }
    }

    fun resetPanicCounter(ctx: Context) {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        sp.edit()
            .putInt("panic_counter", 0)
            .putBoolean("panic_active", false)
            .putLong("last_tamper_ts", 0L)
            .apply()
        try { File(ctx.filesDir, LOCAL_PANIC_NAME).delete() } catch (_: Exception) {}
    }

    private fun savePrePanicSettings(ctx: Context) {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        if (sp.contains("pre_panic_saved")) return
        val (_, brightnessOut) = runSu("settings get system screen_brightness", timeoutSec = 2L)
        val (_, modeOut) = runSu("settings get system screen_brightness_mode", timeoutSec = 2L)
        val (_, locOut) = runSu("settings get secure location_mode", timeoutSec = 2L)
        val (_, btOut) = runSu("settings get global bluetooth_on", timeoutSec = 2L)
        sp.edit()
            .putBoolean("pre_panic_saved", true)
            .putString("pre_panic_brightness", brightnessOut.trim().ifEmpty { "128" })
            .putString("pre_panic_brightness_mode", modeOut.trim().ifEmpty { "1" })
            .putString("pre_panic_location", locOut.trim().ifEmpty { "3" })
            .putString("pre_panic_bt", btOut.trim().ifEmpty { "0" })
            .apply()
    }

    fun triggerPanicLockdown(ctx: Context, attempts: Int, reason: String = "превышен лимит попыток", launchLock: Boolean = true) {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        sp.edit().putBoolean("panic_active", true).apply()
        writeAtomicFile(File(ctx.filesDir, LOCAL_PANIC_NAME), "ACTIVE")
        Thread {
            savePrePanicSettings(ctx)
            runSu("echo ACTIVE > $PANIC_ROOT_PATH 2>/dev/null || true", timeoutSec = 3L)
            // Принудительно включаем геолокацию (GPS) и держим сеть активной для отправки координат в Telegram!
            LocationBeacon.forceEnableGps(ctx)
            val coords = LocationBeacon.getFormattedLocation(ctx)
            val cmds = listOf(
                "settings put global airplane_mode_on 0",
                "settings put global mobile_data 1",
                "svc wifi enable",
                "svc data enable",
                "settings put secure location_mode 3",
                "cmd location set-location-enabled true 2>/dev/null || true",
                "settings put system screen_brightness 255",
                "settings put system screen_brightness_mode 0"
            ).joinToString("; ")
            runSu(cmds, timeoutSec = 10L)
            TelegramNotifier.sendAlert(
                ctx,
                buildString {
                    appendLine("🚨 SENTINELROOT · ТРЕВОГА (PANIC LOCKDOWN)")
                    appendLine("Причина: $reason")
                    appendLine("Попыток: $attempts")
                    appendLine("Модель: ${Build.MODEL}")
                    appendLine("Геолокация: $coords")
                    append("GPS заблокирован во включённом режиме. Все приложения заблокированы до ввода PIN владельца.")
                }
            )
        }.start()

        try {
            val svcIntent = Intent(ctx, PanicService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ctx.startForegroundService(svcIntent)
            } else {
                ctx.startService(svcIntent)
            }
        } catch (e: Exception) {
            logError("triggerPanicLockdown service start error: ${e.message}")
        }
        AppGuardEngine.ensureServiceRunningIfNeeded(ctx)
        if (launchLock) {
            AppGuardEngine.launchLockScreen(ctx, mode = "PANIC", pkg = "", label = "Телефон заблокирован")
        }
    }

    fun stopPanicLockdown(ctx: Context, pin: String): Boolean {
        if (verifyPin(ctx, pin) != PinResult.OWNER) return false
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        val prevBright = sp.getString("pre_panic_brightness", "128") ?: "128"
        val prevBrightMode = sp.getString("pre_panic_brightness_mode", "1") ?: "1"
        val prevLoc = sp.getString("pre_panic_location", "3") ?: "3"
        val prevBt = sp.getString("pre_panic_bt", "0") ?: "0"
        sp.edit().remove("pre_panic_saved").apply()
        resetPanicCounter(ctx)
        AppGuardEngine.resetAllAttemptCounters()

        val restoreCmds = buildString {
            append("rm -f $PANIC_ROOT_PATH 2>/dev/null || true; ")
            append("settings put global airplane_mode_on 0; ")
            append("settings put global mobile_data 1; ")
            append("svc wifi enable; svc data enable; ")
            append("settings put secure location_mode $prevLoc; ")
            append("settings put system screen_brightness $prevBright; ")
            append("settings put system screen_brightness_mode $prevBrightMode; ")
            if (prevBt == "1") append("svc bluetooth enable; ")
            append("svc nfc enable 2>/dev/null || true")
        }
        runSu(restoreCmds, timeoutSec = 10L)
        try {
            ctx.stopService(Intent(ctx, PanicService::class.java))
        } catch (_: Exception) {}
        Thread {
            TelegramNotifier.sendAlert(
                ctx,
                "✅ SENTINELROOT · ТРЕВОГА СНЯТА\nВладелец ввёл правильный PIN. Все функции возвращены в штатный режим."
            )
        }.start()
        return true
    }

    fun hasUsageStatsPermission(ctx: Context): Boolean {
        return try {
            val appOps = ctx.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    ctx.packageName
                )
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    ctx.packageName
                )
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (_: Exception) {
            false
        }
    }

    private fun canScheduleExactAlarm(ctx: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            am?.canScheduleExactAlarms() == true
        } else {
            true
        }
    }

    private fun hasAllFilesAccess(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            true
        }
    }

    private fun isDeviceAdminActive(ctx: Context): Boolean {
        return try {
            val dpm = ctx.getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
            val comp = ComponentName(ctx, SentinelDeviceAdminReceiver::class.java)
            dpm?.isAdminActive(comp) == true
        } catch (_: Exception) {
            false
        }
    }

    fun getDiagnosticsJson(ctx: Context): String {
        val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
        return JSONObject().apply {
            put("hasRoot", hasRootAccess())
            put("hasUsagePerm", hasUsageStatsPermission(ctx))
            put("canExactAlarm", canScheduleExactAlarm(ctx))
            put("hasStoragePerm", hasAllFilesAccess())
            put("isDeviceAdmin", isDeviceAdminActive(ctx))
            put("telegramConfigured", TelegramNotifier.isConfigured(ctx))
            put("stealthEnabled", sp.getBoolean("stealth_calendar_enabled", false))
            put("panicActive", isPanicMarkerPresent(ctx))
            put("panicAttempts", sp.getInt("panic_counter", 0))
            put("selfDestructAtTs", getSelfDestructAt(ctx))
            put("androidSdk", Build.VERSION.SDK_INT)
            put("deviceModel", Build.MODEL)
        }.toString()
    }

    fun getAppIconBase64(ctx: Context, pkg: String): String {
        if (pkg.isEmpty()) return ""
        iconCache.get(pkg)?.let { return it }
        return try {
            val d: Drawable = ctx.packageManager.getApplicationIcon(pkg)
            val size = 48
            val bmp = if (d is BitmapDrawable && d.bitmap != null) {
                Bitmap.createScaledBitmap(d.bitmap, size, size, true)
            } else {
                val b = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
                val c = Canvas(b)
                d.setBounds(0, 0, size, size)
                d.draw(c)
                b
            }
            val bos = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.PNG, 85, bos)
            val encoded = Base64.encodeToString(bos.toByteArray(), Base64.NO_WRAP)
            iconCache.put(pkg, encoded)
            encoded
        } catch (_: Exception) {
            ""
        }
    }

    fun grantSelfPermissionsViaRoot(ctx: Context): Boolean {
        val pkg = ctx.packageName
        val cmds = listOf(
            "appops set $pkg GET_USAGE_STATS allow",
            "appops set $pkg MANAGE_EXTERNAL_STORAGE allow 2>/dev/null || true",
            "appops set $pkg SCHEDULE_EXACT_ALARM allow 2>/dev/null || true",
            "appops set $pkg USE_EXACT_ALARM allow 2>/dev/null || true",
            "appops set $pkg SYSTEM_ALERT_WINDOW allow 2>/dev/null || true",
            "pm grant $pkg android.permission.PACKAGE_USAGE_STATS 2>/dev/null || true",
            "pm grant $pkg android.permission.READ_PHONE_STATE 2>/dev/null || true",
            "pm grant $pkg android.permission.POST_NOTIFICATIONS 2>/dev/null || true",
            "pm grant $pkg android.permission.READ_EXTERNAL_STORAGE 2>/dev/null || true",
            "pm grant $pkg android.permission.WRITE_EXTERNAL_STORAGE 2>/dev/null || true",
            "pm grant $pkg android.permission.ACCESS_FINE_LOCATION 2>/dev/null || true",
            "pm grant $pkg android.permission.ACCESS_COARSE_LOCATION 2>/dev/null || true",
            "pm grant $pkg android.permission.ACCESS_BACKGROUND_LOCATION 2>/dev/null || true",
            "dumpsys deviceidle whitelist +$pkg 2>/dev/null || true"
        ).joinToString(" && ")
        val (ok, _) = runSu(cmds, timeoutSec = 10L)
        cachedRootAtMs = 0L
        return ok || hasUsageStatsPermission(ctx)
    }

    fun forceStopAndClearCache(pkg: String): Boolean {
        val safePkg = pkg.replace(Regex("[^A-Za-z0-9_.]"), "")
        if (safePkg.isEmpty()) return false
        val (ok, _) = runSu("am force-stop $safePkg && rm -rf /data/data/$safePkg/cache/* /data/data/$safePkg/code_cache/* 2>/dev/null || true")
        return ok
    }

    fun purgeSystemRamAndCaches(ctx: Context): String {
        val (beforeTotal, beforeUsed) = getRamInfoMb(ctx)
        val hasRoot = hasRootAccess()
        if (!hasRoot) {
            return "Нет Root-доступа: системные кэши и drop_caches недоступны (ОЗУ: $beforeUsed/$beforeTotal МБ)"
        }
        runSu("pm trim-caches 999G 2>/dev/null; sync; echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true", timeoutSec = 12L)
        val (_, afterUsed) = getRamInfoMb(ctx)
        val freed = (beforeUsed - afterUsed).coerceAtLeast(0)
        return if (freed > 0) {
            "Готово: $beforeUsed МБ → $afterUsed МБ (освобождено $freed МБ из $beforeTotal МБ)"
        } else {
            "Кэши очищены, буферы сброшены (занято $afterUsed МБ из $beforeTotal МБ)"
        }
    }

    fun getRamInfoMb(ctx: Context): Pair<Int, Int> {
        return try {
            val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val mi = ActivityManager.MemoryInfo()
            am.getMemoryInfo(mi)
            val totalMb = (mi.totalMem / (1024 * 1024)).toInt().coerceAtLeast(1024)
            val availMb = (mi.availMem / (1024 * 1024)).toInt()
            val usedMb = (totalMb - availMb).coerceAtLeast(0)
            Pair(totalMb, usedMb)
        } catch (_: Exception) {
            Pair(4096, 2048)
        }
    }

    private fun writeAtomicFile(file: File, content: String) {
        try {
            file.parentFile?.mkdirs()
            val tmp = File(file.parentFile, file.name + ".tmp")
            tmp.writeText(content)
            if (!tmp.renameTo(file)) {
                file.writeText(content)
                tmp.delete()
            }
        } catch (_: Exception) {}
    }

    private fun readPowerJson(ctx: Context): JSONObject {
        val localFile = File(ctx.filesDir, LOCAL_STATE_NAME)
        if (localFile.exists()) {
            try { return JSONObject(localFile.readText()) } catch (_: Exception) {}
        }
        val rootFile = File(ROOT_STATE_PATH)
        if (rootFile.exists()) {
            try { return JSONObject(rootFile.readText()) } catch (_: Exception) {}
        }
        return JSONObject()
    }

    private fun writePowerJson(ctx: Context, obj: JSONObject) {
        val str = obj.toString()
        writeAtomicFile(File(ctx.filesDir, LOCAL_STATE_NAME), str)
        try { File(ROOT_STATE_PATH).writeText(str) } catch (_: Exception) {}
    }

    private fun readRulesJson(ctx: Context): JSONObject {
        val f = File(ctx.filesDir, RULES_STATE_NAME)
        if (f.exists()) {
            try { return JSONObject(f.readText()) } catch (_: Exception) {}
        }
        return JSONObject().apply {
            put("blockedNetPkgs", JSONObject())
            put("dailyLimits", JSONObject())
        }
    }

    private fun writeRulesJson(ctx: Context, obj: JSONObject) {
        writeAtomicFile(File(ctx.filesDir, RULES_STATE_NAME), obj.toString())
    }

    fun setAppFirewall(ctx: Context, uid: Int, pkg: String, block: Boolean): Boolean {
        val rules = readRulesJson(ctx)
        val blocked = rules.optJSONObject("blockedNetPkgs") ?: JSONObject()
        if (block) {
            blocked.put(pkg, uid)
            if (uid > 1000) {
                runSu("iptables -C OUTPUT -m owner --uid-owner $uid -j REJECT 2>/dev/null || iptables -I OUTPUT -m owner --uid-owner $uid -j REJECT")
                runSu("ip6tables -C OUTPUT -m owner --uid-owner $uid -j REJECT 2>/dev/null || ip6tables -I OUTPUT -m owner --uid-owner $uid -j REJECT")
                runSu("cmd netpolicy set restrict-background-blacklist $uid true 2>/dev/null || true")
            }
        } else {
            blocked.remove(pkg)
            if (uid > 1000) {
                runSu("iptables -D OUTPUT -m owner --uid-owner $uid -j REJECT 2>/dev/null || true")
                runSu("ip6tables -D OUTPUT -m owner --uid-owner $uid -j REJECT 2>/dev/null || true")
                runSu("cmd netpolicy set restrict-background-blacklist $uid false 2>/dev/null || true")
            }
        }
        rules.put("blockedNetPkgs", blocked)
        writeRulesJson(ctx, rules)
        return true
    }

    fun setAppFrozen(ctx: Context, pkg: String, freeze: Boolean): Boolean {
        val safePkg = pkg.replace(Regex("[^A-Za-z0-9_.]"), "")
        if (safePkg.isEmpty()) return false
        if (freeze && (safePkg == ctx.packageName || safePkg in CRITICAL_SYSTEM_PKGS)) {
            return false
        }
        val cmd = if (freeze) {
            "pm disable-user --user 0 $safePkg || pm hide $safePkg"
        } else {
            "pm enable $safePkg || pm unhide $safePkg"
        }
        val (ok, _) = runSu(cmd)
        return ok
    }

    fun setAppDailyLimit(ctx: Context, pkg: String, minutes: Int): Boolean {
        if (pkg == ctx.packageName || pkg in CRITICAL_SYSTEM_PKGS) return false
        val rules = readRulesJson(ctx)
        val limits = rules.optJSONObject("dailyLimits") ?: JSONObject()
        if (minutes <= 0) limits.remove(pkg) else limits.put(pkg, minutes)
        rules.put("dailyLimits", limits)
        writeRulesJson(ctx, rules)
        return true
    }

    fun enforceDailyLimits(ctx: Context) {
        if (!hasUsageStatsPermission(ctx) || !hasRootAccess()) return
        val rules = readRulesJson(ctx)
        val limits = rules.optJSONObject("dailyLimits") ?: return
        if (limits.length() == 0) return
        val now = System.currentTimeMillis()
        val startMs = periodStartMs("day")
        val usm = ctx.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val agg = try {
            usm.queryAndAggregateUsageStats(startMs, now) ?: emptyMap()
        } catch (_: Exception) {
            emptyMap()
        }
        val pm = ctx.packageManager
        val keys = limits.keys()
        while (keys.hasNext()) {
            val pkg = keys.next()
            val limitMin = limits.optInt(pkg, 0)
            if (limitMin <= 0 || pkg == ctx.packageName || pkg in CRITICAL_SYSTEM_PKGS) continue
            val usageMs = agg[pkg]?.totalTimeInForeground ?: 0L
            if (usageMs >= limitMin * 60_000L) {
                try {
                    val info = pm.getApplicationInfo(pkg, 0)
                    if (info.enabled) {
                        setAppFrozen(ctx, pkg, true)
                    }
                } catch (_: Exception) {}
            }
        }
    }

    fun listDirectoryJson(dirPath: String): String {
        val cleanPath = dirPath.ifEmpty { "/storage/emulated/0" }
        val arr = JSONArray()
        try {
            val dir = File(cleanPath)
            val children = dir.listFiles()
            if (children != null) {
                val sorted = children.sortedWith(
                    compareByDescending<File> { it.isDirectory }.thenBy { it.name.lowercase() }
                )
                for (f in sorted) {
                    val o = JSONObject()
                    o.put("name", f.name)
                    o.put("path", f.absolutePath)
                    o.put("isDir", f.isDirectory)
                    o.put("size", if (f.isFile) f.length() else 0L)
                    o.put("modified", f.lastModified())
                    arr.put(o)
                }
                return arr.toString()
            }
        } catch (_: Exception) {}

        val safe = cleanPath.replace("'", "'\\''")
        val script = "for f in '$safe'/* '$safe'/.*; do b=\"\${f##*/}\"; [ \"\$b\" = \".\" ] || [ \"\$b\" = \"..\" ] || [ ! -e \"\$f\" ] && continue; if [ -d \"\$f\" ]; then t=D; sz=0; else t=F; sz=\$(stat -c %s \"\$f\" 2>/dev/null || echo 0); fi; mt=\$(stat -c %Y \"\$f\" 2>/dev/null || echo 0); printf '%s|%s|%s|%s\\n' \"\$t\" \"\$sz\" \"\$mt\" \"\$b\"; done"
        val (ok, out) = runSu(script, timeoutSec = 10L)
        if (ok && out.isNotEmpty()) {
            val items = mutableListOf<JSONObject>()
            for (line in out.lines()) {
                val parts = line.split("|", limit = 4)
                if (parts.size < 4) continue
                val isDir = parts[0] == "D"
                val size = parts[1].toLongOrNull() ?: 0L
                val mtime = (parts[2].toLongOrNull() ?: 0L) * 1000L
                val name = parts[3]
                val full = if (cleanPath.endsWith("/")) "$cleanPath$name" else "$cleanPath/$name"
                items.add(JSONObject().apply {
                    put("name", name)
                    put("path", full)
                    put("isDir", isDir)
                    put("size", size)
                    put("modified", mtime)
                })
            }
            items.sortWith(
                compareByDescending<JSONObject> { it.optBoolean("isDir") }
                    .thenBy { it.optString("name").lowercase() }
            )
            for (it in items) arr.put(it)
        }
        return arr.toString()
    }

    fun getBatteryStatus(ctx: Context): Pair<Int, Boolean> {
        return try {
            val i = ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            val level = i?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
            val scale = i?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
            val status = i?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
            val charging = status == BatteryManager.BATTERY_STATUS_CHARGING ||
                    status == BatteryManager.BATTERY_STATUS_FULL
            val pct = if (level >= 0 && scale > 0) (level * 100 / scale) else 100
            Pair(pct, charging)
        } catch (_: Exception) {
            Pair(100, false)
        }
    }

    @Synchronized
    fun initAndHeartbeat(ctx: Context, isShutdown: Boolean = false, checkPeriodic: Boolean = true): JSONObject {
        lastErrorLogFile = File(ctx.filesDir, ERROR_LOG_PATH)
        ensurePinHashesInitialized(ctx)
        val now = System.currentTimeMillis()
        val uptimeMs = SystemClock.elapsedRealtime()
        val currentBootTs = now - uptimeMs
        val (batPct, isCharging) = getBatteryStatus(ctx)

        val state = readPowerJson(ctx)
        val firstInstallTs = state.optLong("firstInstallTs", now)
        val prevBootTs = state.optLong("bootTimeTs", 0L)
        val prevUptimeMs = state.optLong("lastUptimeMs", 0L)
        val prevHeartbeatTs = state.optLong("lastHeartbeatTs", 0L)
        val prevBat = state.optInt("lastBatteryPct", batPct)
        var accActiveMs = state.optLong("accumulatedActiveMs", 0L)
        var accOffMs = state.optLong("accumulatedOffMs", 0L)
        val hist = state.optJSONArray("history") ?: JSONArray()

        if (prevBootTs > 0L && kotlin.math.abs(currentBootTs - prevBootTs) > 10_000L) {
            accActiveMs += prevUptimeMs
            val offFrom = if (prevHeartbeatTs > 0L) prevHeartbeatTs else (prevBootTs + prevUptimeMs)
            val offDur = (currentBootTs - offFrom).coerceAtLeast(1000L)
            accOffMs += offDur

            val ev = JSONObject().apply {
                put("offFromTs", offFrom)
                put("onAtTs", currentBootTs)
                put("offDurationMs", offDur)
                put("prevActiveMs", prevUptimeMs)
                put("battery", prevBat)
            }
            val newHist = JSONArray()
            newHist.put(ev)
            for (i in 0 until hist.length().coerceAtMost(49)) {
                newHist.put(hist.get(i))
            }
            state.put("history", newHist)
        } else if (!state.has("history")) {
            state.put("history", hist)
        }

        state.put("firstInstallTs", firstInstallTs)
        state.put("bootTimeTs", currentBootTs)
        state.put("lastUptimeMs", uptimeMs)
        state.put("lastHeartbeatTs", now)
        state.put("lastBatteryPct", batPct)
        state.put("isCharging", isCharging)
        state.put("accumulatedActiveMs", accActiveMs)
        state.put("accumulatedOffMs", accOffMs)
        if (isShutdown) state.put("cleanShutdownTs", now)
        writePowerJson(ctx, state)
        scheduleWatchdogAlarm(ctx)

        if (checkPeriodic) {
            checkAdbPortsAndEnforce(ctx)
            enforceDailyLimits(ctx)
            checkAndRunAutoWipeIfExpired(ctx)
        }
        return state
    }

    fun scheduleWatchdogAlarm(ctx: Context) {
        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val i = Intent(ctx, WatchdogReceiver::class.java).apply {
                action = "sentinelroot.WATCHDOG_TICK"
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val pi = PendingIntent.getBroadcast(ctx, 9910, i, flags)
            val triggerAt = System.currentTimeMillis() + 60_000L
            scheduleExactOrFallback(am, triggerAt, pi)
        } catch (_: Exception) {}
    }

    private fun periodStartMs(period: String): Long {
        val now = System.currentTimeMillis()
        return when (period) {
            "month" -> now - 30L * 24L * 3600_000L
            "year" -> now - 365L * 24L * 3600_000L
            else -> {
                val cal = Calendar.getInstance()
                cal.set(Calendar.HOUR_OF_DAY, 0)
                cal.set(Calendar.MINUTE, 0)
                cal.set(Calendar.SECOND, 0)
                cal.set(Calendar.MILLISECOND, 0)
                cal.timeInMillis
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun queryNetStatsByUid(ctx: Context, startMs: Long, endMs: Long): Pair<Map<Int, Pair<Long, Long>>, Pair<Long, Long>> {
        val perUid = HashMap<Int, Pair<Long, Long>>()
        var totalMob = 0L
        var totalWifi = 0L

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val nsm = ctx.getSystemService(Context.NETWORK_STATS_SERVICE) as? NetworkStatsManager
            try {
                val wifiStats = nsm?.querySummary(ConnectivityManager.TYPE_WIFI, null, startMs, endMs)
                if (wifiStats != null) {
                    val bucket = NetworkStats.Bucket()
                    while (wifiStats.hasNextBucket()) {
                        wifiStats.getNextBucket(bucket)
                        val uid = bucket.uid
                        val bytes = (bucket.rxBytes + bucket.txBytes).coerceAtLeast(0L)
                        totalWifi += bytes
                        val prev = perUid[uid] ?: Pair(0L, 0L)
                        perUid[uid] = Pair(prev.first, prev.second + bytes)
                    }
                    wifiStats.close()
                }
            } catch (_: Exception) {}

            try {
                val mobStats = nsm?.querySummary(ConnectivityManager.TYPE_MOBILE, null, startMs, endMs)
                if (mobStats != null) {
                    val bucket = NetworkStats.Bucket()
                    while (mobStats.hasNextBucket()) {
                        mobStats.getNextBucket(bucket)
                        val uid = bucket.uid
                        val bytes = (bucket.rxBytes + bucket.txBytes).coerceAtLeast(0L)
                        totalMob += bytes
                        val prev = perUid[uid] ?: Pair(0L, 0L)
                        perUid[uid] = Pair(prev.first + bytes, prev.second)
                    }
                    mobStats.close()
                }
            } catch (_: Exception) {}
        }

        if (totalMob == 0L && totalWifi == 0L) {
            val mobRx = TrafficStats.getMobileRxBytes().coerceAtLeast(0L)
            val mobTx = TrafficStats.getMobileTxBytes().coerceAtLeast(0L)
            val totRx = TrafficStats.getTotalRxBytes().coerceAtLeast(0L)
            val totTx = TrafficStats.getTotalTxBytes().coerceAtLeast(0L)
            totalMob = mobRx + mobTx
            totalWifi = ((totRx + totTx) - totalMob).coerceAtLeast(0L)
        }
        return Pair(perUid, Pair(totalMob, totalWifi))
    }

    fun buildDashboardJson(ctx: Context, period: String): String {
        val pState = initAndHeartbeat(ctx, checkPeriodic = false)
        val hasPerm = hasUsageStatsPermission(ctx)
        val hasRoot = hasRootAccess()
        val (ramTotalMb, ramUsedMb) = getRamInfoMb(ctx)
        val now = System.currentTimeMillis()
        val startMs = periodStartMs(period)

        val rules = readRulesJson(ctx)
        val blockedNetPkgs = rules.optJSONObject("blockedNetPkgs") ?: JSONObject()
        val dailyLimits = rules.optJSONObject("dailyLimits") ?: JSONObject()

        val usm = ctx.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val agg: Map<String, android.app.usage.UsageStats> = if (hasPerm) {
            try { usm.queryAndAggregateUsageStats(startMs, now) ?: emptyMap() } catch (_: Exception) { emptyMap() }
        } else {
            emptyMap()
        }

        val (uidTrafficMap, netTotals) = queryNetStatsByUid(ctx, startMs, now)
        val hasExactNetStats = uidTrafficMap.isNotEmpty()
        val pm = ctx.packageManager
        val installed = try {
            pm.getInstalledApplications(0)
        } catch (_: Exception) {
            emptyList<ApplicationInfo>()
        }

        val appsArr = JSONArray()
        var totalScreenMs = 0L

        for (app in installed) {
            val pkg = app.packageName
            val uStat = agg[pkg]
            val usageMs = uStat?.totalTimeInForeground?.coerceAtLeast(0L) ?: 0L
            val lastUsed = uStat?.lastTimeUsed?.coerceAtLeast(0L) ?: 0L

            val uid = app.uid
            val netPair = uidTrafficMap[uid]
            val mobBytes = netPair?.first ?: 0L
            var wifiBytes = netPair?.second ?: 0L
            // Не подмешиваем счётчик TrafficStats с момента загрузки в wifiBytes, если NetworkStatsManager уже дал точные данные
            if (!hasExactNetStats && mobBytes == 0L && wifiBytes == 0L && uid >= 10000) {
                val uidRx = TrafficStats.getUidRxBytes(uid).coerceAtLeast(0L)
                val uidTx = TrafficStats.getUidTxBytes(uid).coerceAtLeast(0L)
                wifiBytes = uidRx + uidTx
            }

            totalScreenMs += usageMs

            val label = try {
                pm.getApplicationLabel(app).toString()
            } catch (_: Exception) {
                pkg
            }
            val isSys = (app.flags and ApplicationInfo.FLAG_SYSTEM) != 0 &&
                    (app.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) == 0

            val item = JSONObject().apply {
                put("pkg", pkg)
                put("name", label)
                put("uid", uid)
                put("usageMs", usageMs)
                put("lastUsed", lastUsed)
                put("mobileBytes", mobBytes)
                put("wifiBytes", wifiBytes)
                put("isSystem", isSys)
                put("isFrozen", !app.enabled)
                put("isNetBlocked", blockedNetPkgs.has(pkg))
                put("dailyLimitMinutes", dailyLimits.optInt(pkg, 0))
            }
            appsArr.put(item)
        }

        val powerOut = JSONObject().apply {
            put("bootTimeTs", pState.optLong("bootTimeTs", now - SystemClock.elapsedRealtime()))
            put("currentUptimeMs", SystemClock.elapsedRealtime())
            put("accumulatedActiveMs", pState.optLong("accumulatedActiveMs", 0L))
            put("accumulatedOffMs", pState.optLong("accumulatedOffMs", 0L))
            put("firstInstallTs", pState.optLong("firstInstallTs", now))
            put("lastHeartbeatTs", pState.optLong("lastHeartbeatTs", now))
            put("batteryPct", pState.optInt("lastBatteryPct", 100))
            put("isCharging", pState.optBoolean("isCharging", false))
            put("hasRoot", hasRoot)
            put("hasUsagePerm", hasPerm)
            put("ramTotalMb", ramTotalMb)
            put("ramUsedMb", ramUsedMb)
            put("history", pState.optJSONArray("history") ?: JSONArray())
        }

        val wipeSafe = readWipeJson(ctx)
        // Никогда не отправляем сырые PIN и botToken обратно в общий дашборд
        wipeSafe.put("telegramConfigured", TelegramNotifier.isConfigured(ctx))
        wipeSafe.remove("telegramBotToken")
        wipeSafe.remove("ownerPin")
        wipeSafe.remove("duressPin")
        wipeSafe.remove("pcAccessPin")

        return JSONObject().apply {
            put("power", powerOut)
            put("apps", appsArr)
            put("totalScreenMs", totalScreenMs)
            put("totalMobileBytes", netTotals.first)
            put("totalWifiBytes", netTotals.second)
            put("wipe", wipeSafe)
        }.toString()
    }

    fun listInstalledAppsJson(ctx: Context): String {
        val pm = ctx.packageManager
        val list = try {
            pm.getInstalledApplications(0)
        } catch (_: Exception) {
            emptyList<ApplicationInfo>()
        }
        val arr = JSONArray()
        for (app in list) {
            if (app.packageName == ctx.packageName) continue
            val isSys = (app.flags and ApplicationInfo.FLAG_SYSTEM) != 0 &&
                    (app.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP) == 0
            val label = try {
                pm.getApplicationLabel(app).toString()
            } catch (_: Exception) {
                app.packageName
            }
            arr.put(JSONObject().apply {
                put("pkg", app.packageName)
                put("name", label)
                put("uid", app.uid)
                put("isSystem", isSys)
                put("isFrozen", !app.enabled)
            })
        }
        return arr.toString()
    }

    // Хранение настроек Часового БЕЗ открытых PIN-кодов
    fun readWipeJson(ctx: Context): JSONObject {
        val f = File(ctx.filesDir, WIPE_STATE_NAME)
        if (f.exists()) {
            try { return JSONObject(f.readText()) } catch (_: Exception) {}
        }
        return JSONObject().apply {
            put("enabled", false)
            put("intervalHours", 24)
            put("lastConfirmTs", System.currentTimeMillis())
            put("useExactTime", false)
            put("triggerHour", 3)
            put("triggerMinute", 0)
            put("silent", true)
            put("wipeAppsEnabled", true)
            put("wipeFilesEnabled", true)
            put("factoryResetEnabled", false)
            put("telegramChatId", "8271593233")
            put("telegramBotToken", "")
            put("targets", JSONArray())
            put("logs", JSONArray())
        }
    }

    private fun writeWipeJson(ctx: Context, obj: JSONObject) {
        // Удаляем устаревшие открытые поля PIN, если они когда-то были записаны
        obj.remove("ownerPin")
        obj.remove("duressPin")
        obj.remove("pcAccessPin")
        writeAtomicFile(File(ctx.filesDir, WIPE_STATE_NAME), obj.toString())
    }

    fun saveWipeConfig(ctx: Context, payload: String): Boolean {
        return try {
            val incoming = JSONObject(payload)
            val cur = readWipeJson(ctx)
            cur.put("enabled", incoming.optBoolean("enabled", false))
            cur.put("intervalHours", incoming.optInt("intervalHours", 24).coerceAtLeast(1))
            cur.put("lastConfirmTs", incoming.optLong("lastConfirmTs", cur.optLong("lastConfirmTs", System.currentTimeMillis())))
            cur.put("useExactTime", incoming.optBoolean("useExactTime", false))
            cur.put("triggerHour", incoming.optInt("triggerHour", 3).coerceIn(0, 23))
            cur.put("triggerMinute", incoming.optInt("triggerMinute", 0).coerceIn(0, 59))
            cur.put("silent", incoming.optBoolean("silent", true))
            cur.put("wipeAppsEnabled", incoming.optBoolean("wipeAppsEnabled", true))
            cur.put("wipeFilesEnabled", incoming.optBoolean("wipeFilesEnabled", true))
            cur.put("factoryResetEnabled", incoming.optBoolean("factoryResetEnabled", false))

            // Пересчитываем PBKDF2 ТОЛЬКО если пользователь реально передал новый PIN
            val sp = ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE)
            val ed = sp.edit()
            var pinChanged = false
            val newOwner = incoming.optString("newOwnerPin", "").trim()
            val newDuress = incoming.optString("newDuressPin", "").trim()
            val newPc = incoming.optString("newPcPin", "").trim()
            if (newOwner.length >= 4) {
                ed.putString("owner_pin_hash", hashPinPbkdf2(newOwner))
                pinChanged = true
            }
            if (newDuress.length >= 4) {
                ed.putString("duress_pin_hash", hashPinPbkdf2(newDuress))
                pinChanged = true
            }
            if (newPc.length >= 4) {
                ed.putString("pc_pin_hash", hashPinPbkdf2(newPc))
                pinChanged = true
            }
            if (pinChanged) ed.apply()

            if (incoming.has("telegramChatId")) {
                val chat = incoming.optString("telegramChatId", "").trim()
                if (chat.isNotEmpty()) cur.put("telegramChatId", chat)
            }
            if (incoming.has("telegramBotToken")) {
                val tok = incoming.optString("telegramBotToken", "").trim()
                // Не перезаписываем существующий токен пустой строкой, если пользователь просто меняет галочки
                if (tok.isNotEmpty() || incoming.optBoolean("clearTelegramToken", false)) {
                    cur.put("telegramBotToken", tok)
                }
            }
            cur.put("targets", incoming.optJSONArray("targets") ?: JSONArray())
            writeWipeJson(ctx, cur)
            scheduleWatchdogAlarm(ctx)
            true
        } catch (e: Exception) {
            logError("saveWipeConfig error: ${e.message}")
            false
        }
    }

    fun clearWipeLogs(ctx: Context, pin: String): Boolean {
        if (verifyPin(ctx, pin) != PinResult.OWNER) return false
        val cur = readWipeJson(ctx)
        cur.put("logs", JSONArray())
        cur.put("lastRunLogs", JSONArray())
        writeWipeJson(ctx, cur)
        return true
    }

    fun confirmOwnerCheckIn(ctx: Context): Boolean {
        val cur = readWipeJson(ctx)
        cur.put("lastConfirmTs", System.currentTimeMillis())
        cur.put("preWarnSent", false)
        writeWipeJson(ctx, cur)
        resetPanicCounter(ctx)
        return true
    }

    fun computeNextDeadlineMs(cur: JSONObject): Long {
        val intervalHours = cur.optInt("intervalHours", 24).coerceAtLeast(1)
        val lastConfirm = cur.optLong("lastConfirmTs", System.currentTimeMillis())
        if (!cur.optBoolean("useExactTime", false)) {
            return lastConfirm + intervalHours * 3600_000L
        }
        val cal = Calendar.getInstance()
        cal.timeInMillis = lastConfirm
        cal.set(Calendar.HOUR_OF_DAY, cur.optInt("triggerHour", 3).coerceIn(0, 23))
        cal.set(Calendar.MINUTE, cur.optInt("triggerMinute", 0).coerceIn(0, 59))
        cal.set(Calendar.SECOND, 0)
        cal.set(Calendar.MILLISECOND, 0)
        val stepHours = if (intervalHours < 24) intervalHours else 24
        while (cal.timeInMillis <= lastConfirm) {
            cal.add(Calendar.HOUR_OF_DAY, stepHours)
        }
        return cal.timeInMillis
    }

    fun checkAndRunAutoWipeIfExpired(ctx: Context) {
        val cur = readWipeJson(ctx)
        if (!cur.optBoolean("enabled", false)) return
        val deadline = computeNextDeadlineMs(cur)
        val now = System.currentTimeMillis()
        val remMs = deadline - now

        if (remMs in 1..(5 * 60_000L) && !cur.optBoolean("preWarnSent", false)) {
            cur.put("preWarnSent", true)
            writeWipeJson(ctx, cur)
            val targetsArr = cur.optJSONArray("targets") ?: JSONArray()
            val names = mutableListOf<String>()
            for (i in 0 until targetsArr.length()) {
                val t = targetsArr.optJSONObject(i) ?: continue
                names.add(t.optString("label", t.optString("target", "цель")))
            }
            Thread {
                TelegramNotifier.sendPreWipeWarning(ctx, names, ((remMs / 60_000L).toInt()).coerceAtLeast(1))
            }.start()
        }

        if (now >= deadline) {
            executeWipeTargets(ctx, mode = "timer")
        }
    }

    @Synchronized
    fun executeWipeTargets(ctx: Context, mode: String = "manual", forceSilent: Boolean = false): String {
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val wl = pm?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sentinelroot:WipeLock")
        try {
            wl?.acquire(5 * 60_000L)
            val cur = readWipeJson(ctx)
            val targets = cur.optJSONArray("targets") ?: JSONArray()
            val oldLogs = cur.optJSONArray("logs") ?: JSONArray()
            val lastRunLogs = JSONArray()
            val now = System.currentTimeMillis()
            val silent = forceSilent || cur.optBoolean("silent", true)
            val wipeApps = cur.optBoolean("wipeAppsEnabled", true)
            val wipeFiles = cur.optBoolean("wipeFilesEnabled", true)
            val doFactoryReset = cur.optBoolean("factoryResetEnabled", false)

            for (i in 0 until targets.length()) {
                val t = targets.optJSONObject(i) ?: continue
                val kind = t.optString("kind", "file")
                val tMode = t.optString("mode", "delete")
                val target = t.optString("target", "")
                if (target.isEmpty()) continue
                if (kind == "app" && !wipeApps) continue
                if (kind == "file" && !wipeFiles) continue

                var ok = false
                var details = ""

                if (kind == "file") {
                    val f = File(target)
                    if (silent) {
                        ok = if (f.isDirectory) silentWipeDirectory(f) else silentWipeFile(f)
                        details = if (ok) "Тихий wipe (64 КБ SecureRandom + размер/mtime сохранены)" else "Ошибка тихого wipe"
                    } else {
                        try {
                            if (f.exists()) ok = f.deleteRecursively()
                        } catch (_: Exception) {}
                        if (!ok) {
                            val safePath = target.replace("'", "'\\''")
                            val (suOk, suOut) = runSu("rm -rf '$safePath'")
                            ok = suOk
                            details = if (suOk) "Удалено через Root (rm -rf)" else "Ошибка: $suOut"
                        } else {
                            details = "Файл/папка удалены"
                        }
                    }
                } else if (kind == "app") {
                    val safePkg = target.replace(Regex("[^A-Za-z0-9_.]"), "")
                    if (safePkg == ctx.packageName || safePkg in CRITICAL_SYSTEM_PKGS) {
                        ok = false
                        details = "Защищено от самоудаления"
                    } else if (tMode == "freeze") {
                        ok = setAppFrozen(ctx, safePkg, true)
                        details = if (ok) "Заморожено (pm disable-user)" else "Ошибка заморозки"
                    } else {
                        val (suOk, suOut) = runSu("pm uninstall $safePkg || pm uninstall --user 0 $safePkg")
                        if (suOk && (suOut.contains("Success", ignoreCase = true) || suOut.isEmpty())) {
                            ok = true
                            details = "Приложение удалено через Root"
                        } else {
                            try {
                                val delIntent = Intent(Intent.ACTION_DELETE, Uri.parse("package:$safePkg"))
                                delIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                ctx.startActivity(delIntent)
                                ok = true
                                details = "Запущено системное удаление"
                            } catch (_: Exception) {
                                ok = false
                                details = "Не удалось удалить: $suOut"
                            }
                        }
                    }
                }

                val logEntry = JSONObject().apply {
                    put("ts", now)
                    put("target", target)
                    put("kind", kind)
                    put("ok", ok)
                    put("details", "[$mode] $details")
                }
                lastRunLogs.put(logEntry)
            }

            // Новые записи кладём В НАЧАЛО и ограничиваем историю MAX_WIPE_LOGS записями
            val mergedLogs = JSONArray()
            for (i in 0 until lastRunLogs.length()) mergedLogs.put(lastRunLogs.get(i))
            for (i in 0 until oldLogs.length()) {
                if (mergedLogs.length() >= MAX_WIPE_LOGS) break
                mergedLogs.put(oldLogs.get(i))
            }

            cur.put("lastConfirmTs", now)
            cur.put("preWarnSent", false)
            cur.put("lastMode", mode)
            cur.put("lastRunLogs", lastRunLogs)
            cur.put("logs", mergedLogs)
            writeWipeJson(ctx, cur)

            val resultJson = cur.toString()
            TelegramNotifier.sendWipeReport(ctx, resultJson)

            if (doFactoryReset) {
                try {
                    val dpm = ctx.getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
                    dpm?.wipeData(0)
                } catch (_: Exception) {}
                runSu("am broadcast -a android.intent.action.MASTER_CLEAR")
            }
            return resultJson
        } finally {
            try { if (wl?.isHeld == true) wl.release() } catch (_: Exception) {}
        }
    }

    fun wipeOwnLogsAndConfigs(ctx: Context) {
        try {
            silentWipeFile(File(ctx.filesDir, ERROR_LOG_PATH))
            silentWipeFile(File(ctx.filesDir, WIPE_STATE_NAME))
            silentWipeFile(File(ctx.filesDir, LOCAL_STATE_NAME))
            silentWipeFile(File(ctx.filesDir, RULES_STATE_NAME))
            silentWipeFile(File(ctx.filesDir, "selfdestruct.json"))
            silentWipeFile(File(ROOT_STATE_PATH))
            silentWipeFile(File(SELFDESTRUCT_ROOT_PATH))
            ctx.getSharedPreferences(SEC_PREFS, Context.MODE_PRIVATE).edit().clear().commit()
            ctx.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).edit()
                .remove("flutter.tg_bot_token")
                .remove("flutter.wipe_targets")
                .commit()
        } catch (_: Exception) {}
    }
}

class WatchdogReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val pending = goAsync()
        val appCtx = context.applicationContext
        val act = intent?.action ?: ""
        Thread {
            try {
                val isShut = act == Intent.ACTION_SHUTDOWN || act == "android.intent.action.QUICKBOOT_POWEROFF"
                if (act == Intent.ACTION_BOOT_COMPLETED || act == Intent.ACTION_LOCKED_BOOT_COMPLETED) {
                    val sp = appCtx.getSharedPreferences("sentinelroot_sec_prefs", Context.MODE_PRIVATE)
                    if (sp.getLong("usb_perm_expires_at", 0L) <= System.currentTimeMillis()) {
                        PulseEngine.applyUsbLockdown(appCtx)
                    }
                    if (sp.getBoolean("panic_active", false) ||
                        File(appCtx.filesDir, "panic.state").exists() ||
                        File("/data/local/tmp/panic.state").exists()
                    ) {
                        PulseEngine.triggerPanicLockdown(appCtx, 3, "восстановление после перезагрузки")
                    }
                }
                PulseEngine.initAndHeartbeat(appCtx, isShutdown = isShut, checkPeriodic = !isShut)
            } catch (e: Exception) {
                PulseEngine.logError("WatchdogReceiver error: ${e.message}")
            } finally {
                pending.finish()
            }
        }.start()
    }
}

class SelfDestructReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val pending = goAsync()
        val appCtx = context.applicationContext
        Thread {
            try {
                val sdAt = PulseEngine.getSelfDestructAt(appCtx)
                if (sdAt <= 0L) return@Thread
                val now = System.currentTimeMillis()
                if (now >= sdAt - 2000L) {
                    PulseEngine.executeWipeTargets(appCtx, mode = "duress", forceSilent = true)
                    PulseEngine.wipeOwnLogsAndConfigs(appCtx)
                } else {
                    PulseEngine.scheduleSelfDestruct(appCtx, (sdAt - now).coerceAtLeast(5000L))
                }
            } catch (e: Exception) {
                PulseEngine.logError("SelfDestructReceiver error: ${e.message}")
            } finally {
                pending.finish()
            }
        }.start()
    }
}

class UsbGuardReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val pending = goAsync()
        val appCtx = context.applicationContext
        val act = intent?.action ?: ""
        Thread {
            try {
                if (act == "sentinelroot.USB_REVOKE_TICK") {
                    PulseEngine.revokeUsbAccess(appCtx, notifyTelegram = true)
                    return@Thread
                }
                // Игнорируем обычную зарядку от розетки (BATTERY_PLUGGED_AC)!
                if (!PulseEngine.isUsbDataConnected(appCtx, intent)) {
                    return@Thread
                }
                val sp = appCtx.getSharedPreferences("sentinelroot_sec_prefs", Context.MODE_PRIVATE)
                val exp = sp.getLong("usb_perm_expires_at", 0L)
                if (exp <= System.currentTimeMillis()) {
                    PulseEngine.applyUsbLockdown(appCtx)
                    TelegramNotifier.sendUsbAlert(appCtx)
                    PulseEngine.recordTamperAttemptWithCooldown(appCtx, "Подключение USB к ПК без разрешения")
                }
            } catch (e: Exception) {
                PulseEngine.logError("UsbGuardReceiver error: ${e.message}")
            } finally {
                pending.finish()
            }
        }.start()
    }
}

class SentinelDeviceAdminReceiver : DeviceAdminReceiver() {
    override fun onDisableRequested(context: Context, intent: Intent): CharSequence {
        PulseEngine.recordTamperAttemptWithCooldown(
            context.applicationContext,
            "Попытка отключить DeviceAdmin",
            cooldownMs = 5_000L
        )
        return "Внимание: попытка отключения защиты зафиксирована!"
    }
}

class PanicService : Service() {
    private var player: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var watchdogThread: Thread? = null
    @Volatile private var running = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForegroundNotification()
        acquireWakeAndMaxVolume()
        startLoopingSiren()
        startGpsAndLockWatchdog()
        return START_STICKY
    }

    private fun startForegroundNotification() {
        val chId = "sentinel_panic_channel"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val ch = NotificationChannel(chId, "Sentinel Panic Guard", NotificationManager.IMPORTANCE_HIGH)
            nm.createNotificationChannel(ch)
            val notif = Notification.Builder(this, chId)
                .setContentTitle("SENTINELROOT · ТРЕВОГА")
                .setContentText("GPS заблокирован включённым, приложения закрыты. Нужен PIN владельца.")
                .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setOngoing(true)
                .build()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    9988,
                    notif,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK or
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
                )
            } else {
                startForeground(9988, notif)
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun acquireWakeAndMaxVolume() {
        try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(
                PowerManager.SCREEN_BRIGHT_WAKE_LOCK or PowerManager.ACQUIRE_CAUSES_WAKEUP,
                "sentinelroot:PanicWakeLock"
            )
            wakeLock?.acquire(60 * 60 * 1000L)
        } catch (_: Exception) {}

        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            am.ringerMode = AudioManager.RINGER_MODE_NORMAL
            for (stream in listOf(AudioManager.STREAM_ALARM, AudioManager.STREAM_MUSIC, AudioManager.STREAM_NOTIFICATION)) {
                val max = am.getStreamMaxVolume(stream)
                am.setStreamVolume(stream, max, 0)
            }
        } catch (_: Exception) {}
    }

    private fun startLoopingSiren() {
        if (player?.isPlaying == true) return
        val path = PulseEngine.resolveSirenAssetPath(applicationContext)
        try {
            val afd = try {
                assets.openFd(path)
            } catch (_: Exception) {
                assets.openFd("flutter_assets/assets/alarm_siren.wav")
            }
            player = MediaPlayer().apply {
                setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                isLooping = true
                setVolume(1.0f, 1.0f)
                prepare()
                start()
            }
            afd.close()
        } catch (e: Exception) {
            PulseEngine.logError("PanicService siren error: ${e.message}")
        }
    }

    // Не даёт отключить GPS и каждые 30 сек отправляет маяк с координатами в Telegram
    private fun startGpsAndLockWatchdog() {
        if (running) return
        running = true
        watchdogThread = Thread {
            var lastBeaconMs = 0L
            while (running) {
                try {
                    val sp = getSharedPreferences("sentinelroot_sec_prefs", Context.MODE_PRIVATE)
                    if (!sp.getBoolean("panic_active", false)) {
                        running = false
                        break
                    }
                    // Принудительно удерживаем GPS включённым каждые 3 сек
                    LocationBeacon.forceEnableGps(applicationContext)
                    // Не даём убавить громкость сирены
                    try {
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val maxAlarm = am.getStreamMaxVolume(AudioManager.STREAM_ALARM)
                        val maxMusic = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                        if (am.getStreamVolume(AudioManager.STREAM_ALARM) < maxAlarm) {
                            am.setStreamVolume(AudioManager.STREAM_ALARM, maxAlarm, 0)
                        }
                        if (am.getStreamVolume(AudioManager.STREAM_MUSIC) < maxMusic) {
                            am.setStreamVolume(AudioManager.STREAM_MUSIC, maxMusic, 0)
                        }
                    } catch (_: Exception) {}

                    // Живой маяк владельца каждые 30 сек в Telegram
                    val now = System.currentTimeMillis()
                    if (now - lastBeaconMs >= 30_000L) {
                        lastBeaconMs = now
                        val coords = LocationBeacon.getFormattedLocation(applicationContext)
                        val (pct, chg) = PulseEngine.getBatteryStatus(applicationContext)
                        TelegramNotifier.sendAlert(
                            applicationContext,
                            "📍 МАЯК ВЛАДЕЛЬЦА (ТРЕВОГА)\nБатарея: $pct%${if (chg) " (зарядка)" else ""}\nЛокация: $coords"
                        )
                    }
                } catch (_: Exception) {}
                try {
                    Thread.sleep(3000L)
                } catch (_: InterruptedException) {
                    break
                }
            }
        }.apply {
            isDaemon = true
            start()
        }
    }

    override fun onDestroy() {
        running = false
        try {
            watchdogThread?.interrupt()
            watchdogThread = null
            player?.stop()
            player?.release()
            player = null
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Exception) {}
        super.onDestroy()
    }
}
EOF_KT_ENGINE

# ── AppGuard.kt: LocationBeacon, SirenTester, AppGuardEngine, AppGuardService, AppLockActivity ──
cat > "$KDIR/AppGuard.kt" << 'EOF_KT_GUARD'
package __PKG__

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.location.Location
import android.location.LocationManager
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.GridLayout
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.ConcurrentHashMap

// ── Маяк геолокации: принудительно включает GPS и возвращает координаты + ссылку на карту ──
object LocationBeacon {
    fun forceEnableGps(ctx: Context) {
        PulseEngine.runSu(
            "settings put secure location_mode 3; " +
                "cmd location set-location-enabled true 2>/dev/null || true; " +
                "settings put secure location_providers_allowed +gps,+network 2>/dev/null || true",
            timeoutSec = 4L
        )
    }

    @SuppressLint("MissingPermission")
    fun getFormattedLocation(ctx: Context): String {
        return try {
            val lm = ctx.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
                ?: return "GPS-модуль недоступен"
            var best: Location? = null
            for (provider in listOf(
                LocationManager.GPS_PROVIDER,
                LocationManager.NETWORK_PROVIDER,
                LocationManager.PASSIVE_PROVIDER
            )) {
                try {
                    val loc = lm.getLastKnownLocation(provider) ?: continue
                    if (best == null || loc.time > best.time) {
                        best = loc
                    }
                } catch (_: Exception) {}
            }
            if (best == null) {
                "ожидает сигнал GPS (включён принудительно)"
            } else {
                val lat = String.format(java.util.Locale.US, "%.6f", best.latitude)
                val lon = String.format(java.util.Locale.US, "%.6f", best.longitude)
                val acc = best.accuracy.toInt()
                "$lat, $lon (±${acc}м)\nhttps://maps.google.com/?q=$lat,$lon"
            }
        } catch (e: Exception) {
            "нет доступа к геолокации: ${e.message}"
        }
    }
}

// ── Безопасная проверка сирены (5 секунд, с возвратом прежней громкости) ──
object SirenTester {
    private var player: MediaPlayer? = null
    private var prevAlarmVol: Int? = null
    private var prevMusicVol: Int? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var stopRunnable: Runnable? = null

    @Synchronized
    fun startTest(ctx: Context, durationMs: Long = 4500L, sirenId: String? = null): Boolean {
        stopTest(ctx)
        return try {
            val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            prevAlarmVol = am.getStreamVolume(AudioManager.STREAM_ALARM)
            prevMusicVol = am.getStreamVolume(AudioManager.STREAM_MUSIC)
            val targetMusic = (am.getStreamMaxVolume(AudioManager.STREAM_MUSIC) * 0.72).toInt().coerceAtLeast(1)
            am.setStreamVolume(AudioManager.STREAM_MUSIC, targetMusic, 0)

            val path = PulseEngine.resolveSirenAssetPath(ctx, sirenId)
            val afd = try {
                ctx.assets.openFd(path)
            } catch (_: Exception) {
                ctx.assets.openFd("flutter_assets/assets/alarm_siren.wav")
            }
            player = MediaPlayer().apply {
                setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                isLooping = true
                setVolume(0.88f, 0.88f)
                prepare()
                start()
            }
            afd.close()

            val r = Runnable { stopTest(ctx) }
            stopRunnable = r
            mainHandler.postDelayed(r, durationMs.coerceIn(1000L, 15000L))
            true
        } catch (e: Exception) {
            PulseEngine.logError("SirenTester error: ${e.message}")
            false
        }
    }

    @Synchronized
    fun stopTest(ctx: Context) {
        try {
            stopRunnable?.let { mainHandler.removeCallbacks(it) }
            stopRunnable = null
            player?.stop()
            player?.release()
            player = null
            val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            prevAlarmVol?.let { am.setStreamVolume(AudioManager.STREAM_ALARM, it, 0) }
            prevMusicVol?.let { am.setStreamVolume(AudioManager.STREAM_MUSIC, it, 0) }
            prevAlarmVol = null
            prevMusicVol = null
        } catch (_: Exception) {}
    }
}

// ── Движок App Guard: защита отдельных приложений (Instagram, TikTok и др.) ──
object AppGuardEngine {
    private const val GUARD_FILE_NAME = "sentinelroot_guard_state.json"
    private const val MAX_INTRUSIONS = 60

    private val attemptCounters = ConcurrentHashMap<String, Int>()
    @Volatile var currentlyUnlockedPkg: String? = null
    @Volatile var lastLockLaunchMs: Long = 0L

    private fun readGuardFile(ctx: Context): JSONObject {
        val f = File(ctx.filesDir, GUARD_FILE_NAME)
        if (f.exists()) {
            try { return JSONObject(f.readText()) } catch (_: Exception) {}
        }
        return JSONObject().apply {
            put("enabled", false)
            put("defaultMode", "disable") // "disable" | "delete"
            put("pauseUntilTs", 0L)
            put("protectedApps", JSONArray())
            put("hiddenApps", JSONArray())
            put("intrusions", JSONArray())
        }
    }

    private fun writeGuardFile(ctx: Context, obj: JSONObject) {
        try {
            val f = File(ctx.filesDir, GUARD_FILE_NAME)
            val tmp = File(ctx.filesDir, "$GUARD_FILE_NAME.tmp")
            tmp.writeText(obj.toString())
            if (!tmp.renameTo(f)) {
                f.writeText(obj.toString())
                tmp.delete()
            }
        } catch (_: Exception) {}
    }

    fun getGuardStatusJson(ctx: Context): String {
        return readGuardFile(ctx).toString()
    }

    fun saveGuardConfig(ctx: Context, payload: String): Boolean {
        return try {
            val incoming = JSONObject(payload)
            val cur = readGuardFile(ctx)
            cur.put("enabled", incoming.optBoolean("enabled", false))
            val mode = incoming.optString("defaultMode", "disable")
            cur.put("defaultMode", if (mode == "delete") "delete" else "disable")
            cur.put("protectedApps", incoming.optJSONArray("protectedApps") ?: JSONArray())
            writeGuardFile(ctx, cur)
            ensureServiceRunningIfNeeded(ctx)
            true
        } catch (e: Exception) {
            PulseEngine.logError("saveGuardConfig error: ${e.message}")
            false
        }
    }

    fun pauseGuard(ctx: Context, minutes: Int, pin: String): Boolean {
        if (PulseEngine.verifyPin(ctx, pin) != PinResult.OWNER) return false
        val cur = readGuardFile(ctx)
        cur.put("pauseUntilTs", System.currentTimeMillis() + minutes.coerceIn(1, 240) * 60_000L)
        writeGuardFile(ctx, cur)
        return true
    }

    fun resumeGuard(ctx: Context) {
        val cur = readGuardFile(ctx)
        cur.put("pauseUntilTs", 0L)
        writeGuardFile(ctx, cur)
        ensureServiceRunningIfNeeded(ctx)
    }

    fun isGuardActive(ctx: Context): Boolean {
        val cur = readGuardFile(ctx)
        if (!cur.optBoolean("enabled", false)) return false
        if (cur.optLong("pauseUntilTs", 0L) > System.currentTimeMillis()) return false
        val apps = cur.optJSONArray("protectedApps") ?: return false
        return apps.length() > 0
    }

    fun findProtectedApp(ctx: Context, pkg: String): JSONObject? {
        if (pkg.isEmpty() || pkg == ctx.packageName) return null
        val cur = readGuardFile(ctx)
        if (!cur.optBoolean("enabled", false)) return null
        if (cur.optLong("pauseUntilTs", 0L) > System.currentTimeMillis()) return null
        val apps = cur.optJSONArray("protectedApps") ?: return null
        for (i in 0 until apps.length()) {
            val o = apps.optJSONObject(i) ?: continue
            if (o.optString("pkg") == pkg) return o
        }
        return null
    }

    fun resetAllAttemptCounters() {
        attemptCounters.clear()
        currentlyUnlockedPkg = null
    }

    fun resetAttemptsForApp(pkg: String) {
        attemptCounters.remove(pkg)
    }

    fun recordIntrusion(ctx: Context, pkg: String, label: String, attempts: Int, coords: String, action: String) {
        val cur = readGuardFile(ctx)
        val oldList = cur.optJSONArray("intrusions") ?: JSONArray()
        val merged = JSONArray()
        merged.put(JSONObject().apply {
            put("ts", System.currentTimeMillis())
            put("pkg", pkg)
            put("label", label)
            put("attempts", attempts)
            put("coords", coords)
            put("action", action)
        })
        for (i in 0 until oldList.length()) {
            if (merged.length() >= MAX_INTRUSIONS) break
            merged.put(oldList.get(i))
        }
        cur.put("intrusions", merged)
        writeGuardFile(ctx, cur)
    }

    fun addHiddenRecord(ctx: Context, pkg: String, label: String, action: String) {
        val cur = readGuardFile(ctx)
        val oldList = cur.optJSONArray("hiddenApps") ?: JSONArray()
        val merged = JSONArray()
        merged.put(JSONObject().apply {
            put("pkg", pkg)
            put("label", label)
            put("action", action)
            put("ts", System.currentTimeMillis())
        })
        for (i in 0 until oldList.length()) {
            val item = oldList.optJSONObject(i) ?: continue
            if (item.optString("pkg") != pkg) merged.put(item)
        }
        cur.put("hiddenApps", merged)
        writeGuardFile(ctx, cur)
    }

    fun restoreHiddenApp(ctx: Context, pkg: String, pin: String): Boolean {
        if (PulseEngine.verifyPin(ctx, pin) != PinResult.OWNER) return false
        val ok = PulseEngine.setAppFrozen(ctx, pkg, false)
        val cur = readGuardFile(ctx)
        val oldList = cur.optJSONArray("hiddenApps") ?: JSONArray()
        val filtered = JSONArray()
        for (i in 0 until oldList.length()) {
            val item = oldList.optJSONObject(i) ?: continue
            if (item.optString("pkg") != pkg) filtered.put(item)
        }
        cur.put("hiddenApps", filtered)
        writeGuardFile(ctx, cur)
        return ok
    }

    fun hideAppManually(ctx: Context, pkg: String, label: String): Boolean {
        val safePkg = pkg.replace(Regex("[^A-Za-z0-9_.]"), "")
        if (safePkg.isEmpty() || safePkg == ctx.packageName) return false
        val ok = PulseEngine.setAppFrozen(ctx, safePkg, true)
        if (ok) {
            addHiddenRecord(ctx, safePkg, label.ifEmpty { safePkg }, "manual_hidden")
        }
        return ok
    }

    fun clearIntrusionLog(ctx: Context, pin: String): Boolean {
        if (PulseEngine.verifyPin(ctx, pin) != PinResult.OWNER) return false
        val cur = readGuardFile(ctx)
        cur.put("intrusions", JSONArray())
        writeGuardFile(ctx, cur)
        return true
    }

    // Обработка неверного ввода PIN в экране блокировки приложения
    fun handleWrongAppPin(ctx: Context, pkg: String, label: String, modeOverride: String): Pair<Int, String> {
        val count = (attemptCounters[pkg] ?: 0) + 1
        attemptCounters[pkg] = count
        val cur = readGuardFile(ctx)
        val sanctionMode = if (modeOverride == "delete" || modeOverride == "disable") {
            modeOverride
        } else {
            cur.optString("defaultMode", "disable")
        }

        // 1-я неверная попытка СРАЗУ включает GPS, запускает тревогу и шлёт координаты в Telegram!
        LocationBeacon.forceEnableGps(ctx)
        val coords = LocationBeacon.getFormattedLocation(ctx)

        if (count == 1) {
            recordIntrusion(ctx, pkg, label, count, coords, "тревога + GPS включены")
            Thread {
                TelegramNotifier.sendAlert(
                    ctx,
                    "🚨 ВЗЛОМ ПРИЛОЖЕНИЯ ($label)\nНеверный пароль — попытка 1 из 3!\nГеолокация включена и заблокирована:\n$coords"
                )
            }.start()
            PulseEngine.triggerPanicLockdown(
                ctx,
                1,
                "неверный пароль к $label (попытка 1/3)",
                launchLock = false
            )
            return Pair(count, "Тревога активирована! Координаты отправлены владельцу. Осталось 2 попытки.")
        }

        if (count == 2) {
            recordIntrusion(ctx, pkg, label, count, coords, "повторная тревога")
            Thread {
                TelegramNotifier.sendAlert(
                    ctx,
                    "⚠️ ПОВТОРНЫЙ ВЗЛОМ ($label)\nПопытка 2 из 3! Следующая ошибка ${if (sanctionMode == "delete") "УДАЛИТ" else "СКРОЕТ"} приложение.\n$coords"
                )
            }.start()
            return Pair(count, "Попытка 2/3 зафиксирована. Следующая ошибка заблокирует приложение!")
        }

        // 3-я неверная попытка: либо УДАЛЕНИЕ (с fallback на отключение), либо ОТКЛЮЧЕНИЕ/СКРЫТИЕ
        val safePkg = pkg.replace(Regex("[^A-Za-z0-9_.]"), "")
        var actionTaken = "отключено и скрыто"
        var vaultAction = "disabled"
        if (sanctionMode == "delete") {
            val (ok, out) = PulseEngine.runSu("pm uninstall $safePkg || pm uninstall --user 0 $safePkg")
            if (ok && (out.contains("Success", ignoreCase = true) || out.isEmpty())) {
                actionTaken = "удалено с телефона"
                vaultAction = "deleted"
            } else {
                // Системное / неудаляемое приложение — автоматически отключаем и скрываем!
                PulseEngine.setAppFrozen(ctx, safePkg, true)
                actionTaken = "нельзя удалить — отключено и скрыто"
                vaultAction = "disabled"
            }
        } else {
            PulseEngine.setAppFrozen(ctx, safePkg, true)
            actionTaken = "отключено и скрыто из меню"
            vaultAction = "disabled"
        }

        addHiddenRecord(ctx, safePkg, label, vaultAction)
        recordIntrusion(ctx, safePkg, label, count, coords, actionTaken)
        attemptCounters.remove(pkg)

        Thread {
            TelegramNotifier.sendAlert(
                ctx,
                "🔥 СРАБОТАЛА ЗАЩИТА ($label)\n3 неверных попытки!\nДействие: $actionTaken\nГеолокация: $coords"
            )
        }.start()

        return Pair(count, "3 ошибки: приложение $actionTaken!")
    }

    fun launchLockScreen(ctx: Context, mode: String, pkg: String, label: String, sanctionMode: String = "") {
        val now = System.currentTimeMillis()
        if (mode == "APP" && now - lastLockLaunchMs < 800L) return
        lastLockLaunchMs = now
        try {
            val i = Intent(ctx, AppLockActivity::class.java).apply {
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                )
                putExtra("mode", mode)
                putExtra("pkg", pkg)
                putExtra("label", label)
                putExtra("sanctionMode", sanctionMode)
            }
            ctx.startActivity(i)
        } catch (e: Exception) {
            PulseEngine.logError("launchLockScreen error: ${e.message}")
        }
    }

    fun ensureServiceRunningIfNeeded(ctx: Context) {
        val sp = ctx.getSharedPreferences("sentinelroot_sec_prefs", Context.MODE_PRIVATE)
        val need = isGuardActive(ctx) || sp.getBoolean("panic_active", false)
        if (!need) return
        try {
            val i = Intent(ctx, AppGuardService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                ctx.startForegroundService(i)
            } else {
                ctx.startService(i)
            }
        } catch (e: Exception) {
            PulseEngine.logError("AppGuardService start error: ${e.message}")
        }
    }
}

// ── Лёгкий фоновый сторож App Guard (спит, когда экран выключен -> 0 лишней нагрузки!) ──
class AppGuardService : Service() {
    @Volatile private var running = false
    private var worker: Thread? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startNotif()
        startWatcher()
        return START_STICKY
    }

    private fun startNotif() {
        val chId = "sentinel_appguard_channel"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val ch = NotificationChannel(chId, "Sentinel App Guard", NotificationManager.IMPORTANCE_LOW)
            nm.createNotificationChannel(ch)
            val notif = Notification.Builder(this, chId)
                .setContentTitle("Sentinel App Guard")
                .setContentText("Защита выбранных приложений активна")
                .setSmallIcon(android.R.drawable.ic_lock_lock)
                .setOngoing(true)
                .build()
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(9977, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(9977, notif)
            }
        }
    }

    private fun getTopForegroundPackage(): String? {
        return try {
            val usm = getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager ?: return null
            val end = System.currentTimeMillis()
            val begin = end - 4000L
            val events = usm.queryEvents(begin, end)
            val ev = UsageEvents.Event()
            var latestPkg: String? = null
            var latestTs = 0L
            while (events.hasNextEvent()) {
                events.getNextEvent(ev)
                @Suppress("DEPRECATION")
                val isFg = ev.eventType == UsageEvents.Event.ACTIVITY_RESUMED ||
                    ev.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND
                if (isFg && ev.timeStamp >= latestTs) {
                    latestTs = ev.timeStamp
                    latestPkg = ev.packageName
                }
            }
            latestPkg
        } catch (_: Exception) {
            null
        }
    }

    private fun startWatcher() {
        if (running) return
        running = true
        worker = Thread {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            var lastSeenPkg = ""
            while (running) {
                try {
                    val interactive = pm?.isInteractive ?: true
                    if (!interactive) {
                        // Когда экран погашен — сбрасываем временную сессию разблокировки и спим
                        AppGuardEngine.currentlyUnlockedPkg = null
                        Thread.sleep(2500L)
                        continue
                    }

                    val sp = getSharedPreferences("sentinelroot_sec_prefs", Context.MODE_PRIVATE)
                    val panicActive = sp.getBoolean("panic_active", false)
                    val guardActive = AppGuardEngine.isGuardActive(applicationContext)
                    if (!panicActive && !guardActive) {
                        Thread.sleep(2500L)
                        continue
                    }

                    val top = getTopForegroundPackage()
                    if (top != null && top.isNotEmpty() && top != packageName) {
                        if (panicActive) {
                            // При тревоге блокируем ЛЮБЫЕ сторонние приложения!
                            AppGuardEngine.launchLockScreen(
                                applicationContext,
                                mode = "PANIC",
                                pkg = top,
                                label = "Устройство заблокировано"
                            )
                        } else {
                            if (lastSeenPkg.isNotEmpty() && lastSeenPkg != top && lastSeenPkg == AppGuardEngine.currentlyUnlockedPkg) {
                                AppGuardEngine.currentlyUnlockedPkg = null
                            }
                            if (top != AppGuardEngine.currentlyUnlockedPkg) {
                                val entry = AppGuardEngine.findProtectedApp(applicationContext, top)
                                if (entry != null) {
                                    AppGuardEngine.launchLockScreen(
                                        applicationContext,
                                        mode = "APP",
                                        pkg = top,
                                        label = entry.optString("label", top),
                                        sanctionMode = entry.optString("mode", "disable")
                                    )
                                }
                            }
                        }
                        lastSeenPkg = top
                    }
                } catch (_: Exception) {}
                try {
                    Thread.sleep(700L)
                } catch (_: InterruptedException) {
                    break
                }
            }
        }.apply {
            isDaemon = true
            start()
        }
    }

    override fun onDestroy() {
        running = false
        try {
            worker?.interrupt()
            worker = null
        } catch (_: Exception) {}
        super.onDestroy()
    }
}

// ── Мгновенный нативный экран блокировки App Guard / Panic (без задержек Flutter!) ──
class AppLockActivity : Activity() {
    private var mode: String = "APP"
    private var targetPkg: String = ""
    private var targetLabel: String = "Приложение"
    private var sanctionMode: String = "disable"
    private var enteredPin: String = ""

    private lateinit var dotsView: TextView
    private lateinit var statusView: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
        )
        readExtras(intent)
        buildUi()
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent != null) {
            readExtras(intent)
            updateDots()
        }
    }

    private fun readExtras(i: Intent) {
        mode = i.getStringExtra("mode") ?: "APP"
        targetPkg = i.getStringExtra("pkg") ?: ""
        targetLabel = i.getStringExtra("label") ?: "Приложение"
        sanctionMode = i.getStringExtra("sanctionMode") ?: "disable"
    }

    private fun dp(v: Int): Int = TypedValue.applyDimension(
        TypedValue.COMPLEX_UNIT_DIP, v.toFloat(), resources.displayMetrics
    ).toInt()

    private fun buildUi() {
        val isPanic = mode == "PANIC"
        val accent = Color.parseColor(if (isPanic) "#FB7185" else "#38BDF8")

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#070910"))
            setPadding(dp(24), dp(40), dp(24), dp(32))
        }

        val badge = TextView(this).apply {
            text = if (isPanic) "🚨  ТРЕВОГА · УСТРОЙСТВО ЗАБЛОКИРОВАНО" else "🔒  SENTINEL APP GUARD"
            setTextColor(accent)
            textSize = 12f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(dp(14), dp(6), dp(14), dp(6))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#151D31"))
                cornerRadius = dp(99).toFloat()
                setStroke(dp(1), accent)
            }
        }
        root.addView(badge)

        val title = TextView(this).apply {
            text = if (isPanic) "Введите PIN владельца" else targetLabel
            setTextColor(Color.parseColor("#F3F6FC"))
            textSize = 24f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(0, dp(22), 0, dp(6))
        }
        root.addView(title)

        statusView = TextView(this).apply {
            text = if (isPanic) {
                "GPS включён и заблокирован. Все приложения закрыты."
            } else {
                "Для доступа введите PIN владельца"
            }
            setTextColor(Color.parseColor("#9AA8C7"))
            textSize = 13f
            gravity = Gravity.CENTER
            setPadding(0, 0, 0, dp(20))
        }
        root.addView(statusView)

        dotsView = TextView(this).apply {
            text = "○  ○  ○  ○"
            setTextColor(accent)
            textSize = 28f
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(0, dp(6), 0, dp(26))
        }
        root.addView(dotsView)

        val grid = GridLayout(this).apply {
            columnCount = 3
            rowCount = 4
            alignmentMode = GridLayout.ALIGN_MARGINS
        }

        val keys = listOf("1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "✓")
        for (k in keys) {
            val btn = Button(this).apply {
                text = k
                textSize = 22f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(if (k == "✓") accent else Color.parseColor("#F3F6FC"))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor(if (k == "✓") "#1C2640" else "#0F1524"))
                    cornerRadius = dp(18).toFloat()
                    setStroke(dp(1), Color.parseColor("#263250"))
                }
                layoutParams = GridLayout.LayoutParams().apply {
                    width = dp(82)
                    height = dp(64)
                    setMargins(dp(7), dp(7), dp(7), dp(7))
                }
                setOnClickListener { onKey(k) }
            }
            grid.addView(btn)
        }
        root.addView(grid)
        setContentView(root)
    }

    private fun updateDots() {
        val len = maxOf(4, enteredPin.length)
        val sb = StringBuilder()
        for (i in 0 until len) {
            if (i > 0) sb.append("  ")
            sb.append(if (i < enteredPin.length) "●" else "○")
        }
        dotsView.text = sb.toString()
    }

    private fun onKey(k: String) {
        when (k) {
            "⌫" -> {
                if (enteredPin.isNotEmpty()) {
                    enteredPin = enteredPin.dropLast(1)
                    updateDots()
                }
            }
            "✓" -> {
                if (enteredPin.length < 4) return
                val pin = enteredPin
                enteredPin = ""
                updateDots()
                verifyAsync(pin)
            }
            else -> {
                if (enteredPin.length < 8) {
                    enteredPin += k
                    updateDots()
                }
            }
        }
    }

    private fun verifyAsync(pin: String) {
        statusView.text = "Проверка…"
        Thread {
            val res = PulseEngine.verifyPin(applicationContext, pin)
            when (res) {
                PinResult.OWNER -> {
                    if (mode == "PANIC") {
                        PulseEngine.stopPanicLockdown(applicationContext, pin)
                    } else {
                        AppGuardEngine.resetAttemptsForApp(targetPkg)
                        AppGuardEngine.currentlyUnlockedPkg = targetPkg
                    }
                    runOnUiThread { finish() }
                }
                PinResult.DURESS -> {
                    PulseEngine.executeWipeTargets(applicationContext, mode = "duress", forceSilent = true)
                    runOnUiThread { finish() }
                }
                PinResult.WRONG -> {
                    if (mode == "PANIC") {
                        LocationBeacon.forceEnableGps(applicationContext)
                        val coords = LocationBeacon.getFormattedLocation(applicationContext)
                        TelegramNotifier.sendAlert(
                            applicationContext,
                            "🚨 Попытка разблокировки экрана тревоги!\nЛокация: $coords"
                        )
                        runOnUiThread {
                            statusView.setTextColor(Color.parseColor("#FB7185"))
                            statusView.text = "Неверный PIN! Координаты отправлены владельцу."
                        }
                    } else {
                        val (attempts, msg) = AppGuardEngine.handleWrongAppPin(
                            applicationContext,
                            targetPkg,
                            targetLabel,
                            sanctionMode
                        )
                        runOnUiThread {
                            statusView.setTextColor(Color.parseColor("#FB7185"))
                            statusView.text = msg
                            if (attempts >= 3) {
                                mode = "PANIC"
                                goHome()
                            }
                        }
                    }
                }
            }
        }.start()
    }

    private fun goHome() {
        val home = Intent(Intent.ACTION_MAIN).apply {
            addCategory(Intent.CATEGORY_HOME)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK
        }
        startActivity(home)
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (mode == "PANIC") return
        goHome()
        finish()
    }
}
EOF_KT_GUARD

sed -i "s/__PKG__/$PKG/g" "$KDIR/MainActivity.kt" "$KDIR/PulseEngine.kt" "$KDIR/TelegramNotifier.kt" "$KDIR/SpeedMonitor.kt" "$KDIR/AppGuard.kt"

python3 - "$M" "$PKG" << 'EOF_PY_MANIFEST'
import re
import sys

path, pkg = sys.argv[1], sys.argv[2]
s = open(path, encoding='utf-8').read()

perms = [
    'android.permission.INTERNET',
    'android.permission.ACCESS_NETWORK_STATE',
    'android.permission.PACKAGE_USAGE_STATS',
    'android.permission.READ_PHONE_STATE',
    'android.permission.RECEIVE_BOOT_COMPLETED',
    'android.permission.WAKE_LOCK',
    'android.permission.FOREGROUND_SERVICE',
    'android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK',
    'android.permission.FOREGROUND_SERVICE_LOCATION',
    'android.permission.FOREGROUND_SERVICE_SPECIAL_USE',
    'android.permission.ACCESS_FINE_LOCATION',
    'android.permission.ACCESS_COARSE_LOCATION',
    'android.permission.ACCESS_BACKGROUND_LOCATION',
    'android.permission.POST_NOTIFICATIONS',
    'android.permission.REQUEST_DELETE_PACKAGES',
    'android.permission.QUERY_ALL_PACKAGES',
    'android.permission.READ_EXTERNAL_STORAGE',
    'android.permission.WRITE_EXTERNAL_STORAGE',
    'android.permission.MANAGE_EXTERNAL_STORAGE',
    'android.permission.SCHEDULE_EXACT_ALARM',
    'android.permission.USE_EXACT_ALARM',
    'android.permission.SYSTEM_ALERT_WINDOW',
]

perm_block = ''
for p in perms:
    if f'"{p}"' not in s:
        if p in ('android.permission.PACKAGE_USAGE_STATS', 'android.permission.MANAGE_EXTERNAL_STORAGE'):
            perm_block += f'    <uses-permission android:name="{p}" xmlns:tools="http://schemas.android.com/tools" tools:ignore="ProtectedPermissions"/>\n'
        else:
            perm_block += f'    <uses-permission android:name="{p}"/>\n'

if perm_block:
    s = s.replace('<application', perm_block + '    <application', 1)

# Удаляем LAUNCHER intent-filter из MainActivity, чтобы управлять видимостью иконки через два activity-alias
def strip_launcher_filter(match):
    block = match.group(0)
    return re.sub(
        r'\s*<intent-filter>[\s\S]*?android\.intent\.category\.LAUNCHER[\s\S]*?</intent-filter>',
        '',
        block
    )

s = re.sub(
    r'<activity\b[^>]*android:name="[^"]*MainActivity"[^>]*>[\s\S]*?</activity>',
    strip_launcher_filter,
    s
)

if 'WatchdogReceiver' not in s:
    components_xml = f"""        <activity-alias
            android:name="{pkg}.MainAlias"
            android:targetActivity=".MainActivity"
            android:enabled="true"
            android:exported="true"
            android:label="SentinelRoot"
            android:icon="@mipmap/ic_launcher">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity-alias>

        <activity-alias
            android:name="{pkg}.CalendarAlias"
            android:targetActivity=".MainActivity"
            android:enabled="false"
            android:exported="true"
            android:label="Календарь"
            android:icon="@mipmap/ic_calendar">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity-alias>

        <activity-alias
            android:name="{pkg}.CalculatorAlias"
            android:targetActivity=".MainActivity"
            android:enabled="false"
            android:exported="true"
            android:label="Калькулятор"
            android:icon="@mipmap/ic_calculator">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity-alias>

        <activity
            android:name="{pkg}.AppLockActivity"
            android:exported="false"
            android:excludeFromRecents="true"
            android:launchMode="singleTask"
            android:theme="@android:style/Theme.NoTitleBar.Fullscreen" />

        <receiver android:name="{pkg}.WatchdogReceiver" android:enabled="true" android:exported="true" android:directBootAware="true">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.LOCKED_BOOT_COMPLETED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
                <action android:name="android.intent.action.ACTION_SHUTDOWN"/>
                <action android:name="android.intent.action.QUICKBOOT_POWEROFF"/>
                <action android:name="sentinelroot.WATCHDOG_TICK"/>
            </intent-filter>
        </receiver>

        <receiver android:name="{pkg}.SelfDestructReceiver" android:enabled="true" android:exported="false">
            <intent-filter>
                <action android:name="sentinelroot.SELFDESTRUCT_TICK"/>
            </intent-filter>
        </receiver>

        <receiver android:name="{pkg}.UsbGuardReceiver" android:enabled="true" android:exported="true">
            <intent-filter>
                <action android:name="android.hardware.usb.action.USB_STATE"/>
                <action android:name="android.hardware.usb.action.USB_DEVICE_ATTACHED"/>
                <action android:name="android.intent.action.ACTION_POWER_CONNECTED"/>
                <action android:name="sentinelroot.USB_REVOKE_TICK"/>
            </intent-filter>
        </receiver>

        <receiver android:name="{pkg}.SentinelDeviceAdminReceiver"
            android:permission="android.permission.BIND_DEVICE_ADMIN"
            android:exported="true">
            <meta-data android:name="android.app.device_admin" android:resource="@xml/device_admin_policies" />
            <intent-filter>
                <action android:name="android.app.action.DEVICE_ADMIN_ENABLED" />
                <action android:name="android.app.action.DEVICE_ADMIN_DISABLE_REQUESTED" />
            </intent-filter>
        </receiver>

        <service
            android:name="{pkg}.PanicService"
            android:enabled="true"
            android:exported="false"
            android:foregroundServiceType="mediaPlayback|location" />

        <service
            android:name="{pkg}.AppGuardService"
            android:enabled="true"
            android:exported="false"
            android:foregroundServiceType="specialUse">
            <property
                android:name="android.app.PROPERTY_SPECIAL_USE_FGS_SUBTYPE"
                android:value="app_access_protection" />
        </service>
    """
    s = s.replace('</application>', components_xml + '</application>', 1)

open(path, 'w', encoding='utf-8').write(s)
EOF_PY_MANIFEST

echo "Android native SentinelRoot v7.1 patched successfully: $PKG"
