package com.cycleclock.cycle_clock

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

/**
 * 原生事件分发器：桥接 Service 与 Flutter EventChannel，并在冷启动时暂存待消费的响铃事件。
 */
object AlarmEventDispatcher {
    @Volatile
    private var sink: EventChannel.EventSink? = null

    @Volatile
    var pendingLaunchEvent: Map<String, Any?>? = null

    fun attach(eventSink: EventChannel.EventSink?) {
        sink = eventSink
    }

    fun emit(event: Map<String, Any?>) {
        val currentSink = sink
        if (currentSink != null) {
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                currentSink.success(event)
            }
        } else if (event["type"] == "ringing") {
            pendingLaunchEvent = event
        }
    }
}

class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.cycleclock/alarm"
        private const val EVENT_CHANNEL = "com.cycleclock/alarm_events"
        private const val REQ_PICK_AUDIO = 2001
        private const val REQ_EXPORT_JSON = 2002
        private const val REQ_IMPORT_JSON = 2003
        private const val REQ_POST_NOTIFICATIONS = 2004
    }

    private var previewPlayer: MediaPlayer? = null
    private var pendingAudioResult: MethodChannel.Result? = null
    private var pendingExportResult: MethodChannel.Result? = null
    private var pendingExportContent: String? = null
    private var pendingImportResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyLockScreenFlags()
        captureLaunchIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureLaunchIntent(intent)
    }

    private fun applyLockScreenFlags() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            )
        }
    }

    private fun captureLaunchIntent(intent: Intent?) {
        val alarmId = intent?.getStringExtra("launchAlarmId") ?: return
        if (alarmId.isBlank()) return
        val event = mapOf(
            "type" to "ringing",
            "alarmId" to alarmId,
            "occurrenceId" to (intent.getStringExtra("launchOccurrenceId") ?: ""),
            "isSnooze" to intent.getBooleanExtra("launchIsSnooze", false),
            "snoozeNumber" to intent.getIntExtra("launchSnoozeNumber", 0)
        )
        AlarmEventDispatcher.pendingLaunchEvent = event
        AlarmEventDispatcher.emit(event)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    AlarmEventDispatcher.attach(events)
                }

                override fun onCancel(arguments: Any?) {
                    AlarmEventDispatcher.attach(null)
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                handleMethodCall(call, result)
            }
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getStorageDirectory" -> {
                result.success(filesDir.absolutePath)
            }
            "syncSchedule" -> {
                @Suppress("UNCHECKED_CAST")
                val rawList = call.argument<List<Map<String, Any?>>>("occurrences") ?: emptyList()
                val parsed = rawList.mapNotNull { parseOccurrenceMap(it) }
                AlarmScheduler.syncOccurrences(this, parsed)
                result.success(null)
            }
            "stopRinging" -> {
                val stopIntent = Intent(this, AlarmForegroundService::class.java).apply {
                    action = AlarmForegroundService.ACTION_STOP_ONLY
                }
                startService(stopIntent)
                result.success(null)
            }
            "triggerSnooze" -> {
                @Suppress("UNCHECKED_CAST")
                val args = call.arguments as? Map<String, Any?>
                val occ = args?.let { parseOccurrenceMap(it) }
                // 使用 ACTION_STOP_ONLY 仅停播音，防止回发 dismissed 事件清除 Flutter 的稍后提醒状态
                val stopIntent = Intent(this, AlarmForegroundService::class.java).apply {
                    action = AlarmForegroundService.ACTION_STOP_ONLY
                }
                startService(stopIntent)
                if (occ != null) {
                    val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
                    AlarmScheduler.scheduleSingle(this, alarmManager, occ)
                }
                result.success(null)
            }
            "requestNotificationPermission" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                ) {
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_POST_NOTIFICATIONS)
                }
                result.success(null)
            }
            "startPreview" -> {
                val ringtoneId = call.argument<String>("ringtoneId") ?: "morning_chime"
                val ringtonePath = call.argument<String>("ringtonePath")
                val volume = (call.argument<Double>("volume") ?: 0.85).toFloat().coerceIn(0.1f, 1.0f)
                startPreviewPlayback(ringtoneId, ringtonePath, volume)
                result.success(null)
            }
            "stopPreview" -> {
                stopPreviewPlayback()
                result.success(null)
            }
            "importAudioFile" -> {
                pendingAudioResult = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "audio/*"
                    putExtra(
                        Intent.EXTRA_MIME_TYPES,
                        arrayOf("audio/mpeg", "audio/mp4", "audio/x-wav", "audio/wav", "audio/aac", "audio/m4a")
                    )
                }
                startActivityForResult(intent, REQ_PICK_AUDIO)
            }
            "exportBackupJson" -> {
                val content = call.argument<String>("jsonContent") ?: "{}"
                val fileName = call.argument<String>("suggestedFileName") ?: "cycle_clock_backup.json"
                pendingExportContent = content
                pendingExportResult = result
                val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/json"
                    putExtra(Intent.EXTRA_TITLE, fileName)
                }
                startActivityForResult(intent, REQ_EXPORT_JSON)
            }
            "importBackupJson" -> {
                pendingImportResult = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain"))
                }
                startActivityForResult(intent, REQ_IMPORT_JSON)
            }
            "checkPermissions" -> {
                result.success(collectPermissions())
            }
            "openPermissionSetting" -> {
                val key = call.argument<String>("key") ?: ""
                openSettingForKey(key)
                result.success(null)
            }
            "consumePendingLaunchEvent" -> {
                val ev = AlarmEventDispatcher.pendingLaunchEvent ?: AlarmForegroundService.currentRingingEvent
                AlarmEventDispatcher.pendingLaunchEvent = null
                result.success(ev)
            }
            else -> result.notImplemented()
        }
    }

    private fun parseOccurrenceMap(map: Map<String, Any?>): NativeOccurrence? {
        val alarmId = map["alarmId"] as? String ?: return null
        val triggerMs = (map["triggerAtMs"] as? Number)?.toLong() ?: return null
        return NativeOccurrence(
            alarmId = alarmId,
            occurrenceId = (map["occurrenceId"] as? String) ?: "${alarmId}_$triggerMs",
            triggerAtMs = triggerMs,
            isSnooze = map["isSnooze"] == true,
            snoozeNumber = (map["snoozeNumber"] as? Number)?.toInt() ?: 0,
            title = (map["title"] as? String) ?: "循时闹钟",
            notes = (map["notes"] as? String) ?: "",
            ringtoneId = (map["ringtoneId"] as? String) ?: "morning_chime",
            ringtoneName = (map["ringtoneName"] as? String) ?: "清晨钟声",
            ringtonePath = map["ringtonePath"] as? String,
            volume = ((map["volume"] as? Number)?.toFloat() ?: 0.85f).coerceIn(0.1f, 1.0f),
            fadeInSeconds = (map["fadeInSeconds"] as? Number)?.toInt() ?: 15,
            ringMode = (map["ringMode"] as? String) ?: "ringAndVibrate",
            snoozeEnabled = map["snoozeEnabled"] != false,
            snoozeIntervalMinutes = (map["snoozeIntervalMinutes"] as? Number)?.toInt() ?: 9,
            snoozeMaxCount = (map["snoozeMaxCount"] as? Number)?.toInt() ?: 0,
            autoSilenceMinutes = (map["autoSilenceMinutes"] as? Number)?.toInt() ?: 5
        )
    }

    private fun startPreviewPlayback(ringtoneId: String, ringtonePath: String?, volume: Float) {
        stopPreviewPlayback()
        try {
            val player = MediaPlayer()
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            val customFile = if (!ringtonePath.isNullOrBlank()) File(ringtonePath) else null
            if (customFile != null && customFile.exists()) {
                player.setDataSource(this, Uri.fromFile(customFile))
            } else {
                val resId = resources.getIdentifier(ringtoneId, "raw", packageName)
                val safeId = if (resId != 0) resId else resources.getIdentifier("morning_chime", "raw", packageName)
                player.setDataSource(this, Uri.parse("android.resource://$packageName/$safeId"))
            }
            player.isLooping = true
            player.setVolume(volume, volume)
            player.prepare()
            player.start()
            previewPlayer = player
        } catch (_: Exception) {
        }
    }

    private fun stopPreviewPlayback() {
        try {
            previewPlayer?.stop()
            previewPlayer?.release()
        } catch (_: Exception) {
        }
        previewPlayer = null
    }

    private fun collectPermissions(): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()

        // 1. 通知权限
        val notifGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        } else {
            val mgr = getSystemService(NotificationManager::class.java)
            mgr.areNotificationsEnabled()
        }
        list.add(
            mapOf(
                "key" to "notifications",
                "title" to "通知权限",
                "description" to "允许发送闹钟响铃通知与锁屏提醒卡片",
                "granted" to notifGranted,
                "critical" to true
            )
        )

        // 2. 精准闹钟权限（Android 12+）
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val exactGranted = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
        list.add(
            mapOf(
                "key" to "exact_alarm",
                "title" to "精准闹钟权限",
                "description" to "确保在省电 Doze 模式下按精确分钟准时唤醒响铃",
                "granted" to exactGranted,
                "critical" to true
            )
        )

        // 3. 锁屏全屏显示权限（Android 14+）
        val notifMgr = getSystemService(NotificationManager::class.java)
        val fullScreenGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            notifMgr.canUseFullScreenIntent()
        } else {
            true
        }
        list.add(
            mapOf(
                "key" to "full_screen",
                "title" to "锁屏全屏响铃权限",
                "description" to "息屏锁屏状态下自动点亮屏幕并弹出全屏闹钟页",
                "granted" to fullScreenGranted,
                "critical" to true
            )
        )

        // 4. 忽略电池优化
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        val batteryIgnored = pm.isIgnoringBatteryOptimizations(packageName)
        list.add(
            mapOf(
                "key" to "battery_optimization",
                "title" to "忽略电池优化",
                "description" to "防止系统后台强杀导致周期闹钟漏响或延迟",
                "granted" to batteryIgnored,
                "critical" to false
            )
        )

        return list
    }

    private fun openSettingForKey(key: String) {
        when (key) {
            "notifications" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                ) {
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_POST_NOTIFICATIONS)
                    return
                }
                val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
                startActivity(intent)
            }
            "exact_alarm" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                        data = Uri.parse("package:$packageName")
                    }
                    startActivity(intent)
                }
            }
            "full_screen" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    val intent = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT).apply {
                        data = Uri.parse("package:$packageName")
                    }
                    startActivity(intent)
                }
            }
            "battery_optimization" -> {
                val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                    data = Uri.parse("package:$packageName")
                }
                try {
                    startActivity(intent)
                } catch (_: Exception) {
                    startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                }
            }
            else -> {
                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.parse("package:$packageName")
                }
                startActivity(intent)
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val uri = data?.data

        when (requestCode) {
            REQ_PICK_AUDIO -> {
                val callback = pendingAudioResult
                pendingAudioResult = null
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    callback?.success(null)
                    return
                }
                try {
                    val displayName = queryDisplayName(uri) ?: "自定义铃声.mp3"
                    val ext = displayName.substringAfterLast('.', "mp3").lowercase()
                    val ringtonesDir = File(filesDir, "ringtones").apply { mkdirs() }
                    val id = "custom_${System.currentTimeMillis()}"
                    val destFile = File(ringtonesDir, "$id.$ext")
                    contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(destFile).use { output ->
                            input.copyTo(output)
                        }
                    }
                    callback?.success(
                        mapOf(
                            "id" to id,
                            "name" to displayName.substringBeforeLast('.'),
                            "filePath" to destFile.absolutePath,
                            "iosSoundName" to "morning_chime.caf"
                        )
                    )
                } catch (e: Exception) {
                    callback?.error("IMPORT_AUDIO_FAILED", e.message, null)
                }
            }
            REQ_EXPORT_JSON -> {
                val callback = pendingExportResult
                val content = pendingExportContent
                pendingExportResult = null
                pendingExportContent = null
                if (resultCode != Activity.RESULT_OK || uri == null || content == null) {
                    callback?.success(false)
                    return
                }
                try {
                    contentResolver.openOutputStream(uri)?.use { out ->
                        out.write(content.toByteArray(Charsets.UTF_8))
                    }
                    callback?.success(true)
                } catch (e: Exception) {
                    callback?.error("EXPORT_JSON_FAILED", e.message, null)
                }
            }
            REQ_IMPORT_JSON -> {
                val callback = pendingImportResult
                pendingImportResult = null
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    callback?.success(null)
                    return
                }
                try {
                    val text = contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.use {
                        it.readText()
                    }
                    callback?.success(text)
                } catch (e: Exception) {
                    callback?.error("IMPORT_JSON_FAILED", e.message, null)
                }
            }
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) return cursor.getString(idx)
            }
        }
        return null
    }

    override fun onDestroy() {
        stopPreviewPlayback()
        super.onDestroy()
    }
}
