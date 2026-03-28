import 'dart:async';
import 'package:flutter/material.dart';
import 'screens/adhan_screen.dart';
import 'screens/home_shell.dart';
import 'services/adhan_player_service.dart';
import 'services/adhan_intent_service.dart';
import 'services/background_tasks.dart';
import 'services/device_state_service.dart';
import 'services/hadith_service.dart';
import 'services/logging_service.dart';
import 'services/notification_service.dart';
import 'services/prayer_service.dart';
import 'services/quran_player_service.dart';
import 'services/widget_service.dart';
import 'theme/app_theme.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
AdhanLaunchPayload? _pendingAdhanLaunch;
void Function(AdhanLaunchPayload payload)? _launchAdhanHandler;
const bool _enableFullscreenAdhan = false;

class AdhanLaunchPayload {
  const AdhanLaunchPayload({
    required this.prayerName,
    required this.prayerTime,
    required this.location,
    required this.displayName,
    this.prayerDate,
  });

  final String prayerName;
  final String prayerTime;
  final String location;
  final String displayName;
  final DateTime? prayerDate;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LoggingService.instance.initialize();
  LoggingService.instance.installErrorHandlers();
  runZonedGuarded(
    () {
      runApp(const TaqwaPathApp());
    },
    (error, stack) {
      LoggingService.instance.critical(
        'Unhandled zone error',
        error: error,
        stackTrace: stack,
      );
    },
  );
}

class AppLaunchResult {
  const AppLaunchResult({
    this.launchPayload,
    this.prayerData,
    this.hadith,
  });

  final String? launchPayload;
  final PrayerData? prayerData;
  final HadithItem? hadith;
}

Future<AppLaunchResult> _initializeApp() async {
  String? launchPayload;
  PrayerData? prayerData;
  HadithItem? hadith;
  try {
    LoggingService.instance.info('App initialization started');
    await NotificationService.initialize(
      onNotificationTap: (payload) {
        unawaited(_handleNotificationTap(payload));
      },
    );
    launchPayload = await NotificationService.getLaunchPayload();
    launchPayload ??= await AdhanIntentService.consumeLaunchPayload();
    await BackgroundTasks.initialize();
    await AdhanPlayerService.instance.initialize();
    await QuranPlayerService.instance.initialize();

    // Sync prayer notifications on startup (all enabled by default)
    final prayerFuture = _syncPrayerNotificationsOnStartup();
    final hadithFuture = HadithService().loadDailyHadith();
    prayerData = await prayerFuture;
    hadith = await hadithFuture;
  } catch (error) {
    LoggingService.instance.error(
      'App initialization failed',
      error: error,
    );
  }
  LoggingService.instance.info(
    'App initialization complete',
    data: {
      'hasLaunchPayload': launchPayload != null && launchPayload.isNotEmpty,
      'hasPrayerData': prayerData != null,
      'hasHadith': hadith != null,
    },
  );
  return AppLaunchResult(
    launchPayload: launchPayload,
    prayerData: prayerData,
    hadith: hadith,
  );
}

Future<PrayerData?> _syncPrayerNotificationsOnStartup() async {
  final service = PrayerService();
  final settings = await service.loadSettings();
  try {
    final data = await service.fetchPrayerTimes(settings: settings);
    await NotificationService.syncPrayerNotifications(data);
    await WidgetService.updatePrayerWidget(data);
    return data;
  } catch (e) {
    LoggingService.instance.error(
      'Failed to sync notifications on startup',
      error: e,
    );
    try {
      final cached = await service.loadCachedPrayerTimes(settings: settings);
      if (cached == null) return null;
      await NotificationService.syncPrayerNotifications(cached);
      await WidgetService.updatePrayerWidget(cached);
      return cached;
    } catch (cacheError) {
      LoggingService.instance.error(
        'Failed to sync notifications from cache',
        error: cacheError,
      );
    }
  }
  return null;
}

