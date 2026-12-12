/// 循时（CycleClock）核心周期计算与滚动调度队列引擎。
///
/// 设计原则：
/// 1. 纯函数无副作用，完全基于传入的 [now] 计算，便于单测与时间旅行校验。
/// 2. 周期严格按每次触发节拍推算（anchor + N * interval），不受用户关闭或稍后提醒影响。
/// 3. 稍后提醒（Snooze）作为独立临时触发事件叠加，不干扰主周期序列。
/// 4. 完整支持跨午夜生效时段、月末/闰年边界策略、结束条件、跳过下一次与休假模式。
library;

import '../models/alarm_model.dart';
import '../models/app_settings.dart';

/// 供原生层（Android AlarmManager / iOS UNUserNotificationCenter）调度的具体触发事件。
class ScheduledOccurrence {
  const ScheduledOccurrence({
    required this.alarmId,
    required this.occurrenceId,
    required this.triggerAt,
    required this.isSnooze,
    required this.snoozeNumber,
    required this.alarm,
  });

  final String alarmId;

  /// 唯一事件标识（用于 iOS 通知 identifier 与 Android requestCode 哈希）。
  final String occurrenceId;
  final DateTime triggerAt;
  final bool isSnooze;
  final int snoozeNumber;
  final AlarmItem alarm;

  Map<String, dynamic> toNativeMap() => {
        'alarmId': alarmId,
        'occurrenceId': occurrenceId,
        'triggerAtMs': triggerAt.millisecondsSinceEpoch,
        'isSnooze': isSnooze,
        'snoozeNumber': snoozeNumber,
        'title': alarm.title.isEmpty ? '循时闹钟' : alarm.title,
        'notes': alarm.notes,
        'ringtoneId': alarm.ringtoneId,
        'ringtoneName': alarm.ringtoneName,
        'ringtonePath': alarm.ringtonePath,
        'iosSoundName': alarm.iosSoundName,
        'volume': alarm.volume,
        'fadeInSeconds': alarm.fadeInSeconds,
        'ringMode': alarm.ringMode.name,
        'snoozeEnabled': alarm.snooze.enabled,
        'snoozeIntervalMinutes': alarm.snooze.intervalMinutes,
        'snoozeMaxCount': alarm.snooze.maxCount,
        'autoSilenceMinutes': alarm.autoSilenceMinutes,
      };
}

class CycleEngine {
  const CycleEngine._();

  /// 计算某年某月的总天数（自动处理闰年 2 月）。
  static int daysInMonth(int year, int month) {
    // Dart DateTime(year, month + 1, 0) 会精确回退到当月最后一天
    return DateTime(year, month + 1, 0).day;
  }

  /// 判断时间点 [dt] 是否落在生效时段 [window] 内（含边界，支持跨午夜）。
  static bool isInActiveWindow(DateTime dt, ActiveWindow window) {
    if (!window.enabled) return true;
    final mins = dt.hour * 60 + dt.minute;
    final start = window.startMinutes;
    final end = window.endMinutes;
    if (start == end) {
      // 起止相同时视为全天生效
      return true;
    }
    if (start < end) {
      return mins >= start && mins <= end;
    }
    // 跨午夜时段（如 22:00 - 06:00）：>= 22:00 或 <= 06:00 均有效
    return mins >= start || mins <= end;
  }

  /// 计算间隔模式下第 [stepIndex] 步（stepIndex >= 0）对应的原始触发时间点。
  static DateTime computeIntervalStep(AlarmItem alarm, int stepIndex) {
    final anchor = alarm.effectiveAnchorTime;
    final step = alarm.intervalValue * stepIndex;

    switch (alarm.intervalUnit) {
      case IntervalUnit.hour:
        return anchor.add(Duration(hours: step));
      case IntervalUnit.day:
        return DateTime(
          anchor.year,
          anchor.month,
          anchor.day + step,
          anchor.hour,
          anchor.minute,
        );
      case IntervalUnit.week:
        return DateTime(
          anchor.year,
          anchor.month,
          anchor.day + step * 7,
          anchor.hour,
          anchor.minute,
        );
      case IntervalUnit.month:
        return _addCalendarMonths(anchor, step, alarm);
      case IntervalUnit.quarter:
        return _addCalendarMonths(anchor, step * 3, alarm);
      case IntervalUnit.year:
        return _addCalendarMonths(anchor, step * 12, alarm);
    }
  }

