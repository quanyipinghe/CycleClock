package com.cycleclock.cycle_clock

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Calendar

/**
 * Android 原生轻量周期推算器（与 Dart CycleEngine 完全同构）。
 *
 * 用于在设备重启（BOOT_COMPLETED）、系统时间或时区变更时，
 * 无需拉起 Flutter 引擎即可直接读取 cycle_clock_store.json 并重算下一次触发时间。
 */
data class NativeOccurrence(
    val alarmId: String,
    val occurrenceId: String,
    val triggerAtMs: Long,
    val isSnooze: Boolean,
    val snoozeNumber: Int,
    val title: String,
    val notes: String,
    val ringtoneId: String,
    val ringtoneName: String,
    val ringtonePath: String?,
    val volume: Float,
    val fadeInSeconds: Int,
    val ringMode: String,
    val snoozeEnabled: Boolean,
    val snoozeIntervalMinutes: Int,
    val snoozeMaxCount: Int,
    val autoSilenceMinutes: Int
)

object NativeCycleCalculator {
    private const val STORE_FILE = "cycle_clock_store.json"
    private const val BACKUP_FILE = "cycle_clock_store.json.bak"

    fun loadUpcomingFromStore(context: Context, nowMs: Long = System.currentTimeMillis()): List<NativeOccurrence> {
        val dir = context.filesDir
        val root = readJson(File(dir, STORE_FILE)) ?: readJson(File(dir, BACKUP_FILE)) ?: return emptyList()
        val alarms = root.optJSONArray("alarms") ?: return emptyList()
        val settings = root.optJSONObject("settings")
        val vacation = settings?.optJSONObject("vacationMode")

        val results = mutableListOf<NativeOccurrence>()
        for (i in 0 until alarms.length()) {
            val alarm = alarms.optJSONObject(i) ?: continue
            if (!alarm.optBoolean("enabled", true)) continue
            val occ = computeNextForAlarm(alarm, vacation, nowMs)
            if (occ != null) {
                results.add(occ)
            }
        }
        return results.sortedBy { it.triggerAtMs }
    }

    private fun readJson(file: File): JSONObject? {
        return try {
            if (!file.exists()) return null
            val text = file.readText()
            if (text.isBlank()) null else JSONObject(text)
        } catch (_: Exception) {
            null
        }
    }

    private fun computeNextForAlarm(
        alarm: JSONObject,
        vacation: JSONObject?,
        nowMs: Long
    ): NativeOccurrence? {
        val alarmId = alarm.optString("id", "")
        if (alarmId.isEmpty()) return null

        val snoozeObj = alarm.optJSONObject("snooze")
        val snoozeEnabled = snoozeObj?.optBoolean("enabled", true) ?: true
        val snoozeInterval = snoozeObj?.optInt("intervalMinutes", 9) ?: 9
        val snoozeMax = snoozeObj?.optInt("maxCount", 0) ?: 0

        fun buildOccurrence(triggerMs: Long, isSnooze: Boolean, snoozeNum: Int): NativeOccurrence {
            val rawTitle = alarm.optString("title", "")
            val path = if (alarm.isNull("ringtonePath")) null else alarm.optString("ringtonePath", "")
            return NativeOccurrence(
                alarmId = alarmId,
                occurrenceId = "${alarmId}_${if (isSnooze) "snooze" else "main"}_$triggerMs",
                triggerAtMs = triggerMs,
                isSnooze = isSnooze,
                snoozeNumber = snoozeNum,
                title = if (rawTitle.isBlank()) "循时闹钟" else rawTitle,
                notes = alarm.optString("notes", ""),
                ringtoneId = alarm.optString("ringtoneId", "morning_chime"),
                ringtoneName = alarm.optString("ringtoneName", "清晨钟声"),
                ringtonePath = if (path.isNullOrBlank()) null else path,
                volume = alarm.optDouble("volume", 0.85).toFloat().coerceIn(0.1f, 1.0f),
                fadeInSeconds = alarm.optInt("fadeInSeconds", 15),
                ringMode = alarm.optString("ringMode", "ringAndVibrate"),
                snoozeEnabled = snoozeEnabled,
                snoozeIntervalMinutes = snoozeInterval.coerceIn(1, 60),
                snoozeMaxCount = snoozeMax.coerceIn(0, 5),
                autoSilenceMinutes = alarm.optInt("autoSilenceMinutes", 5).coerceIn(1, 30)
            )
        }

        val activeSnoozeMs = if (alarm.isNull("activeSnoozeUntilMs")) null else alarm.optLong("activeSnoozeUntilMs", 0L)
        val snoozeValidMs = if (activeSnoozeMs != null && activeSnoozeMs > nowMs) activeSnoozeMs else null

        val mainNextMs = computeNextMainTriggerMs(alarm, vacation, nowMs)
        return when {
            snoozeValidMs != null && (mainNextMs == null || snoozeValidMs < mainNextMs) ->
                buildOccurrence(snoozeValidMs, true, alarm.optInt("activeSnoozeCount", 1))
            mainNextMs != null ->
                buildOccurrence(mainNextMs, false, 0)
            else -> null
        }
    }

