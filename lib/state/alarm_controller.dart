/// 循时（CycleClock）应用核心状态控制器（基于 Flutter 原生 ChangeNotifier）。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../data/alarm_repository.dart';
import '../engine/cycle_engine.dart';
import '../models/alarm_model.dart';
import '../models/app_settings.dart';
import '../platform/native_alarm_bridge.dart';

/// 首页列表排序方式。
enum AlarmSortMode {
  nextTrigger,
  createdAt,
}

/// 首页列表筛选方式。
enum AlarmFilterMode {
  all,
  regular,
  interval,
}

class AlarmController extends ChangeNotifier {
  AlarmController({
    required this.bridge,
    this.initialRepository,
  }) : _repository = initialRepository;

  final AlarmPlatformBridge bridge;
  final AlarmRepository? initialRepository;
  AlarmRepository? _repository;

  List<AlarmItem> _alarms = [];
  AppSettings _settings = const AppSettings();
  bool _initialized = false;
  DateTime _now = DateTime.now();

  AlarmSortMode _sortMode = AlarmSortMode.nextTrigger;
  AlarmFilterMode _filterMode = AlarmFilterMode.all;
  String? _selectedTag;

  NativeAlarmEvent? _activeRingingEvent;
  List<PermissionStatusItem> _permissions = const [];
  StreamSubscription<NativeAlarmEvent>? _eventSub;
  Timer? _clockTimer;

  bool get initialized => _initialized;
  DateTime get now => _now;
  List<AlarmItem> get alarms => List.unmodifiable(_alarms);
  AppSettings get settings => _settings;
  AlarmSortMode get sortMode => _sortMode;
  AlarmFilterMode get filterMode => _filterMode;
  String? get selectedTag => _selectedTag;
  NativeAlarmEvent? get activeRingingEvent => _activeRingingEvent;
  List<PermissionStatusItem> get missingCriticalPermissions =>
      _permissions.where((p) => p.critical && !p.granted).toList();

  AlarmItem? get activeRingingAlarm {
    final id = _activeRingingEvent?.alarmId;
    if (id == null) return null;
    for (final a in _alarms) {
      if (a.id == id) return a;
    }
    return null;
  }

  /// 所有已使用的自定义标签（去重排序）。
  List<String> get availableTags {
    final tags = _alarms
        .map((e) => e.tag.trim())
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return tags;
  }

