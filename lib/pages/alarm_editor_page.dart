/// 循时（CycleClock）iOS 26 Liquid Glass 新建 / 编辑闹钟页。
/// 支持常规闹钟内嵌 iOS 滚轮直选与间隔周期毛玻璃配置，并实时预览未来 5 次触发时间。
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../engine/cycle_engine.dart';
import '../l10n/app_strings.dart';
import '../models/alarm_model.dart';
import '../state/alarm_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/liquid_glass.dart';

class AlarmEditorPage extends StatefulWidget {
  const AlarmEditorPage({
    super.key,
    required this.controller,
    this.initialAlarm,
  });

  final AlarmController controller;
  final AlarmItem? initialAlarm;

  @override
  State<AlarmEditorPage> createState() => _AlarmEditorPageState();
}

class _AlarmEditorPageState extends State<AlarmEditorPage> {
  late AlarmMode _mode;
  late int _hour;
  late int _minute;
  late RegularRepeatType _regularRepeat;
  late Set<int> _customWeekdays;

  late DateTime _anchorTime;
  late int _intervalValue;
  late IntervalUnit _intervalUnit;
  late ActiveWindow _activeWindow;
  late EndCondition _endCondition;
  late MonthOverflowPolicy _monthOverflowPolicy;
  late MonthlyPatternMode _monthlyPatternMode;
  late WeekdayOrdinal _monthlyWeekdayOrdinal;
  late int _monthlyWeekday;

  late TextEditingController _titleCtrl;
  late TextEditingController _notesCtrl;
  late TextEditingController _tagCtrl;
  late TextEditingController _intervalCtrl;
  late TextEditingController _maxCountCtrl;

  late String _ringtoneId;
  late String _ringtoneName;
  String? _ringtonePath;
  late String _iosSoundName;
  late double _volume;
  late int _fadeInSeconds;
  late RingMode _ringMode;
  late SnoozeConfig _snooze;
  late int _autoSilenceMinutes;

  bool _isPreviewing = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final settings = widget.controller.settings;
    final existing = widget.initialAlarm;

    if (existing != null) {
      _mode = existing.mode;
      _hour = existing.hour;
      _minute = existing.minute;
      _regularRepeat = existing.regularRepeat;
      _customWeekdays = existing.customWeekdays.toSet();
      _anchorTime = existing.effectiveAnchorTime;
      _intervalValue = existing.intervalValue;
      _intervalUnit = existing.intervalUnit;
      _activeWindow = existing.activeWindow;
      _endCondition = existing.endCondition;
      _monthOverflowPolicy = existing.monthOverflowPolicy;
      _monthlyPatternMode = existing.monthlyPatternMode;
      _monthlyWeekdayOrdinal = existing.monthlyWeekdayOrdinal;
      _monthlyWeekday = existing.monthlyWeekday;
      _ringtoneId = existing.ringtoneId;
      _ringtoneName = existing.ringtoneName;
      _ringtonePath = existing.ringtonePath;
      _iosSoundName = existing.iosSoundName;
      _volume = existing.volume;
      _fadeInSeconds = existing.fadeInSeconds;
      _ringMode = existing.ringMode;
      _snooze = existing.snooze;
      _autoSilenceMinutes = existing.autoSilenceMinutes;
      _titleCtrl = TextEditingController(text: existing.title);
      _notesCtrl = TextEditingController(text: existing.notes);
      _tagCtrl = TextEditingController(text: existing.tag);
    } else {
      final defaultNext = now.add(const Duration(minutes: 5));
      final builtIn = BuiltInRingtones.findById(settings.defaultRingtoneId);
      _mode = AlarmMode.regular;
      _hour = defaultNext.hour;
      _minute = defaultNext.minute;
      _regularRepeat = RegularRepeatType.daily;
      _customWeekdays = {1, 2, 3, 4, 5};
      _anchorTime = DateTime(
        defaultNext.year,
        defaultNext.month,
        defaultNext.day,
        defaultNext.hour,
        defaultNext.minute,
      );
      _intervalValue = 2;
      _intervalUnit = IntervalUnit.day;
      _activeWindow = const ActiveWindow();
      _endCondition = const EndCondition();
      _monthOverflowPolicy = MonthOverflowPolicy.lastDayOfMonth;
      _monthlyPatternMode = MonthlyPatternMode.dayOfMonth;
      _monthlyWeekdayOrdinal = WeekdayOrdinal.last;
      _monthlyWeekday = defaultNext.weekday;
      _ringtoneId = builtIn.id;
      _ringtoneName = builtIn.name;
      _ringtonePath = null;
      _iosSoundName = builtIn.iosFileName;
      _volume = 0.85;
      _fadeInSeconds = 15;
      _ringMode = RingMode.ringAndVibrate;
      _snooze = SnoozeConfig(
        enabled: true,
        intervalMinutes: settings.defaultSnoozeMinutes,
        maxCount: 0,
      );
      _autoSilenceMinutes = 5;
      _titleCtrl = TextEditingController();
      _notesCtrl = TextEditingController();
      _tagCtrl = TextEditingController();
    }

