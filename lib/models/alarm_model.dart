/// 循时（CycleClock）闹钟核心数据模型。
/// 所有模型均为不可变结构，支持与原生层（Android Kotlin / iOS Swift）共享的 JSON 序列化。
library;

/// 闹钟模式：常规闹钟 vs 自定义间隔周期。
enum AlarmMode {
  regular,
  interval;

  static AlarmMode fromName(String? value) {
    return AlarmMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AlarmMode.regular,
    );
  }
}

/// 常规闹钟的重复类型。
enum RegularRepeatType {
  once,
  daily,
  weekdays,
  weekends,
  customWeekdays;

  static RegularRepeatType fromName(String? value) {
    return RegularRepeatType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => RegularRepeatType.once,
    );
  }
}

/// 自定义间隔的时间单位（支持小时至年）。
enum IntervalUnit {
  hour,
  day,
  week,
  month,
  quarter,
  year;

  static IntervalUnit fromName(String? value) {
    return IntervalUnit.values.firstWhere(
      (e) => e.name == value,
      orElse: () => IntervalUnit.day,
    );
  }

  /// 是否属于月/季/年自然历法单位（需要月末溢出策略）。
  bool get isCalendarMonthBased =>
      this == IntervalUnit.month ||
      this == IntervalUnit.quarter ||
      this == IntervalUnit.year;
}

/// 月/季/年边界日期处理策略（针对 29/30/31 日或闰年 2 月 29 日）。
enum MonthOverflowPolicy {
  /// 当月天数不足时，在当月最后一天触发（默认）。
  lastDayOfMonth,

  /// 当月天数不足时，顺延至下月 1 日触发。
  firstDayOfNextMonth;

  static MonthOverflowPolicy fromName(String? value) {
    return MonthOverflowPolicy.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MonthOverflowPolicy.lastDayOfMonth,
    );
  }
}

/// 月/季/年自然历法周期的月内日期匹配模式。
enum MonthlyPatternMode {
  /// 按起始锚点的固定日号触发（默认）。
  dayOfMonth,

  /// 按当月第 N 个或最后一个星期几触发（如每月最后一个周五、第 1 个周一）。
  weekdayOfMonth;

  static MonthlyPatternMode fromName(String? value) {
    return MonthlyPatternMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MonthlyPatternMode.dayOfMonth,
    );
  }
}

/// 月内星期序数（第 1～4 个或最后一个，在任意自然月均 100% 存在）。
enum WeekdayOrdinal {
  first,
  second,
  third,
  fourth,
  last;

  static WeekdayOrdinal fromName(String? value) {
    return WeekdayOrdinal.values.firstWhere(
      (e) => e.name == value,
      orElse: () => WeekdayOrdinal.last,
    );
  }
}

/// 间隔闹钟的结束条件类型。
enum EndConditionType {
  never,
  afterCount,
  untilDate;

  static EndConditionType fromName(String? value) {
    return EndConditionType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => EndConditionType.never,
    );
  }
}

/// 响铃提醒模式。
enum RingMode {
  ringAndVibrate,
  vibrateOnly,
  ringOnly;

  static RingMode fromName(String? value) {
    return RingMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => RingMode.ringAndVibrate,
    );
  }
}

/// 生效时段（免打扰窗口），支持跨午夜（例如 22:00 - 06:00）。
class ActiveWindow {
  const ActiveWindow({
    this.enabled = false,
    this.startMinutes = 9 * 60,
    this.endMinutes = 21 * 60,
  });

  final bool enabled;

  /// 当日 00:00 起的起始分钟数（0..1439）。
  final int startMinutes;

  /// 当日 00:00 起的结束分钟数（0..1439）。
  final int endMinutes;

  ActiveWindow copyWith({
    bool? enabled,
    int? startMinutes,
    int? endMinutes,
  }) {
    return ActiveWindow(
      enabled: enabled ?? this.enabled,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'startMinutes': startMinutes,
        'endMinutes': endMinutes,
      };

  factory ActiveWindow.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ActiveWindow();
    return ActiveWindow(
      enabled: json['enabled'] == true,
      startMinutes: (json['startMinutes'] as num?)?.toInt() ?? 9 * 60,
      endMinutes: (json['endMinutes'] as num?)?.toInt() ?? 21 * 60,
    );
  }
}

/// 间隔闹钟的结束条件配置。
class EndCondition {
  const EndCondition({
    this.type = EndConditionType.never,
    this.maxCount = 10,
    this.untilDate,
  });

