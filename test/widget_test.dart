import 'dart:async';

import 'package:cycle_clock/data/alarm_repository.dart';
import 'package:cycle_clock/engine/cycle_engine.dart';
import 'package:cycle_clock/main.dart';
import 'package:cycle_clock/models/alarm_model.dart';
import 'package:cycle_clock/models/app_settings.dart';
import 'package:cycle_clock/platform/native_alarm_bridge.dart';
import 'package:cycle_clock/state/alarm_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _InMemoryAlarmRepository extends AlarmRepository {
  _InMemoryAlarmRepository() : super(storageDirectoryPath: '/memory');

  CycleClockStoreData _data = const CycleClockStoreData();

  @override
  Future<CycleClockStoreData> load() async => _data;

  @override
  Future<void> save(CycleClockStoreData data) async {
    _data = data;
  }
}

class _FakeAlarmBridge implements AlarmPlatformBridge {
  final _events = StreamController<NativeAlarmEvent>.broadcast();
  List<ScheduledOccurrence> lastSynced = const [];
  bool stopped = false;
  final List<String> previewHistory = [];
  final List<String?> previewPathHistory = [];
  int stopPreviewCount = 0;

  @override
  Stream<NativeAlarmEvent> get events => _events.stream;

  @override
  Future<String> getStorageDirectory() async => '/memory';

  @override
  Future<void> syncSchedule(List<ScheduledOccurrence> occurrences) async {
    lastSynced = occurrences;
  }

  @override
  Future<void> stopRinging(String alarmId) async {
    stopped = true;
  }

  @override
  Future<void> triggerSnooze(ScheduledOccurrence snoozeOccurrence) async {}

  @override
  Future<void> startPreview({
    required String ringtoneId,
    String? ringtonePath,
    required double volume,
  }) async {
    previewHistory.add(ringtoneId);
    previewPathHistory.add(ringtonePath);
  }

  @override
  Future<void> stopPreview() async {
    stopPreviewCount += 1;
  }

  @override
  Future<ImportedRingtoneResult?> importAudioFile() async => null;

  @override
  Future<bool> exportBackupJson({
    required String jsonContent,
    required String suggestedFileName,
  }) async =>
      true;

  @override
  Future<String?> importBackupJson() async => null;

  @override
  Future<List<PermissionStatusItem>> checkPermissions() async => const [
        PermissionStatusItem(
          key: 'notifications',
          title: '通知权限',
          description: '允许发送闹钟通知',
          granted: true,
          critical: true,
        ),
      ];

  @override
  Future<void> requestNotificationPermission() async {}

  @override
  Future<void> openPermissionSetting(String permissionKey) async {}

  @override
  Future<NativeAlarmEvent?> consumePendingLaunchEvent() async => null;
}

