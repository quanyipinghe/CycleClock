import 'package:cycle_clock/engine/cycle_engine.dart';
import 'package:cycle_clock/l10n/app_strings.dart';
import 'package:cycle_clock/models/alarm_model.dart';
import 'package:cycle_clock/models/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  AlarmItem makeAlarm({
    String id = 'a1',
    AlarmMode mode = AlarmMode.interval,
    int hour = 8,
    int minute = 0,
    RegularRepeatType regularRepeat = RegularRepeatType.daily,
    List<int> customWeekdays = const [1, 3, 5],
    DateTime? anchorTime,
    int intervalValue = 1,
    IntervalUnit intervalUnit = IntervalUnit.day,
    ActiveWindow activeWindow = const ActiveWindow(),
    EndCondition endCondition = const EndCondition(),
    MonthOverflowPolicy monthOverflowPolicy =
        MonthOverflowPolicy.lastDayOfMonth,
    MonthlyPatternMode monthlyPatternMode = MonthlyPatternMode.dayOfMonth,
    WeekdayOrdinal monthlyWeekdayOrdinal = WeekdayOrdinal.last,
    int monthlyWeekday = 1,
    int? skipNextTargetMs,
    int? activeSnoozeUntilMs,
    int activeSnoozeCount = 0,
  }) {
    final base = anchorTime ?? DateTime(2026, 1, 1, 8, 0);
    return AlarmItem(
      id: id,
      createdAt: base,
      updatedAt: base,
      mode: mode,
      hour: hour,
      minute: minute,
      regularRepeat: regularRepeat,
      customWeekdays: customWeekdays,
      anchorTime: base,
      intervalValue: intervalValue,
      intervalUnit: intervalUnit,
      activeWindow: activeWindow,
      endCondition: endCondition,
      monthOverflowPolicy: monthOverflowPolicy,
      monthlyPatternMode: monthlyPatternMode,
      monthlyWeekdayOrdinal: monthlyWeekdayOrdinal,
      monthlyWeekday: monthlyWeekday,
      skipNextTargetMs: skipNextTargetMs,
      activeSnoozeUntilMs: activeSnoozeUntilMs,
      activeSnoozeCount: activeSnoozeCount,
    );
  }

  group('CycleEngine - 常规闹钟', () {
    test('工作日闹钟跳过周末', () {
      // 2026-01-02 为周五
      final now = DateTime(2026, 1, 2, 9, 0);
      final alarm = makeAlarm(
        mode: AlarmMode.regular,
        hour: 8,
        minute: 30,
        regularRepeat: RegularRepeatType.weekdays,
      );
      final next = CycleEngine.computeNextMainTrigger(alarm, now);
      // 下一个工作日应为 2026-01-05 周一 08:30
      expect(next, DateTime(2026, 1, 5, 8, 30));
    });

    test('仅响一次在当天已过时推至次日', () {
      final now = DateTime(2026, 5, 10, 10, 0);
      final alarm = makeAlarm(
        mode: AlarmMode.regular,
        hour: 7,
        minute: 15,
        regularRepeat: RegularRepeatType.once,
      );
      expect(
        CycleEngine.computeNextMainTrigger(alarm, now),
        DateTime(2026, 5, 11, 7, 15),
      );
    });
  });

  group('CycleEngine - 自定义间隔周期', () {
    test('每 4 小时 + 生效时段 09:00-21:00 静默跳过夜间并严格延续原锚点', () {
      final alarm = makeAlarm(
        anchorTime: DateTime(2026, 3, 1, 9, 0),
        intervalValue: 4,
        intervalUnit: IntervalUnit.hour,
        activeWindow: const ActiveWindow(
          enabled: true,
          startMinutes: 9 * 60,
          endMinutes: 21 * 60,
        ),
      );
      final list = CycleEngine.previewMainTriggers(
        alarm,
        DateTime(2026, 3, 1, 8, 59),
        count: 6,
      );
      expect(list, [
        DateTime(2026, 3, 1, 9, 0),
        DateTime(2026, 3, 1, 13, 0),
        DateTime(2026, 3, 1, 17, 0),
        DateTime(2026, 3, 1, 21, 0),
        // 01:00、05:00 被跳过，次日 09:00 触发
        DateTime(2026, 3, 2, 9, 0),
        DateTime(2026, 3, 2, 13, 0),
      ]);
    });

    test('支持跨午夜生效时段 22:00-06:00（夜班场景）', () {
      final alarm = makeAlarm(
        anchorTime: DateTime(2026, 3, 1, 22, 0),
        intervalValue: 3,
        intervalUnit: IntervalUnit.hour,
        activeWindow: const ActiveWindow(
          enabled: true,
          startMinutes: 22 * 60,
          endMinutes: 6 * 60,
        ),
      );
      final list = CycleEngine.previewMainTriggers(
        alarm,
        DateTime(2026, 3, 1, 21, 0),
        count: 5,
      );
      expect(list, [
        DateTime(2026, 3, 1, 22, 0),
        DateTime(2026, 3, 2, 1, 0),
        DateTime(2026, 3, 2, 4, 0),
        // 07:00..19:00 全部跳过，22:00 再次触发
        DateTime(2026, 3, 2, 22, 0),
        DateTime(2026, 3, 3, 1, 0),
      ]);
    });

    test('每 3 天（倒班/保养）严格按锚点步进', () {
      final alarm = makeAlarm(
        anchorTime: DateTime(2026, 1, 1, 7, 30),
        intervalValue: 3,
        intervalUnit: IntervalUnit.day,
      );
      final next = CycleEngine.computeNextMainTrigger(
        alarm,
        DateTime(2026, 1, 8, 8, 0),
      );
      // 1/1, 1/4, 1/7, 1/10
      expect(next, DateTime(2026, 1, 10, 7, 30));
    });

    test('月末边界策略：1 月 31 日按月重复（默认当月最后一天 vs 顺延至下月 1 日）', () {
      final lastDayAlarm = makeAlarm(
        anchorTime: DateTime(2025, 1, 31, 9, 0),
        intervalValue: 1,
        intervalUnit: IntervalUnit.month,
        monthOverflowPolicy: MonthOverflowPolicy.lastDayOfMonth,
      );
      final lastDayList = CycleEngine.previewMainTriggers(
        lastDayAlarm,
        DateTime(2025, 1, 1, 0, 0),
        count: 4,
      );
      expect(lastDayList, [
        DateTime(2025, 1, 31, 9, 0),
        DateTime(2025, 2, 28, 9, 0),
        DateTime(2025, 3, 31, 9, 0),
        DateTime(2025, 4, 30, 9, 0),
      ]);

      final rollNextAlarm = lastDayAlarm.copyWith(
        monthOverflowPolicy: MonthOverflowPolicy.firstDayOfNextMonth,
      );
      final rollNextList = CycleEngine.previewMainTriggers(
        rollNextAlarm,
        DateTime(2025, 1, 1, 0, 0),
        count: 4,
      );
      expect(rollNextList, [
        DateTime(2025, 1, 31, 9, 0),
        DateTime(2025, 3, 1, 9, 0),
        DateTime(2025, 3, 31, 9, 0),
        DateTime(2025, 5, 1, 9, 0),
      ]);
    });

    test('闰年 2 月 29 日按年重复边界处理', () {
      final alarm = makeAlarm(
        anchorTime: DateTime(2024, 2, 29, 10, 0),
        intervalValue: 1,
        intervalUnit: IntervalUnit.year,
        monthOverflowPolicy: MonthOverflowPolicy.lastDayOfMonth,
      );
      final list = CycleEngine.previewMainTriggers(
        alarm,
        DateTime(2024, 3, 1, 0, 0),
        count: 4,
      );
      expect(list, [
        DateTime(2025, 2, 28, 10, 0),
        DateTime(2026, 2, 28, 10, 0),
        DateTime(2027, 2, 28, 10, 0),
        DateTime(2028, 2, 29, 10, 0),
      ]);
    });

    test('按季度重复（每 1 个季度 = 3 个月）', () {
      final alarm = makeAlarm(
        anchorTime: DateTime(2026, 1, 15, 12, 0),
        intervalValue: 1,
        intervalUnit: IntervalUnit.quarter,
      );
      final list = CycleEngine.previewMainTriggers(
        alarm,
        DateTime(2026, 1, 1, 0, 0),
        count: 4,
      );
      expect(list, [
        DateTime(2026, 1, 15, 12, 0),
        DateTime(2026, 4, 15, 12, 0),
        DateTime(2026, 7, 15, 12, 0),
        DateTime(2026, 10, 15, 12, 0),
      ]);
    });

    test('月内星期序数：每月最后一个周五（跨大月、小月、平年 2 月及跨年）', () {
      final alarm = makeAlarm(
        anchorTime: DateTime(2026, 12, 12, 9, 30),
        intervalValue: 1,
        intervalUnit: IntervalUnit.month,
        monthlyPatternMode: MonthlyPatternMode.weekdayOfMonth,
        monthlyWeekdayOrdinal: WeekdayOrdinal.last,
        monthlyWeekday: DateTime.friday,
      );
      final list = CycleEngine.previewMainTriggers(
        alarm,
        DateTime(2026, 12, 12, 9, 30),
        count: 4,
      );
      expect(list, [
        DateTime(2026, 12, 25, 9, 30), // 2026-12-31 为周四，最后一个周五为 12-25
        DateTime(2027, 1, 29, 9, 30), // 2027-01-31 为周日，最后一个周五为 01-29
        DateTime(2027, 2, 26, 9, 30), // 2027-02-28 为周日，最后一个周五为 02-26
        DateTime(2027, 3, 26, 9, 30), // 2027-03-31 为周三，最后一个周五为 03-26
      ]);
      expect(AppStrings.describeRule(alarm), '每 1 个月 · 最后一个周五');
    });

    test('月内星期序数：第 1 个周一且锚点晚于首月目标日时自动跳过，不消耗重复次数', () {
      // 2026-12 第 1 个周一是 12-07，早于锚点 12-12
      final alarm = makeAlarm(
        anchorTime: DateTime(2026, 12, 12, 8, 0),
        intervalValue: 1,
        intervalUnit: IntervalUnit.month,
        monthlyPatternMode: MonthlyPatternMode.weekdayOfMonth,
        monthlyWeekdayOrdinal: WeekdayOrdinal.first,
        monthlyWeekday: DateTime.monday,
        endCondition: const EndCondition(
          type: EndConditionType.afterCount,
          maxCount: 3,
        ),
      );
      final list = CycleEngine.previewMainTriggers(
        alarm,
        DateTime(2026, 12, 1, 0, 0),
        count: 5,
      );
      expect(list, [
        DateTime(2027, 1, 4, 8, 0),
        DateTime(2027, 2, 1, 8, 0),
        DateTime(2027, 3, 1, 8, 0),
      ]);
    });

    test('月内星期序数：按季度（第 2 个周三）与按年（每年 5 月第 2 个周日）', () {
      final quarterly = makeAlarm(
        anchorTime: DateTime(2026, 1, 1, 10, 0),
        intervalValue: 1,
        intervalUnit: IntervalUnit.quarter,
        monthlyPatternMode: MonthlyPatternMode.weekdayOfMonth,
        monthlyWeekdayOrdinal: WeekdayOrdinal.second,
        monthlyWeekday: DateTime.wednesday,
      );
      expect(
        CycleEngine.previewMainTriggers(
          quarterly,
          DateTime(2026, 1, 1, 0, 0),
          count: 4,
        ),
        [
          DateTime(2026, 1, 14, 10, 0),
          DateTime(2026, 4, 8, 10, 0),
          DateTime(2026, 7, 8, 10, 0),
          DateTime(2026, 10, 14, 10, 0),
        ],
      );

      final yearly = makeAlarm(
        anchorTime: DateTime(2026, 5, 1, 9, 0),
        intervalValue: 1,
        intervalUnit: IntervalUnit.year,
        monthlyPatternMode: MonthlyPatternMode.weekdayOfMonth,
        monthlyWeekdayOrdinal: WeekdayOrdinal.second,
        monthlyWeekday: DateTime.sunday,
      );
      expect(
        CycleEngine.previewMainTriggers(
          yearly,
          DateTime(2026, 5, 1, 0, 0),
          count: 3,
        ),
        [
          DateTime(2026, 5, 10, 9, 0),
          DateTime(2027, 5, 9, 9, 0),
          DateTime(2028, 5, 14, 9, 0),
        ],
      );
    });

    test('结束条件：重复 N 次与截止日期', () {
      final byCount = makeAlarm(
        anchorTime: DateTime(2026, 1, 1, 8, 0),
        intervalValue: 1,
        intervalUnit: IntervalUnit.day,
        endCondition: const EndCondition(
          type: EndConditionType.afterCount,
          maxCount: 3,
        ),
      );
      expect(
        CycleEngine.previewMainTriggers(byCount, DateTime(2025, 12, 31), count: 5)
            .length,
        3,
      );

      final byDate = makeAlarm(
        anchorTime: DateTime(2026, 1, 1, 8, 0),
        intervalValue: 2,
        intervalUnit: IntervalUnit.day,
        endCondition: EndCondition(
          type: EndConditionType.untilDate,
          untilDate: DateTime(2026, 1, 5),
        ),
      );
      expect(
        CycleEngine.previewMainTriggers(byDate, DateTime(2025, 12, 31), count: 5),
        [
          DateTime(2026, 1, 1, 8, 0),
          DateTime(2026, 1, 3, 8, 0),
          DateTime(2026, 1, 5, 8, 0),
        ],
      );
    });
  });

  group('CycleEngine - 跳过下一次、稍后提醒、休假模式与滚动队列', () {
    test('跳过下一次仅跳过单次，不影响后续周期', () {
      final firstTarget = DateTime(2026, 1, 2, 8, 0);
      final alarm = makeAlarm(
        anchorTime: DateTime(2026, 1, 1, 8, 0),
        intervalValue: 1,
        intervalUnit: IntervalUnit.day,
        skipNextTargetMs: firstTarget.millisecondsSinceEpoch,
      );
      final list = CycleEngine.previewMainTriggers(
        alarm,
        DateTime(2026, 1, 1, 9, 0),
        count: 2,
      );
      expect(list, [
        DateTime(2026, 1, 3, 8, 0),
        DateTime(2026, 1, 4, 8, 0),
      ]);
    });

    test('稍后提醒仅临时提前响铃，不干扰主周期节拍', () {
      final now = DateTime(2026, 1, 1, 8, 1);
      final snoozeAt = DateTime(2026, 1, 1, 8, 10);
      final alarm = makeAlarm(
        anchorTime: DateTime(2026, 1, 1, 8, 0),
        intervalValue: 2,
        intervalUnit: IntervalUnit.hour,
        activeSnoozeUntilMs: snoozeAt.millisecondsSinceEpoch,
        activeSnoozeCount: 1,
      );
      expect(CycleEngine.computeNextEffectiveTrigger(alarm, now), snoozeAt);
      // 主周期依然严格锁定在 10:00
      expect(
        CycleEngine.computeNextMainTrigger(alarm, now),
        DateTime(2026, 1, 1, 10, 0),
      );
    });

    test('休假模式仅暂停间隔闹钟，并按自动恢复日期恢复', () {
      final vacation = VacationMode(
        enabled: true,
        scope: VacationScope.intervalOnly,
        resumeAt: DateTime(2026, 1, 5, 0, 0),
      );
      final now = DateTime(2026, 1, 1, 9, 0);
      final regularAlarm = makeAlarm(
        id: 'reg',
        mode: AlarmMode.regular,
        hour: 8,
        minute: 0,
      );
      final intervalAlarm = makeAlarm(
        id: 'int',
        anchorTime: DateTime(2026, 1, 1, 8, 0),
        intervalValue: 1,
        intervalUnit: IntervalUnit.day,
      );

      expect(
        CycleEngine.computeNextMainTrigger(
          regularAlarm,
          now,
          vacation: vacation,
        ),
        DateTime(2026, 1, 2, 8, 0),
      );
      expect(
        CycleEngine.computeNextMainTrigger(
          intervalAlarm,
          now,
          vacation: vacation,
        ),
        DateTime(2026, 1, 5, 8, 0),
      );
    });

    test('iOS 滚动调度队列严格限制 60 条并按时间升序排列', () {
      final now = DateTime(2026, 1, 1, 0, 0);
      final alarms = List.generate(
        5,
        (i) => makeAlarm(
          id: 'a$i',
          anchorTime: DateTime(2026, 1, 1, i + 1, 0),
          intervalValue: 2,
          intervalUnit: IntervalUnit.hour,
        ),
      );
      final queue = CycleEngine.buildRollingSchedule(alarms, now, maxTotal: 60);
      expect(queue.length, 60);
      for (var i = 1; i < queue.length; i++) {
        expect(
          queue[i].triggerAt.isBefore(queue[i - 1].triggerAt),
          isFalse,
        );
      }
    });
  });
}
