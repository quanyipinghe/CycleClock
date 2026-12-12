/// 循时（CycleClock）iOS 26 Liquid Glass 首页：大标题导航、Hero 倒计时、玻璃分段筛选与闹钟列表。
library;

import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/cycle_engine.dart';
import '../l10n/app_strings.dart';
import '../models/alarm_model.dart';
import '../models/app_settings.dart';
import '../state/alarm_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/liquid_glass.dart';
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
      CupertinoPageRoute<void>(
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

    final confirmed = await showLiquidGlassSheet<bool>(
      context: context,
      builder: (ctx) {
        final tokens = LiquidGlassTokens.of(ctx);
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '开启休假模式（一键暂停）',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 16),
                  LiquidGlassSegmentedControl<VacationScope>(
                    segments: const [
                      (
                        value: VacationScope.all,
                        label: '暂停全部闹钟',
                        icon: null,
                      ),
                      (
                        value: VacationScope.intervalOnly,
                        label: '仅暂停间隔闹钟',
                        icon: null,
                      ),
                    ],
                    selected: scope,
                    onChanged: (v) => setModalState(() => scope = v),
                  ),
                  const SizedBox(height: 16),
                  LiquidGlassSurface(
                    borderRadius: 20,
                    showShadow: false,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.event_available_rounded,
                          color: tokens.accent,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '自动恢复日期（可选）',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                resumeAt == null
                                    ? '不设置（手动关闭前保持暂停）'
                                    : AppStrings.formatDateOnly(resumeAt!),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: tokens.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (resumeAt != null)
                          IconButton(
                            onPressed: () =>
                                setModalState(() => resumeAt = null),
                            icon: Icon(
                              Icons.cancel_rounded,
                              size: 20,
                              color: tokens.textTertiary,
                            ),
                          ),
                        TextButton(
                          onPressed: () async {
                            final now = DateTime.now();
                            final picked = await showLiquidGlassDateSheet(
                              context: ctx,
                              initialDate:
                                  resumeAt ?? now.add(const Duration(days: 3)),
                              minimumDate: now.add(const Duration(days: 1)),
                              maximumDate: now.add(const Duration(days: 365)),
                              title: '选择自动恢复日期',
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
                          child: Text(
                            '选择日期',
                            style: TextStyle(
                              color: tokens.accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: LiquidGlassCapsuleButton(
                      accentFilled: true,
                      label: '确认开启休假模式',
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      onTap: () => Navigator.of(ctx).pop(true),
                    ),
                  ),
                ],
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

  Future<void> _showSortSheet(BuildContext context) async {
    final selected = await showLiquidGlassSheet<AlarmSortMode>(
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
                '排序方式',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              _SheetOptionTile(
                icon: Icons.schedule_rounded,
                title: '按即将响铃时间排序',
                selected: controller.sortMode == AlarmSortMode.nextTrigger,
                onTap: () => Navigator.of(ctx).pop(AlarmSortMode.nextTrigger),
              ),
              Divider(height: 1, color: tokens.hairline),
              _SheetOptionTile(
                icon: Icons.history_rounded,
                title: '按创建时间排序',
                selected: controller.sortMode == AlarmSortMode.createdAt,
                onTap: () => Navigator.of(ctx).pop(AlarmSortMode.createdAt),
              ),
            ],
          ),
        );
      },
    );
    if (selected != null) {
      controller.setSortMode(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    final use24h = _resolveUse24h(context);
    final nearest = controller.nearestUpcoming;
    final alarms = controller.filteredAlarms;
    final tags = controller.availableTags;
    final vacation = controller.settings.vacationMode;
    final missingPerms = controller.missingCriticalPermissions;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LiquidGlassBackground(
        child: Stack(
          children: [
            CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                // 1. iOS 26 大标题导航栏 + 液态玻璃胶囊操作组
                SliverAppBar(
                  pinned: true,
                  expandedHeight: 112,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  automaticallyImplyLeading: false,
                  systemOverlayStyle:
                      Theme.of(context).brightness == Brightness.dark
                          ? SystemUiOverlayStyle.light
                          : SystemUiOverlayStyle.dark,
                  flexibleSpace: LayoutBuilder(
                    builder: (context, constraints) {
                      final topPadding = MediaQuery.of(context).padding.top;
                      final minExtent = kToolbarHeight + topPadding;
                      final maxExtent = 112 + topPadding;
                      final t = ((constraints.maxHeight - minExtent) /
                              (maxExtent - minExtent))
                          .clamp(0.0, 1.0);
                      final collapsed = t < 0.28;

                      return ClipRect(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(
                            sigmaX: collapsed ? tokens.blurSigma : 0,
                            sigmaY: collapsed ? tokens.blurSigma : 0,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              color: collapsed
                                  ? tokens.surface
                                  : Colors.transparent,
                              border: collapsed
                                  ? Border(
                                      bottom: BorderSide(
                                        color: tokens.hairline,
                                        width: 0.5,
                                      ),
                                    )
                                  : null,
                            ),
                            child: SafeArea(
                              bottom: false,
                              child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 8, 16, 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                AppStrings.appName,
                                                style: TextStyle(
                                                  fontSize: 22 + 12 * t,
                                                  fontWeight: FontWeight.w700,
                                                  color: tokens.textPrimary,
                                                  letterSpacing: -0.6,
                                                  height: 1.08,
                                                ),
                                              ),
                                              if (t > 0.35)
                                                Opacity(
                                                  opacity: ((t - 0.35) / 0.65)
                                                      .clamp(0.0, 1.0),
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                      top: 2,
                                                    ),
                                                    child: Text(
                                                      AppStrings.appSubtitle,
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        letterSpacing: 1.8,
                                                        color:
                                                            tokens.textTertiary,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        // 液态玻璃胶囊操作组
                                        _TopGlassActionGroup(
                                          hasMissingPerms:
                                              missingPerms.isNotEmpty,
                                          vacationEnabled: vacation.enabled,
                                          onPermissionTap: () {
                                            Navigator.of(context).push(
                                              CupertinoPageRoute<void>(
                                                builder: (_) =>
                                                    PermissionCheckPage(
                                                  controller: controller,
                                                ),
                                              ),
                                            );
                                          },
                                          onVacationTap: () =>
                                              _toggleVacationQuick(context),
                                          onSettingsTap: () {
                                            Navigator.of(context).push(
                                              CupertinoPageRoute<void>(
                                                builder: (_) => SettingsPage(
                                                  controller: controller,
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // 2. 核心权限缺失提醒横幅
                if (missingPerms.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                      child: _PermissionWarningBanner(
                        missingNames:
                            missingPerms.map((e) => e.title).toList(),
                        onOpenCheck: () {
                          Navigator.of(context).push(
                            CupertinoPageRoute<void>(
                              builder: (_) =>
                                  PermissionCheckPage(controller: controller),
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                // 3. 顶部最近一次闹钟 Hero 液态玻璃卡片
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: _HeroCountdownCard(
                      nearest: nearest,
                      now: controller.now,
                      use24h: use24h,
                    ),
                  ),
                ),

                // 4. 休假模式横幅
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

                // 5. 液态玻璃分段筛选 + 排序胶囊 + 标签
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: LiquidGlassSegmentedControl<
                                  AlarmFilterMode>(
                                height: 40,
                                segments: const [
                                  (
                                    value: AlarmFilterMode.all,
                                    label: '全部',
                                    icon: null,
                                  ),
                                  (
                                    value: AlarmFilterMode.regular,
                                    label: '常规闹钟',
                                    icon: null,
                                  ),
                                  (
                                    value: AlarmFilterMode.interval,
                                    label: '间隔周期',
                                    icon: null,
                                  ),
                                ],
                                selected: controller.filterMode,
                                onChanged: controller.setFilterMode,
                              ),
                            ),
                            const SizedBox(width: 8),
                            LiquidGlassCapsuleButton(
                              tooltip: '排序方式',
                              icon: Icons.swap_vert_rounded,
                              iconSize: 18,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              onTap: () => _showSortSheet(context),
                            ),
                          ],
                        ),
                        if (tags.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: tags.map((tag) {
                                final selected = controller.selectedTag == tag;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: LiquidGlassChip(
                                    label: '# $tag',
                                    selected: selected,
                                    onTap: () => controller.setSelectedTag(tag),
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

                // 6. 闹钟列表或空状态
                if (alarms.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyAlarmState(
                      onCreate: () => _openEditor(context),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 110),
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

            // 7. 底部悬浮液态玻璃「新建闹钟」胶囊按钮
            Positioned(
              right: 20,
              bottom: 20 + MediaQuery.of(context).padding.bottom,
              child: LiquidGlassCapsuleButton(
                accentFilled: true,
                icon: Icons.add_rounded,
                label: '新建闹钟',
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                onTap: () => _openEditor(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopGlassActionGroup extends StatelessWidget {
  const _TopGlassActionGroup({
    required this.hasMissingPerms,
    required this.vacationEnabled,
    required this.onPermissionTap,
    required this.onVacationTap,
    required this.onSettingsTap,
  });

  final bool hasMissingPerms;
  final bool vacationEnabled;
  final VoidCallback onPermissionTap;
  final VoidCallback onVacationTap;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    return LiquidGlassSurface(
      borderRadius: 999,
      elevated: true,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CapsuleIconItem(
            tooltip: '权限自检',
            icon: Icons.verified_user_rounded,
            color: hasMissingPerms ? const Color(0xFFFF3B30) : tokens.textPrimary,
            onTap: onPermissionTap,
          ),
          _CapsuleIconItem(
            tooltip: '休假模式',
            icon: vacationEnabled
                ? Icons.beach_access_rounded
                : Icons.beach_access_outlined,
            color: vacationEnabled ? tokens.accent : tokens.textPrimary,
            onTap: onVacationTap,
          ),
          _CapsuleIconItem(
            tooltip: '设置与备份',
            icon: Icons.settings_rounded,
            color: tokens.textPrimary,
            onTap: onSettingsTap,
          ),
        ],
      ),
    );
  }
}

class _CapsuleIconItem extends StatelessWidget {
  const _CapsuleIconItem({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Icon(icon, size: 19, color: color),
          ),
        ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const danger = Color(0xFFFF3B30);
    return LiquidGlassSurface(
      borderRadius: 22,
      color: danger.withValues(alpha: isDark ? 0.22 : 0.12),
      borderColor: danger.withValues(alpha: 0.45),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          const Icon(
            Icons.notifications_off_rounded,
            color: danger,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '缺少关键响铃权限，后台/杀进程时可能无法弹出通知',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? const Color(0xFFFF8A80) : const Color(0xFFB71C1C),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '未开启：${missingNames.join('、')}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.72)
                        : const Color(0xFF7F1D1D),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onOpenCheck,
            child: const Text(
              '去开启',
              style: TextStyle(color: danger, fontWeight: FontWeight.w700),
            ),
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
    final tokens = LiquidGlassTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LiquidGlassSurface(
      borderRadius: 28,
      elevated: true,
      highlightTint: tokens.accent.withValues(alpha: isDark ? 0.14 : 0.10),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: nearest == null
                            ? tokens.textTertiary
                            : tokens.accent,
                        boxShadow: nearest == null
                            ? null
                            : [
                                BoxShadow(
                                  color: tokens.accent.withValues(alpha: 0.65),
                                  blurRadius: 8,
                                ),
                              ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      nearest == null ? '暂无待响铃闹钟' : '距离下一次闹钟响铃还有',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (nearest == null)
                  Text(
                    '点击右下角新建常规或周期闹钟',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: tokens.textSecondary,
                    ),
                  )
                else ...[
                  Text(
                    AppStrings.formatCountdown(
                      nearest!.triggerAt.difference(now),
                    ),
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                      letterSpacing: -0.8,
                      height: 1.1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${nearest!.alarm.title.isEmpty ? '循时闹钟' : nearest!.alarm.title} · ${AppStrings.formatFullDateTime(nearest!.triggerAt, use24h: use24h)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          // 装饰性循环光环微徽章
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tokens.accentSoft,
              border: Border.all(
                color: tokens.accent.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: Icon(
              nearest == null
                  ? Icons.schedule_rounded
                  : Icons.alarm_on_rounded,
              color: tokens.accent,
              size: 23,
            ),
          ),
        ],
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
    final tokens = LiquidGlassTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scopeText =
        vacation.scope == VacationScope.all ? '全部闹钟' : '间隔周期闹钟';
    final resumeText = vacation.resumeAt == null
        ? '手动恢复前生效'
        : '将于 ${AppStrings.formatDateOnly(vacation.resumeAt!)} 自动恢复';

    return LiquidGlassSurface(
      borderRadius: 22,
      color: tokens.accent.withValues(alpha: isDark ? 0.20 : 0.13),
      borderColor: tokens.accent.withValues(alpha: 0.45),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(Icons.beach_access_rounded, color: tokens.accent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '休假模式已开启（暂停$scopeText）',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  resumeText,
                  style: TextStyle(fontSize: 12.5, color: tokens.textSecondary),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onDisable,
            child: Text(
              '立即恢复',
              style: TextStyle(
                color: tokens.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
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
    final tokens = LiquidGlassTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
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

    final mutedOpacity = alarm.enabled ? 1.0 : 0.48;

    return _SwipeRevealDelete(
      key: ValueKey('alarm_card_${alarm.id}'),
      onDeleteTap: () async {
        final confirmed = await _confirmDelete(context);
        if (confirmed && context.mounted) {
          await _deleteWithUndo(context);
          return true;
        }
        return false;
      },
      child: LiquidGlassSurface(
        borderRadius: 26,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(26),
            onTap: onEdit,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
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
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: alarm.mode == AlarmMode.interval
                                          ? tokens.accentSoft
                                          : (isDark
                                              ? Colors.white
                                                  .withValues(alpha: 0.1)
                                              : Colors.black
                                                  .withValues(alpha: 0.06)),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      alarm.mode == AlarmMode.interval
                                          ? '间隔周期'
                                          : '常规',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: alarm.mode == AlarmMode.interval
                                            ? tokens.accent
                                            : tokens.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (alarm.tag.trim().isNotEmpty)
                                    Text(
                                      '# ${alarm.tag.trim()}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  if (isSkipped)
                                    Text(
                                      '· 已跳过下一次',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: tokens.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  if (isSnoozing)
                                    Text(
                                      '· 稍后提醒中',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: tokens.accent,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                AppStrings.formatHourMinute(
                                  displayHour,
                                  displayMinute,
                                  use24h: use24h,
                                ),
                                style: TextStyle(
                                  fontSize: 44,
                                  fontWeight: FontWeight.w300,
                                  color: tokens.textPrimary,
                                  letterSpacing: -1.5,
                                  height: 1.05,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CupertinoSwitch(
                              value: alarm.enabled,
                              activeTrackColor: tokens.accent,
                              onChanged: (v) =>
                                  controller.toggleAlarm(alarm.id, v),
                            ),
                            IconButton(
                              tooltip: '更多操作',
                              icon: Icon(
                                Icons.more_horiz_rounded,
                                color: tokens.textSecondary,
                                size: 22,
                              ),
                              onPressed: () =>
                                  _showActionSheet(context, isSkipped),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (alarm.title.trim().isNotEmpty)
                      Text(
                        alarm.title.trim(),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                    const SizedBox(height: 3),
                    Text(
                      AppStrings.describeRule(alarm),
                      style: TextStyle(
                        fontSize: 13,
                        color: tokens.textSecondary,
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
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: tokens.accent,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showActionSheet(BuildContext context, bool isSkipped) async {
    final action = await showLiquidGlassSheet<String>(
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
                alarm.title.trim().isEmpty ? '循时闹钟' : alarm.title.trim(),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              if (alarm.enabled && !isSkipped) ...[
                _SheetOptionTile(
                  icon: Icons.skip_next_rounded,
                  title: '跳过下一次响铃',
                  onTap: () => Navigator.of(ctx).pop('skip'),
                ),
                Divider(height: 1, color: tokens.hairline),
              ],
              if (isSkipped) ...[
                _SheetOptionTile(
                  icon: Icons.undo_rounded,
                  title: '恢复已跳过的响铃',
                  onTap: () => Navigator.of(ctx).pop('unskip'),
                ),
                Divider(height: 1, color: tokens.hairline),
              ],
              _SheetOptionTile(
                icon: Icons.content_copy_rounded,
                title: '复制闹钟',
                onTap: () => Navigator.of(ctx).pop('duplicate'),
              ),
              Divider(height: 1, color: tokens.hairline),
              _SheetOptionTile(
                icon: Icons.notifications_active_rounded,
                title: '预览全屏响铃页',
                onTap: () => Navigator.of(ctx).pop('preview_ring'),
              ),
              Divider(height: 1, color: tokens.hairline),
              _SheetOptionTile(
                icon: Icons.delete_outline_rounded,
                title: '删除闹钟',
                destructive: true,
                onTap: () => Navigator.of(ctx).pop('delete'),
              ),
            ],
          ),
        );
      },
    );

    if (action == null || !context.mounted) return;
    await _handleMenuAction(context, action);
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
        if (await _confirmDelete(context) && context.mounted) {
          await _deleteWithUndo(context);
        }
    }
  }

  /// 弹出液态玻璃风格的删除二次确认面板。
  Future<bool> _confirmDelete(BuildContext context) async {
    final displayName =
        alarm.title.trim().isEmpty ? '循时闹钟' : alarm.title.trim();
    final confirmed = await showLiquidGlassSheet<bool>(
      context: context,
      builder: (ctx) {
        final tokens = LiquidGlassTokens.of(ctx);
        const danger = Color(0xFFFF3B30);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '确认删除闹钟？',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '将移除「$displayName」并取消其后续所有响铃计划。',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: LiquidGlassCapsuleButton(
                      label: '取消',
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      onTap: () => Navigator.of(ctx).pop(false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Material(
                      color: danger,
                      borderRadius: BorderRadius.circular(999),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => Navigator.of(ctx).pop(true),
                        child: Container(
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          child: const Text(
                            '确认删除',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    return confirmed == true;
  }

  /// 执行删除并展示支持「撤销」恢复的底部提示。
  Future<void> _deleteWithUndo(BuildContext context) async {
    // 提前捕获 ScaffoldMessenger，避免卡片卸载后 context 失效导致提示丢失
    final messenger = ScaffoldMessenger.of(context);
    final removed = await controller.deleteAlarm(alarm.id);
    if (removed == null) return;
    final displayName =
        removed.title.trim().isEmpty ? '循时闹钟' : removed.title.trim();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          content: Text('已删除「$displayName」'),
          action: SnackBarAction(
            label: '撤销',
            onPressed: () {
              controller.restoreAlarm(removed);
            },
          ),
        ),
      );
  }
}

/// iOS 原生风格左滑展开右侧「删除」按钮的卡片容器：
/// 左滑仅露出一枚独立圆角红色删除按钮，卡片主体保留在屏幕内；
/// 静止时右侧按钮宽度为 0，不会在半透明液态玻璃卡片背后透出红边。
class _SwipeRevealDelete extends StatefulWidget {
  const _SwipeRevealDelete({
    super.key,
    required this.child,
    required this.onDeleteTap,
  });

  final Widget child;

  /// 点击「删除」按钮回调，返回 true 表示已删除，false 表示取消并收起卡片。
  final Future<bool> Function() onDeleteTap;

  @override
  State<_SwipeRevealDelete> createState() => _SwipeRevealDeleteState();
}

class _SwipeRevealDeleteState extends State<_SwipeRevealDelete>
    with SingleTickerProviderStateMixin {
  static const double _actionWidth = 86.0;
  static const double _gap = 8.0;

  late final AnimationController _animController;
  Animation<double>? _offsetAnim;
  double _offset = 0.0;

  bool get _isOpen => _offset < -1.0;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        final anim = _offsetAnim;
        if (anim != null) {
          setState(() {
            _offset = anim.value;
          });
        }
      });
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _animateTo(double target) {
    _offsetAnim = Tween<double>(begin: _offset, end: target).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _animController
      ..reset()
      ..forward();
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (_animController.isAnimating) {
      _animController.stop();
    }
    final next = (_offset + details.delta.dx).clamp(-_actionWidth, 0.0);
    if (next != _offset) {
      setState(() {
        _offset = next;
      });
    }
  }

  void _handleDragEnd(DragEndDetails details) {
    final vx = details.primaryVelocity ?? 0.0;
    final shouldOpen = vx < -260 || (_offset < -_actionWidth * 0.45 && vx <= 260);
    _animateTo(shouldOpen ? -_actionWidth : 0.0);
  }

  Future<void> _handleDeletePressed() async {
    final deleted = await widget.onDeleteTap();
    if (!deleted && mounted) {
      _animateTo(0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final revealedWidth = (-_offset - _gap).clamp(0.0, _actionWidth - _gap);
    final progress = (-_offset / _actionWidth).clamp(0.0, 1.0);

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: _handleDragUpdate,
      onHorizontalDragEnd: _handleDragEnd,
      onHorizontalDragCancel: () => _animateTo(
        _offset < -_actionWidth * 0.45 ? -_actionWidth : 0.0,
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          // 右侧随滑动自然拉出的独立圆角红色删除按钮（与卡片主体无重叠，避免毛玻璃透色）
          if (revealedWidth > 2.0)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: revealedWidth,
              child: Opacity(
                opacity: progress,
                child: Material(
                  color: const Color(0xFFFF3B30)
                      .withValues(alpha: isDark ? 0.90 : 0.95),
                  borderRadius: BorderRadius.circular(26),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(26),
                    onTap: _handleDeletePressed,
                    child: ClipRect(
                      child: Center(
                        child: revealedWidth >= 52
                            ? const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.delete_outline_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    '删除',
                                    maxLines: 1,
                                    overflow: TextOverflow.fade,
                                    softWrap: false,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              )
                            : const Icon(
                                Icons.delete_outline_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // 卡片主体：展开状态下点击主体先平滑收起，防止误触打开编辑页
          Transform.translate(
            offset: Offset(_offset, 0),
            child: _isOpen
                ? GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _animateTo(0.0),
                    child: AbsorbPointer(child: widget.child),
                  )
                : widget.child,
          ),
        ],
      ),
    );
  }
}

class _SheetOptionTile extends StatelessWidget {
  const _SheetOptionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.selected = false,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final bool selected;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    final color = destructive
        ? const Color(0xFFFF3B30)
        : (selected ? tokens.accent : tokens.textPrimary);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
              ),
            ),
            if (selected)
              Icon(
                Icons.check_rounded,
                size: 18,
                color: tokens.accent,
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyAlarmState extends StatelessWidget {
  const _EmptyAlarmState({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 12, 28, 90),
        child: LiquidGlassSurface(
          borderRadius: 30,
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: tokens.accentSoft,
                  border: Border.all(
                    color: tokens.accent.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(
                  Icons.alarm_rounded,
                  size: 32,
                  color: tokens.accent,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                '还没有闹钟',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '支持常规闹钟与小时/天/周/月/季/年任意间隔周期，纯离线本地运行',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 22),
              LiquidGlassCapsuleButton(
                accentFilled: true,
                icon: Icons.add_rounded,
                label: '创建第一个闹钟',
                onTap: onCreate,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
