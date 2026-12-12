/// 循时（CycleClock）iOS 26 Liquid Glass 全屏响铃触发页。
/// 呼吸感暖橙极光背景 + 液态玻璃大尺寸「稍后提醒」按钮 + 防误触玻璃滑动关闭条。
library;

import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../main.dart';
import '../models/alarm_model.dart';
import '../platform/native_alarm_bridge.dart';
import '../state/alarm_controller.dart';

class RingingPage extends StatefulWidget {
  const RingingPage({
    super.key,
    required this.controller,
    required this.event,
    required this.alarm,
  });

  final AlarmController controller;
  final NativeAlarmEvent event;
  final AlarmItem? alarm;

  @override
  State<RingingPage> createState() => _RingingPageState();
}

class _RingingPageState extends State<RingingPage>
    with SingleTickerProviderStateMixin {
  late DateTime _clockNow;
  Timer? _timer;
  late AnimationController _pulseCtrl;
  double _slideProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _clockNow = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _clockNow = DateTime.now());
      }
    });
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulseCtrl.dispose();
    super.dispose();
  }

  bool get _canSnooze {
    final alarm = widget.alarm;
    if (alarm == null || !alarm.snooze.enabled) return false;
    if (alarm.snooze.maxCount == 0) return true;
    return widget.event.snoozeNumber < alarm.snooze.maxCount;
  }

  Future<void> _handleSnooze() async {
    final minutes = widget.alarm?.snooze.intervalMinutes ??
        widget.controller.settings.defaultSnoozeMinutes;
    final nextAt = await widget.controller.snoozeActiveAlarm();
    if (nextAt != null) {
      appScaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            '已设置稍后提醒（$minutes 分钟后，${AppStrings.formatHourMinute(nextAt.hour, nextAt.minute, use24h: true)} 再次响铃）',
          ),
        ),
      );
    }
  }

  Future<void> _handleDismiss() async {
    await widget.controller.dismissActiveAlarm();
  }

  @override
  Widget build(BuildContext context) {
    final alarm = widget.alarm;
    final use24h = widget.controller.settings.use24HourFormat ??
        MediaQuery.of(context).alwaysUse24HourFormat;
    final title =
        (alarm == null || alarm.title.trim().isEmpty) ? '循时闹钟' : alarm.title;
    final notes = alarm?.notes.trim() ?? '';
    final snoozeMinutes = alarm?.snooze.intervalMinutes ??
        widget.controller.settings.defaultSnoozeMinutes;

    const amber = Color(0xFFFF9F0A);

    return Scaffold(
      backgroundColor: const Color(0xFF040508),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 呼吸感暖橙氛围极光背景
          AnimatedBuilder(
            animation: _pulseCtrl,
            builder: (context, _) {
              final v = _pulseCtrl.value;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned(
                    top: -90 + 24 * v,
                    left: -60,
                    right: -60,
                    child: Container(
                      height: 440,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            amber.withValues(alpha: 0.24 + 0.14 * v),
                            const Color(0xFFFF6B00).withValues(alpha: 0.08),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.52, 1.0],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -140,
                    left: -80,
                    child: Container(
                      width: 340,
                      height: 340,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFF2C5BFF)
                                .withValues(alpha: 0.18 + 0.06 * (1 - v)),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
              child: Column(
                children: [
                  const Spacer(flex: 2),
                  if (widget.event.isSnooze)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: amber.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: amber.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            '稍后提醒 · 第 ${widget.event.snoozeNumber} 次',
                            style: const TextStyle(
                              color: amber,
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),
                  Text(
                    AppStrings.formatHourMinute(
                      _clockNow.hour,
                      _clockNow.minute,
                      use24h: use24h,
                    ),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 80,
                      fontWeight: FontWeight.w200,
                      letterSpacing: -2.4,
                      height: 1.0,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    AppStrings.formatFullDateTime(_clockNow, use24h: use24h),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.68),
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                  if (alarm != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      AppStrings.describeRule(alarm),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.58),
                        fontSize: 14,
                      ),
                    ),
                  ],
                  if (notes.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(22),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Text(
                            notes,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15.5,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const Spacer(flex: 3),

                  // 液态玻璃大尺寸「稍后提醒」按钮
                  if (_canSnooze) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 64,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(32),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(32),
                              onTap: _handleSnooze,
                              child: Ink(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(32),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      Color(0xFFFFB340),
                                      Color(0xFFFF9500),
                                    ],
                                  ),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.45),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: amber.withValues(alpha: 0.40),
                                      blurRadius: 24,
                                      offset: const Offset(0, 8),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Text(
                                    '稍后提醒（$snoozeMinutes 分钟）',
                                    style: const TextStyle(
                                      color: Colors.black,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                  ],

                  // 液态玻璃防误触滑动关闭条
                  _SlideToDismissBar(
                    progress: _slideProgress,
                    onChanged: (v) => setState(() => _slideProgress = v),
                    onCompleted: _handleDismiss,
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: _handleDismiss,
                    child: Text(
                      '点击关闭闹钟',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.62),
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SlideToDismissBar extends StatefulWidget {
  const _SlideToDismissBar({
    required this.progress,
    required this.onChanged,
    required this.onCompleted,
  });

  final double progress;
  final ValueChanged<double> onChanged;
  final VoidCallback onCompleted;

  @override
  State<_SlideToDismissBar> createState() => _SlideToDismissBarState();
}

class _SlideToDismissBarState extends State<_SlideToDismissBar> {
  static const double _knobSize = 56.0;
  static const double _padding = 4.0;
  static const double _releaseThreshold = 0.72;

  bool _dragging = false;
  bool _completed = false;
  double _dragAnchorOffset = _knobSize / 2;

  void _completeOnce() {
    if (_completed) return;
    _completed = true;
    _dragging = false;
    widget.onChanged(1.0);
    widget.onCompleted();
  }

  @override
  Widget build(BuildContext context) {
    const amber = Color(0xFFFF9F0A);
    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final maxTravel =
            (totalWidth - _knobSize - _padding * 2).clamp(1.0, 600.0);
        final knobLeft = widget.progress * maxTravel;
        final readyToRelease = widget.progress >= _releaseThreshold;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (details) {
            if (_completed) return;
            final touchX = details.localPosition.dx - _padding;
            final knobCenter = knobLeft + _knobSize / 2;
            final nearKnob = (touchX - knobCenter).abs() <= _knobSize * 1.1;
            if (!nearKnob && touchX > totalWidth * 0.45) {
              _dragging = false;
              return;
            }
            setState(() {
              _dragging = true;
              _dragAnchorOffset = touchX - knobLeft;
            });
          },
          onHorizontalDragUpdate: (details) {
            if (!_dragging || _completed) return;
            final touchX = details.localPosition.dx - _padding;
            final next =
                ((touchX - _dragAnchorOffset) / maxTravel).clamp(0.0, 1.0);
            widget.onChanged(next);
          },
          onHorizontalDragEnd: (details) {
            if (!_dragging || _completed) return;
            final velocity = details.primaryVelocity ?? 0.0;
            if (widget.progress >= _releaseThreshold ||
                (widget.progress >= 0.45 && velocity > 450)) {
              _completeOnce();
            } else {
              setState(() => _dragging = false);
              widget.onChanged(0.0);
            }
          },
          onHorizontalDragCancel: () {
            if (!_dragging || _completed) return;
            setState(() => _dragging = false);
            widget.onChanged(0.0);
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(32),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Container(
                height: 64,
                padding: const EdgeInsets.all(_padding),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.24),
                    width: 1,
                  ),
                ),
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    AnimatedContainer(
                      duration: _dragging
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: _knobSize + knobLeft,
                      height: _knobSize,
                      decoration: BoxDecoration(
                        color: (readyToRelease ? amber : Colors.white)
                            .withValues(alpha: readyToRelease ? 0.36 : 0.18),
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    Center(
                      child: Text(
                        readyToRelease ? '松手关闭闹钟' : '向右滑动关闭闹钟  >>>',
                        style: TextStyle(
                          color: Colors.white.withValues(
                            alpha: readyToRelease
                                ? 0.96
                                : (0.78 - widget.progress * 0.45)
                                    .clamp(0.25, 0.78),
                          ),
                          fontSize: 15,
                          fontWeight:
                              readyToRelease ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    ),
                    AnimatedPositioned(
                      duration: _dragging
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      left: knobLeft,
                      child: Container(
                        width: _knobSize,
                        height: _knobSize,
                        decoration: BoxDecoration(
                          color: readyToRelease ? amber : Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.alarm_off_rounded,
                          color: Color(0xFF0A0C10),
                          size: 25,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
