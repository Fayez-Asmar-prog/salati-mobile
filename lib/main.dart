import 'dart:async';

import 'package:flutter/material.dart';

import 'screens/home_shell.dart';
import 'services/notification_service.dart';
import 'services/update_service.dart';

export 'models/app_settings.dart';
export 'screens/home_shell.dart';
export 'screens/settings_screen.dart';
export 'services/hijri_helper.dart';
export 'services/prayer_calculator.dart';
export 'services/prayer_log_service.dart';
export 'services/qibla_service.dart';
export 'services/update_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService().initialize();
  unawaited(NotificationService().cleanupUpdateApks());
  runApp(const SalatiApp());

  // طلب الأذونات الأساسية وفحص التحديث تلقائياً بعد ثانيتين من تشغيل التطبيق
  Future.delayed(const Duration(seconds: 2), () {
    requestAppPermissions();
    checkAppUpdate();
  });
}

/// التطبيق الرئيسي "صلاتي"
class SalatiApp extends StatelessWidget {
  const SalatiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'صلاتي',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F4C5C),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const HomeShell(),
    );
  }
}