  /// 计算指定年月中「第 N 个 / 最后一个星期几」对应的具体日期时间。
  static DateTime resolveWeekdayOfMonth(
    int year,
    int month,
    WeekdayOrdinal ordinal,
    int weekday,
    int hour,
    int minute,
  ) {
    final targetWeekday = weekday.clamp(1, 7);
    final maxDay = daysInMonth(year, month);
    final int day;

    if (ordinal == WeekdayOrdinal.last) {
      final lastWeekday = DateTime(year, month, maxDay).weekday;
      final diff = (lastWeekday - targetWeekday + 7) % 7;
      day = maxDay - diff;
    } else {
      final firstWeekday = DateTime(year, month, 1).weekday;
      final offset = (targetWeekday - firstWeekday + 7) % 7;
      final nth = ordinal.index + 1; // first=1 .. fourth=4
      day = 1 + offset + (nth - 1) * 7;
    }

    return DateTime(year, month, day, hour, minute);
  }

  /// 按自然历法增加 [monthsToAdd] 个月，支持固定日期（含月末溢出策略）与月内星期序数两种模式。
  static DateTime _addCalendarMonths(
    DateTime anchor,
    int monthsToAdd,
    AlarmItem alarm,
  ) {
    final totalMonths = (anchor.year * 12 + (anchor.month - 1)) + monthsToAdd;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;

    if (alarm.monthlyPatternMode == MonthlyPatternMode.weekdayOfMonth) {
      return resolveWeekdayOfMonth(
        targetYear,
        targetMonth,
        alarm.monthlyWeekdayOrdinal,
        alarm.monthlyWeekday,
        anchor.hour,
        anchor.minute,
      );
    }

    final maxDay = daysInMonth(targetYear, targetMonth);

    if (anchor.day <= maxDay) {
      return DateTime(
        targetYear,
        targetMonth,
        anchor.day,
        anchor.hour,
        anchor.minute,
      );
    }

    // 目标月份天数不足（如 1/31 -> 2 月，或闰年 2/29 -> 平年 2 月）
    if (alarm.monthOverflowPolicy == MonthOverflowPolicy.firstDayOfNextMonth) {
      return DateTime(
        targetYear,
        targetMonth + 1,
        1,
        anchor.hour,
        anchor.minute,
      );
    }
    return DateTime(
      targetYear,
      targetMonth,
      maxDay,
      anchor.hour,
      anchor.minute,
    );
  }

  /// 计算闹钟在 [now] 之后的下一次主周期触发时间（不含临时稍后提醒）。
  /// 若闹钟已关闭、受休假无限期暂停、或已超过结束条件，则返回 null。
  static DateTime? computeNextMainTrigger(
    AlarmItem alarm,
    DateTime now, {
    VacationMode? vacation,
    bool honorSkipNext = true,
  }) {
    final upcoming = previewMainTriggers(
      alarm,
      now,
      count: 1,
      vacation: vacation,
      honorSkipNext: honorSkipNext,
    );
    return upcoming.isEmpty ? null : upcoming.first;
  }

  /// 计算闹钟在 [now] 之后的下一次实际响铃时间（综合考虑激活中的稍后提醒与主周期）。
  static DateTime? computeNextEffectiveTrigger(
    AlarmItem alarm,
    DateTime now, {
    VacationMode? vacation,
  }) {
    if (!alarm.enabled) return null;

    DateTime? snoozeTime;
    if (alarm.activeSnoozeUntilMs != null) {
      final candidate =
          DateTime.fromMillisecondsSinceEpoch(alarm.activeSnoozeUntilMs!);
      if (candidate.isAfter(now)) {
        snoozeTime = candidate;
      }
    }

    final mainTime = computeNextMainTrigger(
      alarm,
      now,
      vacation: vacation,
      honorSkipNext: true,
    );

    if (snoozeTime == null) return mainTime;
    if (mainTime == null) return snoozeTime;
    return snoozeTime.isBefore(mainTime) ? snoozeTime : mainTime;
  }

