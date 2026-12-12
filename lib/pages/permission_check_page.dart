/// 循时（CycleClock）双端系统权限自检中心。
library;

import 'dart:io';

import 'package:flutter/material.dart';

import '../platform/native_alarm_bridge.dart';
import '../state/alarm_controller.dart';

class PermissionCheckPage extends StatefulWidget {
  const PermissionCheckPage({super.key, required this.controller});

  final AlarmController controller;

  @override
  State<PermissionCheckPage> createState() => _PermissionCheckPageState();
}

class _PermissionCheckPageState extends State<PermissionCheckPage>
    with WidgetsBindingObserver {
  List<PermissionStatusItem> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final result = await widget.controller.checkPermissions();
    if (mounted) {
      setState(() {
        _items = result;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final allCriticalGranted = _items
        .where((e) => e.critical)
        .every((e) => e.granted);

    return Scaffold(
      appBar: AppBar(
        title: const Text('系统权限自检'),
        actions: [
          IconButton(
            tooltip: '重新检测',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Icon(
                          allCriticalGranted
                              ? Icons.check_circle_rounded
                              : Icons.warning_amber_rounded,
                          size: 32,
                          color: allCriticalGranted ? Colors.green : cs.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                allCriticalGranted
                                    ? '核心响铃权限已就绪'
                                    : '建议开启以下关键权限，避免漏响',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '闹钟高度依赖系统底层调度，请确保授权状态为「已开启」。',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ..._items.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        leading: Icon(
                          item.granted
                              ? Icons.check_circle_outline
                              : Icons.error_outline,
                          color: item.granted
                              ? Colors.green
                              : (item.critical ? Colors.redAccent : Colors.orange),
                        ),
                        title: Text(item.title),
                        subtitle: Text(item.description),
                        trailing: item.granted
                            ? const Chip(label: Text('已开启'))
                            : FilledButton.tonal(
                                onPressed: () => widget.controller
                                    .openPermissionSetting(item.key),
                                child: const Text('去开启'),
                              ),
                      ),
                    ),
                  );
                }),
                if (Platform.isIOS) ...[
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'iOS 专注模式白名单引导',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            '由于 iOS 系统限制，静音开关与「睡眠/勿扰」专注模式可能拦截普通本地通知。建议按以下步骤将「循时」加入白名单：\n'
                            '1. 打开系统「设置」→「专注模式」\n'
                            '2. 选择您常用的专注模式（如「睡眠」「勿扰」）\n'
                            '3. 点击「App」→「允许通知来自」→ 添加「循时」\n'
                            '4. 同时确保开启「时效性通知」以提升触达优先级',
                            style: TextStyle(height: 1.55),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
