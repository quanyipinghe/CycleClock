/// 循时（CycleClock）全屏响铃触发页。
/// 对标 iOS 闹钟大尺寸「稍后提醒」按钮与防误触滑动关闭体验。
library;

import 'dart:async';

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

class _RingingPageState extends State<RingingPage> {
  late DateTime _clockNow;
  Timer? _timer;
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
  }

  @override
  void dispose() {
    _timer?.cancel();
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
    final snoozeMinutes =
        alarm?.snooze.intervalMinutes ?? widget.controller.settings.defaultSnoozeMinutes;

    return Scaffold(
      backgroundColor: const Color(0xFF0A0C10),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            children: [
              const Spacer(flex: 2),
              if (widget.event.isSnooze)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF8547).withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '稍后提醒 · 第 ${widget.event.snoozeNumber} 次',
                    style: const TextStyle(
                      color: Color(0xFFFF8547),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              Text(
                AppStrings.formatHourMinute(
                  _clockNow.hour,
                  _clockNow.minute,
                  use24h: use24h,
                ),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 72,
                  fontWeight: FontWeight.w700,
                  height: 1.0,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppStrings.formatFullDateTime(_clockNow, use24h: use24h),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontSize: 15,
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
                ),
              ),
              if (alarm != null) ...[
                const SizedBox(height: 8),
                Text(
                  AppStrings.describeRule(alarm),
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 14,
                  ),
                ),
              ],
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    notes,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              const Spacer(flex: 3),

              // 类似 iOS 的大尺寸「稍后提醒」按钮
              if (_canSnooze) ...[
                SizedBox(
                  width: double.infinity,
                  height: 64,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFF8547),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(32),
                      ),
                    ),
                    onPressed: _handleSnooze,
                    child: Text(
                      '稍后提醒（$snoozeMinutes 分钟）',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // 防误触滑动关闭条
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
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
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
            // 允许从滑块位置或轨道左侧半区起手，方便睡眼朦胧时盲操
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
          child: Container(
            height: 64,
            padding: const EdgeInsets.all(_padding),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(32),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                // 随手指进度伸展的轨道填充条
                AnimatedContainer(
                  duration: _dragging
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  width: _knobSize + knobLeft,
                  height: _knobSize,
                  decoration: BoxDecoration(
                    color: (readyToRelease
                            ? const Color(0xFFFF8547)
                            : Colors.white)
                        .withValues(alpha: readyToRelease ? 0.35 : 0.16),
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                Center(
                  child: Text(
                    readyToRelease ? '松手关闭闹钟' : '向右滑动关闭闹钟  >>>',
                    style: TextStyle(
                      color: Colors.white.withValues(
                        alpha: readyToRelease
                            ? 0.95
                            : (0.75 - widget.progress * 0.45).clamp(0.25, 0.75),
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
                      color: readyToRelease
                          ? const Color(0xFFFF8547)
                          : Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.alarm_off_rounded,
                      color: Color(0xFF0A0C10),
                      size: 26,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