  /// 预览未来 [count] 次主周期触发时间（用于编辑页预览条与调度队列生成）。
  static List<DateTime> previewMainTriggers(
    AlarmItem alarm,
    DateTime now, {
    int count = 5,
    VacationMode? vacation,
    bool honorSkipNext = true,
    bool ignoreEnabledFlag = false,
  }) {
    if (!ignoreEnabledFlag && !alarm.enabled) return const [];
    if (count <= 0) return const [];

    // 计算休假模式下的最早允许触发边界
    DateTime minThreshold = now;
    if (vacation != null && vacation.affectsAlarm(alarm, now)) {
      if (vacation.resumeAt == null) {
        // 无自动恢复日期：无限期暂停
        return const [];
      }
      if (vacation.resumeAt!.isAfter(minThreshold)) {
        minThreshold = vacation.resumeAt!;
      }
    }

    final rawList = alarm.mode == AlarmMode.regular
        ? _previewRegular(alarm, minThreshold, count + 1)
        : _previewInterval(alarm, minThreshold, count + 1);

    // 应用“跳过下一次”
    final skipMs = honorSkipNext ? alarm.skipNextTargetMs : null;
    final filtered = <DateTime>[];
    for (final dt in rawList) {
      if (skipMs != null && dt.millisecondsSinceEpoch == skipMs) {
        continue;
      }
      filtered.add(dt);
      if (filtered.length >= count) break;
    }
    return filtered;
  }

  /// 常规闹钟未来触发点推算。
  static List<DateTime> _previewRegular(
    AlarmItem alarm,
    DateTime afterTime,
    int count,
  ) {
    final results = <DateTime>[];
    final baseDay = DateTime(
      afterTime.year,
      afterTime.month,
      afterTime.day,
      alarm.hour,
      alarm.minute,
    );

    if (alarm.regularRepeat == RegularRepeatType.once) {
      final candidate =
          baseDay.isAfter(afterTime) ? baseDay : baseDay.add(const Duration(days: 1));
      return [candidate];
    }

    final allowedWeekdays = _resolveAllowedWeekdays(alarm);
    if (allowedWeekdays.isEmpty) return const [];

    // 最多向前搜索 366 天确保找到所需次数
    var dayOffset = 0;
    while (results.length < count && dayOffset < 366 * count) {
      final candidate = DateTime(
        baseDay.year,
        baseDay.month,
        baseDay.day + dayOffset,
        alarm.hour,
        alarm.minute,
      );
      dayOffset++;
      if (!candidate.isAfter(afterTime)) continue;
      if (allowedWeekdays.contains(candidate.weekday)) {
        results.add(candidate);
      }
    }
    return results;
  }

  static Set<int> _resolveAllowedWeekdays(AlarmItem alarm) {
    switch (alarm.regularRepeat) {
      case RegularRepeatType.once:
      case RegularRepeatType.daily:
        return const {1, 2, 3, 4, 5, 6, 7};
      case RegularRepeatType.weekdays:
        return const {1, 2, 3, 4, 5};
      case RegularRepeatType.weekends:
        return const {6, 7};
      case RegularRepeatType.customWeekdays:
        return alarm.customWeekdays.toSet();
    }
  }

  /// 间隔周期闹钟未来触发点推算（严格按 anchor + N * interval，支持生效时段与结束条件）。
  static List<DateTime> _previewInterval(
    AlarmItem alarm,
    DateTime afterTime,
    int count,
  ) {
    final anchor = alarm.effectiveAnchorTime;
    final endCond = alarm.endCondition;
    final untilLimit = endCond.type == EndConditionType.untilDate &&
            endCond.untilDate != null
        ? DateTime(
            endCond.untilDate!.year,
            endCond.untilDate!.month,
            endCond.untilDate!.day,
            23,
            59,
            59,
          )
        : null;

    final usesWeekdayOfMonth = alarm.intervalUnit.isCalendarMonthBased &&
        alarm.monthlyPatternMode == MonthlyPatternMode.weekdayOfMonth;

    // 当存在“重复 N 次后结束”且启用了生效时段或月内星期序数时，需要从 step 0 起统计已发生的有效触发次数；
    // 否则可以使用 O(1) 步长快进，大幅提升历史锚点计算性能。
    final needsExactCountFromAnchor =
        endCond.type == EndConditionType.afterCount &&
            (alarm.activeWindow.enabled || usesWeekdayOfMonth);

    var stepIndex = needsExactCountFromAnchor
        ? 0
        : _estimateStartStepIndex(alarm, anchor, afterTime);

    var validEmittedCount = 0;
    final results = <DateTime>[];

    // 安全上限防止极端配置（如全天被窗口拦截）导致死循环
    const maxIterations = 50000;
    for (var iter = 0; iter < maxIterations && results.length < count; iter++) {
      final candidate = computeIntervalStep(alarm, stepIndex);
      stepIndex++;

      // 月内星期序数模式下，锚点所在月的目标星期几可能早于锚点本身，跳过且不计入次数
      if (usesWeekdayOfMonth && candidate.isBefore(anchor)) {
        continue;
      }

      // 超过截止日期，立即结束
      if (untilLimit != null && candidate.isAfter(untilLimit)) {
        break;
      }

      // 生效时段校验：不在窗口内的触发点静默跳过，不计入有效次数
      if (!isInActiveWindow(candidate, alarm.activeWindow)) {
        continue;
      }

      // 次数上限校验
      if (endCond.type == EndConditionType.afterCount) {
        final effectiveIndex =
            needsExactCountFromAnchor ? validEmittedCount : (stepIndex - 1);
        if (effectiveIndex >= endCond.maxCount) {
          break;
        }
        validEmittedCount++;
      }

      if (candidate.isAfter(afterTime)) {
        results.add(candidate);
      }
    }

    return results;
  }

