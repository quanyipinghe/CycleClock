/// 循时（CycleClock）iOS 26 Liquid Glass 视觉主题（浅色与深色全适配）。
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// iOS 26 液态玻璃（Liquid Glass）视觉令牌扩展。
@immutable
class LiquidGlassTokens extends ThemeExtension<LiquidGlassTokens> {
  const LiquidGlassTokens({
    required this.accent,
    required this.accentSoft,
    required this.canvasBase,
    required this.glowPrimary,
    required this.glowSecondary,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceSubtle,
    required this.borderTop,
    required this.borderBottom,
    required this.shadowColor,
    required this.hairline,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.blurSigma,
  });

  /// iOS 经典琥珀暖橙主强调色。
  final Color accent;

  /// 暖橙柔和透光填充色。
  final Color accentSoft;

  /// 页面基底画布色。
  final Color canvasBase;

  /// 氛围主光晕色（暖琥珀）。
  final Color glowPrimary;

  /// 氛围辅光晕色（冰蓝 / 午夜靛）。
  final Color glowSecondary;

  /// 主液态玻璃表面底色。
  final Color surface;

  /// 高层级浮层/胶囊玻璃底色。
  final Color surfaceElevated;

  /// 次级弱化玻璃底色。
  final Color surfaceSubtle;

  /// 顶部折射高光边框色。
  final Color borderTop;

  /// 底部微弱边缘边框色。
  final Color borderBottom;

  /// 环境投影色。
  final Color shadowColor;

  /// 0.5px 精细发丝分割线。
  final Color hairline;

  /// 主文本色。
  final Color textPrimary;

  /// 次要文本色。
  final Color textSecondary;

  /// 弱提示文本色。
  final Color textTertiary;

  /// 毛玻璃模糊半径。
  final double blurSigma;

  static const LiquidGlassTokens light = LiquidGlassTokens(
    accent: Color(0xFFFF9500),
    accentSoft: Color(0x22FF9500),
    canvasBase: Color(0xFFF3F5F9),
    glowPrimary: Color(0x36FFB74D),
    glowSecondary: Color(0x2E7BB9FF),
    surface: Color(0xCCFFFFFF),
    surfaceElevated: Color(0xE6FFFFFF),
    surfaceSubtle: Color(0x99FFFFFF),
    borderTop: Color(0xF5FFFFFF),
    borderBottom: Color(0x140E172A),
    shadowColor: Color(0x120E172A),
    hairline: Color(0x140E172A),
    textPrimary: Color(0xFF111318),
    textSecondary: Color(0xFF5A6070),
    textTertiary: Color(0xFF8C92A3),
    blurSigma: 20.0,
  );

  static const LiquidGlassTokens dark = LiquidGlassTokens(
    accent: Color(0xFFFF9F0A),
    accentSoft: Color(0x2EFF9F0A),
    canvasBase: Color(0xFF000000),
    glowPrimary: Color(0x30FF8800),
    glowSecondary: Color(0x302C5BFF),
    surface: Color(0x991C1F2B),
    surfaceElevated: Color(0xB8262A3A),
    surfaceSubtle: Color(0x73141720),
    borderTop: Color(0x38FFFFFF),
    borderBottom: Color(0x0DFFFFFF),
    shadowColor: Color(0x66000000),
    hairline: Color(0x1FFFFFFF),
    textPrimary: Color(0xFFF7F8FA),
    textSecondary: Color(0xFFA0A6B8),
    textTertiary: Color(0xFF6B7184),
    blurSigma: 24.0,
  );

