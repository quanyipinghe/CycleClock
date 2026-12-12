import 'dart:io';

import 'package:cycle_clock/data/alarm_repository.dart';
import 'package:cycle_clock/models/alarm_model.dart';
import 'package:cycle_clock/models/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late AlarmRepository repo;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cycle_clock_repo_test_');
    repo = AlarmRepository(storageDirectoryPath: tempDir.path);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('原子写入与读取往返保持数据一致', () async {
    final now = DateTime(2026, 6, 1, 8, 0);
    final alarm = AlarmItem(
      id: 'a1',
      createdAt: now,
      updatedAt: now,
      title: '倒班白班',
      notes: '记得带工牌',
      tag: '倒班',
      mode: AlarmMode.interval,
      anchorTime: now,
      intervalValue: 4,
      intervalUnit: IntervalUnit.day,
    );
    await repo.save(CycleClockStoreData(alarms: [alarm]));

    final loaded = await repo.load();
    expect(loaded.alarms.length, 1);
    expect(loaded.alarms.first.title, '倒班白班');
    expect(loaded.alarms.first.intervalValue, 4);
    expect(loaded.alarms.first.intervalUnit, IntervalUnit.day);
  });

  test('主文件损坏时自动从 .bak 备份恢复', () async {
    final now = DateTime(2026, 6, 1, 8, 0);
    await repo.save(
      CycleClockStoreData(
        alarms: [AlarmItem(id: 'first', createdAt: now, updatedAt: now, title: '第一版')],
      ),
    );
    // 第二次保存会生成 .bak 备份
    await repo.save(
      CycleClockStoreData(
        alarms: [AlarmItem(id: 'second', createdAt: now, updatedAt: now, title: '第二版')],
      ),
    );

    // 破坏主 JSON 文件
    final primaryFile = File('${tempDir.path}/${AlarmRepository.storeFileName}');
    await primaryFile.writeAsString('{corrupted json');

    final recovered = await repo.load();
    expect(recovered.alarms.length, 1);
    expect(recovered.alarms.first.title, '第一版');
  });

  test('导出与导入校验拒绝非法 JSON', () {
    expect(() => repo.parseImportJson('not json'), throwsFormatException);
    expect(() => repo.parseImportJson('{"foo": 1}'), throwsFormatException);

    final validJson = repo.exportToJsonString(const CycleClockStoreData());
    final parsed = repo.parseImportJson(validJson);
    expect(parsed.alarms, isEmpty);
  });

  test('月内星期序数字段持久化往返与旧版 JSON 向后兼容', () async {
    final now = DateTime(2026, 12, 12, 9, 0);
    final alarm = AlarmItem(
      id: 'monthly_wd',
      createdAt: now,
      updatedAt: now,
      title: '月末例会',
      mode: AlarmMode.interval,
      anchorTime: now,
      intervalValue: 1,
      intervalUnit: IntervalUnit.month,
      monthlyPatternMode: MonthlyPatternMode.weekdayOfMonth,
      monthlyWeekdayOrdinal: WeekdayOrdinal.last,
      monthlyWeekday: DateTime.friday,
    );
    await repo.save(CycleClockStoreData(alarms: [alarm]));

    final loaded = await repo.load();
    expect(loaded.alarms.length, 1);
    final restored = loaded.alarms.first;
    expect(restored.monthlyPatternMode, MonthlyPatternMode.weekdayOfMonth);
    expect(restored.monthlyWeekdayOrdinal, WeekdayOrdinal.last);
    expect(restored.monthlyWeekday, DateTime.friday);

    // 模拟不含新字段的旧版 JSON
    final legacy = AlarmItem.fromJson({
      'id': 'legacy_1',
      'mode': 'interval',
      'intervalValue': 1,
      'intervalUnit': 'month',
    });
    expect(legacy.monthlyPatternMode, MonthlyPatternMode.dayOfMonth);
    expect(legacy.monthlyWeekdayOrdinal, WeekdayOrdinal.last);
    expect(legacy.monthlyWeekday, 1);
  });
}
