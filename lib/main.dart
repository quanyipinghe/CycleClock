/// 循时（CycleClock）应用入口。
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/app_strings.dart';
import 'pages/home_page.dart';
import 'pages/ringing_page.dart';
import 'platform/native_alarm_bridge.dart';
import 'state/alarm_controller.dart';
import 'theme/app_theme.dart';

/// 全局 SnackBar 管理器，确保全屏响铃页关闭切回首页后依然可见操作反馈。
final GlobalKey<ScaffoldMessengerState> appScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AlarmController(bridge: NativeAlarmBridge());
  runApp(CycleClockApp(controller: controller));
}

class CycleClockApp extends StatefulWidget {
  const CycleClockApp({super.key, required this.controller});

  final AlarmController controller;

  @override
  State<CycleClockApp> createState() => _CycleClockAppState();
}

class _CycleClockAppState extends State<CycleClockApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!widget.controller.initialized) {
      widget.controller.initialize();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App 回到前台或切后台时同步调度队列，顺便适配时区与系统时间变更
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.paused) {
      if (widget.controller.initialized) {
        widget.controller.refreshAndResync();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final ringingEvent = widget.controller.activeRingingEvent;
        return MaterialApp(
          title: AppStrings.appName,
          scaffoldMessengerKey: appScaffoldMessengerKey,
          debugShowCheckedModeBanner: false,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: widget.controller.settings.themeMode,
          home: !widget.controller.initialized
              ? const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                )
              : ringingEvent != null
                  ? RingingPage(
                      controller: widget.controller,
                      event: ringingEvent,
                      alarm: widget.controller.activeRingingAlarm,
                    )
                  : HomePage(controller: widget.controller),
        );
      },
    );
  }
}
