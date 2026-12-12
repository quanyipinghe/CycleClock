/// 循时（CycleClock）首页：最近响铃倒计时、休假横幅、排序筛选与闹钟列表。
library;

import 'package:flutter/material.dart';

import '../engine/cycle_engine.dart';
import '../l10n/app_strings.dart';
import '../models/alarm_model.dart';
import '../models/app_settings.dart';
import '../state/alarm_controller.dart';
import 'alarm_editor_page.dart';
import 'permission_check_page.dart';
import 'settings_page.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.controller});

  final AlarmController controller;

  bool _resolveUse24h(BuildContext context) {
    return controller.settings.use24HourFormat ??
        MediaQuery.of(context).alwaysUse24HourFormat;
  }

  Future<void> _openEditor(BuildContext context, {AlarmItem? alarm}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AlarmEditorPage(
          controller: controller,
          initialAlarm: alarm,
        ),
      ),
    );
  }

  Future<void> _toggleVacationQuick(BuildContext context) async {
    final current = controller.settings.vacationMode;
    if (current.enabled) {
      await controller.setVacationMode(
        current.copyWith(enabled: false, clearResumeAt: true),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已关闭休假模式，所有闹钟恢复调度')),
        );
      }
      return;
    }

    var scope = current.scope;
    DateTime? resumeAt;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '开启休假模式（一键暂停）',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<VacationScope>(
                      segments: const [
                        ButtonSegment(
                          value: VacationScope.all,
                          label: Text('暂停全部闹钟'),
                        ),
                        ButtonSegment(
                          value: VacationScope.intervalOnly,
                          label: Text('仅暂停间隔闹钟'),
                        ),
                      ],
                      selected: {scope},
                      onSelectionChanged: (v) {
                        setModalState(() => scope = v.first);
                      },
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event_available_outlined),
                      title: const Text('自动恢复日期（可选）'),
                      subtitle: Text(
                        resumeAt == null
                            ? '不设置（手动关闭前保持暂停）'
                            : AppStrings.formatDateOnly(resumeAt!),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (resumeAt != null)
                            IconButton(
                              onPressed: () =>
                                  setModalState(() => resumeAt = null),
                              icon: const Icon(Icons.clear),
                            ),
                          TextButton(
                            onPressed: () async {
                              final now = DateTime.now();
                              final picked = await showDatePicker(
                                context: ctx,
                                firstDate: now.add(const Duration(days: 1)),
                                lastDate: now.add(const Duration(days: 365)),
                                initialDate:
                                    resumeAt ?? now.add(const Duration(days: 3)),
                                helpText: '选择自动恢复日期',
                                cancelText: '取消',
                                confirmText: '确定',
                              );
                              if (picked != null) {
                                setModalState(() {
                                  resumeAt = DateTime(
                                    picked.year,
                                    picked.month,
                                    picked.day,
                                    0,
                                    0,
                                  );
                                });
                              }
                            },
                            child: const Text('选择日期'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('确认开启休假模式'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (confirmed == true) {
      await controller.setVacationMode(
        VacationMode(enabled: true, scope: scope, resumeAt: resumeAt),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final use24h = _resolveUse24h(context);
    final nearest = controller.nearestUpcoming;
    final alarms = controller.filteredAlarms;
    final tags = controller.availableTags;
    final vacation = controller.settings.vacationMode;
    final missingPerms = controller.missingCriticalPermissions;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.appName,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 22),
            ),
            Text(
              AppStrings.appSubtitle,
              style: TextStyle(fontSize: 11, letterSpacing: 1.2),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '权限自检',
            icon: const Icon(Icons.verified_user_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PermissionCheckPage(controller: controller),
                ),
              );
            },
          ),
          IconButton(
            tooltip: '休假模式',
            icon: Icon(
              vacation.enabled ? Icons.beach_access : Icons.beach_access_outlined,
              color: vacation.enabled
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            onPressed: () => _toggleVacationQuick(context),
          ),
          IconButton(
            tooltip: '设置与备份',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsPage(controller: controller),
                ),
              );
            },
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          // 1. 核心权限缺失提醒横幅（避免系统隐藏锁屏与通知栏响铃 UI）
          if (missingPerms.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: _PermissionWarningBanner(
                  missingNames: missingPerms.map((e) => e.title).toList(),
                  onOpenCheck: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            PermissionCheckPage(controller: controller),
                      ),
                    );
                  },
                ),
              ),
            ),

          // 2. 顶部最近一次闹钟倒计时卡片
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: _HeroCountdownCard(
                nearest: nearest,
                now: controller.now,
                use24h: use24h,
              ),
            ),
          ),

          // 2. 休假模式横幅
          if (vacation.enabled)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: _VacationBanner(
                  vacation: vacation,
                  onDisable: () => _toggleVacationQuick(context),
                ),
              ),
            ),

          // 3. 排序与筛选控制区
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _FilterChip(
                                label: '全部',
                                selected:
                                    controller.filterMode == AlarmFilterMode.all,
                                onTap: () => controller
                                    .setFilterMode(AlarmFilterMode.all),
                              ),
                              const SizedBox(width: 8),
                              _FilterChip(
                                label: '常规闹钟',
                                selected: controller.filterMode ==
                                    AlarmFilterMode.regular,
                                onTap: () => controller
                                    .setFilterMode(AlarmFilterMode.regular),
                              ),
                              const SizedBox(width: 8),
                              _FilterChip(
                                label: '间隔周期',
                                selected: controller.filterMode ==
                                    AlarmFilterMode.interval,
                                onTap: () => controller
                                    .setFilterMode(AlarmFilterMode.interval),
                              ),
                            ],
                          ),
                        ),
                      ),
                      PopupMenuButton<AlarmSortMode>(
                        tooltip: '排序方式',
                        initialValue: controller.sortMode,
                        onSelected: controller.setSortMode,
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: AlarmSortMode.nextTrigger,
                            child: Text('按即将响铃时间排序'),
                          ),
                          PopupMenuItem(
                            value: AlarmSortMode.createdAt,
                            child: Text('按创建时间排序'),
                          ),
                        ],
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.sort, size: 18),
                              const SizedBox(width: 4),
                              Text(
                                controller.sortMode == AlarmSortMode.nextTrigger
                                    ? '即将响铃'
                                    : '创建时间',
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (tags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: tags.map((tag) {
                          final selected = controller.selectedTag == tag;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text('# $tag'),
                              selected: selected,
                              onSelected: (_) => controller.setSelectedTag(tag),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 4. 闹钟列表或空状态
          if (alarms.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EmptyAlarmState(
                onCreate: () => _openEditor(context),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              sliver: SliverList.separated(
                itemCount: alarms.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final alarm = alarms[index];
                  return _AlarmCard(
                    alarm: alarm,
                    controller: controller,
                    use24h: use24h,
                    onEdit: () => _openEditor(context, alarm: alarm),
                  );
                },
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context),
        icon: const Icon(Icons.add),
        label: const Text('新建闹钟'),
      ),
    );
  }
}

class _PermissionWarningBanner extends StatelessWidget {
  const _PermissionWarningBanner({
    required this.missingNames,
    required this.onOpenCheck,
  });

  final List<String> missingNames;
  final VoidCallback onOpenCheck;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cs.errorContainer.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.notifications_off_outlined, color: cs.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '缺少关键响铃权限，后台/杀进程时可能无法弹出通知',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: cs.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '未开启：${missingNames.join('、')}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onErrorContainer,
                      ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onOpenCheck,
            child: const Text('去开启'),
          ),
        ],
      ),
    );
  }
}

