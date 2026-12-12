/// 循时（CycleClock）简体中文文案与日期/倒计时/周期规则格式化工具。
library;

import '../models/alarm_model.dart';

class AppStrings {
  const AppStrings._();

  static const String appName = '循时';
  static const String appSubtitle = 'CycleClock';

  static const List<String> weekdayShort = [
    '周一',
    '周二',
    '周三',
    '周四',
    '周五',
    '周六',
    '周日',
  ];

  static String unitLabel(IntervalUnit unit) {
    switch (unit) {
      case IntervalUnit.hour:
        return '小时';
      case IntervalUnit.day:
        return '天';
      case IntervalUnit.week:
        return '周';
      case IntervalUnit.month:
        return '个月';
      case IntervalUnit.quarter:
        return '个季度';
      case IntervalUnit.year:
        return '年';
    }
  }

  static String ringModeLabel(RingMode mode) {
    switch (mode) {
      case RingMode.ringAndVibrate:
        return '铃声 + 震动';
      case RingMode.vibrateOnly:
        return '仅震动';
      case RingMode.ringOnly:
        return '仅铃声';
    }
  }

  static String overflowPolicyLabel(MonthOverflowPolicy policy) {
    switch (policy) {
      case MonthOverflowPolicy.lastDayOfMonth:
        return '当月最后一天触发';
      case MonthOverflowPolicy.firstDayOfNextMonth:
        return '顺延至下月 1 日';
    }
  }

  static String weekdayOrdinalLabel(WeekdayOrdinal ordinal) {
    switch (ordinal) {
      case WeekdayOrdinal.first:
        return '第 1 个';
      case WeekdayOrdinal.second:
        return '第 2 个';
      case WeekdayOrdinal.third:
        return '第 3 个';
      case WeekdayOrdinal.fourth:
        return '第 4 个';
      case WeekdayOrdinal.last:
        return '最后一个';
    }
  }

  static String monthlyWeekdayRuleLabel(WeekdayOrdinal ordinal, int weekday) {
    final wd = weekdayShort[(weekday - 1).clamp(0, 6)];
    return '${weekdayOrdinalLabel(ordinal)}$wd';
  }

  static String pad2(int n) => n.toString().padLeft(2, '0');

  /// 按 12/24 小时制格式化时分。
  static String formatHourMinute(int hour, int minute, {required bool use24h}) {
    if (use24h) {
      return '${pad2(hour)}:${pad2(minute)}';
    }
    final period = hour < 12 ? '上午' : '下午';
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$period ${pad2(h12)}:${pad2(minute)}';
  }

  static String formatMinutesOfDay(int totalMinutes) {
    final h = (totalMinutes ~/ 60) % 24;
    final m = totalMinutes % 60;
    return '${pad2(h)}:${pad2(m)}';
  }

  /// 格式化完整日期、星期与时间（用于触发时间预览条）。
  static String formatFullDateTime(DateTime dt, {required bool use24h}) {
    final wd = weekdayShort[dt.weekday - 1];
    final timeStr = formatHourMinute(dt.hour, dt.minute, use24h: use24h);
    return '${dt.year}/${pad2(dt.month)}/${pad2(dt.day)} $wd $timeStr';
  }

  static String formatDateOnly(DateTime dt) {
    return '${dt.year}-${pad2(dt.month)}-${pad2(dt.day)}';
  }

  /// 格式化距离下次响铃的倒计时（如「2 天 3 小时 15 分钟」）。
  static String formatCountdown(Duration diff) {
    if (diff.isNegative || diff.inSeconds < 60) {
      return '不到 1 分钟';
    }
    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final minutes = diff.inMinutes % 60;
    final parts = <String>[];
    if (days > 0) parts.add('$days 天');
    if (hours > 0) parts.add('$hours 小时');
    if (minutes > 0 || parts.isEmpty) parts.add('$minutes 分钟');
    return parts.join(' ');
  }

  /// 生成单条闹钟卡片的周期规则简述。
  static String describeRule(AlarmItem alarm) {
    if (alarm.mode == AlarmMode.regular) {
      switch (alarm.regularRepeat) {
        case RegularRepeatType.once:
          return '仅响一次';
        case RegularRepeatType.daily:
          return '每天';
        case RegularRepeatType.weekdays:
          return '周一至周五';
        case RegularRepeatType.weekends:
          return '周末';
        case RegularRepeatType.customWeekdays:
          if (alarm.customWeekdays.length == 7) return '每天';
          return alarm.customWeekdays
              .map((d) => weekdayShort[(d - 1).clamp(0, 6)])
              .join('、');
      }
    }

    final base = '每 ${alarm.intervalValue} ${unitLabel(alarm.intervalUnit)}';
    final extras = <String>[];
    if (alarm.intervalUnit.isCalendarMonthBased &&
        alarm.monthlyPatternMode == MonthlyPatternMode.weekdayOfMonth) {
      extras.add(
        monthlyWeekdayRuleLabel(
          alarm.monthlyWeekdayOrdinal,
          alarm.monthlyWeekday,
        ),
      );
    }
    if (alarm.activeWindow.enabled) {
      extras.add(
        '${formatMinutesOfDay(alarm.activeWindow.startMinutes)}-${formatMinutesOfDay(alarm.activeWindow.endMinutes)}',
      );
    }
    if (alarm.endCondition.type == EndConditionType.afterCount) {
      extras.add('共 ${alarm.endCondition.maxCount} 次');
    } else if (alarm.endCondition.type == EndConditionType.untilDate &&
        alarm.endCondition.untilDate != null) {
      extras.add('至 ${formatDateOnly(alarm.endCondition.untilDate!)}');
    }
    return extras.isEmpty ? base : '$base · ${extras.join(' · ')}';
  }
}