  /// 初始化：加载本地共享 JSON、监听原生响铃事件、同步调度队列并启动时钟刷新。
  Future<void> initialize() async {
    if (_repository == null) {
      final dir = await bridge.getStorageDirectory();
      _repository = AlarmRepository(storageDirectoryPath: dir);
    }

    final store = await _repository!.load();
    _alarms = List<AlarmItem>.from(store.alarms);
    _settings = store.settings;
    _now = DateTime.now();
    _cleanupExpiredStates();
    _initialized = true;

    _eventSub?.cancel();
    _eventSub = bridge.events.listen(_handleNativeEvent);

    final pending = await bridge.consumePendingLaunchEvent();
    if (pending != null && pending.type == 'ringing') {
      _activeRingingEvent = pending;
    }

    await _syncNativeSchedule();

    // 启动时检测核心权限；若通知权限未开启，主动弹出系统授权框
    _permissions = await bridge.checkPermissions();
    final notifMissing = _permissions.any(
      (p) => p.key == 'notifications' && !p.granted,
    );
    if (notifMissing) {
      await bridge.requestNotificationPermission();
      _permissions = await bridge.checkPermissions();
    }

    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _now = DateTime.now();
      _cleanupExpiredStates();
      notifyListeners();
    });

    notifyListeners();
  }

  /// 外部（如 App 回到前台或系统时间/时区变化）触发同步刷新。
  Future<void> refreshAndResync() async {
    _now = DateTime.now();
    _cleanupExpiredStates();
    await _persistAndSync();
    _permissions = await bridge.checkPermissions();
    notifyListeners();
  }

  /// 清理已过期的“跳过下一次”、已过期的一次性闹钟与已过期的休假模式。
  void _cleanupExpiredStates() {
    if (_settings.vacationMode.enabled &&
        _settings.vacationMode.resumeAt != null &&
        !_now.isBefore(_settings.vacationMode.resumeAt!)) {
      _settings = _settings.copyWith(
        vacationMode: _settings.vacationMode
            .copyWith(enabled: false, clearResumeAt: true),
      );
    }

    for (var i = 0; i < _alarms.length; i++) {
      var alarm = _alarms[i];
      var changed = false;

      if (alarm.skipNextTargetMs != null &&
          alarm.skipNextTargetMs! <= _now.millisecondsSinceEpoch) {
        alarm = alarm.copyWith(clearSkipNext: true);
        changed = true;
      }

      if (alarm.activeSnoozeUntilMs != null &&
          alarm.activeSnoozeUntilMs! <= _now.millisecondsSinceEpoch) {
        alarm = alarm.copyWith(clearActiveSnooze: true);
        changed = true;
      }

      if (changed) {
        _alarms[i] = alarm;
      }
    }
  }

  void _handleNativeEvent(NativeAlarmEvent event) {
    _now = DateTime.now();
    if (event.type == 'ringing') {
      _activeRingingEvent = event;
      notifyListeners();
    } else if (event.type == 'dismissed') {
      if (_activeRingingEvent?.alarmId == event.alarmId) {
        _activeRingingEvent = null;
      }
      _finalizeDismissState(event.alarmId);
    } else if (event.type == 'snoozed') {
      if (_activeRingingEvent?.alarmId == event.alarmId) {
        _activeRingingEvent = null;
      }
      _recordSnoozeState(
        event.alarmId,
        minutes: event.snoozeMinutes ?? _settings.defaultSnoozeMinutes,
        snoozeNumber: event.snoozeNumber,
      );
    }
  }

  /// 获取某条闹钟的下一次有效响铃时间。
  DateTime? nextTriggerFor(AlarmItem alarm) {
    return CycleEngine.computeNextEffectiveTrigger(
      alarm,
      _now,
      vacation: _settings.vacationMode,
    );
  }

  /// 获取全局最近一次即将响铃的闹钟及其触发时间。
  ({AlarmItem alarm, DateTime triggerAt})? get nearestUpcoming {
    AlarmItem? bestAlarm;
    DateTime? bestTime;
    for (final alarm in _alarms) {
      if (!alarm.enabled) continue;
      final t = nextTriggerFor(alarm);
      if (t == null) continue;
      if (bestTime == null || t.isBefore(bestTime)) {
        bestTime = t;
        bestAlarm = alarm;
      }
    }
    if (bestAlarm == null || bestTime == null) return null;
    return (alarm: bestAlarm, triggerAt: bestTime);
  }

  /// 按当前排序和筛选条件返回可见闹钟列表。
  List<AlarmItem> get filteredAlarms {
    var list = _alarms.where((a) {
      if (_filterMode == AlarmFilterMode.regular && a.mode != AlarmMode.regular) {
        return false;
      }
      if (_filterMode == AlarmFilterMode.interval &&
          a.mode != AlarmMode.interval) {
        return false;
      }
      if (_selectedTag != null && _selectedTag!.isNotEmpty) {
        if (a.tag.trim() != _selectedTag) return false;
      }
      return true;
    }).toList();

    if (_sortMode == AlarmSortMode.createdAt) {
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } else {
      list.sort((a, b) {
        final ta = nextTriggerFor(a);
        final tb = nextTriggerFor(b);
        if (ta == null && tb == null) return b.updatedAt.compareTo(a.updatedAt);
        if (ta == null) return 1;
        if (tb == null) return -1;
        return ta.compareTo(tb);
      });
    }
    return list;
  }

  void setSortMode(AlarmSortMode mode) {
    _sortMode = mode;
    notifyListeners();
  }

  void setFilterMode(AlarmFilterMode mode) {
    _filterMode = mode;
    notifyListeners();
  }

  void setSelectedTag(String? tag) {
    _selectedTag = (_selectedTag == tag) ? null : tag;
    notifyListeners();
  }

  /// 当前选中标签已无任何闹钟引用时自动重置，避免筛选后首页假清空。
  void _normalizeSelectedTag() {
    if (_selectedTag != null && !availableTags.contains(_selectedTag)) {
      _selectedTag = null;
    }
  }

  /// 新增或更新闹钟。
  Future<void> upsertAlarm(AlarmItem alarm) async {
    _now = DateTime.now();
    final idx = _alarms.indexWhere((e) => e.id == alarm.id);
    final updated = alarm.copyWith(updatedAt: _now);
    if (idx >= 0) {
      _alarms[idx] = updated;
    } else {
      _alarms.add(updated);
    }
    _normalizeSelectedTag();
    await _persistAndSync();
    notifyListeners();
  }

  /// 复制已有闹钟。
  Future<void> duplicateAlarm(AlarmItem source) async {
    _now = DateTime.now();
    final copy = source.copyWith(
      id: 'alarm_${_now.millisecondsSinceEpoch}',
      title: source.title.isEmpty ? '闹钟副本' : '${source.title} (副本)',
      createdAt: _now,
      updatedAt: _now,
      clearSkipNext: true,
      clearActiveSnooze: true,
    );
    _alarms.add(copy);
    await _persistAndSync();
    notifyListeners();
  }

  /// 删除闹钟，并返回被删除的条目供撤销恢复；若该闹钟正在响铃则同步停止播音。
  Future<AlarmItem?> deleteAlarm(String id) async {
    final idx = _alarms.indexWhere((e) => e.id == id);
    if (idx < 0) return null;
    final removed = _alarms.removeAt(idx);
    _now = DateTime.now();

    if (_activeRingingEvent?.alarmId == id) {
      _activeRingingEvent = null;
      await bridge.stopRinging(id);
    }

    _normalizeSelectedTag();
    await _persistAndSync();
    notifyListeners();
    return removed;
  }

  /// 恢复已删除的闹钟（用于删除后的撤销操作）。
  Future<void> restoreAlarm(AlarmItem alarm) async {
    _now = DateTime.now();
    final idx = _alarms.indexWhere((e) => e.id == alarm.id);
    if (idx >= 0) {
      _alarms[idx] = alarm;
    } else {
      _alarms.add(alarm);
    }
    await _persistAndSync();
    notifyListeners();
  }

  /// 单条启用或停用。
  Future<void> toggleAlarm(String id, bool enabled) async {
    _now = DateTime.now();
    final idx = _alarms.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    _alarms[idx] = _alarms[idx].copyWith(
      enabled: enabled,
      updatedAt: _now,
      clearSkipNext: !enabled,
      clearActiveSnooze: !enabled,
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// 跳过下一次响铃（不关闭整个周期闹钟）。
  Future<bool> skipNextOccurrence(String id) async {
    _now = DateTime.now();
    final idx = _alarms.indexWhere((e) => e.id == id);
    if (idx < 0) return false;
    final alarm = _alarms[idx];
    final nextMain = CycleEngine.computeNextMainTrigger(
      alarm,
      _now,
      vacation: _settings.vacationMode,
      honorSkipNext: false,
    );
    if (nextMain == null) return false;
    _alarms[idx] = alarm.copyWith(
      skipNextTargetMs: nextMain.millisecondsSinceEpoch,
      updatedAt: _now,
    );
    await _persistAndSync();
    notifyListeners();
    return true;
  }

  /// 取消“跳过下一次”标记。
  Future<void> clearSkipNext(String id) async {
    final idx = _alarms.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    _alarms[idx] = _alarms[idx].copyWith(
      clearSkipNext: true,
      updatedAt: DateTime.now(),
    );
    await _persistAndSync();
    notifyListeners();
  }

  /// 用户在全屏响铃页点击“关闭”：停止播音，清理稍后提醒，不影响主周期节拍。
  Future<void> dismissActiveAlarm() async {
    final ev = _activeRingingEvent;
    if (ev == null) return;
    _activeRingingEvent = null;
    await bridge.stopRinging(ev.alarmId);
    await _finalizeDismissState(ev.alarmId);
  }

  Future<void> _finalizeDismissState(String alarmId) async {
    _now = DateTime.now();
    final idx = _alarms.indexWhere((e) => e.id == alarmId);
    if (idx >= 0) {
      var alarm = _alarms[idx].copyWith(clearActiveSnooze: true);
      // 常规「仅响一次」在关闭后自动停用
      if (alarm.mode == AlarmMode.regular &&
          alarm.regularRepeat == RegularRepeatType.once) {
        alarm = alarm.copyWith(enabled: false);
      }
      _alarms[idx] = alarm;
    }
    await _persistAndSync();
    notifyListeners();
  }

  /// 用户在全屏响铃页点击“稍后提醒（Snooze）”：严格不影响主周期节拍。
  Future<DateTime?> snoozeActiveAlarm() async {
    final ev = _activeRingingEvent;
    final alarm = activeRingingAlarm;
    if (ev == null || alarm == null) return null;
    if (!alarm.snooze.enabled) return null;

    final nextSnoozeNum = ev.snoozeNumber + 1;
    if (alarm.snooze.maxCount > 0 && nextSnoozeNum > alarm.snooze.maxCount) {
      return null;
    }

    _now = DateTime.now();
    final snoozeAt = _now.add(Duration(minutes: alarm.snooze.intervalMinutes));
    _activeRingingEvent = null;

    final snoozeOcc = ScheduledOccurrence(
      alarmId: alarm.id,
      occurrenceId: '${alarm.id}_snooze_${snoozeAt.millisecondsSinceEpoch}',
      triggerAt: snoozeAt,
      isSnooze: true,
      snoozeNumber: nextSnoozeNum,
      alarm: alarm,
    );

    await _recordSnoozeState(
      alarm.id,
      minutes: alarm.snooze.intervalMinutes,
      snoozeNumber: nextSnoozeNum,
      exactUntil: snoozeAt,
    );
    await bridge.triggerSnooze(snoozeOcc);
    return snoozeAt;
  }

  Future<void> _recordSnoozeState(
    String alarmId, {
    required int minutes,
    required int snoozeNumber,
    DateTime? exactUntil,
  }) async {
    _now = DateTime.now();
    final until = exactUntil ?? _now.add(Duration(minutes: minutes));
    final idx = _alarms.indexWhere((e) => e.id == alarmId);
    if (idx >= 0) {
      _alarms[idx] = _alarms[idx].copyWith(
        activeSnoozeUntilMs: until.millisecondsSinceEpoch,
        activeSnoozeCount: snoozeNumber,
      );
    }
    await _persistAndSync();
    notifyListeners();
  }

  /// 更新全局设置（主题、12/24 小时制、默认贪睡/铃声、休假模式）。
  Future<void> updateSettings(AppSettings nextSettings) async {
    _now = DateTime.now();
    _settings = nextSettings;
    await _persistAndSync();
    notifyListeners();
  }

  /// 一键切换休假模式。
  Future<void> setVacationMode(VacationMode mode) async {
    await updateSettings(_settings.copyWith(vacationMode: mode));
  }

  /// 导入自定义音频铃声。
  Future<CustomRingtone?> importCustomRingtone() async {
    final imported = await bridge.importAudioFile();
    if (imported == null) return null;
    final custom = imported.toCustomRingtone();
    final list = [..._settings.customRingtones, custom];
    await updateSettings(_settings.copyWith(customRingtones: list));
    return custom;
  }

  Future<void> startPreview({
    required String ringtoneId,
    String? ringtonePath,
    required double volume,
  }) {
    return bridge.startPreview(
      ringtoneId: ringtoneId,
      ringtonePath: ringtonePath,
      volume: volume,
    );
  }

  Future<void> stopPreview() => bridge.stopPreview();

  /// 导出全部配置为本地 JSON 文件。
  Future<bool> exportBackup() async {
    final repo = _repository;
    if (repo == null) return false;
    final jsonText = repo.exportToJsonString(
      CycleClockStoreData(alarms: _alarms, settings: _settings),
    );
    final now = DateTime.now();
    final fileName =
        'cycle_clock_backup_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}.json';
    return bridge.exportBackupJson(
      jsonContent: jsonText,
      suggestedFileName: fileName,
    );
  }

  /// 从本地 JSON 文件恢复配置，返回恢复的闹钟条数；取消返回 null，格式错误抛出 FormatException。
  Future<int?> importBackup() async {
    final repo = _repository;
    if (repo == null) return null;
    final raw = await bridge.importBackupJson();
    if (raw == null) return null;
    final parsed = repo.parseImportJson(raw);
    _alarms = List<AlarmItem>.from(parsed.alarms);
    _settings = parsed.settings;
    _now = DateTime.now();
    _normalizeSelectedTag();
    await _persistAndSync();
    notifyListeners();
    return _alarms.length;
  }

  Future<List<PermissionStatusItem>> checkPermissions() =>
      bridge.checkPermissions();

  Future<void> openPermissionSetting(String key) =>
      bridge.openPermissionSetting(key);

  /// 供调试/演示用的本地模拟触发全屏响铃页。
  void simulateRingingForPreview(AlarmItem alarm) {
    _activeRingingEvent = NativeAlarmEvent(
      type: 'ringing',
      alarmId: alarm.id,
      occurrenceId: '${alarm.id}_preview',
      isSnooze: false,
      snoozeNumber: 0,
    );
    notifyListeners();
  }

  Future<void> _persistAndSync() async {
    await _repository?.save(
      CycleClockStoreData(alarms: _alarms, settings: _settings),
    );
    await _syncNativeSchedule();
  }

  Future<void> _syncNativeSchedule() async {
    final occurrences = CycleEngine.buildRollingSchedule(
      _alarms,
      _now,
      maxTotal: 60,
      vacation: _settings.vacationMode,
    );
    await bridge.syncSchedule(occurrences);
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }
}