    _intervalCtrl = TextEditingController(text: '$_intervalValue');
    _maxCountCtrl = TextEditingController(text: '${_endCondition.maxCount}');
  }

  @override
  void dispose() {
    if (_isPreviewing) {
      widget.controller.stopPreview();
    }
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _tagCtrl.dispose();
    _intervalCtrl.dispose();
    _maxCountCtrl.dispose();
    super.dispose();
  }

  bool _resolveUse24h(BuildContext context) {
    return widget.controller.settings.use24HourFormat ??
        MediaQuery.of(context).alwaysUse24HourFormat;
  }

  AlarmItem _buildDraftAlarm() {
    final now = DateTime.now();
    final existing = widget.initialAlarm;
    return AlarmItem(
      id: existing?.id ?? 'alarm_${now.millisecondsSinceEpoch}',
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      title: _titleCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
      tag: _tagCtrl.text.trim(),
      enabled: existing?.enabled ?? true,
      mode: _mode,
      hour: _hour,
      minute: _minute,
      regularRepeat: _regularRepeat,
      customWeekdays: (_customWeekdays.toList()..sort()),
      anchorTime: _anchorTime,
      intervalValue: _intervalValue.clamp(1, 9999),
      intervalUnit: _intervalUnit,
      activeWindow: _activeWindow,
      endCondition: _endCondition,
      monthOverflowPolicy: _monthOverflowPolicy,
      monthlyPatternMode: _monthlyPatternMode,
      monthlyWeekdayOrdinal: _monthlyWeekdayOrdinal,
      monthlyWeekday: _monthlyWeekday,
      ringtoneId: _ringtoneId,
      ringtoneName: _ringtoneName,
      ringtonePath: _ringtonePath,
      iosSoundName: _iosSoundName,
      volume: _volume,
      fadeInSeconds: _fadeInSeconds,
      ringMode: _ringMode,
      snooze: _snooze,
      autoSilenceMinutes: _autoSilenceMinutes,
    );
  }

  Future<void> _save() async {
    if (_mode == AlarmMode.regular &&
        _regularRepeat == RegularRepeatType.customWeekdays &&
        _customWeekdays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请至少选择一个重复星期')),
      );
      return;
    }

    if (_isPreviewing) {
      await widget.controller.stopPreview();
      _isPreviewing = false;
    }

    final draft = _buildDraftAlarm();
    await widget.controller.upsertAlarm(draft);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _pickAnchorDate() async {
    final now = DateTime.now();
    final picked = await showLiquidGlassDateSheet(
      context: context,
      initialDate: _anchorTime,
      minimumDate: DateTime(now.year - 5),
      maximumDate: DateTime(now.year + 20),
      title: '选择起始日期',
    );
    if (picked != null) {
      setState(() {
        _anchorTime = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _anchorTime.hour,
          _anchorTime.minute,
        );
      });
    }
  }

  Future<void> _pickAnchorTime() async {
    final picked = await showLiquidGlassTimeSheet(
      context: context,
      initialTime: TimeOfDay(
        hour: _anchorTime.hour,
        minute: _anchorTime.minute,
      ),
      use24h: _resolveUse24h(context),
      title: '选择首次触发时间',
    );
    if (picked != null) {
      setState(() {
        _anchorTime = DateTime(
          _anchorTime.year,
          _anchorTime.month,
          _anchorTime.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _pickWindowTime({required bool isStart}) async {
    final currentMins =
        isStart ? _activeWindow.startMinutes : _activeWindow.endMinutes;
    final picked = await showLiquidGlassTimeSheet(
      context: context,
      initialTime: TimeOfDay(
        hour: currentMins ~/ 60,
        minute: currentMins % 60,
      ),
      use24h: _resolveUse24h(context),
      title: isStart ? '选择生效开始时间' : '选择生效结束时间',
    );
    if (picked != null) {
      final mins = picked.hour * 60 + picked.minute;
      setState(() {
        _activeWindow = isStart
            ? _activeWindow.copyWith(startMinutes: mins)
            : _activeWindow.copyWith(endMinutes: mins);
      });
    }
  }

  Future<void> _pickIntervalUnit() async {
    final chosen = await showLiquidGlassSheet<IntervalUnit>(
      context: context,
      builder: (ctx) {
        final tokens = LiquidGlassTokens.of(ctx);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '选择周期单位',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              ...IntervalUnit.values.map((u) {
                final selected = u == _intervalUnit;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(ctx).pop(u),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                      horizontal: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppStrings.unitLabel(u),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w500,
                              color: selected
                                  ? tokens.accent
                                  : tokens.textPrimary,
                            ),
                          ),
                        ),
                        if (selected)
                          Icon(
                            Icons.check_rounded,
                            color: tokens.accent,
                            size: 18,
                          ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
    if (chosen != null) {
      setState(() => _intervalUnit = chosen);
    }
  }

  Future<void> _togglePreview() async {
    if (_isPreviewing) {
      await widget.controller.stopPreview();
      setState(() => _isPreviewing = false);
    } else {
      await widget.controller.startPreview(
        ringtoneId: _ringtoneId,
        ringtonePath: _ringtonePath,
        volume: _volume,
      );
      setState(() => _isPreviewing = true);
    }
  }

  Future<void> _openRingtonePicker() async {
    // 若外部行正在试听，打开弹窗前先停止，避免与弹窗内试听状态冲突
    if (_isPreviewing) {
      await widget.controller.stopPreview();
      if (mounted) {
        setState(() => _isPreviewing = false);
      } else {
        _isPreviewing = false;
      }
    }
    if (!mounted) return;

    String? previewingId;
    try {
      await showLiquidGlassSheet<void>(
        context: context,
        builder: (ctx) {
          final tokens = LiquidGlassTokens.of(ctx);
          return StatefulBuilder(
            builder: (sheetCtx, setSheetState) {
              Future<void> togglePreview({
                required String ringtoneId,
                String? ringtonePath,
              }) async {
                if (previewingId == ringtoneId) {
                  await widget.controller.stopPreview();
                  previewingId = null;
                } else {
                  await widget.controller.startPreview(
                    ringtoneId: ringtoneId,
                    ringtonePath: ringtonePath,
                    volume: _volume,
                  );
                  previewingId = ringtoneId;
                }
                if (sheetCtx.mounted) {
                  setSheetState(() {});
                }
              }

              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '选择铃声',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: tokens.textPrimary,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            if (previewingId != null) {
                              await widget.controller.stopPreview();
                              previewingId = null;
                              if (sheetCtx.mounted) {
                                setSheetState(() {});
                              }
                            }
                            try {
                              final custom = await widget.controller
                                  .importCustomRingtone();
                              if (custom != null && mounted) {
                                setState(() {
                                  _ringtoneId = custom.id;
                                  _ringtoneName = custom.name;
                                  _ringtonePath = custom.filePath;
                                  _iosSoundName = custom.iosSoundName;
                                });
                                if (ctx.mounted) Navigator.of(ctx).pop();
                              }
                            } catch (e) {
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('导入音频失败：$e')),
                                );
                              }
                            }
                          },
                          icon: Icon(
                            Icons.audio_file_rounded,
                            size: 18,
                            color: tokens.accent,
                          ),
                          label: Text(
                            '本地导入',
                            style: TextStyle(
                              color: tokens.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...BuiltInRingtones.all.map((r) {
                      final selected =
                          _ringtoneId == r.id && _ringtonePath == null;
                      final isPreviewing = previewingId == r.id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          setState(() {
                            _ringtoneId = r.id;
                            _ringtoneName = r.name;
                            _ringtonePath = null;
                            _iosSoundName = r.iosFileName;
                          });
                          Navigator.of(ctx).pop();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 6,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.name,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: selected
                                            ? tokens.accent
                                            : tokens.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      r.description,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (selected) ...[
                                Icon(
                                  Icons.check_circle_rounded,
                                  color: tokens.accent,
                                  size: 20,
                                ),
                                const SizedBox(width: 4),
                              ],
                              // 内置铃声独立试听按钮
                              IconButton(
                                tooltip: isPreviewing
                                    ? '停止试听 ${r.name}'
                                    : '试听 ${r.name}',
                                visualDensity: VisualDensity.compact,
                                onPressed: () =>
                                    togglePreview(ringtoneId: r.id),
                                icon: Icon(
                                  isPreviewing
                                      ? Icons.stop_circle_rounded
                                      : Icons.play_circle_rounded,
                                  color: tokens.accent,
                                  size: 26,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    if (widget.controller.settings.customRingtones
                        .isNotEmpty) ...[
                      Divider(height: 16, color: tokens.hairline),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          '已导入的本地铃声',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                      ...widget.controller.settings.customRingtones.map((c) {
                        final selected = _ringtoneId == c.id;
                        final isPreviewing = previewingId == c.id;
                        return InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            setState(() {
                              _ringtoneId = c.id;
                              _ringtoneName = c.name;
                              _ringtonePath = c.filePath;
                              _iosSoundName = c.iosSoundName;
                            });
                            Navigator.of(ctx).pop();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 6,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.music_note_rounded,
                                  size: 18,
                                  color: tokens.textSecondary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    c.name,
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w500,
                                      color: selected
                                          ? tokens.accent
                                          : tokens.textPrimary,
                                    ),
                                  ),
                                ),
                                if (selected) ...[
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: tokens.accent,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                // 已导入本地铃声独立试听按钮
                                IconButton(
                                  tooltip: isPreviewing
                                      ? '停止试听 ${c.name}'
                                      : '试听 ${c.name}',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => togglePreview(
                                    ringtoneId: c.id,
                                    ringtonePath: c.filePath,
                                  ),
                                  icon: Icon(
                                    isPreviewing
                                        ? Icons.stop_circle_rounded
                                        : Icons.play_circle_rounded,
                                    color: tokens.accent,
                                    size: 26,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              );
            },
          );
        },
      );
    } finally {
      // 无论选中关闭、导入关闭还是点击遮罩取消，均确保停止试听
      if (previewingId != null) {
        await widget.controller.stopPreview();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final use24h = _resolveUse24h(context);
    final draft = _buildDraftAlarm();
    final previews = CycleEngine.previewMainTriggers(
      draft,
      DateTime.now(),
      count: 5,
      ignoreEnabledFlag: true,
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LiquidGlassBackground(
        child: Column(
          children: [
            LiquidGlassTopBar(
              leading: LiquidGlassCapsuleButton(
                label: '取消',
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                onTap: () => Navigator.of(context).pop(),
              ),
              title: widget.initialAlarm == null ? '新建闹钟' : '编辑闹钟',
              trailing: LiquidGlassCapsuleButton(
                accentFilled: true,
                label: '保存',
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                onTap: _save,
              ),
            ),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 44),
                children: [
                  // 1. 顶部液态玻璃模式切换
                  LiquidGlassSegmentedControl<AlarmMode>(
                    segments: const [
                      (
                        value: AlarmMode.regular,
                        label: '常规闹钟',
                        icon: Icons.alarm_rounded,
                      ),
                      (
                        value: AlarmMode.interval,
                        label: '间隔周期',
                        icon: Icons.autorenew_rounded,
                      ),
                    ],
                    selected: _mode,
                    onChanged: (v) => setState(() => _mode = v),
                  ),
                  const SizedBox(height: 16),

                  // 2. 时间与规则配置区
                  if (_mode == AlarmMode.regular)
                    _buildRegularSection(context, use24h)
                  else
                    _buildIntervalSection(context, use24h),

                  const SizedBox(height: 16),

                  // 3. 未来触发时间预览条
                  _buildPreviewCard(context, previews, use24h),
                  const SizedBox(height: 16),

                  // 4. 通用配置区（标签、备注、铃声、震动、稍后提醒）
                  _buildCommonSection(context),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRegularSection(BuildContext context, bool use24h) {
    final tokens = LiquidGlassTokens.of(context);
    return LiquidGlassSurface(
      borderRadius: 26,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 内嵌 iOS 滚轮时间选择器
          LiquidGlassTimeWheel(
            hour: _hour,
            minute: _minute,
            use24h: use24h,
            onChanged: (h, m) {
              setState(() {
                _hour = h;
                _minute = m;
              });
            },
          ),
          Divider(height: 22, color: tokens.hairline),
          Text(
            '重复方式',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              (RegularRepeatType.once, '仅响一次'),
              (RegularRepeatType.daily, '每天'),
              (RegularRepeatType.weekdays, '周一至周五'),
              (RegularRepeatType.weekends, '周末'),
              (RegularRepeatType.customWeekdays, '自定义星期'),
            ].map((item) {
              return LiquidGlassChip(
                label: item.$2,
                selected: _regularRepeat == item.$1,
                onTap: () => setState(() => _regularRepeat = item.$1),
              );
            }).toList(),
          ),
          if (_regularRepeat == RegularRepeatType.customWeekdays) ...[
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(7, (idx) {
                final day = idx + 1;
                final selected = _customWeekdays.contains(day);
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      if (selected) {
                        _customWeekdays.remove(day);
                      } else {
                        _customWeekdays.add(day);
                      }
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? tokens.accent : tokens.surfaceSubtle,
                      border: Border.all(
                        color: selected ? tokens.accent : tokens.hairline,
                      ),
                    ),
                    child: Text(
                      AppStrings.weekdayShort[idx],
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: selected ? Colors.white : tokens.textPrimary,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildIntervalSection(BuildContext context, bool use24h) {
    final tokens = LiquidGlassTokens.of(context);
    return LiquidGlassSurface(
      borderRadius: 26,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '起始锚点（首次触发时间）',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: LiquidGlassCapsuleButton(
                  icon: Icons.calendar_today_rounded,
                  iconSize: 16,
                  label: AppStrings.formatDateOnly(_anchorTime),
                  onTap: _pickAnchorDate,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LiquidGlassCapsuleButton(
                  icon: Icons.schedule_rounded,
                  iconSize: 17,
                  label: AppStrings.formatHourMinute(
                    _anchorTime.hour,
                    _anchorTime.minute,
                    use24h: use24h,
                  ),
                  onTap: _pickAnchorTime,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            '自定义间隔步长',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                '每隔',
                style: TextStyle(fontSize: 15, color: tokens.textPrimary),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 88,
                child: TextField(
                  controller: _intervalCtrl,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(isDense: true),
                  onChanged: (v) {
                    final parsed = int.tryParse(v);
                    if (parsed != null && parsed >= 1) {
                      setState(() => _intervalValue = parsed.clamp(1, 9999));
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LiquidGlassCapsuleButton(
                  label: AppStrings.unitLabel(_intervalUnit),
                  icon: Icons.unfold_more_rounded,
                  iconSize: 17,
                  onTap: _pickIntervalUnit,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_rounded,
                  size: 16,
                  color: tokens.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '严格按起始锚点 + N × 间隔推算，稍后提醒不影响主周期节拍。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_intervalUnit.isCalendarMonthBased) ...[
            Divider(height: 26, color: tokens.hairline),
            Text(
              '月内日期规则',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            LiquidGlassSegmentedControl<MonthlyPatternMode>(
              segments: const [
                (
                  value: MonthlyPatternMode.dayOfMonth,
                  label: '按固定日期',
                  icon: null,
                ),
                (
                  value: MonthlyPatternMode.weekdayOfMonth,
                  label: '按星期序数',
                  icon: null,
                ),
              ],
              selected: _monthlyPatternMode,
              onChanged: (v) => setState(() => _monthlyPatternMode = v),
            ),
            if (_monthlyPatternMode == MonthlyPatternMode.dayOfMonth) ...[
              const SizedBox(height: 14),
              Text(
                '月末 / 闰年边界处理',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              LiquidGlassSegmentedControl<MonthOverflowPolicy>(
                segments: const [
                  (
                    value: MonthOverflowPolicy.lastDayOfMonth,
                    label: '当月最后一天',
                    icon: null,
                  ),
                  (
                    value: MonthOverflowPolicy.firstDayOfNextMonth,
                    label: '顺延至下月 1 日',
                    icon: null,
                  ),
                ],
                selected: _monthOverflowPolicy,
                onChanged: (v) => setState(() => _monthOverflowPolicy = v),
              ),
            ] else ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: WeekdayOrdinal.values.map((ordinal) {
                  return LiquidGlassChip(
                    label: AppStrings.weekdayOrdinalLabel(ordinal),
                    selected: _monthlyWeekdayOrdinal == ordinal,
                    onTap: () =>
                        setState(() => _monthlyWeekdayOrdinal = ordinal),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(7, (idx) {
                  final day = idx + 1;
                  final selected = _monthlyWeekday == day;
                  return GestureDetector(
                    onTap: () => setState(() => _monthlyWeekday = day),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: selected ? tokens.accent : tokens.surfaceSubtle,
                        border: Border.all(
                          color: selected ? tokens.accent : tokens.hairline,
                        ),
                      ),
                      child: Text(
                        AppStrings.weekdayShort[idx],
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: selected ? Colors.white : tokens.textPrimary,
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 10),
              Text(
                '从起始锚点所在月份起，按「${AppStrings.monthlyWeekdayRuleLabel(_monthlyWeekdayOrdinal, _monthlyWeekday)}」推算，早于锚点的首月将自动跳过。',
                style: TextStyle(
                  fontSize: 12.5,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ],
          Divider(height: 26, color: tokens.hairline),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '生效时段（免打扰窗口）',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '仅在指定时段内响铃，其余时间静默跳过（支持跨午夜）',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              CupertinoSwitch(
                value: _activeWindow.enabled,
                activeTrackColor: tokens.accent,
                onChanged: (v) => setState(
                  () => _activeWindow = _activeWindow.copyWith(enabled: v),
                ),
              ),
            ],
          ),
          if (_activeWindow.enabled) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: LiquidGlassCapsuleButton(
                    label:
                        '开始 ${AppStrings.formatMinutesOfDay(_activeWindow.startMinutes)}',
                    onTap: () => _pickWindowTime(isStart: true),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Text(
                    '至',
                    style: TextStyle(color: tokens.textSecondary),
                  ),
                ),
                Expanded(
                  child: LiquidGlassCapsuleButton(
                    label:
                        '结束 ${AppStrings.formatMinutesOfDay(_activeWindow.endMinutes)}',
                    onTap: () => _pickWindowTime(isStart: false),
                  ),
                ),
              ],
            ),
          ],
          Divider(height: 26, color: tokens.hairline),
          Text(
            '结束条件',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          LiquidGlassSegmentedControl<EndConditionType>(
            segments: const [
              (value: EndConditionType.never, label: '永不结束', icon: null),
              (value: EndConditionType.afterCount, label: '重复 N 次', icon: null),
              (value: EndConditionType.untilDate, label: '截止日期', icon: null),
            ],
            selected: _endCondition.type,
            onChanged: (type) {
              setState(() {
                _endCondition = _endCondition.copyWith(
                  type: type,
                  untilDate: type == EndConditionType.untilDate
                      ? (_endCondition.untilDate ??
                          DateTime.now().add(const Duration(days: 30)))
                      : _endCondition.untilDate,
                );
              });
            },
          ),
          if (_endCondition.type == EndConditionType.afterCount) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '累计有效触发',
                  style: TextStyle(color: tokens.textPrimary),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 88,
                  child: TextField(
                    controller: _maxCountCtrl,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(isDense: true),
                    onChanged: (v) {
                      final n = int.tryParse(v);
                      if (n != null && n >= 1) {
                        setState(() {
                          _endCondition = _endCondition.copyWith(
                            maxCount: n.clamp(1, 99999),
                          );
                        });
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '次后自动结束',
                  style: TextStyle(color: tokens.textPrimary),
                ),
              ],
            ),
          ],
          if (_endCondition.type == EndConditionType.untilDate) ...[
            const SizedBox(height: 12),
            LiquidGlassCapsuleButton(
              icon: Icons.event_rounded,
              iconSize: 17,
              label:
                  '截止至：${AppStrings.formatDateOnly(_endCondition.untilDate ?? DateTime.now())}',
              onTap: () async {
                final now = DateTime.now();
                final picked = await showLiquidGlassDateSheet(
                  context: context,
                  initialDate: _endCondition.untilDate ??
                      now.add(const Duration(days: 30)),
                  minimumDate: now,
                  maximumDate: DateTime(now.year + 20),
                  title: '选择截止日期',
                );
                if (picked != null) {
                  setState(() {
                    _endCondition = _endCondition.copyWith(untilDate: picked);
                  });
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPreviewCard(
    BuildContext context,
    List<DateTime> previews,
    bool use24h,
  ) {
    final tokens = LiquidGlassTokens.of(context);
    return LiquidGlassSurface(
      borderRadius: 24,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.timeline_rounded,
                size: 18,
                color: tokens.accent,
              ),
              const SizedBox(width: 6),
              Text(
                '未来触发时间预览（最多 5 次）',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (previews.isEmpty)
            Text(
              '当前规则在未来没有有效触发时间，请检查起始时间、生效时段或结束条件。',
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.error,
              ),
            )
          else
            ...List.generate(previews.length, (i) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: tokens.accentSoft,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: tokens.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      AppStrings.formatFullDateTime(
                        previews[i],
                        use24h: use24h,
                      ),
                      style: TextStyle(
                        fontSize: 14.5,
                        color: tokens.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildCommonSection(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    return LiquidGlassSurface(
      borderRadius: 26,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '标签与备注',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: '闹钟标题（如：白班起床、服药提醒）',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _notesCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: '详细备注（响铃时全屏展示）',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _tagCtrl,
            decoration: const InputDecoration(
              labelText: '自定义分组标签（可选，如：倒班 / 健康 / 保养）',
            ),
          ),
          Divider(height: 28, color: tokens.hairline),
          Text(
            '铃声与震动',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _openRingtonePicker,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '闹钟铃声',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _ringtoneName,
                          style: TextStyle(
                            fontSize: 13.5,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: _isPreviewing ? '停止试听' : '试听',
                    onPressed: _togglePreview,
                    icon: Icon(
                      _isPreviewing
                          ? Icons.stop_circle_rounded
                          : Icons.play_circle_rounded,
                      color: tokens.accent,
                      size: 26,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: tokens.textTertiary,
                  ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              Icon(
                Icons.volume_up_rounded,
                size: 19,
                color: tokens.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                '音量',
                style: TextStyle(fontSize: 14.5, color: tokens.textPrimary),
              ),
              Expanded(
                child: CupertinoSlider(
                  value: _volume,
                  min: 0.1,
                  max: 1.0,
                  activeColor: tokens.accent,
                  onChanged: (v) => setState(() => _volume = v),
                ),
              ),
              SizedBox(
                width: 42,
                child: Text(
                  '${(_volume * 100).round()}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: tokens.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '提醒方式',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          LiquidGlassSegmentedControl<RingMode>(
            segments: const [
              (value: RingMode.ringAndVibrate, label: '铃声+震动', icon: null),
              (value: RingMode.vibrateOnly, label: '仅震动', icon: null),
              (value: RingMode.ringOnly, label: '仅铃声', icon: null),
            ],
            selected: _ringMode,
            onChanged: (v) => setState(() => _ringMode = v),
          ),
          const SizedBox(height: 14),
          Text(
            '铃声渐强（Fade-in）',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [0, 15, 30, 60].map((sec) {
              return LiquidGlassChip(
                label: sec == 0 ? '关闭' : '$sec秒',
                selected: _fadeInSeconds == sec,
                onTap: () => setState(() => _fadeInSeconds = sec),
              );
            }).toList(),
          ),
          Divider(height: 28, color: tokens.hairline),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '稍后提醒（Snooze）',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '类似 iOS 闹钟体验，不改变原周期节拍',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              CupertinoSwitch(
                value: _snooze.enabled,
                activeTrackColor: tokens.accent,
                onChanged: (v) =>
                    setState(() => _snooze = _snooze.copyWith(enabled: v)),
              ),
            ],
          ),
          if (_snooze.enabled) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  '间隔时长',
                  style: TextStyle(fontSize: 14.5, color: tokens.textPrimary),
                ),
                Expanded(
                  child: CupertinoSlider(
                    value: _snooze.intervalMinutes.toDouble(),
                    min: 1,
                    max: 60,
                    divisions: 59,
                    activeColor: tokens.accent,
                    onChanged: (v) => setState(
                      () => _snooze =
                          _snooze.copyWith(intervalMinutes: v.round()),
                    ),
                  ),
                ),
                SizedBox(
                  width: 58,
                  child: Text(
                    '${_snooze.intervalMinutes} 分钟',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: tokens.textSecondary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '最大稍后提醒次数',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [0, 1, 2, 3, 5].map((cnt) {
                return LiquidGlassChip(
                  label: cnt == 0 ? '无限次' : '$cnt 次',
                  selected: _snooze.maxCount == cnt,
                  onTap: () => setState(
                    () => _snooze = _snooze.copyWith(maxCount: cnt),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
