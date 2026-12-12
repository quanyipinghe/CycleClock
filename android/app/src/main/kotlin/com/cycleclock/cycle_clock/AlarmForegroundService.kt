package com.cycleclock.cycle_clock

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import java.io.File

/**
 * 响铃期间短时前台服务：
 * 1. 通过 USAGE_ALARM 独立音频流循环播放铃声，绕过媒体静音。
 * 2. 支持自定义音量、铃声渐强（Fade-in）与震动模式。
 * 3. 通过 FullScreenIntent 唤醒锁屏并拉起 Flutter 全屏响铃页。
 * 4. 支持通知栏直接点击「稍后提醒」或「关闭」，以及超时自动静音。
 */
class AlarmForegroundService : Service() {
    companion object {
        const val CHANNEL_ID = "cycle_clock_alarm_ringing_v2"
        const val NOTIFICATION_ID = 4096
        const val ACTION_START_RINGING = "com.cycleclock.action.START_RINGING"
        const val ACTION_DISMISS = "com.cycleclock.action.DISMISS"
        const val ACTION_SNOOZE = "com.cycleclock.action.SNOOZE"
        const val ACTION_STOP_ONLY = "com.cycleclock.action.STOP_ONLY"

        @Volatile
        var currentRingingAlarmId: String? = null
            private set

        @Volatile
        var currentRingingEvent: Map<String, Any?>? = null
            private set
    }

    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var fadeRunnable: Runnable? = null
    private var autoSilenceRunnable: Runnable? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP_ONLY -> {
                // 仅静默停止播音与前台服务，不发送 dismissed 事件，避免冲掉 Flutter 侧的稍后提醒状态
                stopRingingInternal()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_DISMISS -> {
                val alarmId = intent.getStringExtra("alarmId") ?: currentRingingAlarmId ?: ""
                stopRingingInternal()
                AlarmEventDispatcher.emit(mapOf("type" to "dismissed", "alarmId" to alarmId))
                AlarmScheduler.rebuildFromDisk(this)
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_SNOOZE -> {
                val alarmId = intent.getStringExtra("alarmId") ?: currentRingingAlarmId ?: ""
                val snoozeMinutes = intent.getIntExtra("snoozeIntervalMinutes", 9).coerceIn(1, 60)
                val nextSnoozeNum = intent.getIntExtra("snoozeNumber", 0) + 1
                stopRingingInternal()
                scheduleQuickSnooze(intent, snoozeMinutes, nextSnoozeNum)
                AlarmEventDispatcher.emit(
                    mapOf(
                        "type" to "snoozed",
                        "alarmId" to alarmId,
                        "snoozeMinutes" to snoozeMinutes,
                        "snoozeNumber" to nextSnoozeNum
                    )
                )
                stopSelf()
                return START_NOT_STICKY
            }
            else -> {
                startRingingInternal(intent)
                return START_STICKY
            }
        }
    }

