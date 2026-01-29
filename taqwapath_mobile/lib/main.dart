import 'dart:async';

import 'package:flutter/material.dart';
import 'screens/adhan_screen.dart';
import 'screens/home_shell.dart';
import 'services/adhan_player_service.dart';
import 'services/background_tasks.dart';
import 'services/notification_service.dart';
import 'services/prayer_service.dart';
import 'services/quran_player_service.dart';
import 'services/widget_service.dart';
import 'theme/app_theme.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TaqwaPathApp());
}

Future<String?> _initializeApp() async {
  String? launchPayload;
  try {
    await NotificationService.initialize(
      onNotificationTap: _handleNotificationTap,
    );
    launchPayload = await NotificationService.getLaunchPayload();
    await BackgroundTasks.initialize();
    await AdhanPlayerService.instance.initialize();
    await QuranPlayerService.instance.initialize();

    // Sync prayer notifications on startup (all enabled by default)
    await _syncPrayerNotificationsOnStartup();
  } catch (error) {
    debugPrint('App initialization failed: $error');
  }
  return launchPayload;
}

Future<void> _syncPrayerNotificationsOnStartup() async {
  final service = PrayerService();
  final settings = await service.loadSettings();
  try {
    final data = await service.fetchPrayerTimes(settings: settings);
    await NotificationService.syncPrayerNotifications(data);
    await WidgetService.updatePrayerWidget(data);
  } catch (e) {
    debugPrint('Failed to sync notifications on startup: $e');
    try {
      final cached = await service.loadCachedPrayerTimes(settings: settings);
      if (cached == null) return;
      await NotificationService.syncPrayerNotifications(cached);
      await WidgetService.updatePrayerWidget(cached);
    } catch (cacheError) {
      debugPrint('Failed to sync notifications from cache: $cacheError');
    }
  }
}

void _handleNotificationTap(String? payload) {
  if (payload == null) return;

  final parts = payload.split('|');
  if (parts.length < 3) return;

  final type = parts[0];
  if (type == 'adhan') {
    final prayerName = parts[1];
    final prayerTime = parts[2];
    final location = parts.length > 3 ? parts[3] : '';

    navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (context) => AdhanScreen(
          prayerName: prayerName,
          prayerTime: prayerTime,
          location: location,
          autoPlay: true,
        ),
      ),
    );
  }
}

class TaqwaPathApp extends StatelessWidget {
  const TaqwaPathApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TaqwaPath',
      theme: AppTheme.light(),
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      home: const AppBootstrap(),
    );
  }
}

class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key});

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _initApp();
  }

  Future<void> _initApp() async {
    final payload = await _initializeApp();
    if (!mounted) return;
    setState(() {
      _ready = true;
    });
    if (payload != null && payload.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleNotificationTap(payload);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) {
      return const HomeShell();
    }
    return const AdhanScreen(
      prayerName: '',
      prayerTime: '',
      location: '',
      autoPlay: false,
      showDismiss: false,
      showDetails: false,
      titleOverride: 'TaqwaPath',
    );
  }
}
