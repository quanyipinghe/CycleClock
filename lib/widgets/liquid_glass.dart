/// 循时（CycleClock）iOS 26 Liquid Glass 基础视觉组件库（零第三方依赖）。
library;

import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// 柔和氛围光晕画布，为前景液态玻璃提供真实折射层次感。
class LiquidGlassBackground extends StatelessWidget {
  const LiquidGlassBackground({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: tokens.canvasBase),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 顶部右侧暖琥珀柔光
          Positioned(
            top: -110,
            right: -80,
            child: IgnorePointer(
              child: Container(
                width: 340,
                height: 340,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      tokens.glowPrimary,
                      tokens.glowPrimary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // 底部左侧冰蓝 / 午夜靛柔光
          Positioned(
            bottom: -140,
            left: -100,
            child: IgnorePointer(
              child: Container(
                width: 380,
                height: 380,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      tokens.glowSecondary,
                      tokens.glowSecondary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// iOS 26 核心液态玻璃容器：毛玻璃模糊 + 顶部折射高光渐变描边 + 柔和阴影。
class LiquidGlassSurface extends StatelessWidget {
  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 26,
    this.padding,
    this.color,
    this.blurSigma,
    this.borderColor,
    this.elevated = false,
    this.highlightTint,
    this.showShadow = true,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final double? blurSigma;
  final Color? borderColor;
  final bool elevated;
  final Color? highlightTint;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);
    final surfaceColor =
        color ?? (elevated ? tokens.surfaceElevated : tokens.surface);
    final sigma = blurSigma ?? tokens.blurSigma;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: tokens.shadowColor,
                  blurRadius: elevated ? 26 : 18,
                  offset: Offset(0, elevated ? 10 : 6),
                  spreadRadius: -4,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: CustomPaint(
            foregroundPainter: _LiquidGlassBorderPainter(
              borderRadius: borderRadius,
              topColor: borderColor ?? tokens.borderTop,
              bottomColor: borderColor?.withValues(alpha: 0.25) ??
                  tokens.borderBottom,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                color: surfaceColor,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      highlightTint ??
                          Colors.white.withValues(alpha: isDark ? 0.08 : 0.45),
                      Colors.white.withValues(alpha: 0.0),
                      Colors.black.withValues(alpha: isDark ? 0.08 : 0.015),
                    ],
                    stops: const [0.0, 0.48, 1.0],
                  ),
                ),
                child: padding != null
                    ? Padding(padding: padding!, child: child)
                    : child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidGlassBorderPainter extends CustomPainter {
  const _LiquidGlassBorderPainter({
    required this.borderRadius,
    required this.topColor,
    required this.bottomColor,
  });

  final double borderRadius;
  final Color topColor;
  final Color bottomColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.5),
      Radius.circular((borderRadius - 0.5).clamp(0.0, 999.0)),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, bottomColor],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassBorderPainter oldDelegate) {
    return oldDelegate.borderRadius != borderRadius ||
        oldDelegate.topColor != topColor ||
        oldDelegate.bottomColor != bottomColor;
  }
}

/// 液态玻璃可点击胶囊按钮（支持纯图标、图标+文字、暖橙高亮态）。
class LiquidGlassCapsuleButton extends StatelessWidget {
  const LiquidGlassCapsuleButton({
    super.key,
    required this.onTap,
    this.icon,
    this.label,
    this.tooltip,
    this.highlighted = false,
    this.accentFilled = false,
    this.padding,
    this.iconSize = 20,
  });

  final VoidCallback? onTap;
  final IconData? icon;
  final String? label;
  final String? tooltip;
  final bool highlighted;
  final bool accentFilled;
  final EdgeInsetsGeometry? padding;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fgColor = accentFilled
        ? (isDark ? Colors.black : Colors.white)
        : (highlighted ? tokens.accent : tokens.textPrimary);

    final bgColor = accentFilled
        ? tokens.accent
        : (highlighted
            ? tokens.accent.withValues(alpha: isDark ? 0.24 : 0.16)
            : null);

    final borderColor = accentFilled
        ? Colors.white.withValues(alpha: 0.48)
        : (highlighted ? tokens.accent.withValues(alpha: 0.55) : null);

    final content = LiquidGlassSurface(
      borderRadius: 999,
      elevated: true,
      color: bgColor,
      borderColor: borderColor,
      highlightTint: accentFilled
          ? Colors.white.withValues(alpha: 0.26)
          : null,
      padding: padding ??
          EdgeInsets.symmetric(
            horizontal: label == null ? 11 : 16,
            vertical: label == null ? 11 : 10,
          ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) Icon(icon, size: iconSize, color: fgColor),
          if (icon != null && label != null) const SizedBox(width: 6),
          if (label != null)
            Text(
              label!,
              style: TextStyle(
                color: fgColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
              ),
            ),
        ],
      ),
    );

    final button = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: content,
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// iOS 26 风格滑动玻璃分段控制器。
class LiquidGlassSegmentedControl<T> extends StatelessWidget {
  const LiquidGlassSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.height = 42,
  });

  final List<({T value, String label, IconData? icon})> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedIndex = segments
        .indexWhere((s) => s.value == selected)
        .clamp(0, segments.length - 1);

    return LiquidGlassSurface(
      borderRadius: 999,
      color: isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.055),
      showShadow: false,
      padding: const EdgeInsets.all(3),
      child: SizedBox(
        height: height - 6,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = constraints.maxWidth / segments.length;
            return Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  left: selectedIndex * itemWidth,
                  top: 0,
                  bottom: 0,
                  width: itemWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.18)
                          : Colors.white.withValues(alpha: 0.94),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.22)
                            : Colors.white,
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.35 : 0.08,
                          ),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: segments.map((seg) {
                    final isSelected = seg.value == selected;
                    return Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onChanged(seg.value),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (seg.icon != null) ...[
                                Icon(
                                  seg.icon,
                                  size: 16,
                                  color: isSelected
                                      ? tokens.accent
                                      : tokens.textSecondary,
                                ),
                                const SizedBox(width: 5),
                              ],
                              Flexible(
                                child: Text(
                                  seg.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? tokens.textPrimary
                                        : tokens.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// iOS 风格分组玻璃容器（上方小标题 + 内部 0.5px 精细分割线）。
class LiquidGlassSection extends StatelessWidget {
  const LiquidGlassSection({
    super.key,
    this.title,
    required this.children,
    this.padding,
    this.showDividers = true,
  });

  final String? title;
  final List<Widget> children;
  final EdgeInsetsGeometry? padding;
  final bool showDividers;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (showDividers && i < children.length - 1) {
        items.add(
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: 16,
            endIndent: 16,
            color: tokens.hairline,
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Text(
              title!,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: tokens.textSecondary,
                letterSpacing: 0.2,
              ),
            ),
          ),
        LiquidGlassSurface(
          borderRadius: 24,
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: items,
          ),
        ),
      ],
    );
  }
}

