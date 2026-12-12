/// 循时（CycleClock）iOS 26 Liquid Glass 双端系统权限自检中心。
library;

import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../platform/native_alarm_bridge.dart';
import '../state/alarm_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/liquid_glass.dart';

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
    final tokens = LiquidGlassTokens.of(context);
    final allCriticalGranted = _items
        .where((e) => e.critical)
        .every((e) => e.granted);
    const okGreen = Color(0xFF34C759);
    const dangerRed = Color(0xFFFF3B30);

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
              title: '系统权限自检',
              trailing: LiquidGlassCapsuleButton(
                tooltip: '重新检测',
                icon: Icons.refresh_rounded,
                iconSize: 18,
                onTap: _refresh,
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CupertinoActivityIndicator(radius: 14))
                  : ListView(
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
                      children: [
                        // 顶部状态总览玻璃卡
                        LiquidGlassSurface(
                          borderRadius: 26,
                          elevated: true,
                          highlightTint: (allCriticalGranted
                                  ? okGreen
                                  : tokens.accent)
                              .withValues(alpha: 0.14),
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: (allCriticalGranted
                                          ? okGreen
                                          : tokens.accent)
                                      .withValues(alpha: 0.16),
                                ),
                                child: Icon(
                                  allCriticalGranted
                                      ? Icons.verified_rounded
                                      : Icons.warning_amber_rounded,
                                  size: 24,
                                  color: allCriticalGranted
                                      ? okGreen
                                      : tokens.accent,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      allCriticalGranted
                                          ? '核心响铃权限已就绪'
                                          : '建议开启以下关键权限，避免漏响',
                                      style: TextStyle(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w700,
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '闹钟高度依赖系统底层调度，请确保授权状态为「已开启」。',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: tokens.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        ..._items.map((item) {
                          final statusColor = item.granted
                              ? okGreen
                              : (item.critical ? dangerRed : tokens.accent);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: LiquidGlassSurface(
                              borderRadius: 22,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 14,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    item.granted
                                        ? Icons.check_circle_rounded
                                        : Icons.error_rounded,
                                    color: statusColor,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.title,
                                          style: TextStyle(
                                            fontSize: 15.5,
                                            fontWeight: FontWeight.w600,
                                            color: tokens.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          item.description,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            color: tokens.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  if (item.granted)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: okGreen.withValues(alpha: 0.16),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: const Text(
                                        '已开启',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: okGreen,
                                        ),
                                      ),
                                    )
                                  else
                                    LiquidGlassCapsuleButton(
                                      accentFilled: true,
                                      label: '去开启',
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 7,
                                      ),
                                      onTap: () => widget.controller
                                          .openPermissionSetting(item.key),
                                    ),
                                ],
                              ),
                            ),
                          );
                        }),
                        if (Platform.isIOS) ...[
                          const SizedBox(height: 8),
                          LiquidGlassSurface(
                            borderRadius: 24,
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'iOS 专注模式白名单引导',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  '由于 iOS 系统限制，静音开关与「睡眠/勿扰」专注模式可能拦截普通本地通知。建议按以下步骤将「循时」加入白名单：\n'
                                  '1. 打开系统「设置」→「专注模式」\n'
                                  '2. 选择您常用的专注模式（如「睡眠」「勿扰」）\n'
                                  '3. 点击「App」→「允许通知来自」→ 添加「循时」\n'
                                  '4. 同时确保开启「时效性通知」以提升触达优先级',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.6,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
