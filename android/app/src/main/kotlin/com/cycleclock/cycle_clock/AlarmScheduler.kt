package com.cycleclock.cycle_clock

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Android 精准闹钟调度器：基于 AlarmManager.setAlarmClock() 确保 Doze 模式下准时唤醒。
 */
object AlarmScheduler {
    private const val PREFS_NAME = "cycle_clock_scheduler_prefs"
    private const val KEY_REGISTERED_IDS = "registered_request_codes"

    @Synchronized
    fun syncOccurrences(context: Context, occurrences: List<NativeOccurrence>) {
        cancelAll(context)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()

        // Android 端每个 alarmId 只需注册最早的一次触发（到点响铃后自动重算下一次）
        val nextPerAlarm = LinkedHashMap<String, NativeOccurrence>()
        for (occ in occurrences.sortedBy { it.triggerAtMs }) {
            if (occ.triggerAtMs <= now) continue
            if (!nextPerAlarm.containsKey(occ.alarmId)) {
                nextPerAlarm[occ.alarmId] = occ
            }
        }

        val registeredCodes = mutableSetOf<String>()
        for (occ in nextPerAlarm.values) {
            val code = scheduleSingle(context, alarmManager, occ, trackCode = false)
            registeredCodes.add(code.toString())
        }
        prefs.edit().putStringSet(KEY_REGISTERED_IDS, registeredCodes).apply()
    }

    @Synchronized
    fun scheduleSingle(
        context: Context,
        alarmManager: AlarmManager,
        occ: NativeOccurrence,
        trackCode: Boolean = true
    ): Int {
        // 稍后提醒与主周期使用独立 requestCode，避免互相覆盖
        val keySeed = if (occ.isSnooze) "${occ.alarmId}_snooze" else occ.alarmId
        val requestCode = keySeed.hashCode() and 0x7FFFFFFF
        val triggerIntent = Intent(context, AlarmTriggerReceiver::class.java).apply {
            action = AlarmTriggerReceiver.ACTION_ALARM_TRIGGER
            putExtra("alarmId", occ.alarmId)
            putExtra("occurrenceId", occ.occurrenceId)
            putExtra("isSnooze", occ.isSnooze)
            putExtra("snoozeNumber", occ.snoozeNumber)
            putExtra("title", occ.title)
            putExtra("notes", occ.notes)
            putExtra("ringtoneId", occ.ringtoneId)
            putExtra("ringtoneName", occ.ringtoneName)
            putExtra("ringtonePath", occ.ringtonePath)
            putExtra("volume", occ.volume)
            putExtra("fadeInSeconds", occ.fadeInSeconds)
            putExtra("ringMode", occ.ringMode)
            putExtra("snoozeEnabled", occ.snoozeEnabled)
            putExtra("snoozeIntervalMinutes", occ.snoozeIntervalMinutes)
            putExtra("snoozeMaxCount", occ.snoozeMaxCount)
            putExtra("autoSilenceMinutes", occ.autoSilenceMinutes)
        }

        val pendingIntent = PendingIntent.getBroadcast(
            context,
            requestCode,
            triggerIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val showIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val showPendingIntent = PendingIntent.getActivity(
            context,
            requestCode + 1,
            showIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val canExact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
        if (canExact) {
            val info = AlarmManager.AlarmClockInfo(occ.triggerAtMs, showPendingIntent)
            alarmManager.setAlarmClock(info, pendingIntent)
        } else {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                occ.triggerAtMs,
                pendingIntent
            )
        }
        if (trackCode) {
            // 将单独注册的稍后提醒等 requestCode 同步写入追踪集合，防止删除闹钟后残留幽灵定时
            trackRequestCode(context, requestCode)
        }
        return requestCode
    }

    private fun trackRequestCode(context: Context, requestCode: Int) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val existing = prefs.getStringSet(KEY_REGISTERED_IDS, emptySet())?.toMutableSet() ?: mutableSetOf()
        if (existing.add(requestCode.toString())) {
            prefs.edit().putStringSet(KEY_REGISTERED_IDS, existing).apply()
        }
    }

    @Synchronized
    fun cancelAll(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val codes = prefs.getStringSet(KEY_REGISTERED_IDS, emptySet()) ?: emptySet()
        for (codeStr in codes) {
            val code = codeStr.toIntOrNull() ?: continue
            val intent = Intent(context, AlarmTriggerReceiver::class.java).apply {
                action = AlarmTriggerReceiver.ACTION_ALARM_TRIGGER
            }
            val pi = PendingIntent.getBroadcast(
                context,
                code,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pi != null) {
                alarmManager.cancel(pi)
                pi.cancel()
            }
        }
        prefs.edit().remove(KEY_REGISTERED_IDS).apply()
    }

    fun rebuildFromDisk(context: Context) {
        val upcoming = NativeCycleCalculator.loadUpcomingFromStore(context)
        syncOccurrences(context, upcoming)
    }
}
