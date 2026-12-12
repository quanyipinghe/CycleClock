/// 循时（CycleClock）Flutter <-> 原生（Android Kotlin / iOS Swift）通信桥接层。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../engine/cycle_engine.dart';
import '../models/app_settings.dart';

/// 权限自检单项状态。
class PermissionStatusItem {
  const PermissionStatusItem({
    required this.key,
    required this.title,
    required this.description,
    required this.granted,
    required this.critical,
  });

  final String key;
  final String title;
  final String description;
  final bool granted;
  final bool critical;

  factory PermissionStatusItem.fromMap(Map<dynamic, dynamic> map) {
    return PermissionStatusItem(
      key: (map['key'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      granted: map['granted'] == true,
      critical: map['critical'] == true,
    );
  }
}

/// 原生推送给 Flutter 的响铃/通知事件。
class NativeAlarmEvent {
  const NativeAlarmEvent({
    required this.type,
    required this.alarmId,
    this.occurrenceId,
    this.isSnooze = false,
    this.snoozeNumber = 0,
    this.snoozeMinutes,
  });

  /// 事件类型：ringing | dismissed | snoozed | reschedule_needed
  final String type;
  final String alarmId;
  final String? occurrenceId;
  final bool isSnooze;
  final int snoozeNumber;
  final int? snoozeMinutes;

  factory NativeAlarmEvent.fromMap(Map<dynamic, dynamic> map) {
    return NativeAlarmEvent(
      type: (map['type'] as String?) ?? 'ringing',
      alarmId: (map['alarmId'] as String?) ?? '',
      occurrenceId: map['occurrenceId'] as String?,
      isSnooze: map['isSnooze'] == true,
      snoozeNumber: (map['snoozeNumber'] as num?)?.toInt() ?? 0,
      snoozeMinutes: (map['snoozeMinutes'] as num?)?.toInt(),
    );
  }
}

/// 导入音频后的返回结果。
class ImportedRingtoneResult {
  const ImportedRingtoneResult({
    required this.id,
    required this.name,
    required this.filePath,
    required this.iosSoundName,
  });

  final String id;
  final String name;
  final String filePath;
  final String iosSoundName;

  CustomRingtone toCustomRingtone() => CustomRingtone(
        id: id,
        name: name,
        filePath: filePath,
        iosSoundName: iosSoundName,
      );
}

/// 原生桥接抽象接口，方便单元测试注入内存替身。
abstract class AlarmPlatformBridge {
  Stream<NativeAlarmEvent> get events;

  Future<String> getStorageDirectory();

  Future<void> syncSchedule(List<ScheduledOccurrence> occurrences);

  Future<void> stopRinging(String alarmId);

  Future<void> triggerSnooze(
    ScheduledOccurrence snoozeOccurrence,
  );

  Future<void> startPreview({
    required String ringtoneId,
    String? ringtonePath,
    required double volume,
  });

  Future<void> stopPreview();

  Future<ImportedRingtoneResult?> importAudioFile();

  Future<bool> exportBackupJson({
    required String jsonContent,
    required String suggestedFileName,
  });

  Future<String?> importBackupJson();

  Future<List<PermissionStatusItem>> checkPermissions();

  Future<void> requestNotificationPermission();

  Future<void> openPermissionSetting(String permissionKey);

  Future<NativeAlarmEvent?> consumePendingLaunchEvent();
}

/// 基于 MethodChannel / EventChannel 的真实原生实现。
class NativeAlarmBridge implements AlarmPlatformBridge {
  NativeAlarmBridge();

  static const MethodChannel _method = MethodChannel('com.cycleclock/alarm');
  static const EventChannel _eventChannel =
      EventChannel('com.cycleclock/alarm_events');

  Stream<NativeAlarmEvent>? _eventStream;

  @override
  Stream<NativeAlarmEvent> get events {
    _eventStream ??= _eventChannel
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => NativeAlarmEvent.fromMap(event as Map))
        .asBroadcastStream();
    return _eventStream!;
  }

  @override
  Future<String> getStorageDirectory() async {
    try {
      final dir = await _method.invokeMethod<String>('getStorageDirectory');
      if (dir != null && dir.isNotEmpty) return dir;
    } catch (_) {
      // 回退至系统临时目录（例如纯桌面测试环境）
    }
    return Directory.systemTemp.path;
  }

  @override
  Future<void> syncSchedule(List<ScheduledOccurrence> occurrences) async {
    try {
      await _method.invokeMethod<void>('syncSchedule', {
        'occurrences': occurrences.map((e) => e.toNativeMap()).toList(),
      });
    } catch (_) {
      // 忽略未绑定原生实现时的异常（如单元测试环境）
    }
  }

  @override
  Future<void> stopRinging(String alarmId) async {
    try {
      await _method.invokeMethod<void>('stopRinging', {'alarmId': alarmId});
    } catch (_) {}
  }

  @override
  Future<void> triggerSnooze(ScheduledOccurrence snoozeOccurrence) async {
    try {
      await _method.invokeMethod<void>(
        'triggerSnooze',
        snoozeOccurrence.toNativeMap(),
      );
    } catch (_) {}
  }

  @override
  Future<void> startPreview({
    required String ringtoneId,
    String? ringtonePath,
    required double volume,
  }) async {
    try {
      await _method.invokeMethod<void>('startPreview', {
        'ringtoneId': ringtoneId,
        'ringtonePath': ringtonePath,
        'volume': volume,
      });
    } catch (_) {}
  }

  @override
  Future<void> stopPreview() async {
    try {
      await _method.invokeMethod<void>('stopPreview');
    } catch (_) {}
  }

  @override
  Future<ImportedRingtoneResult?> importAudioFile() async {
    final result = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'importAudioFile',
    );
    if (result == null) return null;
    final path = result['filePath'] as String?;
    if (path == null || path.isEmpty) return null;
    return ImportedRingtoneResult(
      id: (result['id'] as String?) ??
          'custom_${DateTime.now().millisecondsSinceEpoch}',
      name: (result['name'] as String?) ?? '自定义铃声',
      filePath: path,
      iosSoundName: (result['iosSoundName'] as String?) ?? 'morning_chime.caf',
    );
  }

  @override
  Future<bool> exportBackupJson({
    required String jsonContent,
    required String suggestedFileName,
  }) async {
    final ok = await _method.invokeMethod<bool>('exportBackupJson', {
      'jsonContent': jsonContent,
      'suggestedFileName': suggestedFileName,
    });
    return ok == true;
  }

  @override
  Future<String?> importBackupJson() async {
    return _method.invokeMethod<String>('importBackupJson');
  }

  @override
  Future<List<PermissionStatusItem>> checkPermissions() async {
    try {
      final list =
          await _method.invokeMethod<List<dynamic>>('checkPermissions');
      if (list == null) return const [];
      return list
          .whereType<Map<dynamic, dynamic>>()
          .map(PermissionStatusItem.fromMap)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> requestNotificationPermission() async {
    try {
      await _method.invokeMethod<void>('requestNotificationPermission');
    } catch (_) {}
  }

  @override
  Future<void> openPermissionSetting(String permissionKey) async {
    try {
      await _method.invokeMethod<void>('openPermissionSetting', {
        'key': permissionKey,
      });
    } catch (_) {}
  }

  @override
  Future<NativeAlarmEvent?> consumePendingLaunchEvent() async {
    try {
      final map = await _method.invokeMethod<Map<dynamic, dynamic>>(
        'consumePendingLaunchEvent',
      );
      if (map == null) return null;
      return NativeAlarmEvent.fromMap(map);
    } catch (_) {
      return null;
    }
  }
}
