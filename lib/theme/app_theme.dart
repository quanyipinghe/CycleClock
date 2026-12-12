/// 循时（CycleClock）极简现代时钟视觉主题（支持浅色与深色模式）。
library;

import 'package:flutter/material.dart';

class AppTheme {
  const AppTheme._();

  static const Color _accentOrange = Color(0xFFFF6B2C);
  static const Color _accentDarkOrange = Color(0xFFFF8547);

  static ThemeData light() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _accentOrange,
      brightness: Brightness.light,
      primary: _accentOrange,
      surface: const Color(0xFFF6F7F9),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFFF3F4F7),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.black.withValues(alpha: 0.05)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Color(0xFFF3F4F7),
        foregroundColor: Color(0xFF12151C),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: _accentOrange,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static ThemeData dark() {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: _accentDarkOrange,
      brightness: Brightness.dark,
      primary: _accentDarkOrange,
      surface: const Color(0xFF14171F),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: const Color(0xFF0B0D12),
      cardTheme: CardThemeData(
        color: const Color(0xFF161A23),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Color(0xFF0B0D12),
        foregroundColor: Color(0xFFF4F6FA),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: _accentDarkOrange,
        foregroundColor: Colors.black,
        elevation: 2,
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