/// 液态玻璃小胶囊选择标签。
class LiquidGlassChip extends StatelessWidget {
  const LiquidGlassChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: selected
              ? tokens.accent.withValues(alpha: isDark ? 0.28 : 0.16)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.black.withValues(alpha: 0.045)),
          border: Border.all(
            color: selected
                ? tokens.accent.withValues(alpha: 0.7)
                : tokens.hairline,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? tokens.accent : tokens.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// iOS 26 悬浮毛玻璃顶部导航栏。
class LiquidGlassTopBar extends StatelessWidget {
  const LiquidGlassTopBar({
    super.key,
    this.leading,
    this.title,
    this.trailing,
  });

  final Widget? leading;
  final String? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: SizedBox(
          height: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (leading != null)
                Align(alignment: Alignment.centerLeft, child: leading!),
              if (title != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 76),
                  child: Text(
                    title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
              if (trailing != null)
                Align(alignment: Alignment.centerRight, child: trailing!),
            ],
          ),
        ),
      ),
    );
  }
}

/// 弹出 iOS 26 毛玻璃底部弹窗。
Future<T?> showLiquidGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.36),
    builder: (ctx) {
      final tokens = LiquidGlassTokens.of(ctx);
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: tokens.blurSigma + 6,
              sigmaY: tokens.blurSigma + 6,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: tokens.surfaceElevated,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(32)),
                border: Border(
                  top: BorderSide(color: tokens.borderTop, width: 1.0),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 38,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: tokens.textTertiary.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Flexible(child: builder(ctx)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// 内嵌式 iOS 滚轮时间选择器（支持 24 小时制与 12 小时制）。
class LiquidGlassTimeWheel extends StatefulWidget {
  const LiquidGlassTimeWheel({
    super.key,
    required this.hour,
    required this.minute,
    required this.use24h,
    required this.onChanged,
    this.height = 196,
  });

  final int hour;
  final int minute;
  final bool use24h;
  final void Function(int hour, int minute) onChanged;
  final double height;

  @override
  State<LiquidGlassTimeWheel> createState() => _LiquidGlassTimeWheelState();
}

class _LiquidGlassTimeWheelState extends State<LiquidGlassTimeWheel> {
  late FixedExtentScrollController _periodCtrl;
  late FixedExtentScrollController _hourCtrl;
  late FixedExtentScrollController _minuteCtrl;

  late bool _isPm;
  late int _hour24;
  late int _minute;

  @override
  void initState() {
    super.initState();
    _hour24 = widget.hour.clamp(0, 23);
    _minute = widget.minute.clamp(0, 59);
    _isPm = _hour24 >= 12;
    _periodCtrl = FixedExtentScrollController(initialItem: _isPm ? 1 : 0);
    _hourCtrl = FixedExtentScrollController(
      initialItem: widget.use24h ? _hour24 : ((_hour24 % 12 == 0 ? 12 : _hour24 % 12) - 1),
    );
    _minuteCtrl = FixedExtentScrollController(initialItem: _minute);
  }

  @override
  void didUpdateWidget(covariant LiquidGlassTimeWheel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.use24h != widget.use24h) {
      _hourCtrl.dispose();
      _hourCtrl = FixedExtentScrollController(
        initialItem: widget.use24h
            ? _hour24
            : ((_hour24 % 12 == 0 ? 12 : _hour24 % 12) - 1),
      );
    }
  }

  @override
  void dispose() {
    _periodCtrl.dispose();
    _hourCtrl.dispose();
    _minuteCtrl.dispose();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(_hour24, _minute);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = LiquidGlassTokens.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textStyle = TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w500,
      color: tokens.textPrimary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final selectionOverlay = Container(
      margin: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: tokens.accent.withValues(alpha: isDark ? 0.16 : 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: tokens.accent.withValues(alpha: 0.35),
          width: 0.9,
        ),
      ),
    );

    return SizedBox(
      height: widget.height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          IgnorePointer(
            child: SizedBox(
              height: 44,
              width: double.infinity,
              child: selectionOverlay,
            ),
          ),
          Row(
            children: [
              if (!widget.use24h)
                Expanded(
                  flex: 2,
                  child: CupertinoPicker(
                    scrollController: _periodCtrl,
                    itemExtent: 44,
                    selectionOverlay: const SizedBox.shrink(),
                    onSelectedItemChanged: (idx) {
                      _isPm = idx == 1;
                      final h12 = _hour24 % 12;
                      _hour24 = _isPm ? h12 + 12 : h12;
                      _emit();
                    },
                    children: [
                      Center(
                        child: Text(
                          '上午',
                          style: textStyle.copyWith(fontSize: 20),
                        ),
                      ),
                      Center(
                        child: Text(
                          '下午',
                          style: textStyle.copyWith(fontSize: 20),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                flex: 3,
                child: CupertinoPicker(
                  scrollController: _hourCtrl,
                  itemExtent: 44,
                  looping: true,
                  selectionOverlay: const SizedBox.shrink(),
                  onSelectedItemChanged: (idx) {
                    if (widget.use24h) {
                      _hour24 = idx % 24;
                    } else {
                      final h12 = (idx % 12) + 1;
                      final base = h12 == 12 ? 0 : h12;
                      _hour24 = _isPm ? base + 12 : base;
                    }
                    _emit();
                  },
                  children: List.generate(widget.use24h ? 24 : 12, (idx) {
                    final value = widget.use24h ? idx : idx + 1;
                    return Center(
                      child: Text(
                        value.toString().padLeft(2, '0'),
                        style: textStyle,
                      ),
                    );
                  }),
                ),
              ),
              Text(
                ':',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  color: tokens.accent,
                ),
              ),
              Expanded(
                flex: 3,
                child: CupertinoPicker(
                  scrollController: _minuteCtrl,
                  itemExtent: 44,
                  looping: true,
                  selectionOverlay: const SizedBox.shrink(),
                  onSelectedItemChanged: (idx) {
                    _minute = idx % 60;
                    _emit();
                  },
                  children: List.generate(60, (idx) {
                    return Center(
                      child: Text(
                        idx.toString().padLeft(2, '0'),
                        style: textStyle,
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 毛玻璃底部日期滚轮选择器。
Future<DateTime?> showLiquidGlassDateSheet({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime minimumDate,
  required DateTime maximumDate,
  required String title,
}) async {
  var tempDate = initialDate;
  if (tempDate.isBefore(minimumDate)) tempDate = minimumDate;
  if (tempDate.isAfter(maximumDate)) tempDate = maximumDate;

  return showLiquidGlassSheet<DateTime>(
    context: context,
    builder: (ctx) {
      final tokens = LiquidGlassTokens.of(ctx);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(
                    '取消',
                    style: TextStyle(color: tokens.textSecondary, fontSize: 16),
                  ),
                ),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(tempDate),
                  child: Text(
                    '确定',
                    style: TextStyle(
                      color: tokens.accent,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(
              height: 216,
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                initialDateTime: tempDate,
                minimumDate: minimumDate,
                maximumDate: maximumDate,
                onDateTimeChanged: (d) => tempDate = d,
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// 毛玻璃底部时间滚轮选择器。
Future<TimeOfDay?> showLiquidGlassTimeSheet({
  required BuildContext context,
  required TimeOfDay initialTime,
  required bool use24h,
  required String title,
}) async {
  var h = initialTime.hour;
  var m = initialTime.minute;

  return showLiquidGlassSheet<TimeOfDay>(
    context: context,
    builder: (ctx) {
      final tokens = LiquidGlassTokens.of(ctx);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(
                    '取消',
                    style: TextStyle(color: tokens.textSecondary, fontSize: 16),
                  ),
                ),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.of(ctx).pop(TimeOfDay(hour: h, minute: m)),
                  child: Text(
                    '确定',
                    style: TextStyle(
                      color: tokens.accent,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            LiquidGlassTimeWheel(
              hour: h,
              minute: m,
              use24h: use24h,
              onChanged: (nh, nm) {
                h = nh;
                m = nm;
              },
            ),
          ],
        ),
      );
    },
  );
}
