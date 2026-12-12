/// 循时（CycleClock）新建 / 编辑闹钟页。
/// 支持「常规闹钟」与「间隔周期」双模式，并实时计算展示未来 5 次具体触发时间预览。
library;

import 'package:flutter/material.dart';

import '../engine/cycle_engine.dart';
import '../l10n/app_strings.dart';
import '../models/alarm_model.dart';
import '../state/alarm_controller.dart';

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

  Future<TimeOfDay?> _showLocalizedTimePicker({
    required TimeOfDay initialTime,
    required String helpText,
  }) {
    final use24h = _resolveUse24h(context);
    return showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: helpText,
      cancelText: '取消',
      confirmText: '确定',
      hourLabelText: '小时',
      minuteLabelText: '分钟',
      errorInvalidText: '请输入有效时间',
      builder: (ctx, child) {
        return MediaQuery(
          data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: use24h),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }

  Future<void> _pickRegularTime() async {
    final picked = await _showLocalizedTimePicker(
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
      helpText: '选择响铃时间',
    );
    if (picked != null) {
      setState(() {
        _hour = picked.hour;
        _minute = picked.minute;
      });
    }
  }

  Future<void> _pickAnchorDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 20),
      initialDate: _anchorTime,
      helpText: '选择起始日期',
      cancelText: '取消',
      confirmText: '确定',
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
    final picked = await _showLocalizedTimePicker(
      initialTime: TimeOfDay(
        hour: _anchorTime.hour,
        minute: _anchorTime.minute,
      ),
      helpText: '选择首次触发时间',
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
    final picked = await _showLocalizedTimePicker(
      initialTime: TimeOfDay(
        hour: currentMins ~/ 60,
        minute: currentMins % 60,
      ),
      helpText: isStart ? '选择生效开始时间' : '选择生效结束时间',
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
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('选择铃声', style: Theme.of(ctx).textTheme.titleLarge),
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          final custom =
                              await widget.controller.importCustomRingtone();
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
                      icon: const Icon(Icons.audio_file_outlined),
                      label: const Text('本地导入'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...BuiltInRingtones.all.map((r) {
                  final selected = _ringtoneId == r.id && _ringtonePath == null;
                  return ListTile(
                    title: Text(r.name),
                    subtitle: Text(r.description),
                    trailing: selected
                        ? Icon(
                            Icons.check_circle,
                            color: Theme.of(ctx).colorScheme.primary,
                          )
                        : null,
                    onTap: () {
                      setState(() {
                        _ringtoneId = r.id;
                        _ringtoneName = r.name;
                        _ringtonePath = null;
                        _iosSoundName = r.iosFileName;
                      });
                      Navigator.of(ctx).pop();
                    },
                  );
                }),
                if (widget.controller.settings.customRingtones.isNotEmpty) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Text(
                      '已导入的本地铃声',
                      style: Theme.of(ctx).textTheme.labelMedium,
                    ),
                  ),
                  ...widget.controller.settings.customRingtones.map((c) {
                    final selected = _ringtoneId == c.id;
                    return ListTile(
                      leading: const Icon(Icons.music_note_outlined),
                      title: Text(c.name),
                      trailing: selected
                          ? Icon(
                              Icons.check_circle,
                              color: Theme.of(ctx).colorScheme.primary,
                            )
                          : null,
                      onTap: () {
                        setState(() {
                          _ringtoneId = c.id;
                          _ringtoneName = c.name;
                          _ringtonePath = c.filePath;
                          _iosSoundName = c.iosSoundName;
                        });
                        Navigator.of(ctx).pop();
                      },
                    );
                  }),
                ],
              ],
            ),
          ),
        );
      },
    );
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
      appBar: AppBar(
        title: Text(widget.initialAlarm == null ? '新建闹钟' : '编辑闹钟'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _save,
              child: const Text('保存'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          // 1. 顶部模式切换
          SegmentedButton<AlarmMode>(
            segments: const [
              ButtonSegment(
                value: AlarmMode.regular,
                icon: Icon(Icons.alarm),
                label: Text('常规闹钟'),
              ),
              ButtonSegment(
                value: AlarmMode.interval,
                icon: Icon(Icons.autorenew),
                label: Text('间隔周期'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (v) => setState(() => _mode = v.first),
          ),
          const SizedBox(height: 16),

          // 2. 时间与规则配置区
          if (_mode == AlarmMode.regular)
            _buildRegularSection(context, use24h)
          else
            _buildIntervalSection(context, use24h),

          const SizedBox(height: 16),

          // 3. 未来触发时间预览条（关键体验）
          _buildPreviewCard(context, previews, use24h),
          const SizedBox(height: 16),

          // 4. 通用配置区（标签、备注、铃声、震动、稍后提醒）
          _buildCommonSection(context),
        ],
      ),
    );
  }

  Widget _buildRegularSection(BuildContext context, bool use24h) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _pickRegularTime,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  child: Column(
                    children: [
                      Text(
                        AppStrings.formatHourMinute(
                          _hour,
                          _minute,
                          use24h: use24h,
                        ),
                        style: theme.textTheme.displayMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '点击修改响铃时间',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const Divider(height: 24),
            Text('重复方式', style: theme.textTheme.titleSmall),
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
                return ChoiceChip(
                  label: Text(item.$2),
                  selected: _regularRepeat == item.$1,
                  onSelected: (_) => setState(() => _regularRepeat = item.$1),
                );
              }).toList(),
            ),
            if (_regularRepeat == RegularRepeatType.customWeekdays) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: List.generate(7, (idx) {
                  final day = idx + 1;
                  final selected = _customWeekdays.contains(day);
                  return FilterChip(
                    label: Text(AppStrings.weekdayShort[idx]),
                    selected: selected,
                    onSelected: (v) {
                      setState(() {
                        if (v) {
                          _customWeekdays.add(day);
                        } else {
                          _customWeekdays.remove(day);
                        }
                      });
                    },
                  );
                }),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildIntervalSection(BuildContext context, bool use24h) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('起始锚点（首次触发时间）', style: theme.textTheme.titleSmall),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickAnchorDate,
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text(AppStrings.formatDateOnly(_anchorTime)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickAnchorTime,
                    icon: const Icon(Icons.access_time, size: 18),
                    label: Text(
                      AppStrings.formatHourMinute(
                        _anchorTime.hour,
                        _anchorTime.minute,
                        use24h: use24h,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('自定义间隔步长', style: theme.textTheme.titleSmall),
            const SizedBox(height: 10),
            Row(
              children: [
                const Text('每隔'),
                const SizedBox(width: 10),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: _intervalCtrl,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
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
                  child: DropdownButtonFormField<IntervalUnit>(
                    initialValue: _intervalUnit,
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: IntervalUnit.values.map((u) {
                      return DropdownMenuItem(
                        value: u,
                        child: Text(AppStrings.unitLabel(u)),
                      );
                    }).toList(),
                    onChanged: (u) {
                      if (u != null) setState(() => _intervalUnit = u);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 16, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '严格按起始锚点 + N × 间隔推算，稍后提醒不影响主周期节拍。',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),

            // 月/季/年边界日期策略
            if (_intervalUnit.isCalendarMonthBased) ...[
              const Divider(height: 24),
              Text('月末 / 闰年边界处理', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              SegmentedButton<MonthOverflowPolicy>(
                segments: const [
                  ButtonSegment(
                    value: MonthOverflowPolicy.lastDayOfMonth,
                    label: Text('当月最后一天'),
                  ),
                  ButtonSegment(
                    value: MonthOverflowPolicy.firstDayOfNextMonth,
                    label: Text('顺延至下月 1 日'),
                  ),
                ],
                selected: {_monthOverflowPolicy},
                onSelectionChanged: (v) =>
                    setState(() => _monthOverflowPolicy = v.first),
              ),
            ],

            const Divider(height: 24),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('生效时段（免打扰窗口）'),
              subtitle: const Text('仅在指定时段内响铃，其余时间静默跳过（支持跨午夜）'),
              value: _activeWindow.enabled,
              onChanged: (v) => setState(
                () => _activeWindow = _activeWindow.copyWith(enabled: v),
              ),
            ),
            if (_activeWindow.enabled)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickWindowTime(isStart: true),
                      child: Text(
                        '开始 ${AppStrings.formatMinutesOfDay(_activeWindow.startMinutes)}',
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text('至'),
                  ),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _pickWindowTime(isStart: false),
                      child: Text(
                        '结束 ${AppStrings.formatMinutesOfDay(_activeWindow.endMinutes)}',
                      ),
                    ),
                  ),
                ],
              ),

            const Divider(height: 24),
            Text('结束条件', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<EndConditionType>(
              segments: const [
                ButtonSegment(
                  value: EndConditionType.never,
                  label: Text('永不结束'),
                ),
                ButtonSegment(
                  value: EndConditionType.afterCount,
                  label: Text('重复 N 次'),
                ),
                ButtonSegment(
                  value: EndConditionType.untilDate,
                  label: Text('截止日期'),
                ),
              ],
              selected: {_endCondition.type},
              onSelectionChanged: (v) {
                final type = v.first;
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
                  const Text('累计有效触发'),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 90,
                    child: TextField(
                      controller: _maxCountCtrl,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      decoration: const InputDecoration(
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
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
                  const Text('次后自动结束'),
                ],
              ),
            ],
            if (_endCondition.type == EndConditionType.untilDate) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    firstDate: now,
                    lastDate: DateTime(now.year + 20),
                    initialDate: _endCondition.untilDate ??
                        now.add(const Duration(days: 30)),
                    helpText: '选择截止日期',
                    cancelText: '取消',
                    confirmText: '确定',
                  );
                  if (picked != null) {
                    setState(() {
                      _endCondition = _endCondition.copyWith(untilDate: picked);
                    });
                  }
                },
                icon: const Icon(Icons.event),
                label: Text(
                  '截止至：${AppStrings.formatDateOnly(_endCondition.untilDate ?? DateTime.now())}',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewCard(
    BuildContext context,
    List<DateTime> previews,
    bool use24h,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.timeline_rounded, size: 18, color: cs.primary),
                const SizedBox(width: 6),
                Text(
                  '未来触发时间预览（最多 5 次）',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (previews.isEmpty)
              Text(
                '当前规则在未来没有有效触发时间，请检查起始时间、生效时段或结束条件。',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.error),
              )
            else
              ...List.generate(previews.length, (i) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 10,
                        backgroundColor: cs.primary.withValues(alpha: 0.14),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.primary,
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
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildCommonSection(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('标签与备注', style: theme.textTheme.titleSmall),
            const SizedBox(height: 10),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: '闹钟标题（如：白班起床、服药提醒）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: '详细备注（响铃时全屏展示）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _tagCtrl,
              decoration: const InputDecoration(
                labelText: '自定义分组标签（可选，如：倒班 / 健康 / 保养）',
                border: OutlineInputBorder(),
              ),
            ),
            const Divider(height: 28),
            Text('铃声与震动', style: theme.textTheme.titleSmall),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('闹钟铃声'),
              subtitle: Text(_ringtoneName),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: _isPreviewing ? '停止试听' : '试听',
                    onPressed: _togglePreview,
                    icon: Icon(
                      _isPreviewing ? Icons.stop_circle : Icons.play_circle,
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              onTap: _openRingtonePicker,
            ),
            Row(
              children: [
                const Icon(Icons.volume_up_outlined, size: 20),
                const SizedBox(width: 8),
                const Text('音量'),
                Expanded(
                  child: Slider(
                    value: _volume,
                    min: 0.1,
                    max: 1.0,
                    onChanged: (v) => setState(() => _volume = v),
                  ),
                ),
                Text('${(_volume * 100).round()}%'),
              ],
            ),
            const SizedBox(height: 8),
            Text('提醒方式', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            SegmentedButton<RingMode>(
              segments: const [
                ButtonSegment(
                  value: RingMode.ringAndVibrate,
                  label: Text('铃声+震动'),
                ),
                ButtonSegment(
                  value: RingMode.vibrateOnly,
                  label: Text('仅震动'),
                ),
                ButtonSegment(
                  value: RingMode.ringOnly,
                  label: Text('仅铃声'),
                ),
              ],
              selected: {_ringMode},
              onSelectionChanged: (v) => setState(() => _ringMode = v.first),
            ),
            const SizedBox(height: 12),
            Text('铃声渐强（Fade-in）', style: theme.textTheme.labelLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [0, 15, 30, 60].map((sec) {
                return ChoiceChip(
                  label: Text(sec == 0 ? '关闭' : '$sec秒'),
                  selected: _fadeInSeconds == sec,
                  onSelected: (_) => setState(() => _fadeInSeconds = sec),
                );
              }).toList(),
            ),
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('稍后提醒（Snooze）'),
              subtitle: const Text('类似 iOS 闹钟体验，不改变原周期节拍'),
              value: _snooze.enabled,
              onChanged: (v) =>
                  setState(() => _snooze = _snooze.copyWith(enabled: v)),
            ),
            if (_snooze.enabled) ...[
              Row(
                children: [
                  const Text('间隔时长'),
                  Expanded(
                    child: Slider(
                      value: _snooze.intervalMinutes.toDouble(),
                      min: 1,
                      max: 60,
                      divisions: 59,
                      label: '${_snooze.intervalMinutes} 分钟',
                      onChanged: (v) => setState(
                        () => _snooze =
                            _snooze.copyWith(intervalMinutes: v.round()),
                      ),
                    ),
                  ),
                  Text('${_snooze.intervalMinutes} 分钟'),
                ],
              ),
              const SizedBox(height: 4),
              Text('最大稍后提醒次数', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [0, 1, 2, 3, 5].map((cnt) {
                  return ChoiceChip(
                    label: Text(cnt == 0 ? '无限次' : '$cnt 次'),
                    selected: _snooze.maxCount == cnt,
                    onSelected: (_) => setState(
                      () => _snooze = _snooze.copyWith(maxCount: cnt),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