  final EndConditionType type;

  /// 当 type == afterCount 时生效：总共重复触发次数。
  final int maxCount;

  /// 当 type == untilDate 时生效：截止日期时间（包含当天 23:59:59）。
  final DateTime? untilDate;

  EndCondition copyWith({
    EndConditionType? type,
    int? maxCount,
    DateTime? untilDate,
    bool clearUntilDate = false,
  }) {
    return EndCondition(
      type: type ?? this.type,
      maxCount: maxCount ?? this.maxCount,
      untilDate: clearUntilDate ? null : (untilDate ?? this.untilDate),
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'maxCount': maxCount,
        'untilDateMs': untilDate?.millisecondsSinceEpoch,
      };

  factory EndCondition.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const EndCondition();
    final untilMs = (json['untilDateMs'] as num?)?.toInt();
    return EndCondition(
      type: EndConditionType.fromName(json['type'] as String?),
      maxCount: ((json['maxCount'] as num?)?.toInt() ?? 10).clamp(1, 99999),
      untilDate:
          untilMs != null ? DateTime.fromMillisecondsSinceEpoch(untilMs) : null,
    );
  }
}

/// 稍后提醒（Snooze）配置，对标 iOS 闹钟体验。
class SnoozeConfig {
  const SnoozeConfig({
    this.enabled = true,
    this.intervalMinutes = 9,
    this.maxCount = 0,
  });

  final bool enabled;

  /// 稍后提醒间隔（1–60 分钟，默认 9 分钟）。
  final int intervalMinutes;

  /// 最大贪睡次数：0 表示无限次，1–5 表示有限次数。
  final int maxCount;

  SnoozeConfig copyWith({
    bool? enabled,
    int? intervalMinutes,
    int? maxCount,
  }) {
    return SnoozeConfig(
      enabled: enabled ?? this.enabled,
      intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      maxCount: maxCount ?? this.maxCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'intervalMinutes': intervalMinutes,
        'maxCount': maxCount,
      };

  factory SnoozeConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const SnoozeConfig();
    return SnoozeConfig(
      enabled: json['enabled'] != false,
      intervalMinutes:
          ((json['intervalMinutes'] as num?)?.toInt() ?? 9).clamp(1, 60),
      maxCount: ((json['maxCount'] as num?)?.toInt() ?? 0).clamp(0, 5),
    );
  }
}

/// 内置铃声定义。
class BuiltInRingtone {
  const BuiltInRingtone({
    required this.id,
    required this.name,
    required this.description,
  });

  final String id;
  final String name;
  final String description;

  /// iOS Bundle 内对应的 .caf 文件名。
  String get iosFileName => '$id.caf';
}

/// 5 款内置悦耳合成铃声列表。
class BuiltInRingtones {
  static const String defaultId = 'dawn_harp';
  static const String defaultIosSoundName = 'dawn_harp.caf';

  /// 兼容历史配置：将已下线的内置铃声 ID 平滑映射到新铃声。
  static const Map<String, String> _legacyIdMapping = {
    'morning_chime': 'dawn_harp',
    'bright_beacon': 'starlight_box',
  };

  static const List<BuiltInRingtone> all = [
    BuiltInRingtone(
      id: 'dawn_harp',
      name: '晨光竖琴',
      description: '晶莹温润的晨间竖琴与温暖电钢琴和弦',
    ),
    BuiltInRingtone(
      id: 'starlight_box',
      name: '星光八音盒',
      description: '空灵清澈的八音盒与钢片琴梦幻旋律',
    ),
    BuiltInRingtone(
      id: 'soft_chord',
      name: '柔和和弦',
      description: '温暖平缓的呼吸式唤醒和弦',
    ),
    BuiltInRingtone(
      id: 'classic_bell',
      name: '经典双铃',
      description: '干脆利落的传统机械闹铃',
    ),
    BuiltInRingtone(
      id: 'marimba_pulse',
      name: '清脆木琴',
      description: '轻快富有节奏感的四连音木琴',
    ),
  ];

  /// 判断是否为已下线的历史内置铃声 ID。
  static bool isLegacyId(String id) => _legacyIdMapping.containsKey(id);

  /// 将历史内置铃声 ID 映射为当前有效 ID。
  static String normalizeId(String id) => _legacyIdMapping[id] ?? id;

