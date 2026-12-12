/// 循时（CycleClock）iOS 26 Liquid Glass 设置与工具页。
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/alarm_model.dart';
import '../state/alarm_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/liquid_glass.dart';
import 'permission_check_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.controller});

  final AlarmController controller;

  Future<void> _pickDefaultSnooze(BuildContext context) async {
    final settings = controller.settings;
    final picked = await showLiquidGlassSheet<int>(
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
                '默认稍后提醒间隔',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              ...[5, 9, 10, 15, 20, 30].map((m) {
                final selected = m == settings.defaultSnoozeMinutes;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(ctx).pop(m),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 13,
                      horizontal: 8,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$m 分钟',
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
    if (picked != null) {
      await controller.updateSettings(
        settings.copyWith(defaultSnoozeMinutes: picked),
      );
    }
  }

  Future<void> _pickDefaultRingtone(BuildContext context) async {
    final settings = controller.settings;
    String? previewingId;
    String? picked;
    try {
      picked = await showLiquidGlassSheet<String>(
        context: context,
        builder: (ctx) {
          final tokens = LiquidGlassTokens.of(ctx);
          return StatefulBuilder(
            builder: (sheetCtx, setSheetState) {
              Future<void> togglePreview(String ringtoneId) async {
                if (previewingId == ringtoneId) {
                  await controller.stopPreview();
                  previewingId = null;
                } else {
                  await controller.startPreview(
                    ringtoneId: ringtoneId,
                    volume: 0.85,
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
                    Text(
                      '默认内置铃声',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: tokens.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...BuiltInRingtones.all.map((r) {
                      final selected = r.id == settings.defaultRingtoneId;
                      final isPreviewing = previewingId == r.id;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.of(ctx).pop(r.id),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 8,
                            horizontal: 8,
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
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                        color: selected
                                            ? tokens.accent
                                            : tokens.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      r.description,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (selected) ...[
                                Icon(
                                  Icons.check_rounded,
                                  color: tokens.accent,
                                  size: 18,
                                ),
                                const SizedBox(width: 4),
                              ],
                              // 独立试听按钮：点击切换播放/停止，不触发外层行选中关闭
                              IconButton(
                                tooltip: isPreviewing
                                    ? '停止试听 ${r.name}'
                                    : '试听 ${r.name}',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => togglePreview(r.id),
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
                ),
              );
            },
          );
        },
      );
    } finally {
      // 无论选中关闭还是点击遮罩/返回关闭，均确保停止试听
      if (previewingId != null) {
        await controller.stopPreview();
      }
    }
    if (picked != null) {
      await controller.updateSettings(
        settings.copyWith(defaultRingtoneId: picked),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    final settings = controller.settings;
    final defaultRingtone =
        BuiltInRingtones.findById(settings.defaultRingtoneId);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LiquidGlassBackground(
        child: Column(
          children: [
            LiquidGlassTopBar(
              leading: LiquidGlassCapsuleButton(
                icon: Icons.arrow_back_ios_new_rounded,
                label: '返回',
                iconSize: 15,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                onTap: () => Navigator.of(context).pop(),
              ),
              title: '设置与工具',
            ),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                children: [
                  LiquidGlassSection(
                    title: '外观与时间格式',
                    showDividers: false,
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        '主题模式',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      LiquidGlassSegmentedControl<ThemeMode>(
                        segments: const [
                          (value: ThemeMode.system, label: '跟随系统', icon: null),
                          (value: ThemeMode.light, label: '浅色', icon: null),
                          (value: ThemeMode.dark, label: '深色', icon: null),
                        ],
                        selected: settings.themeMode,
                        onChanged: (v) {
                          controller.updateSettings(
                            settings.copyWith(themeMode: v),
                          );
                        },
                      ),
                      const SizedBox(height: 18),
                      Text(
                        '时间制式',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      LiquidGlassSegmentedControl<String>(
                        segments: const [
                          (value: 'system', label: '跟随系统', icon: null),
                          (value: '24', label: '24 小时制', icon: null),
                          (value: '12', label: '12 小时制', icon: null),
                        ],
                        selected: settings.use24HourFormat == null
                            ? 'system'
                            : (settings.use24HourFormat! ? '24' : '12'),
                        onChanged: (choice) {
                          if (choice == 'system') {
                            controller.updateSettings(
                              settings.copyWith(followSystemTimeFormat: true),
                            );
                          } else {
                            controller.updateSettings(
                              settings.copyWith(
                                use24HourFormat: choice == '24',
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  LiquidGlassSection(
                    title: '新建闹钟默认值',
                    children: [
                      _GlassSettingsTile(
                        icon: Icons.snooze_rounded,
                        iconBg: tokens.accent,
                        title: '默认稍后提醒间隔',
                        trailingText: '${settings.defaultSnoozeMinutes} 分钟',
                        onTap: () => _pickDefaultSnooze(context),
                      ),
                      _GlassSettingsTile(
                        icon: Icons.music_note_rounded,
                        iconBg: const Color(0xFFFF375F),
                        title: '默认内置铃声',
                        trailingText: defaultRingtone.name,
                        onTap: () => _pickDefaultRingtone(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  LiquidGlassSection(
                    title: '系统保障与权限',
                    children: [
                      _GlassSettingsTile(
                        icon: Icons.verified_user_rounded,
                        iconBg: const Color(0xFF34C759),
                        title: '系统权限自检中心',
                        subtitle: '检测通知、精准闹钟、锁屏全屏、电池优化与专注模式配置',
                        onTap: () {
                          Navigator.of(context).push(
                            CupertinoPageRoute<void>(
                              builder: (_) =>
                                  PermissionCheckPage(controller: controller),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  LiquidGlassSection(
                    title: '纯离线数据备份与恢复',
                    children: [
                      _GlassSettingsTile(
                        icon: Icons.upload_file_rounded,
                        iconBg: const Color(0xFF007AFF),
                        title: '导出配置为本地 JSON 文件',
                        subtitle: '当前共有 ${controller.alarms.length} 条闹钟配置',
                        onTap: () async {
                          try {
                            final ok = await controller.exportBackup();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok ? '本地 JSON 备份导出成功' : '已取消导出',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('导出失败：$e')),
                              );
                            }
                          }
                        },
                      ),
                      _GlassSettingsTile(
                        icon: Icons.download_rounded,
                        iconBg: const Color(0xFF5856D6),
                        title: '从 JSON 备份文件恢复',
                        subtitle: '导入后会覆盖当前全部闹钟与全局设置',
                        onTap: () async {
                          try {
                            final count = await controller.importBackup();
                            if (context.mounted && count != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('已成功恢复 $count 条闹钟配置'),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('恢复失败：$e')),
                              );
                            }
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Center(
                    child: Text(
                      '${AppStrings.appName} ${AppStrings.appSubtitle} · 100% 纯离线本地运行',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: tokens.textTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassSettingsTile extends StatelessWidget {
  const _GlassSettingsTile({
    required this.icon,
    required this.iconBg,
    required this.title,
    this.subtitle,
    this.trailingText,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: Colors.white),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                        color: tokens.textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailingText != null) ...[
                const SizedBox(width: 8),
                Text(
                  trailingText!,
                  style: TextStyle(
                    fontSize: 14.5,
                    color: tokens.textSecondary,
                  ),
                ),
              ],
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: tokens.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