Future<void> _handleNotificationTap(
  String? payload, {
  bool fromLaunch = false,
}) async {
  if (payload == null) return;
  LoggingService.instance.info(
    'Notification tap received',
    data: {'payload': payload, 'fromLaunch': fromLaunch},
  );

  final adhanPayload = _parseAdhanPayload(payload);
  if (adhanPayload == null) return;
  if (!_enableFullscreenAdhan) {
    LoggingService.instance.info(
      'Fullscreen adhan disabled; ignoring adhan payload',
      data: {
        'prayerName': adhanPayload.prayerName,
        'prayerTime': adhanPayload.prayerTime,
      },
    );
    return;
  }

  try {
    await AdhanPlayerService.instance.stop();
  } catch (_) {}

  if (fromLaunch) {
    final wasLocked = await DeviceStateService.consumeLaunchWasLocked();
    LoggingService.instance.info(
      'Notification launch detected',
      data: {
        'payload': payload,
        'wasLocked': wasLocked,
      },
    );
  }

  final navigator = navigatorKey.currentState;
  if (fromLaunch || navigator == null) {
    if (_launchAdhanHandler != null) {
      _launchAdhanHandler!(adhanPayload);
      return;
    }
    _pendingAdhanLaunch = adhanPayload;
    LoggingService.instance.info(
      'Queued adhan payload (navigator not ready)',
      data: {
        'prayerName': adhanPayload.prayerName,
        'prayerTime': adhanPayload.prayerTime,
      },
    );
    return;
  }

  navigator.push(
    MaterialPageRoute(
      builder: (context) => AdhanScreen(
        prayerName: adhanPayload.prayerName,
        prayerTime: adhanPayload.prayerTime,
        location: adhanPayload.location,
        displayName: adhanPayload.displayName,
        autoPlay: false,
      ),
    ),
  );
}

AdhanLaunchPayload? _parseAdhanPayload(String? payload) {
  if (payload == null || payload.isEmpty) return null;
  final parts = payload.split('|');
  if (parts.length < 3) return null;
  if (parts[0] != 'adhan') return null;
  final prayerName = parts[1];
  if (prayerName.isEmpty) return null;
  final prayerTime = parts[2];
  final location = parts.length > 3 ? parts[3] : '';
  final prayerDate = parts.length > 4 ? DateTime.tryParse(parts[4]) : null;
  final displayName = PrayerService.displayPrayerName(
    prayerName,
    date: prayerDate ?? DateTime.now(),
  );
  return AdhanLaunchPayload(
    prayerName: prayerName,
    prayerTime: prayerTime,
    location: location,
    displayName: displayName,
    prayerDate: prayerDate,
  );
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
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        return MediaQuery(
          data: mediaQuery.copyWith(
            textScaler: const TextScaler.linear(1.0),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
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
  PrayerData? _initialPrayerData;
  HadithItem? _initialHadith;
  AdhanLaunchPayload? _pendingAdhan;
  bool _showAdhan = false;
  StreamSubscription<String>? _adhanIntentSubscription;

  @override
  void initState() {
    super.initState();
    _launchAdhanHandler = _handleAdhanLaunch;
    final queued = _pendingAdhanLaunch;
    if (queued != null) {
      _pendingAdhanLaunch = null;
      _handleAdhanLaunch(queued);
    }
    _initApp();
    _adhanIntentSubscription =
        AdhanIntentService.payloadStream().listen((payload) {
      unawaited(_handleNotificationTap(payload));
    });
  }

  @override
  void dispose() {
    if (_launchAdhanHandler == _handleAdhanLaunch) {
      _launchAdhanHandler = null;
    }
    _adhanIntentSubscription?.cancel();
    super.dispose();
  }

  Future<void> _initApp() async {
    final result = await _initializeApp();
    if (!mounted) return;
    setState(() {
      _ready = true;
      _initialPrayerData = result.prayerData;
      _initialHadith = result.hadith;
    });
    final payload = result.launchPayload;
    if (payload != null && payload.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_handleNotificationTap(payload, fromLaunch: true));
      });
    }
  }

  void _handleAdhanLaunch(AdhanLaunchPayload payload) {
    if (!_enableFullscreenAdhan) {
      LoggingService.instance.info(
        'Fullscreen adhan disabled; launch payload ignored',
        data: {
          'prayerName': payload.prayerName,
          'prayerTime': payload.prayerTime,
        },
      );
      return;
    }
    if (!mounted) {
      _pendingAdhan = payload;
      _showAdhan = true;
      return;
    }
    setState(() {
      _pendingAdhan = payload;
      _showAdhan = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pendingAdhan;
    if (_enableFullscreenAdhan && _showAdhan && pending != null) {
      return AdhanScreen(
        prayerName: pending.prayerName,
        prayerTime: pending.prayerTime,
        location: pending.location,
        displayName: pending.displayName,
        autoPlay: false,
        onDismiss: () {
          setState(() {
            _showAdhan = false;
          });
        },
      );
    }
    if (_ready) {
      return HomeShell(
        initialPrayerData: _initialPrayerData,
        initialHadith: _initialHadith,
      );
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