class _HeroCountdownCard extends StatelessWidget {
  const _HeroCountdownCard({
    required this.nearest,
    required this.now,
    required this.use24h,
  });

  final ({AlarmItem alarm, DateTime triggerAt})? nearest;
  final DateTime now;
  final bool use24h;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.alarm_on_rounded, size: 18, color: cs.primary),
                const SizedBox(width: 6),
                Text(
                  nearest == null ? '暂无待响铃闹钟' : '距离下一次闹钟响铃还有',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (nearest == null)
              Text(
                '点击右下角新建常规或周期闹钟',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              )
            else ...[
              Text(
                AppStrings.formatCountdown(nearest!.triggerAt.difference(now)),
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${nearest!.alarm.title.isEmpty ? '循时闹钟' : nearest!.alarm.title} · ${AppStrings.formatFullDateTime(nearest!.triggerAt, use24h: use24h)}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _VacationBanner extends StatelessWidget {
  const _VacationBanner({
    required this.vacation,
    required this.onDisable,
  });

  final VacationMode vacation;
  final VoidCallback onDisable;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final scopeText =
        vacation.scope == VacationScope.all ? '全部闹钟' : '间隔周期闹钟';
    final resumeText = vacation.resumeAt == null
        ? '手动恢复前生效'
        : '将于 ${AppStrings.formatDateOnly(vacation.resumeAt!)} 自动恢复';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.beach_access, color: cs.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '休假模式已开启（暂停$scopeText）',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  resumeText,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onDisable,
            child: const Text('立即恢复'),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _AlarmCard extends StatelessWidget {
  const _AlarmCard({
    required this.alarm,
    required this.controller,
    required this.use24h,
    required this.onEdit,
  });

  final AlarmItem alarm;
  final AlarmController controller;
  final bool use24h;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final nextTrigger = controller.nextTriggerFor(alarm);
    final displayHour = alarm.mode == AlarmMode.regular
        ? alarm.hour
        : (nextTrigger?.hour ?? alarm.effectiveAnchorTime.hour);
    final displayMinute = alarm.mode == AlarmMode.regular
        ? alarm.minute
        : (nextTrigger?.minute ?? alarm.effectiveAnchorTime.minute);
    final isSkipped = alarm.skipNextTargetMs != null;
    final isSnoozing = alarm.activeSnoozeUntilMs != null &&
        alarm.activeSnoozeUntilMs! > controller.now.millisecondsSinceEpoch;
    final pausedByVacation = controller.settings.vacationMode
        .affectsAlarm(alarm, controller.now);

    final mutedOpacity = alarm.enabled ? 1.0 : 0.5;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
          child: Opacity(
            opacity: mutedOpacity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: alarm.mode == AlarmMode.interval
                                      ? cs.primary.withValues(alpha: 0.14)
                                      : cs.secondaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  alarm.mode == AlarmMode.interval
                                      ? '间隔周期'
                                      : '常规',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: alarm.mode == AlarmMode.interval
                                        ? cs.primary
                                        : cs.onSecondaryContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (alarm.tag.trim().isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '# ${alarm.tag.trim()}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                              if (isSkipped) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '· 已跳过下一次',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: cs.tertiary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                              if (isSnoozing) ...[
                                const SizedBox(width: 6),
                                Text(
                                  '· 稍后提醒中',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            AppStrings.formatHourMinute(
                              displayHour,
                              displayMinute,
                              use24h: use24h,
                            ),
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.05,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Switch(
                              value: alarm.enabled,
                              onChanged: (v) =>
                                  controller.toggleAlarm(alarm.id, v),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (action) =>
                                  _handleMenuAction(context, action),
                              itemBuilder: (_) => [
                                if (alarm.enabled && !isSkipped)
                                  const PopupMenuItem(
                                    value: 'skip',
                                    child: Text('跳过下一次响铃'),
                                  ),
                                if (isSkipped)
                                  const PopupMenuItem(
                                    value: 'unskip',
                                    child: Text('恢复已跳过的响铃'),
                                  ),
                                const PopupMenuItem(
                                  value: 'duplicate',
                                  child: Text('复制闹钟'),
                                ),
                                const PopupMenuItem(
                                  value: 'preview_ring',
                                  child: Text('预览全屏响铃页'),
                                ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text(
                                    '删除闹钟',
                                    style: TextStyle(color: Colors.redAccent),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (alarm.title.trim().isNotEmpty)
                  Text(
                    alarm.title.trim(),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  AppStrings.describeRule(alarm),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                if (alarm.enabled) ...[
                  const SizedBox(height: 6),
                  Text(
                    pausedByVacation && nextTrigger == null
                        ? '休假暂停中'
                        : nextTrigger == null
                            ? '周期已结束'
                            : '下次响铃：${AppStrings.formatCountdown(nextTrigger.difference(controller.now))}后（${AppStrings.formatFullDateTime(nextTrigger, use24h: use24h)}）',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: cs.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleMenuAction(BuildContext context, String action) async {
    switch (action) {
      case 'skip':
        final ok = await controller.skipNextOccurrence(alarm.id);
        if (context.mounted) {
          final nextAfterSkip = CycleEngine.computeNextMainTrigger(
            controller.alarms.firstWhere((e) => e.id == alarm.id),
            DateTime.now(),
            vacation: controller.settings.vacationMode,
          );
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ok
                    ? (nextAfterSkip != null
                        ? '已跳过下一次，顺延至 ${AppStrings.formatFullDateTime(nextAfterSkip, use24h: use24h)}'
                        : '已跳过下一次响铃')
                    : '当前无可跳过的触发时间',
              ),
            ),
          );
        }
      case 'unskip':
        await controller.clearSkipNext(alarm.id);
      case 'duplicate':
        await controller.duplicateAlarm(alarm);
      case 'preview_ring':
        controller.simulateRingingForPreview(alarm);
      case 'delete':
        await controller.deleteAlarm(alarm.id);
    }
  }
}

class _EmptyAlarmState extends StatelessWidget {
  const _EmptyAlarmState({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.schedule_rounded,
              size: 64,
              color: cs.onSurfaceVariant.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 16),
            Text(
              '还没有闹钟',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              '支持常规闹钟与小时/天/周/月/季/年任意间隔周期，纯离线本地运行',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: const Text('创建第一个闹钟'),
            ),
          ],
        ),
      ),
    );
  }
}