  static BuiltInRingtone findById(String id) {
    final normalized = normalizeId(id);
    return all.firstWhere(
      (r) => r.id == normalized,
      orElse: () => all.first,
    );
  }
}

/// 单条闹钟完整实体。
class AlarmItem {
  const AlarmItem({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.title = '',
    this.notes = '',
    this.tag = '',
    this.enabled = true,
    this.mode = AlarmMode.regular,
    // 常规模式字段
    this.hour = 8,
    this.minute = 0,
    this.regularRepeat = RegularRepeatType.daily,
    this.customWeekdays = const [1, 2, 3, 4, 5],
    // 间隔周期模式字段（严格按每次触发时间推算）
    this.anchorTime,
    this.intervalValue = 1,
    this.intervalUnit = IntervalUnit.day,
    this.activeWindow = const ActiveWindow(),
    this.endCondition = const EndCondition(),
    this.monthOverflowPolicy = MonthOverflowPolicy.lastDayOfMonth,
    this.monthlyPatternMode = MonthlyPatternMode.dayOfMonth,
    this.monthlyWeekdayOrdinal = WeekdayOrdinal.last,
    this.monthlyWeekday = 1,
    // 响铃与提醒字段
    this.ringtoneId = BuiltInRingtones.defaultId,
    this.ringtoneName = '晨光竖琴',
    this.ringtonePath,
    this.iosSoundName = BuiltInRingtones.defaultIosSoundName,
    this.volume = 0.85,
    this.fadeInSeconds = 15,
    this.ringMode = RingMode.ringAndVibrate,
    this.snooze = const SnoozeConfig(),
    this.autoSilenceMinutes = 5,
    // 运行态字段
    this.skipNextTargetMs,
    this.activeSnoozeUntilMs,
    this.activeSnoozeCount = 0,
  });

  final String id;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String title;
  final String notes;
  final String tag;
  final bool enabled;
  final AlarmMode mode;

  // 常规闹钟配置
  final int hour;
  final int minute;
  final RegularRepeatType regularRepeat;

  /// 自定义星期：1=周一 .. 7=周日（遵循 Dart DateTime.weekday）。
  final List<int> customWeekdays;

  // 间隔周期配置
  final DateTime? anchorTime;
  final int intervalValue;
  final IntervalUnit intervalUnit;
  final ActiveWindow activeWindow;
  final EndCondition endCondition;
  final MonthOverflowPolicy monthOverflowPolicy;
  final MonthlyPatternMode monthlyPatternMode;
  final WeekdayOrdinal monthlyWeekdayOrdinal;

  /// 月内星期序数模式的目标星期：1=周一 .. 7=周日（遵循 Dart DateTime.weekday）。
  final int monthlyWeekday;

  // 响铃与贪睡配置
  final String ringtoneId;
  final String ringtoneName;

  /// 本地导入铃声的沙盒文件路径（内置铃声时为 null）。
  final String? ringtonePath;

  /// iOS UNNotificationSound 使用的文件名（如 dawn_harp.caf 或自定义转码后的 .caf）。
  final String iosSoundName;

  /// 独立闹钟音量（0.1 - 1.0）。
  final double volume;

  /// 铃声渐强时长（秒）：0 / 15 / 30 / 60。
  final int fadeInSeconds;
  final RingMode ringMode;
  final SnoozeConfig snooze;

  /// 单次响铃无人操作时的自动静音时长（分钟）。
  final int autoSilenceMinutes;

  /// “跳过下一次”目标时间戳（毫秒）；当调度引擎推进超过该时间后自动失效。
  final int? skipNextTargetMs;

  /// 当前生效中的“稍后提醒”触发时间戳（毫秒），不影响主周期节拍。
  final int? activeSnoozeUntilMs;

  /// 当前周期内已使用的稍后提醒次数。
  final int activeSnoozeCount;

  /// 获取有效锚点时间（默认回退到 createdAt 的整分钟）。
  DateTime get effectiveAnchorTime {
    final base = anchorTime ?? createdAt;
    return DateTime(base.year, base.month, base.day, base.hour, base.minute);
  }