    private fun computeNextMainTriggerMs(
        alarm: JSONObject,
        vacation: JSONObject?,
        nowMs: Long
    ): Long? {
        val mode = alarm.optString("mode", "regular")
        var minThreshold = nowMs

        if (vacation != null && vacation.optBoolean("enabled", false)) {
            val scope = vacation.optString("scope", "all")
            val affected = scope == "all" || mode == "interval"
            if (affected) {
                val resumeMs = if (vacation.isNull("resumeAtMs")) null else vacation.optLong("resumeAtMs", 0L)
                if (resumeMs == null) return null
                if (resumeMs > minThreshold) {
                    minThreshold = resumeMs
                }
            }
        }

        val skipMs = if (alarm.isNull("skipNextTargetMs")) null else alarm.optLong("skipNextTargetMs", -1L)
        val candidates = if (mode == "regular") {
            computeRegularCandidates(alarm, minThreshold, 2)
        } else {
            computeIntervalCandidates(alarm, minThreshold, 2)
        }
        return candidates.firstOrNull { skipMs == null || it != skipMs }
    }

    private fun computeRegularCandidates(alarm: JSONObject, afterMs: Long, count: Int): List<Long> {
        val hour = alarm.optInt("hour", 8).coerceIn(0, 23)
        val minute = alarm.optInt("minute", 0).coerceIn(0, 59)
        val repeat = alarm.optString("regularRepeat", "daily")

        val base = Calendar.getInstance().apply {
            timeInMillis = afterMs
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }

        if (repeat == "once") {
            if (base.timeInMillis <= afterMs) {
                base.add(Calendar.DAY_OF_MONTH, 1)
            }
            return listOf(base.timeInMillis)
        }

        val allowed = when (repeat) {
            "daily" -> setOf(1, 2, 3, 4, 5, 6, 7)
            "weekdays" -> setOf(1, 2, 3, 4, 5)
            "weekends" -> setOf(6, 7)
            else -> parseWeekdays(alarm.optJSONArray("customWeekdays"))
        }
        if (allowed.isEmpty()) return emptyList()

        val result = mutableListOf<Long>()
        for (offset in 0 until 366 * count) {
            val cal = (base.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, offset) }
            if (cal.timeInMillis <= afterMs) continue
            val isoWeekday = toIsoWeekday(cal.get(Calendar.DAY_OF_WEEK))
            if (allowed.contains(isoWeekday)) {
                result.add(cal.timeInMillis)
                if (result.size >= count) break
            }
        }
        return result
    }

    private fun computeIntervalCandidates(alarm: JSONObject, afterMs: Long, count: Int): List<Long> {
        val anchorMs = alarm.optLong("anchorTimeMs", afterMs)
        val iv = alarm.optInt("intervalValue", 1).coerceAtLeast(1)
        val unit = alarm.optString("intervalUnit", "day")
        val policy = alarm.optString("monthOverflowPolicy", "lastDayOfMonth")
        val monthlyPatternMode = alarm.optString("monthlyPatternMode", "dayOfMonth")
        val monthlyWeekdayOrdinal = alarm.optString("monthlyWeekdayOrdinal", "last")
        val monthlyWeekday = alarm.optInt("monthlyWeekday", 1).coerceIn(1, 7)
        val isCalendarMonthBased = unit == "month" || unit == "quarter" || unit == "year"
        val usesWeekdayOfMonth = isCalendarMonthBased && monthlyPatternMode == "weekdayOfMonth"
        val window = alarm.optJSONObject("activeWindow")
        val winEnabled = window?.optBoolean("enabled", false) ?: false
        val winStart = window?.optInt("startMinutes", 540) ?: 540
        val winEnd = window?.optInt("endMinutes", 1260) ?: 1260

        val endCond = alarm.optJSONObject("endCondition")
        val endType = endCond?.optString("type", "never") ?: "never"
        val maxCount = endCond?.optInt("maxCount", 10) ?: 10
        val untilMs = if (endCond == null || endCond.isNull("untilDateMs")) null else {
            val cal = Calendar.getInstance().apply {
                timeInMillis = endCond.optLong("untilDateMs", 0L)
                set(Calendar.HOUR_OF_DAY, 23)
                set(Calendar.MINUTE, 59)
                set(Calendar.SECOND, 59)
                set(Calendar.MILLISECOND, 0)
            }
            cal.timeInMillis
        }

        val anchorCal = Calendar.getInstance().apply {
            timeInMillis = anchorMs
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }

        val needsExactCount = endType == "afterCount" && (winEnabled || usesWeekdayOfMonth)
        var stepIndex = if (needsExactCount) 0L else estimateStep(anchorCal, afterMs, iv, unit)
        var validCount = 0L
        val results = mutableListOf<Long>()

        for (iter in 0 until 50000) {
            if (results.size >= count) break
            val candidateCal = computeStepCalendar(
                anchorCal,
                stepIndex,
                iv,
                unit,
                policy,
                monthlyPatternMode,
                monthlyWeekdayOrdinal,
                monthlyWeekday
            )
            val candidateMs = candidateCal.timeInMillis
            stepIndex++

            if (usesWeekdayOfMonth && candidateMs < anchorCal.timeInMillis) {
                continue
            }

            if (untilMs != null && candidateMs > untilMs) break

            if (winEnabled && !inActiveWindow(candidateCal, winStart, winEnd)) {
                continue
            }

            if (endType == "afterCount") {
                val eff = if (needsExactCount) validCount else (stepIndex - 1)
                if (eff >= maxCount) break
                validCount++
            }

            if (candidateMs > afterMs) {
                results.add(candidateMs)
            }
        }
        return results
    }

    private fun estimateStep(anchor: Calendar, afterMs: Long, iv: Int, unit: String): Long {
        if (afterMs <= anchor.timeInMillis) return 0L
        val diffMs = afterMs - anchor.timeInMillis
        return when (unit) {
            "hour" -> (diffMs / (3600_000L * iv)).coerceAtLeast(0L)
            "day" -> ((diffMs / (86400_000L * iv)) - 1L).coerceAtLeast(0L)
            "week" -> ((diffMs / (7L * 86400_000L * iv)) - 1L).coerceAtLeast(0L)
            else -> 0L
        }
    }

    private fun computeStepCalendar(
        anchor: Calendar,
        stepIndex: Long,
        iv: Int,
        unit: String,
        policy: String,
        monthlyPatternMode: String,
        monthlyWeekdayOrdinal: String,
        monthlyWeekday: Int
    ): Calendar {
        val step = (stepIndex * iv).toInt()
        val cal = anchor.clone() as Calendar
        when (unit) {
            "hour" -> cal.add(Calendar.HOUR_OF_DAY, step)
            "day" -> cal.add(Calendar.DAY_OF_MONTH, step)
            "week" -> cal.add(Calendar.DAY_OF_MONTH, step * 7)
            "month" -> return addCalendarMonths(
                anchor,
                step,
                policy,
                monthlyPatternMode,
                monthlyWeekdayOrdinal,
                monthlyWeekday
            )
            "quarter" -> return addCalendarMonths(
                anchor,
                step * 3,
                policy,
                monthlyPatternMode,
                monthlyWeekdayOrdinal,
                monthlyWeekday
            )
            "year" -> return addCalendarMonths(
                anchor,
                step * 12,
                policy,
                monthlyPatternMode,
                monthlyWeekdayOrdinal,
                monthlyWeekday
            )
        }
        return cal
    }

    private fun addCalendarMonths(
        anchor: Calendar,
        monthsToAdd: Int,
        policy: String,
        monthlyPatternMode: String,
        monthlyWeekdayOrdinal: String,
        monthlyWeekday: Int
    ): Calendar {
        val totalMonths = anchor.get(Calendar.YEAR) * 12 + anchor.get(Calendar.MONTH) + monthsToAdd
        val targetYear = totalMonths / 12
        val targetMonth = totalMonths % 12
        val hour = anchor.get(Calendar.HOUR_OF_DAY)
        val minute = anchor.get(Calendar.MINUTE)

        val probe = Calendar.getInstance().apply {
            clear()
            set(targetYear, targetMonth, 1, hour, minute, 0)
        }
        val maxDay = probe.getActualMaximum(Calendar.DAY_OF_MONTH)

        if (monthlyPatternMode == "weekdayOfMonth") {
            val day = if (monthlyWeekdayOrdinal == "last") {
                probe.set(Calendar.DAY_OF_MONTH, maxDay)
                val lastWd = toIsoWeekday(probe.get(Calendar.DAY_OF_WEEK))
                val diff = (lastWd - monthlyWeekday + 7) % 7
                maxDay - diff
            } else {
                val firstWd = toIsoWeekday(probe.get(Calendar.DAY_OF_WEEK))
                val offset = (monthlyWeekday - firstWd + 7) % 7
                val nth = when (monthlyWeekdayOrdinal) {
                    "first" -> 1
                    "second" -> 2
                    "third" -> 3
                    "fourth" -> 4
                    else -> 1
                }
                1 + offset + (nth - 1) * 7
            }
            probe.set(Calendar.DAY_OF_MONTH, day)
            return probe
        }

        val anchorDay = anchor.get(Calendar.DAY_OF_MONTH)
        if (anchorDay <= maxDay) {
            probe.set(Calendar.DAY_OF_MONTH, anchorDay)
        } else if (policy == "firstDayOfNextMonth") {
            probe.add(Calendar.MONTH, 1)
            probe.set(Calendar.DAY_OF_MONTH, 1)
        } else {
            probe.set(Calendar.DAY_OF_MONTH, maxDay)
        }
        return probe
    }

    private fun inActiveWindow(cal: Calendar, startMin: Int, endMin: Int): Boolean {
        if (startMin == endMin) return true
        val mins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        return if (startMin < endMin) {
            mins in startMin..endMin
        } else {
            mins >= startMin || mins <= endMin
        }
    }

    private fun parseWeekdays(arr: JSONArray?): Set<Int> {
        if (arr == null) return setOf(1, 2, 3, 4, 5)
        val set = mutableSetOf<Int>()
        for (i in 0 until arr.length()) {
            val d = arr.optInt(i, -1)
            if (d in 1..7) set.add(d)
        }
        return set
    }

    private fun toIsoWeekday(calendarDayOfWeek: Int): Int {
        return when (calendarDayOfWeek) {
            Calendar.MONDAY -> 1
            Calendar.TUESDAY -> 2
            Calendar.WEDNESDAY -> 3
            Calendar.THURSDAY -> 4
            Calendar.FRIDAY -> 5
            Calendar.SATURDAY -> 6
            else -> 7
        }
    }
}