    private fun startRingingInternal(intent: Intent?) {
        stopRingingInternal()
        if (intent == null) return

        val alarmId = intent.getStringExtra("alarmId") ?: ""
        val occurrenceId = intent.getStringExtra("occurrenceId") ?: ""
        val title = intent.getStringExtra("title") ?: "循时闹钟"
        val notes = intent.getStringExtra("notes") ?: ""
        val ringtoneId = intent.getStringExtra("ringtoneId") ?: "morning_chime"
        val ringtonePath = intent.getStringExtra("ringtonePath")
        val volume = intent.getFloatExtra("volume", 0.85f).coerceIn(0.1f, 1.0f)
        val fadeInSeconds = intent.getIntExtra("fadeInSeconds", 15).coerceAtLeast(0)
        val ringMode = intent.getStringExtra("ringMode") ?: "ringAndVibrate"
        val isSnooze = intent.getBooleanExtra("isSnooze", false)
        val snoozeNumber = intent.getIntExtra("snoozeNumber", 0)
        val snoozeEnabled = intent.getBooleanExtra("snoozeEnabled", true)
        val snoozeIntervalMinutes = intent.getIntExtra("snoozeIntervalMinutes", 9)
        val snoozeMaxCount = intent.getIntExtra("snoozeMaxCount", 0)
        val autoSilenceMinutes = intent.getIntExtra("autoSilenceMinutes", 5).coerceIn(1, 30)

        currentRingingAlarmId = alarmId
        ensureChannel()

        // 全屏锁屏唤醒 Intent
        val fullScreenIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("launchAlarmId", alarmId)
            putExtra("launchOccurrenceId", occurrenceId)
            putExtra("launchIsSnooze", isSnooze)
            putExtra("launchSnoozeNumber", snoozeNumber)
        }
        val fullScreenPendingIntent = PendingIntent.getActivity(
            this,
            9001,
            fullScreenIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val dismissIntent = Intent(this, AlarmForegroundService::class.java).apply {
            action = ACTION_DISMISS
            putExtra("alarmId", alarmId)
        }
        val dismissPi = PendingIntent.getService(
            this,
            9002,
            dismissIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }

        builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText(if (notes.isNotBlank()) notes else "闹钟正在响铃")
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setUsesChronometer(true)
            .setDefaults(Notification.DEFAULT_LIGHTS)
            .setFullScreenIntent(fullScreenPendingIntent, true)
            .setContentIntent(fullScreenPendingIntent)
            .addAction(
                Notification.Action.Builder(null, "关闭", dismissPi).build()
            )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12+ 默认会延迟显示前台服务通知，必须声明立即展示
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        } else {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_MAX)
        }

        val canSnooze = snoozeEnabled && (snoozeMaxCount == 0 || snoozeNumber < snoozeMaxCount)
        if (canSnooze) {
            val snoozeIntent = Intent(this, AlarmForegroundService::class.java).apply {
                action = ACTION_SNOOZE
                putExtras(intent)
            }
            val snoozePi = PendingIntent.getService(
                this,
                9003,
                snoozeIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            builder.addAction(
                Notification.Action.Builder(null, "稍后提醒(${snoozeIntervalMinutes}分钟)", snoozePi).build()
            )
        }

        startForeground(NOTIFICATION_ID, builder.build())

        val ringingPayload = mapOf(
            "type" to "ringing",
            "alarmId" to alarmId,
            "occurrenceId" to occurrenceId,
            "isSnooze" to isSnooze,
            "snoozeNumber" to snoozeNumber
        )
        currentRingingEvent = ringingPayload

        // 通知 Flutter 层进入全屏响铃页
        AlarmEventDispatcher.emit(ringingPayload)

        // 尝试直接拉起 Activity（部分国产 ROM 在亮屏状态下需要显式启动）
        try {
            startActivity(fullScreenIntent)
        } catch (_: Exception) {
        }

        if (ringMode != "vibrateOnly") {
            startAudioPlayback(ringtoneId, ringtonePath, volume, fadeInSeconds)
        }
        if (ringMode != "ringOnly") {
            startVibration()
        }

        // 到点触发后立即重算下一次主周期调度，严格保证周期节拍不丢失
        AlarmScheduler.rebuildFromDisk(this)

        // 超时自动静音保护
        autoSilenceRunnable = Runnable {
            stopRingingInternal()
            AlarmEventDispatcher.emit(mapOf("type" to "dismissed", "alarmId" to alarmId))
            stopSelf()
        }
        mainHandler.postDelayed(autoSilenceRunnable!!, autoSilenceMinutes * 60_000L)
    }

    private fun startAudioPlayback(
        ringtoneId: String,
        ringtonePath: String?,
        targetVolume: Float,
        fadeInSeconds: Int
    ) {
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
                val resId = resolveRawResourceId(ringtoneId)
                val uri = Uri.parse("android.resource://$packageName/$resId")
                player.setDataSource(this, uri)
            }

            player.isLooping = true
            player.prepare()

            if (fadeInSeconds <= 0) {
                player.setVolume(targetVolume, targetVolume)
                player.start()
            } else {
                val startVol = 0.05f
                player.setVolume(startVol, startVol)
                player.start()

                val totalSteps = (fadeInSeconds * 5).coerceAtLeast(1)
                var currentStep = 0
                val runnable = object : Runnable {
                    override fun run() {
                        currentStep++
                        val ratio = (currentStep.toFloat() / totalSteps.toFloat()).coerceIn(0f, 1f)
                        val vol = startVol + (targetVolume - startVol) * ratio
                        try {
                            mediaPlayer?.setVolume(vol, vol)
                        } catch (_: Exception) {
                            return
                        }
                        if (currentStep < totalSteps) {
                            mainHandler.postDelayed(this, 200L)
                        }
                    }
                }
                fadeRunnable = runnable
                mainHandler.postDelayed(runnable, 200L)
            }
            mediaPlayer = player
        } catch (_: Exception) {
        }
    }

    private fun startVibration() {
        val vib = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val mgr = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
            mgr.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        vibrator = vib
        val pattern = longArrayOf(0, 600, 400, 600, 1000)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vib.vibrate(VibrationEffect.createWaveform(pattern, 0))
        } else {
            @Suppress("DEPRECATION")
            vib.vibrate(pattern, 0)
        }
    }

    private fun scheduleQuickSnooze(sourceIntent: Intent, minutes: Int, nextSnoozeNum: Int) {
        val alarmId = sourceIntent.getStringExtra("alarmId") ?: return
        val triggerAtMs = System.currentTimeMillis() + minutes * 60_000L
        val occ = NativeOccurrence(
            alarmId = alarmId,
            occurrenceId = "${alarmId}_snooze_$triggerAtMs",
            triggerAtMs = triggerAtMs,
            isSnooze = true,
            snoozeNumber = nextSnoozeNum,
            title = sourceIntent.getStringExtra("title") ?: "循时闹钟",
            notes = sourceIntent.getStringExtra("notes") ?: "",
            ringtoneId = sourceIntent.getStringExtra("ringtoneId") ?: "morning_chime",
            ringtoneName = sourceIntent.getStringExtra("ringtoneName") ?: "清晨钟声",
            ringtonePath = sourceIntent.getStringExtra("ringtonePath"),
            volume = sourceIntent.getFloatExtra("volume", 0.85f),
            fadeInSeconds = sourceIntent.getIntExtra("fadeInSeconds", 15),
            ringMode = sourceIntent.getStringExtra("ringMode") ?: "ringAndVibrate",
            snoozeEnabled = sourceIntent.getBooleanExtra("snoozeEnabled", true),
            snoozeIntervalMinutes = minutes,
            snoozeMaxCount = sourceIntent.getIntExtra("snoozeMaxCount", 0),
            autoSilenceMinutes = sourceIntent.getIntExtra("autoSilenceMinutes", 5)
        )
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as android.app.AlarmManager
        AlarmScheduler.scheduleSingle(this, alarmManager, occ)
    }

    private fun resolveRawResourceId(ringtoneId: String): Int {
        val id = resources.getIdentifier(ringtoneId, "raw", packageName)
        return if (id != 0) id else resources.getIdentifier("morning_chime", "raw", packageName)
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val mgr = getSystemService(NotificationManager::class.java)
            if (mgr.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "循时闹钟响铃",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    description = "闹钟响铃、顶部横幅与锁屏全屏提醒通道"
                    setSound(null, null)
                    enableVibration(false)
                    enableLights(true)
                    setShowBadge(true)
                    setBypassDnd(true)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
                mgr.createNotificationChannel(channel)
            }
        }
    }

    private fun stopRingingInternal() {
        fadeRunnable?.let { mainHandler.removeCallbacks(it) }
        fadeRunnable = null
        autoSilenceRunnable?.let { mainHandler.removeCallbacks(it) }
        autoSilenceRunnable = null
        try {
            mediaPlayer?.stop()
            mediaPlayer?.release()
        } catch (_: Exception) {
        }
        mediaPlayer = null
        try {
            vibrator?.cancel()
        } catch (_: Exception) {
        }
        vibrator = null
        currentRingingAlarmId = null
        currentRingingEvent = null
    }

    override fun onDestroy() {
        stopRingingInternal()
        super.onDestroy()
    }
}