  AlarmItem copyWith({
    String? id,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? title,
    String? notes,
    String? tag,
    bool? enabled,
    AlarmMode? mode,
    int? hour,
    int? minute,
    RegularRepeatType? regularRepeat,
    List<int>? customWeekdays,
    DateTime? anchorTime,
    int? intervalValue,
    IntervalUnit? intervalUnit,
    ActiveWindow? activeWindow,
    EndCondition? endCondition,
    MonthOverflowPolicy? monthOverflowPolicy,
    MonthlyPatternMode? monthlyPatternMode,
    WeekdayOrdinal? monthlyWeekdayOrdinal,
    int? monthlyWeekday,
    String? ringtoneId,
    String? ringtoneName,
    String? ringtonePath,
    bool clearRingtonePath = false,
    String? iosSoundName,
    double? volume,
    int? fadeInSeconds,
    RingMode? ringMode,
    SnoozeConfig? snooze,
    int? autoSilenceMinutes,
    int? skipNextTargetMs,
    bool clearSkipNext = false,
    int? activeSnoozeUntilMs,
    bool clearActiveSnooze = false,
    int? activeSnoozeCount,
  }) {
    return AlarmItem(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      tag: tag ?? this.tag,
      enabled: enabled ?? this.enabled,
      mode: mode ?? this.mode,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      regularRepeat: regularRepeat ?? this.regularRepeat,
      customWeekdays: customWeekdays ?? this.customWeekdays,
      anchorTime: anchorTime ?? this.anchorTime,
      intervalValue: intervalValue ?? this.intervalValue,
      intervalUnit: intervalUnit ?? this.intervalUnit,
      activeWindow: activeWindow ?? this.activeWindow,
      endCondition: endCondition ?? this.endCondition,
      monthOverflowPolicy: monthOverflowPolicy ?? this.monthOverflowPolicy,
      monthlyPatternMode: monthlyPatternMode ?? this.monthlyPatternMode,
      monthlyWeekdayOrdinal:
          monthlyWeekdayOrdinal ?? this.monthlyWeekdayOrdinal,
      monthlyWeekday: monthlyWeekday ?? this.monthlyWeekday,
      ringtoneId: ringtoneId ?? this.ringtoneId,
      ringtoneName: ringtoneName ?? this.ringtoneName,
      ringtonePath:
          clearRingtonePath ? null : (ringtonePath ?? this.ringtonePath),
      iosSoundName: iosSoundName ?? this.iosSoundName,
      volume: volume ?? this.volume,
      fadeInSeconds: fadeInSeconds ?? this.fadeInSeconds,
      ringMode: ringMode ?? this.ringMode,
      snooze: snooze ?? this.snooze,
      autoSilenceMinutes: autoSilenceMinutes ?? this.autoSilenceMinutes,
      skipNextTargetMs:
          clearSkipNext ? null : (skipNextTargetMs ?? this.skipNextTargetMs),
      activeSnoozeUntilMs: clearActiveSnooze
          ? null
          : (activeSnoozeUntilMs ?? this.activeSnoozeUntilMs),
      activeSnoozeCount:
          clearActiveSnooze ? 0 : (activeSnoozeCount ?? this.activeSnoozeCount),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAtMs': createdAt.millisecondsSinceEpoch,
        'updatedAtMs': updatedAt.millisecondsSinceEpoch,
        'title': title,
        'notes': notes,
        'tag': tag,
        'enabled': enabled,
        'mode': mode.name,
        'hour': hour,
        'minute': minute,
        'regularRepeat': regularRepeat.name,
        'customWeekdays': customWeekdays,
        'anchorTimeMs': effectiveAnchorTime.millisecondsSinceEpoch,
        'intervalValue': intervalValue,
        'intervalUnit': intervalUnit.name,
        'activeWindow': activeWindow.toJson(),
        'endCondition': endCondition.toJson(),
        'monthOverflowPolicy': monthOverflowPolicy.name,
        'monthlyPatternMode': monthlyPatternMode.name,
        'monthlyWeekdayOrdinal': monthlyWeekdayOrdinal.name,
        'monthlyWeekday': monthlyWeekday,
        'ringtoneId': ringtoneId,
        'ringtoneName': ringtoneName,
        'ringtonePath': ringtonePath,
        'iosSoundName': iosSoundName,
        'volume': volume,
        'fadeInSeconds': fadeInSeconds,
        'ringMode': ringMode.name,
        'snooze': snooze.toJson(),
        'autoSilenceMinutes': autoSilenceMinutes,
        'skipNextTargetMs': skipNextTargetMs,
        'activeSnoozeUntilMs': activeSnoozeUntilMs,
        'activeSnoozeCount': activeSnoozeCount,
      };

  factory AlarmItem.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final createdMs =
        (json['createdAtMs'] as num?)?.toInt() ?? now.millisecondsSinceEpoch;
    final updatedMs = (json['updatedAtMs'] as num?)?.toInt() ?? createdMs;
    final anchorMs = (json['anchorTimeMs'] as num?)?.toInt();
    final weekdaysRaw = json['customWeekdays'];
    final weekdays = weekdaysRaw is List
        ? (weekdaysRaw
            .map((e) => (e as num).toInt())
            .where((d) => d >= 1 && d <= 7)
            .toSet()
            .toList()
          ..sort())
        : <int>[1, 2, 3, 4, 5];

    final rawRingtoneId =
        (json['ringtoneId'] as String?) ?? BuiltInRingtones.defaultId;
    final rawRingtonePath = json['ringtonePath'] as String?;
    final isBuiltInLegacy =
        rawRingtonePath == null && BuiltInRingtones.isLegacyId(rawRingtoneId);
    final ringtoneId = isBuiltInLegacy
        ? BuiltInRingtones.normalizeId(rawRingtoneId)
        : rawRingtoneId;
    final builtIn = BuiltInRingtones.findById(ringtoneId);

    return AlarmItem(
      id: (json['id'] as String?) ?? 'alarm_$createdMs',
      createdAt: DateTime.fromMillisecondsSinceEpoch(createdMs),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs),
      title: (json['title'] as String?) ?? '',
      notes: (json['notes'] as String?) ?? '',
      tag: (json['tag'] as String?) ?? '',
      enabled: json['enabled'] != false,
      mode: AlarmMode.fromName(json['mode'] as String?),
      hour: ((json['hour'] as num?)?.toInt() ?? 8).clamp(0, 23),
      minute: ((json['minute'] as num?)?.toInt() ?? 0).clamp(0, 59),
      regularRepeat:
          RegularRepeatType.fromName(json['regularRepeat'] as String?),
      customWeekdays: weekdays.isEmpty ? const [1, 2, 3, 4, 5] : weekdays,
      anchorTime: anchorMs != null
          ? DateTime.fromMillisecondsSinceEpoch(anchorMs)
          : null,
      intervalValue:
          ((json['intervalValue'] as num?)?.toInt() ?? 1).clamp(1, 9999),
      intervalUnit: IntervalUnit.fromName(json['intervalUnit'] as String?),
      activeWindow: ActiveWindow.fromJson(
        json['activeWindow'] as Map<String, dynamic>?,
      ),
      endCondition: EndCondition.fromJson(
        json['endCondition'] as Map<String, dynamic>?,
      ),
      monthOverflowPolicy: MonthOverflowPolicy.fromName(
        json['monthOverflowPolicy'] as String?,
      ),
      monthlyPatternMode: MonthlyPatternMode.fromName(
        json['monthlyPatternMode'] as String?,
      ),
      monthlyWeekdayOrdinal: WeekdayOrdinal.fromName(
        json['monthlyWeekdayOrdinal'] as String?,
      ),
      monthlyWeekday:
          ((json['monthlyWeekday'] as num?)?.toInt() ?? 1).clamp(1, 7),
      ringtoneId: ringtoneId,
      ringtoneName: isBuiltInLegacy
          ? builtIn.name
          : ((json['ringtoneName'] as String?) ?? builtIn.name),
      ringtonePath: rawRingtonePath,
      iosSoundName: isBuiltInLegacy
          ? builtIn.iosFileName
          : ((json['iosSoundName'] as String?) ?? builtIn.iosFileName),
      volume: ((json['volume'] as num?)?.toDouble() ?? 0.85).clamp(0.1, 1.0),
      fadeInSeconds: (json['fadeInSeconds'] as num?)?.toInt() ?? 15,
      ringMode: RingMode.fromName(json['ringMode'] as String?),
      snooze: SnoozeConfig.fromJson(json['snooze'] as Map<String, dynamic>?),
      autoSilenceMinutes:
          ((json['autoSilenceMinutes'] as num?)?.toInt() ?? 5).clamp(1, 30),
      skipNextTargetMs: (json['skipNextTargetMs'] as num?)?.toInt(),
      activeSnoozeUntilMs: (json['activeSnoozeUntilMs'] as num?)?.toInt(),
      activeSnoozeCount: (json['activeSnoozeCount'] as num?)?.toInt() ?? 0,
    );
  }
}