  /// 使用 O(1) 数学估算快速跳过早于 [afterTime] 的历史步数。
  static int _estimateStartStepIndex(
    AlarmItem alarm,
    DateTime anchor,
    DateTime afterTime,
  ) {
    if (!afterTime.isAfter(anchor)) return 0;
    final diff = afterTime.difference(anchor);
    final iv = alarm.intervalValue;

    switch (alarm.intervalUnit) {
      case IntervalUnit.hour:
        final totalHours = diff.inHours;
        return (totalHours ~/ iv).clamp(0, 1 << 30);
      case IntervalUnit.day:
        final totalDays = diff.inDays;
        return ((totalDays ~/ iv) - 1).clamp(0, 1 << 30);
      case IntervalUnit.week:
        final totalWeeks = diff.inDays ~/ 7;
        return ((totalWeeks ~/ iv) - 1).clamp(0, 1 << 30);
      case IntervalUnit.month:
        final months = (afterTime.year - anchor.year) * 12 +
            (afterTime.month - anchor.month);
        return ((months ~/ iv) - 1).clamp(0, 1 << 30);
      case IntervalUnit.quarter:
        final months = (afterTime.year - anchor.year) * 12 +
            (afterTime.month - anchor.month);
        return ((months ~/ (iv * 3)) - 1).clamp(0, 1 << 30);
      case IntervalUnit.year:
        final years = afterTime.year - anchor.year;
        return ((years ~/ iv) - 1).clamp(0, 1 << 30);
    }
  }

  /// 归并所有启用闹钟的未来触发点，生成最多 [maxTotal] 条按时间排序的滚动调度队列。
  /// iOS 受限于 64 条本地通知上限，默认取 60 条（留 4 条余量给临时稍后提醒）。
  static List<ScheduledOccurrence> buildRollingSchedule(
    List<AlarmItem> alarms,
    DateTime now, {
    int maxTotal = 60,
    VacationMode? vacation,
  }) {
    final activeAlarms = alarms.where((a) => a.enabled).toList();
    if (activeAlarms.isEmpty || maxTotal <= 0) return const [];

    final allOccurrences = <ScheduledOccurrence>[];

    // 每条闹钟预先展开适量的候选触发点，确保高频闹钟不会饿死低频闹钟
    final perAlarmQuota = (maxTotal / activeAlarms.length).ceil().clamp(3, 20);

    for (final alarm in activeAlarms) {
      // 1. 若有正在生效的稍后提醒，优先纳入队列
      if (alarm.activeSnoozeUntilMs != null) {
        final snoozeAt =
            DateTime.fromMillisecondsSinceEpoch(alarm.activeSnoozeUntilMs!);
        if (snoozeAt.isAfter(now)) {
          allOccurrences.add(
            ScheduledOccurrence(
              alarmId: alarm.id,
              occurrenceId:
                  '${alarm.id}_snooze_${snoozeAt.millisecondsSinceEpoch}',
              triggerAt: snoozeAt,
              isSnooze: true,
              snoozeNumber: alarm.activeSnoozeCount,
              alarm: alarm,
            ),
          );
        }
      }

      // 2. 展开主周期触发点
      final triggers = previewMainTriggers(
        alarm,
        now,
        count: perAlarmQuota,
        vacation: vacation,
        honorSkipNext: true,
      );
      for (final dt in triggers) {
        allOccurrences.add(
          ScheduledOccurrence(
            alarmId: alarm.id,
            occurrenceId: '${alarm.id}_main_${dt.millisecondsSinceEpoch}',
            triggerAt: dt,
            isSnooze: false,
            snoozeNumber: 0,
            alarm: alarm,
          ),
        );
      }
    }

    // 按触发时间升序排列，截取最近 maxTotal 条
    allOccurrences.sort((a, b) => a.triggerAt.compareTo(b.triggerAt));
    if (allOccurrences.length > maxTotal) {
      return allOccurrences.sublist(0, maxTotal);
    }
    return allOccurrences;
  }
}
