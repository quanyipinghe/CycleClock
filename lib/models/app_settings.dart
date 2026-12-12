/// 循时（CycleClock）应用全局设置、休假模式与本地存储顶层模型。
library;

import 'package:flutter/material.dart';

import 'alarm_model.dart';

/// 休假模式暂停范围。
enum VacationScope {
  /// 暂停所有闹钟。
  all,

  /// 仅暂停间隔周期闹钟。
  intervalOnly;

  static VacationScope fromName(String? value) {
    return VacationScope.values.firstWhere(
      (e) => e.name == value,
      orElse: () => VacationScope.all,
    );
  }
}

/// 休假模式（一键暂停）配置。
class VacationMode {
  const VacationMode({
    this.enabled = false,
    this.scope = VacationScope.all,
    this.resumeAt,
  });

  final bool enabled;
  final VacationScope scope;

  /// 自动恢复时间；为空表示手动恢复前一直暂停。
  final DateTime? resumeAt;

  /// 判断某条闹钟在当前时刻是否受休假模式暂停影响。
  bool affectsAlarm(AlarmItem alarm, DateTime now) {
    if (!enabled) return false;
    if (resumeAt != null && !now.isBefore(resumeAt!)) {
      return false;
    }
    if (scope == VacationScope.intervalOnly && alarm.mode != AlarmMode.interval) {
      return false;
    }
    return true;
  }

  VacationMode copyWith({
    bool? enabled,
    VacationScope? scope,
    DateTime? resumeAt,
    bool clearResumeAt = false,
  }) {
    return VacationMode(
      enabled: enabled ?? this.enabled,
      scope: scope ?? this.scope,
      resumeAt: clearResumeAt ? null : (resumeAt ?? this.resumeAt),
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'scope': scope.name,
        'resumeAtMs': resumeAt?.millisecondsSinceEpoch,
      };

  factory VacationMode.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const VacationMode();
    final resumeMs = (json['resumeAtMs'] as num?)?.toInt();
    return VacationMode(
      enabled: json['enabled'] == true,
      scope: VacationScope.fromName(json['scope'] as String?),
      resumeAt: resumeMs != null
          ? DateTime.fromMillisecondsSinceEpoch(resumeMs)
          : null,
    );
  }
}

/// 用户从本地导入的自定义铃声元数据。
class CustomRingtone {
  const CustomRingtone({
    required this.id,
    required this.name,
    required this.filePath,
    required this.iosSoundName,
  });

  final String id;
  final String name;
  final String filePath;
  final String iosSoundName;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'filePath': filePath,
        'iosSoundName': iosSoundName,
      };

  factory CustomRingtone.fromJson(Map<String, dynamic> json) {
    return CustomRingtone(
      id: (json['id'] as String?) ?? 'custom_0',
      name: (json['name'] as String?) ?? '自定义铃声',
      filePath: (json['filePath'] as String?) ?? '',
      iosSoundName: (json['iosSoundName'] as String?) ??
          BuiltInRingtones.defaultIosSoundName,
    );
  }
}

/// 应用全局设置。
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.use24HourFormat,
    this.defaultSnoozeMinutes = 9,
    this.defaultRingtoneId = BuiltInRingtones.defaultId,
    this.vacationMode = const VacationMode(),
    this.customRingtones = const [],
  });

  final ThemeMode themeMode;

  /// null 表示跟随系统设置，true 为 24 小时制，false 为 12 小时制。
  final bool? use24HourFormat;
  final int defaultSnoozeMinutes;
  final String defaultRingtoneId;
  final VacationMode vacationMode;
  final List<CustomRingtone> customRingtones;

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? use24HourFormat,
    bool followSystemTimeFormat = false,
    int? defaultSnoozeMinutes,
    String? defaultRingtoneId,
    VacationMode? vacationMode,
    List<CustomRingtone>? customRingtones,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      use24HourFormat: followSystemTimeFormat
          ? null
          : (use24HourFormat ?? this.use24HourFormat),
      defaultSnoozeMinutes: defaultSnoozeMinutes ?? this.defaultSnoozeMinutes,
      defaultRingtoneId: defaultRingtoneId ?? this.defaultRingtoneId,
      vacationMode: vacationMode ?? this.vacationMode,
      customRingtones: customRingtones ?? this.customRingtones,
    );
  }

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'use24HourFormat': use24HourFormat,
        'defaultSnoozeMinutes': defaultSnoozeMinutes,
        'defaultRingtoneId': defaultRingtoneId,
        'vacationMode': vacationMode.toJson(),
        'customRingtones': customRingtones.map((e) => e.toJson()).toList(),
      };

  factory AppSettings.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AppSettings();
    final themeName = json['themeMode'] as String?;
    final themeMode = ThemeMode.values.firstWhere(
      (e) => e.name == themeName,
      orElse: () => ThemeMode.system,
    );
    final rawRingtones = json['customRingtones'];
    final customRingtones = rawRingtones is List
        ? rawRingtones
            .whereType<Map<String, dynamic>>()
            .map(CustomRingtone.fromJson)
            .where((e) => e.filePath.isNotEmpty)
            .toList()
        : <CustomRingtone>[];

    return AppSettings(
      themeMode: themeMode,
      use24HourFormat: json['use24HourFormat'] as bool?,
      defaultSnoozeMinutes:
          ((json['defaultSnoozeMinutes'] as num?)?.toInt() ?? 9).clamp(1, 60),
      defaultRingtoneId: BuiltInRingtones.findById(
        (json['defaultRingtoneId'] as String?) ?? BuiltInRingtones.defaultId,
      ).id,
      vacationMode: VacationMode.fromJson(
        json['vacationMode'] as Map<String, dynamic>?,
      ),
      customRingtones: customRingtones,
    );
  }
}

/// 本地共享 JSON 存储文件顶层结构。
class CycleClockStoreData {
  const CycleClockStoreData({
    this.schemaVersion = currentSchemaVersion,
    this.alarms = const [],
    this.settings = const AppSettings(),
  });

  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final List<AlarmItem> alarms;
  final AppSettings settings;

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'exportedAtMs': DateTime.now().millisecondsSinceEpoch,
        'alarms': alarms.map((e) => e.toJson()).toList(),
        'settings': settings.toJson(),
      };

  factory CycleClockStoreData.fromJson(Map<String, dynamic> json) {
    final version = (json['schemaVersion'] as num?)?.toInt() ?? 1;
    final rawAlarms = json['alarms'];
    final alarms = rawAlarms is List
        ? rawAlarms
            .whereType<Map<String, dynamic>>()
            .map(AlarmItem.fromJson)
            .toList()
        : <AlarmItem>[];
    final settings = AppSettings.fromJson(
      json['settings'] as Map<String, dynamic>?,
    );
    return CycleClockStoreData(
      schemaVersion: version,
      alarms: alarms,
      settings: settings,
    );
  }
}
