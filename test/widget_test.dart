import 'dart:async';

import 'package:cycle_clock/data/alarm_repository.dart';
import 'package:cycle_clock/engine/cycle_engine.dart';
import 'package:cycle_clock/main.dart';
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
  }) async {}

  @override
  Future<void> stopPreview() async {}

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
}