  static LiquidGlassTokens of(BuildContext context) {
    final ext = Theme.of(context).extension<LiquidGlassTokens>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  @override
  LiquidGlassTokens copyWith({
    Color? accent,
    Color? accentSoft,
    Color? canvasBase,
    Color? glowPrimary,
    Color? glowSecondary,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceSubtle,
    Color? borderTop,
    Color? borderBottom,
    Color? shadowColor,
    Color? hairline,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    double? blurSigma,
  }) {
    return LiquidGlassTokens(
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      canvasBase: canvasBase ?? this.canvasBase,
      glowPrimary: glowPrimary ?? this.glowPrimary,
      glowSecondary: glowSecondary ?? this.glowSecondary,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      borderTop: borderTop ?? this.borderTop,
      borderBottom: borderBottom ?? this.borderBottom,
      shadowColor: shadowColor ?? this.shadowColor,
      hairline: hairline ?? this.hairline,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      blurSigma: blurSigma ?? this.blurSigma,
    );
  }

  @override
  LiquidGlassTokens lerp(ThemeExtension<LiquidGlassTokens>? other, double t) {
    if (other is! LiquidGlassTokens) return this;
    return LiquidGlassTokens(
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t) ?? accentSoft,
      canvasBase: Color.lerp(canvasBase, other.canvasBase, t) ?? canvasBase,
      glowPrimary: Color.lerp(glowPrimary, other.glowPrimary, t) ?? glowPrimary,
      glowSecondary:
          Color.lerp(glowSecondary, other.glowSecondary, t) ?? glowSecondary,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceElevated:
          Color.lerp(surfaceElevated, other.surfaceElevated, t) ??
              surfaceElevated,
      surfaceSubtle:
          Color.lerp(surfaceSubtle, other.surfaceSubtle, t) ?? surfaceSubtle,
      borderTop: Color.lerp(borderTop, other.borderTop, t) ?? borderTop,
      borderBottom:
          Color.lerp(borderBottom, other.borderBottom, t) ?? borderBottom,
      shadowColor: Color.lerp(shadowColor, other.shadowColor, t) ?? shadowColor,
      hairline: Color.lerp(hairline, other.hairline, t) ?? hairline,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textTertiary:
          Color.lerp(textTertiary, other.textTertiary, t) ?? textTertiary,
      blurSigma: blurSigma + (other.blurSigma - blurSigma) * t,
    );
  }
}

class AppTheme {
  const AppTheme._();

  static const Color lightAccent = Color(0xFFFF9500);
  static const Color darkAccent = Color(0xFFFF9F0A);

  static ThemeData light() {
    const tokens = LiquidGlassTokens.light;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: lightAccent,
      brightness: Brightness.light,
      primary: lightAccent,
      onPrimary: Colors.white,
      surface: tokens.canvasBase,
      onSurface: tokens.textPrimary,
      onSurfaceVariant: tokens.textSecondary,
      error: const Color(0xFFFF3B30),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvasBase,
      extensions: const [tokens],
      cupertinoOverrideTheme: const CupertinoThemeData(
        brightness: Brightness.light,
        primaryColor: lightAccent,
        scaffoldBackgroundColor: Color(0xFFF2F4F8),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: Color(0xFF111318),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
      ),
      dividerTheme: DividerThemeData(
        color: tokens.hairline,
        thickness: 0.5,
        space: 1,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Color(0xE61C1F2B),
        contentTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.black.withValues(alpha: 0.035),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: lightAccent, width: 1.4),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: lightAccent,
        selectionColor: lightAccent.withValues(alpha: 0.22),
        selectionHandleColor: lightAccent,
      ),
    );
  }

  static ThemeData dark() {
    const tokens = LiquidGlassTokens.dark;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: darkAccent,
      brightness: Brightness.dark,
      primary: darkAccent,
      onPrimary: Colors.black,
      surface: const Color(0xFF141720),
      onSurface: tokens.textPrimary,
      onSurfaceVariant: tokens.textSecondary,
      error: const Color(0xFFFF453A),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: tokens.canvasBase,
      extensions: const [tokens],
      cupertinoOverrideTheme: const CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: darkAccent,
        scaffoldBackgroundColor: Color(0xFF000000),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: Color(0xFFF7F8FA),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      dividerTheme: DividerThemeData(
        color: tokens.hairline,
        thickness: 0.5,
        space: 1,
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Color(0xEB262A3A),
        contentTextStyle: TextStyle(
          color: Color(0xFFF7F8FA),
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.06),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: tokens.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: darkAccent, width: 1.4),
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: darkAccent,
        selectionColor: darkAccent.withValues(alpha: 0.25),
        selectionHandleColor: darkAccent,
      ),
    );
  }
}
