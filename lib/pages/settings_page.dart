/// 循时（CycleClock）设置与工具页：外观、默认铃声/贪睡、休假模式、本地备份与权限入口。
library;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/alarm_model.dart';
import '../state/alarm_controller.dart';
import 'permission_check_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.controller});

  final AlarmController controller;

  @override
  Widget build(BuildContext context) {
    final settings = controller.settings;
    final defaultRingtone = BuiltInRingtones.findById(settings.defaultRingtoneId);

    return Scaffold(
      appBar: AppBar(title: const Text('设置与工具')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          _SectionCard(
            title: '外观与时间格式',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('主题模式'),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('跟随系统'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('浅色'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('深色'),
                          ),
                        ],
                        selected: {settings.themeMode},
                        onSelectionChanged: (v) {
                          controller.updateSettings(
                            settings.copyWith(themeMode: v.first),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('时间制式'),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'system', label: Text('跟随系统')),
                          ButtonSegment(value: '24', label: Text('24 小时制')),
                          ButtonSegment(value: '12', label: Text('12 小时制')),
                        ],
                        selected: {
                          settings.use24HourFormat == null
                              ? 'system'
                              : (settings.use24HourFormat! ? '24' : '12'),
                        },
                        onSelectionChanged: (v) {
                          final choice = v.first;
                          if (choice == 'system') {
                            controller.updateSettings(
                              settings.copyWith(followSystemTimeFormat: true),
                            );
                          } else {
                            controller.updateSettings(
                              settings.copyWith(use24HourFormat: choice == '24'),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: '新建闹钟默认值',
            children: [
              ListTile(
                title: const Text('默认稍后提醒间隔'),
                subtitle: Text('${settings.defaultSnoozeMinutes} 分钟'),
                trailing: DropdownButton<int>(
                  value: settings.defaultSnoozeMinutes,
                  underline: const SizedBox.shrink(),
                  items: const [5, 9, 10, 15, 20, 30]
                      .map((m) => DropdownMenuItem(value: m, child: Text('$m 分钟')))
                      .toList(),
                  onChanged: (m) {
                    if (m != null) {
                      controller.updateSettings(
                        settings.copyWith(defaultSnoozeMinutes: m),
                      );
                    }
                  },
                ),
              ),
              ListTile(
                title: const Text('默认内置铃声'),
                subtitle: Text(defaultRingtone.name),
                trailing: DropdownButton<String>(
                  value: defaultRingtone.id,
                  underline: const SizedBox.shrink(),
                  items: BuiltInRingtones.all
                      .map(
                        (r) => DropdownMenuItem(value: r.id, child: Text(r.name)),
                      )
                      .toList(),
                  onChanged: (id) {
                    if (id != null) {
                      controller.updateSettings(
                        settings.copyWith(defaultRingtoneId: id),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: '系统保障与权限',
            children: [
              ListTile(
                leading: const Icon(Icons.verified_user_outlined),
                title: const Text('系统权限自检中心'),
                subtitle: const Text('检测通知、精准闹钟、锁屏全屏、电池优化与专注模式配置'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PermissionCheckPage(controller: controller),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          _SectionCard(
            title: '纯离线数据备份与恢复',
            children: [
              ListTile(
                leading: const Icon(Icons.upload_file_outlined),
                title: const Text('导出配置为本地 JSON 文件'),
                subtitle: Text('当前共有 ${controller.alarms.length} 条闹钟配置'),
                onTap: () async {
                  try {
                    final ok = await controller.exportBackup();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(ok ? '本地 JSON 备份导出成功' : '已取消导出'),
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
              ListTile(
                leading: const Icon(Icons.download_outlined),
                title: const Text('从 JSON 备份文件恢复'),
                subtitle: const Text('导入后会覆盖当前全部闹钟与全局设置'),
                onTap: () async {
                  try {
                    final count = await controller.importBackup();
                    if (context.mounted && count != null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('已成功恢复 $count 条闹钟配置')),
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
          const SizedBox(height: 16),
          Center(
            child: Text(
              '${AppStrings.appName} ${AppStrings.appSubtitle} · 100% 纯离线本地运行',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}