void main() {
  testWidgets('创建间隔周期闹钟、展示未来预览并在全屏响铃页关闭', (tester) async {
    final bridge = _FakeAlarmBridge();
    final repo = _InMemoryAlarmRepository();
    final controller = AlarmController(bridge: bridge, initialRepository: repo);
    await controller.initialize();

    await tester.pumpWidget(CycleClockApp(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 1. 首页空状态与新建按钮
    expect(find.text('循时'), findsOneWidget);
    expect(find.text('还没有闹钟'), findsOneWidget);

    await tester.tap(find.text('新建闹钟'));
    await tester.pumpAndSettle();

    // 2. 切换至「间隔周期」模式，验证未来触发时间预览条存在
    await tester.tap(find.text('间隔周期'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('未来触发时间预览（最多 5 次）'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('未来触发时间预览（最多 5 次）'), findsOneWidget);

    // 3. 滚动至标题输入框并保存
    final titleField = find.widgetWithText(TextField, '闹钟标题（如：白班起床、服药提醒）');
    await tester.scrollUntilVisible(
      titleField,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(titleField, '做二休二早班');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    // 4. 首页卡片展示且已同步到原生队列
    expect(find.text('做二休二早班'), findsOneWidget);
    expect(bridge.lastSynced, isNotEmpty);

    // 5. 模拟进入全屏响铃页，验证点击「稍后提醒」后保留稍后提醒状态（不会误被清除）
    controller.simulateRingingForPreview(controller.alarms.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.textContaining('稍后提醒（9 分钟）'), findsOneWidget);

    await tester.tap(find.textContaining('稍后提醒（9 分钟）'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.alarms.first.activeSnoozeUntilMs, isNotNull);
    expect(controller.alarms.first.activeSnoozeCount, 1);
    expect(find.text('· 稍后提醒中'), findsOneWidget);

    // 6. 再次模拟响铃并点击关闭
    controller.simulateRingingForPreview(controller.alarms.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('点击关闭闹钟'), findsOneWidget);

    await tester.tap(find.text('点击关闭闹钟'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(bridge.stopped, isTrue);
    expect(controller.alarms.first.activeSnoozeUntilMs, isNull);
    expect(find.text('做二休二早班'), findsOneWidget);
  });

  testWidgets('iOS 26 液态玻璃主题切换、设置页与权限页及内嵌滚轮正常渲染', (tester) async {
    final bridge = _FakeAlarmBridge();
    final repo = _InMemoryAlarmRepository();
    final controller = AlarmController(bridge: bridge, initialRepository: repo);
    await controller.initialize();

    await tester.pumpWidget(CycleClockApp(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 打开新建闹钟页，确认内嵌滚轮时间选择器正常渲染
    await tester.tap(find.text('新建闹钟'));
    await tester.pumpAndSettle();
    expect(find.text('常规闹钟'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    // 进入设置页并切换深色与浅色模式
    await tester.tap(find.byTooltip('设置与备份'));
    await tester.pumpAndSettle();
    expect(find.text('设置与工具'), findsOneWidget);
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(controller.settings.themeMode, ThemeMode.dark);
    await tester.tap(find.text('浅色'));
    await tester.pumpAndSettle();
    expect(controller.settings.themeMode, ThemeMode.light);

    // 从设置页进入系统权限自检中心
    await tester.tap(find.text('系统权限自检中心'));
    await tester.pumpAndSettle();
    expect(find.text('系统权限自检'), findsOneWidget);
    expect(find.text('核心响铃权限已就绪'), findsOneWidget);
  });

  test('删除正在响铃的周期闹钟会停止播音并自动清理失效的标签筛选', () async {
    final bridge = _FakeAlarmBridge();
    final repo = _InMemoryAlarmRepository();
    final controller = AlarmController(bridge: bridge, initialRepository: repo);
    await controller.initialize();

    final now = DateTime.now();
    final alarmA = AlarmItem(
      id: 'interval_a',
      createdAt: now,
      updatedAt: now,
      title: '吃药提醒',
      tag: '吃药',
      mode: AlarmMode.interval,
      anchorTime: now.add(const Duration(hours: 2)),
      intervalValue: 8,
      intervalUnit: IntervalUnit.hour,
    );
    final alarmB = AlarmItem(
      id: 'regular_b',
      createdAt: now,
      updatedAt: now,
      title: '早起闹钟',
      tag: '日常',
      mode: AlarmMode.regular,
    );

    await controller.upsertAlarm(alarmA);
    await controller.upsertAlarm(alarmB);

    // 选中「吃药」标签并模拟该闹钟正在响铃
    controller.setSelectedTag('吃药');
    expect(controller.filteredAlarms.length, 1);
    controller.simulateRingingForPreview(alarmA);
    expect(controller.activeRingingEvent?.alarmId, 'interval_a');

    // 删除该闹钟：应停止播音、清空响铃状态、自动重置 selectedTag 并重新同步调度
    final removed = await controller.deleteAlarm('interval_a');
    expect(removed?.id, 'interval_a');
    expect(bridge.stopped, isTrue);
    expect(controller.activeRingingEvent, isNull);
    expect(controller.selectedTag, isNull);
    expect(controller.filteredAlarms.map((e) => e.id), ['regular_b']);
    expect(
      bridge.lastSynced.any((o) => o.alarmId == 'interval_a'),
      isFalse,
    );

    // 撤销恢复后闹钟与原生调度队列均恢复
    await controller.restoreAlarm(removed!);
    expect(controller.alarms.any((e) => e.id == 'interval_a'), isTrue);
    expect(
      bridge.lastSynced.any((o) => o.alarmId == 'interval_a'),
      isTrue,
    );
  });

  testWidgets('删除周期闹钟支持二次确认与撤销恢复', (tester) async {
    final bridge = _FakeAlarmBridge();
    final repo = _InMemoryAlarmRepository();
    final controller = AlarmController(bridge: bridge, initialRepository: repo);
    await controller.initialize();

    final now = DateTime.now();
    await controller.upsertAlarm(
      AlarmItem(
        id: 'cycle_1',
        createdAt: now,
        updatedAt: now,
        title: '每三天浇花',
        mode: AlarmMode.interval,
        anchorTime: now.add(const Duration(hours: 3)),
        intervalValue: 3,
        intervalUnit: IntervalUnit.day,
      ),
    );

    await tester.pumpWidget(CycleClockApp(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('每三天浇花'), findsOneWidget);

    // 点击更多菜单 -> 删除闹钟 -> 点击取消，闹钟应保留
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除闹钟'));
    await tester.pumpAndSettle();
    expect(find.text('确认删除闹钟？'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('每三天浇花'), findsOneWidget);

    // 再次删除并确认 -> 闹钟消失且出现撤销提示 -> 点击撤销恢复
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除闹钟'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();

    expect(find.text('每三天浇花'), findsNothing);
    expect(find.text('已删除「每三天浇花」'), findsOneWidget);
    expect(find.text('撤销'), findsOneWidget);
    expect(bridge.lastSynced, isEmpty);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('每三天浇花'), findsOneWidget);
    expect(bridge.lastSynced, isNotEmpty);

    // 测试左滑展开右侧「删除」按钮：卡片主体保留在屏幕上，点击后弹确认框
    await tester.drag(find.text('每三天浇花'), const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(find.text('删除'), findsOneWidget);
    expect(find.text('每三天浇花'), findsOneWidget);

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('确认删除闹钟？'), findsOneWidget);
    // 弹窗打开期间卡片主体仍在屏幕上，不会变成一整块红底
    expect(find.text('每三天浇花'), findsOneWidget);

    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    expect(find.text('每三天浇花'), findsNothing);
    expect(find.text('已删除「每三天浇花」'), findsOneWidget);
  });

  testWidgets('设置页默认内置铃声支持逐项试听并在选中或关闭时停止试听', (tester) async {
    final bridge = _FakeAlarmBridge();
    final repo = _InMemoryAlarmRepository();
    final controller = AlarmController(bridge: bridge, initialRepository: repo);
    await controller.initialize();

    await tester.pumpWidget(CycleClockApp(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 进入设置页并打开「默认内置铃声」弹窗
    await tester.tap(find.byTooltip('设置与备份'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('默认内置铃声'));
    await tester.pumpAndSettle();

    // 1. 试听第一首铃声，再切换试听另一首，再手动停止
    await tester.tap(find.byTooltip('试听 晨光竖琴'));
    await tester.pump();
    expect(bridge.previewHistory, ['dawn_harp']);
    expect(find.byTooltip('停止试听 晨光竖琴'), findsOneWidget);

    await tester.tap(find.byTooltip('试听 柔和和弦'));
    await tester.pump();
    expect(bridge.previewHistory, ['dawn_harp', 'soft_chord']);
    expect(find.byTooltip('停止试听 柔和和弦'), findsOneWidget);
    expect(find.byTooltip('试听 晨光竖琴'), findsOneWidget);

    await tester.tap(find.byTooltip('停止试听 柔和和弦'));
    await tester.pump();
    expect(bridge.stopPreviewCount, 1);
    expect(find.byTooltip('试听 柔和和弦'), findsOneWidget);

    // 2. 试听「经典双铃」期间直接点击该项选中，应保存并自动停止试听
    await tester.tap(find.byTooltip('试听 经典双铃'));
    await tester.pump();
    expect(bridge.previewHistory.last, 'classic_bell');

    await tester.tap(find.text('经典双铃'));
    await tester.pumpAndSettle();
    expect(controller.settings.defaultRingtoneId, 'classic_bell');
    expect(bridge.stopPreviewCount, 2);

    // 3. 再次打开弹窗试听后直接点击外部关闭，应自动停止试听且不改变当前选中
    await tester.tap(find.text('默认内置铃声'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('试听 清脆木琴'));
    await tester.pump();
    expect(bridge.previewHistory.last, 'marimba_pulse');

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(controller.settings.defaultRingtoneId, 'classic_bell');
    expect(bridge.stopPreviewCount, 3);
  });

  testWidgets('闹钟编辑页选择铃声弹窗支持逐项试听内置与本地铃声并自动停播', (tester) async {
    final bridge = _FakeAlarmBridge();
    final repo = _InMemoryAlarmRepository();
    final controller = AlarmController(bridge: bridge, initialRepository: repo);
    await controller.initialize();
    await controller.updateSettings(
      controller.settings.copyWith(
        customRingtones: const [
          CustomRingtone(
            id: 'custom_1',
            name: '我的早安曲',
            filePath: '/memory/custom_1.m4a',
            iosSoundName: 'custom_1.caf',
          ),
        ],
      ),
    );

    await tester.pumpWidget(CycleClockApp(controller: controller));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 打开新建闹钟页，切换到间隔周期模式避开时间滚轮，滚动到「闹钟铃声」行
    await tester.tap(find.text('新建闹钟'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('间隔周期'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('闹钟铃声'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // 先在外部行开启试听，再打开「选择铃声」弹窗：应自动停止外部试听
    await tester.tap(find.byTooltip('试听'));
    await tester.pump();
    expect(bridge.previewHistory, ['dawn_harp']);

    await tester.tap(find.text('闹钟铃声'));
    await tester.pumpAndSettle();
    expect(bridge.stopPreviewCount, 1);

    // 1. 弹窗内试听内置铃声并切换到已导入的本地铃声
    await tester.tap(find.byTooltip('试听 柔和和弦'));
    await tester.pump();
    expect(bridge.previewHistory.last, 'soft_chord');
    expect(bridge.previewPathHistory.last, isNull);

    await tester.tap(find.byTooltip('试听 我的早安曲'));
    await tester.pump();
    expect(bridge.previewHistory.last, 'custom_1');
    expect(bridge.previewPathHistory.last, '/memory/custom_1.m4a');
    expect(find.byTooltip('停止试听 我的早安曲'), findsOneWidget);

    // 2. 直接点击「我的早安曲」选中，应关闭弹窗、更新展示名称并自动停止试听
    await tester.tap(find.text('我的早安曲'));
    await tester.pumpAndSettle();
    expect(find.text('我的早安曲'), findsOneWidget);
    expect(bridge.stopPreviewCount, 2);

    // 3. 再次打开弹窗试听内置铃声后点击外部关闭，应自动停止试听
    await tester.tap(find.text('闹钟铃声'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('试听 星光八音盒'));
    await tester.pump();
    expect(bridge.previewHistory.last, 'starlight_box');

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(bridge.stopPreviewCount, 3);
  });

  test('已下线的旧内置铃声配置可平滑迁移至新内置铃声', () {
    final migratedSettings = AppSettings.fromJson({
      'defaultRingtoneId': 'morning_chime',
    });
    expect(migratedSettings.defaultRingtoneId, 'dawn_harp');

    final migratedAlarmA = AlarmItem.fromJson({
      'id': 'legacy_a',
      'ringtoneId': 'morning_chime',
      'ringtoneName': '清晨钟声',
      'iosSoundName': 'morning_chime.caf',
    });
    expect(migratedAlarmA.ringtoneId, 'dawn_harp');
    expect(migratedAlarmA.ringtoneName, '晨光竖琴');
    expect(migratedAlarmA.iosSoundName, 'dawn_harp.caf');

    final migratedAlarmB = AlarmItem.fromJson({
      'id': 'legacy_b',
      'ringtoneId': 'bright_beacon',
      'ringtoneName': '活力脉冲',
      'iosSoundName': 'bright_beacon.caf',
    });
    expect(migratedAlarmB.ringtoneId, 'starlight_box');
    expect(migratedAlarmB.ringtoneName, '星光八音盒');
    expect(migratedAlarmB.iosSoundName, 'starlight_box.caf');
  });
}
