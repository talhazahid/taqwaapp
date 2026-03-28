import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:taqwapath_mobile/models/media_item.dart';

import 'adhan_player_service.dart';
import 'adhan_alarm_service.dart';
import 'logging_service.dart';
import 'prayer_service.dart';

enum MediaNotificationAction { previous, play, pause, stop, next }

class AdhanSound {
  const AdhanSound({
    required this.key,
    required this.label,
    required this.channelId,
    required this.channelName,
    required this.resource,
  });

  final String key;
  final String label;
  final String channelId;
  final String channelName;
  final String resource;
}

class AdhanAlertPreferences {
  const AdhanAlertPreferences({
    required this.bypassSilent,
    required this.asAlarm,
  });

  final bool bypassSilent;
  final bool asAlarm;
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static bool _clearedLegacyNotifications = false;
  static bool _notificationsPermissionChecked = false;
  static bool _exactAlarmPermissionChecked = false;

  static const String _mediaChannelId = 'taqwa.quran.media.transport';
  static const String _mediaChannelName = 'Quran playback';
  static const String _mediaChannelDescription =
      'Playback controls while Quran audio is playing';
  static const int _mediaNotificationId = 800;
  static const String _adhanAlertChannelId = 'prayer_times_fullscreen';
  static const String _adhanAlertChannelName = 'Salah Alerts';
  static const String _adhanAlertChannelDescription =
      'Fullscreen Salah alerts without notification sound';
  static const int _testAdhanNotificationId = 990;
  static const String _mediaPayloadPrefix = 'player|';
  static const String _mediaActionPrevious = 'player.previous';
  static const String _mediaActionPlay = 'player.play';
  static const String _mediaActionPause = 'player.pause';
  static const String _mediaActionNext = 'player.next';
  static const String _mediaActionStop = 'player.stop';
  static const String _adhanStopActionId = 'adhan.stop';
  static String get adhanStopActionId => _adhanStopActionId;

  static const AndroidBitmap<Object> _prevActionIcon =
      DrawableResourceAndroidBitmap('ic_notif_previous');
  static const AndroidBitmap<Object> _playActionIcon =
      DrawableResourceAndroidBitmap('ic_notif_play');
  static const AndroidBitmap<Object> _pauseActionIcon =
      DrawableResourceAndroidBitmap('ic_notif_pause');
  static const AndroidBitmap<Object> _nextActionIcon =
      DrawableResourceAndroidBitmap('ic_notif_next');
  static const AndroidBitmap<Object> _stopActionIcon =
      DrawableResourceAndroidBitmap('ic_notif_stop');

  static final StreamController<MediaNotificationAction>
      _mediaActionController =
      StreamController<MediaNotificationAction>.broadcast();
  static Stream<MediaNotificationAction> get mediaActionStream =>
      _mediaActionController.stream;
  static final StreamController<String?> _adhanStopController =
      StreamController<String?>.broadcast();
  static Stream<String?> get adhanStopStream => _adhanStopController.stream;
  static void Function(String?)? _onNotificationTap;

  static const String _channelDescription =
      'Prayer time notifications with Adhan audio';
  static const String adhanSoundPrefKey = 'taqwa.adhan.sound';
  static const String defaultAdhanSoundKey = 'adhan_1';
  static const String notificationsEnabledKey = 'taqwa.notifications.enabled';
  static const String adhanBypassSilentPrefKey =
      'taqwa.notifications.adhan.bypass_silent';
  static const String adhanAsAlarmPrefKey =
      'taqwa.notifications.adhan.as_alarm';
  static const String _adhanVibrateOnlyPrefix = 'taqwa.notify.vibrate.';
  static const String _prayerPrefsRecoveredDefaultsKey =
      'taqwa.notify.defaults.recovered.v1';
  static final ValueNotifier<bool> notificationsEnabledNotifier = ValueNotifier(
    true,
  );
  static final AudioPlayer _previewPlayer = AudioPlayer();
  static final StreamController<String?> _previewKeyController =
      StreamController<String?>.broadcast();
  static String? _activePreviewKey;
  static StreamSubscription<PlayerState>? _playerStateSubscription;
  static Stream<bool> get previewPlayingStream => _previewPlayer.playingStream;
  static Stream<String?> get previewKeyStream => _previewKeyController.stream;

  static const List<AdhanSound> _adhanSounds = [
    AdhanSound(
      key: 'adhan_1',
      label: 'Adhan 1',
      channelId: 'prayer_times_adhan_1',
      channelName: 'Salah Times (Adhan 1)',
      resource: 'adhan_1',
    ),
    AdhanSound(
      key: 'adhan_2',
      label: 'Adhan 2',
      channelId: 'prayer_times_adhan_2',
      channelName: 'Salah Times (Adhan 2)',
      resource: 'adhan_2',
    ),
    AdhanSound(
      key: 'adhan_3',
      label: 'Adhan 3',
      channelId: 'prayer_times_adhan_3',
      channelName: 'Salah Times (Adhan 3)',
      resource: 'adhan_3',
    ),
  ];

  static const Map<String, int> _legacyPrayerIds = {
    'Fajr': 201,
    'Sunrise': 202,
    'Dhuhr': 203,
    'Asr': 204,
    'Maghrib': 205,
    'Isha': 206,
  };
  static const Map<String, int> _prayerIndex = {
    'Fajr': 1,
    'Dhuhr': 2,
    'Asr': 3,
    'Maghrib': 4,
    'Isha': 5,
    'Sunrise': 6,
  };
  static const List<String> _prayerKeys = [
    'Fajr',
    'Dhuhr',
    'Asr',
    'Maghrib',
    'Isha',
  ];
  // Keep under Android's per-app alarm limit (commonly 500). We schedule 5 prayers/day and
  // native fallback checks shortly after each main alarm for reliability.
  static const int _scheduleDaysAhead = 45;
  static const String _adhanIdMigrationKey =
      'taqwa.notifications.adhan.alarm_id_scheme.v2';

  static Future<void> initialize({
    bool requestPermissions = true,
    void Function(String?)? onNotificationTap,
  }) async {
    LoggingService.instance.info(
      'NotificationService initialize',
      data: {'requestPermissions': requestPermissions},
    );
    if (onNotificationTap != null) {
      _onNotificationTap = onNotificationTap;
    }
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const settings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: _handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          notificationTapBackground,
    );
    await _configureLocalTimeZone();
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await _createChannels(androidPlugin);
    if (!_clearedLegacyNotifications) {
      _clearedLegacyNotifications = true;
      await _clearLegacyAdhanNotifications();
      await _migrateLegacyNativeAdhanAlarmsIfNeeded();
    }
    if (requestPermissions) {
      await _ensureAndroidPermissions(
        androidPlugin,
        requestNotifications: true,
        requestExactAlarms: true,
      );
    }
    _initialized = true;
    LoggingService.instance.info('NotificationService initialized');
  }

  static Future<void> ensureInitialized({
    bool requestPermissions = false,
  }) async {
    if (_initialized) return;
    await initialize(requestPermissions: requestPermissions);
  }

  static Future<void> schedulePrayerNotification(
    String name,
    DateTime time, {
    String? location,
    bool ensureAndroidPermissions = true,
  }) async {
    await ensureInitialized(requestPermissions: false);
    if (ensureAndroidPermissions) {
      await _ensureAndroidPermissions(
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>(),
        requestNotifications: false,
        requestExactAlarms: true,
      );
    }
    final now = DateTime.now();
    if (!time.isAfter(now)) return;
    final dateOnly = DateTime(time.year, time.month, time.day);
    final id = _occurrenceId(name, dateOnly);
    if (id == null) return;
    final tzTime = tz.TZDateTime.from(time, tz.local);
    final timeStr = DateFormat.jm().format(time);
    final payload =
        'adhan|$name|$timeStr|${location ?? ''}|${time.toIso8601String()}';
    final sound = await _resolveSelectedSound();
    final alertPrefs = await loadAdhanAlertPreferences();
    final vibrateEnabled = await loadPrayerVibrateOnly(name);
    final displayName =
        PrayerService.displayPrayerName(name, date: time);
    LoggingService.instance.info(
      'Scheduling prayer notification',
      data: {
        'name': name,
        'id': id,
        'time': time.toIso8601String(),
        'tzTime': tzTime.toIso8601String(),
        'soundKey': sound.key,
        'vibrateWithSound': vibrateEnabled,
        'permissionsChecked': ensureAndroidPermissions,
      },
    );

    await AdhanAlarmService.schedule(
      id: id,
      scheduledTime: tzTime.toLocal(),
      payload: payload,
      title: 'Salah Reminder',
      body: 'It is time for $displayName',
      soundKey: sound.key,
      vibrateOnly: false,
      vibrateWithSound: vibrateEnabled,
      bypassSilent: alertPrefs.bypassSilent,
      adhanAsAlarm: alertPrefs.asAlarm,
    );
  }

  static Future<void> scheduleTestAdhanNotification({
    Duration delay = const Duration(minutes: 1),
    bool vibrateOnly = false,
    bool vibrateWithSound = false,
  }) async {
    await ensureInitialized(requestPermissions: false);
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await _ensureAndroidPermissions(
      androidPlugin,
      requestNotifications: true,
      requestExactAlarms: true,
    );
    if (defaultTargetPlatform == TargetPlatform.android) {
      bool? notificationsEnabled;
      try {
        notificationsEnabled = await androidPlugin?.areNotificationsEnabled();
      } catch (_) {
        // Ignore - best-effort check.
      }
      if (notificationsEnabled == false) {
        throw Exception(
          'Notifications are disabled for TaqwaPath. Please enable notifications to test Adhan alerts.',
        );
      }

      bool? canExact;
      try {
        canExact = await androidPlugin?.canScheduleExactNotifications();
      } catch (_) {
        // Ignore - best-effort check.
      }
      if (canExact == false) {
        throw Exception(
          'Exact alarms are disabled for TaqwaPath. Please enable the "Alarms & reminders" (Exact alarms) permission to make Adhan alerts reliable.',
        );
      }
    }
    final now = DateTime.now();
    final scheduleTime = now.add(delay);
    final tzTime = tz.TZDateTime.from(scheduleTime, tz.local);
    final timeStr = DateFormat.jm().format(scheduleTime);
    final sound = await _resolveSelectedSound();
    final alertPrefs = await loadAdhanAlertPreferences();
    LoggingService.instance.info(
      'Scheduling test adhan notification',
      data: {
        'time': scheduleTime.toIso8601String(),
        'tzTime': tzTime.toIso8601String(),
        'soundKey': sound.key,
      },
    );

    await AdhanAlarmService.cancel(_testAdhanNotificationId);
    await AdhanAlarmService.schedule(
      id: _testAdhanNotificationId,
      scheduledTime: tzTime.toLocal(),
      payload: 'adhan|Test|$timeStr|Test|${scheduleTime.toIso8601String()}',
      title: 'Test Adhan',
      body: 'It is time for Test',
      soundKey: sound.key,
      vibrateOnly: vibrateOnly,
      vibrateWithSound: vibrateWithSound,
      bypassSilent: alertPrefs.bypassSilent,
      adhanAsAlarm: alertPrefs.asAlarm,
    );
  }

  static Future<void> cancelTestAdhanNotification() async {
    await AdhanAlarmService.cancel(_testAdhanNotificationId);
  }

  static Future<List<PendingNotificationRequest>>
      pendingNotificationRequests() async {
    return _plugin.pendingNotificationRequests();
  }

  static int get testAdhanNotificationId => _testAdhanNotificationId;

  static Future<void> cancelPrayerNotification(String name) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (var offset = 0; offset < _scheduleDaysAhead; offset++) {
      final date = today.add(Duration(days: offset));
      final id = _occurrenceId(name, date);
      if (id == null) continue;
      await AdhanAlarmService.cancel(id);
    }
    final legacy = _legacyPrayerIds[name];
    if (legacy != null) {
      await AdhanAlarmService.cancel(legacy);
    }
  }

  static Future<void> cancelAll() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final prayer in _prayerKeys) {
      for (var offset = 0; offset < _scheduleDaysAhead; offset++) {
        final date = today.add(Duration(days: offset));
        final id = _occurrenceId(prayer, date);
        if (id == null) continue;
        await AdhanAlarmService.cancel(id);
      }
    }
    for (final legacyId in _legacyPrayerIds.values) {
      await AdhanAlarmService.cancel(legacyId);
    }
    await AdhanAlarmService.cancel(_testAdhanNotificationId);
  }

  static Future<void> _clearLegacyAdhanNotifications() async {
    for (final id in _legacyPrayerIds.values) {
      await _plugin.cancel(id);
    }
    await _plugin.cancel(_testAdhanNotificationId);
  }

  static Future<void> syncPrayerNotifications(
    PrayerData data, {
    Map<String, bool>? preferences,
    bool ensureAndroidPermissions = true,
  }) async {
    final prefs = preferences ?? await _loadNotificationPrefs();
    final enabledCount = prefs.values.where((enabled) => enabled).length;
    LoggingService.instance.info(
      'Syncing prayer notifications',
      data: {
        'count': prefs.length,
        'enabledCount': enabledCount,
        'location': data.locationLabel,
      },
    );
    if (enabledCount == 0) {
      LoggingService.instance.warn(
        'No prayer reminders enabled; skipping scheduling',
      );
    }
    await ensureInitialized(requestPermissions: false);
    if (ensureAndroidPermissions) {
      await _ensureAndroidPermissions(
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>(),
        requestNotifications: false,
        requestExactAlarms: true,
      );
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final locationLabel = data.locationLabel;
    final sound = await _resolveSelectedSound();
    final alertPrefs = await loadAdhanAlertPreferences();
    final vibratePrefs = await loadPrayerVibratePreferences();
    final prayerService = PrayerService();
    final settings = await prayerService.loadSettings();

    // Cancel all disabled prayers up-front.
    for (final entry in prefs.entries) {
      if (entry.value) continue;
      await cancelPrayerNotification(entry.key);
    }

    for (var offset = 0; offset < _scheduleDaysAhead; offset++) {
      final date = today.add(Duration(days: offset));
      final Map<String, DateTime>? timesForDate;
      if (offset == 0) {
        timesForDate = data.times;
      } else {
        timesForDate = await prayerService.loadPrayerTimesForDate(
          date,
          settings: settings,
        );
      }
      if (timesForDate == null || timesForDate.isEmpty) {
        LoggingService.instance.warn(
          'No cached prayer times available for date; skipping scheduling',
          data: {'date': date.toIso8601String()},
        );
        continue;
      }

      for (final entry in prefs.entries) {
        final name = entry.key;
        if (!entry.value) continue;
        final scheduledTime = timesForDate[name];
        if (scheduledTime == null) continue;
        if (!scheduledTime.isAfter(now)) continue;
        final id = _occurrenceId(name, scheduledTime);
        if (id == null) continue;
        final tzTime = tz.TZDateTime.from(scheduledTime, tz.local);
        final timeStr = DateFormat.jm().format(scheduledTime);
        final payload =
            'adhan|$name|$timeStr|$locationLabel|${scheduledTime.toIso8601String()}';
        final displayName =
            PrayerService.displayPrayerName(name, date: scheduledTime);
        final vibrateEnabled = vibratePrefs[name] ?? false;
        LoggingService.instance.info(
          'Scheduling prayer notification',
          data: {
            'name': name,
            'id': id,
            'time': scheduledTime.toIso8601String(),
            'tzTime': tzTime.toIso8601String(),
            'soundKey': sound.key,
            'vibrateWithSound': vibrateEnabled,
            'permissionsChecked': ensureAndroidPermissions,
          },
        );
        await AdhanAlarmService.schedule(
          id: id,
          scheduledTime: tzTime.toLocal(),
          payload: payload,
          title: 'Salah Reminder',
          body: 'It is time for $displayName',
          soundKey: sound.key,
          vibrateOnly: false,
          vibrateWithSound: vibrateEnabled,
          bypassSilent: alertPrefs.bypassSilent,
          adhanAsAlarm: alertPrefs.asAlarm,
        );
      }
    }
  }

  static int? _occurrenceId(String prayerName, DateTime date) {
    final index = _prayerIndex[prayerName];
    if (index == null) return null;
    final dateKey = date.year * 10000 + date.month * 100 + date.day;
    return (dateKey * 10) + index;
  }

  static Future<void> _migrateLegacyNativeAdhanAlarmsIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final migrated = prefs.getBool(_adhanIdMigrationKey) ?? false;
      if (migrated) return;

      // Legacy native alarms used fixed IDs (201-206). After switching to per-date IDs,
      // we cancel them to avoid duplicate alerts.
      var anySucceeded = false;
      for (final id in _legacyPrayerIds.values) {
        try {
          await AdhanAlarmService.cancel(id);
          anySucceeded = true;
        } catch (_) {
          // Best-effort cancellation.
        }
      }
      if (!anySucceeded) {
        // Likely running in a context where the native channel isn't available (e.g. background isolate).
        return;
      }

      await prefs.setBool(_adhanIdMigrationKey, true);
      LoggingService.instance.info('Migrated legacy native adhan alarm IDs');
    } catch (error) {
      LoggingService.instance.warn(
        'Legacy adhan alarm migration skipped/failed',
        error: error,
      );
    }
  }

  static Future<void> _configureLocalTimeZone() async {
    tz.initializeTimeZones();
    try {
      final timeZoneInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZoneInfo.identifier));
    } catch (error) {
      LoggingService.instance.warn(
        'Failed to set local timezone, falling back to UTC',
        error: error,
      );
      tz.setLocalLocation(tz.getLocation('UTC'));
    }
  }

  static Future<void> _createChannels(
    AndroidFlutterLocalNotificationsPlugin? androidPlugin,
  ) async {
    if (androidPlugin == null) return;
    Future<void> resetChannel(String id) async {
      try {
        await androidPlugin.deleteNotificationChannel(id);
      } catch (_) {
        // Ignore channel delete failures and continue.
      }
    }
    final mediaChannel = AndroidNotificationChannel(
      _mediaChannelId,
      _mediaChannelName,
      description: _mediaChannelDescription,
      importance: Importance.high,
      playSound: false,
      showBadge: false,
    );
    await androidPlugin.createNotificationChannel(mediaChannel);
    await resetChannel(_adhanAlertChannelId);
    for (final sound in _adhanSounds) {
      await resetChannel(sound.channelId);
    }
    final adhanChannel = AndroidNotificationChannel(
      _adhanAlertChannelId,
      _adhanAlertChannelName,
      description: _adhanAlertChannelDescription,
      importance: Importance.max,
      playSound: false,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
    await androidPlugin.createNotificationChannel(adhanChannel);
    for (final sound in _adhanSounds) {
      final channel = AndroidNotificationChannel(
        sound.channelId,
        sound.channelName,
        description: _channelDescription,
        importance: Importance.max,
        sound: RawResourceAndroidNotificationSound(sound.resource),
        playSound: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      );
      await androidPlugin.createNotificationChannel(channel);
    }
    LoggingService.instance.info(
      'Notification channels created',
      data: {'adhanSounds': _adhanSounds.length},
    );
  }

  static AndroidNotificationDetails _buildAdhanNotificationDetails(
    AdhanSound sound,
  ) {
    return AndroidNotificationDetails(
      sound.channelId,
      sound.channelName,
      channelDescription: _channelDescription,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      sound: RawResourceAndroidNotificationSound(sound.resource),
      audioAttributesUsage: AudioAttributesUsage.alarm,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public,
      fullScreenIntent: false,
      ongoing: false,
      autoCancel: true,
      actions: const [
        AndroidNotificationAction(
          _adhanStopActionId,
          'Stop',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    );
  }

  static Future<void> _ensureAndroidPermissions(
    AndroidFlutterLocalNotificationsPlugin? androidPlugin, {
    required bool requestNotifications,
    required bool requestExactAlarms,
  }) async {
    if (androidPlugin == null) return;
    if (requestNotifications) {
      try {
        final enabled = await androidPlugin.areNotificationsEnabled();
        LoggingService.instance.info(
          'Notifications permission status',
          data: {'enabled': enabled ?? false},
        );
        if (enabled == false || !_notificationsPermissionChecked) {
          _notificationsPermissionChecked = true;
          await androidPlugin.requestNotificationsPermission();
          LoggingService.instance.info('Requested notifications permission');
        }
      } catch (error) {
        LoggingService.instance.error(
          'Failed to request notifications permission',
          error: error,
        );
      }
    }
    if (requestExactAlarms) {
      try {
        final canExact = await androidPlugin.canScheduleExactNotifications();
        LoggingService.instance.info(
          'Exact alarm permission status',
          data: {'canExact': canExact ?? false},
        );
        if (canExact == false || !_exactAlarmPermissionChecked) {
          _exactAlarmPermissionChecked = true;
          await androidPlugin.requestExactAlarmsPermission();
          LoggingService.instance.info('Requested exact alarm permission');
        }
      } catch (error) {
        LoggingService.instance.error(
          'Failed to request exact alarm permission',
          error: error,
        );
      }
    }
  }

  static Future<AndroidScheduleMode> _resolveScheduleMode() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    try {
      final canExact = await androidPlugin?.canScheduleExactNotifications();
      if (canExact == false) {
        LoggingService.instance.warn(
          'Exact alarms not allowed, using inexact schedule',
        );
        return AndroidScheduleMode.inexactAllowWhileIdle;
      }
    } catch (error) {
      LoggingService.instance.warn(
        'Exact alarm capability check failed',
        error: error,
      );
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
    return AndroidScheduleMode.exactAllowWhileIdle;
  }

  static Future<void> _zonedScheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime time,
    required NotificationDetails details,
    required AndroidScheduleMode scheduleMode,
    String? payload,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        time,
        details,
        payload: payload,
        androidScheduleMode: scheduleMode,
      );
    } catch (error) {
      LoggingService.instance.warn(
        'Exact schedule failed, retrying inexact',
        data: {'id': id, 'title': title},
        error: error,
      );
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        time,
        details,
        payload: payload,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  static void _handleNotificationResponse(NotificationResponse details) {
    LoggingService.instance.info(
      'Notification response received',
      data: {
        'actionId': details.actionId,
        'payload': details.payload ?? '',
      },
    );
    if (details.actionId == _adhanStopActionId) {
      unawaited(_handleAdhanStop(details));
      return;
    }
    final action = _mapNotificationAction(details.actionId);
    if (action != null) {
      _mediaActionController.add(action);
      return;
    }

    final payload = details.payload;
    if (payload?.startsWith(_mediaPayloadPrefix) ?? false) {
      return;
    }

    _onNotificationTap?.call(payload);
  }

  static Future<void> _handleAdhanStop(NotificationResponse details) async {
    try {
      await AdhanPlayerService.instance.stop();
    } catch (error) {
      LoggingService.instance.error(
        'Failed to stop adhan playback',
        error: error,
      );
    }
    try {
      await AdhanAlarmService.stopPlayback();
    } catch (error) {
      LoggingService.instance.error(
        'Failed to stop native adhan playback',
        error: error,
      );
    }
    final payload = details.payload;
    final notificationId = details.id;
    String? prayerName;
    if (payload != null && payload.isNotEmpty) {
      final parts = payload.split('|');
      if (parts.isNotEmpty && parts.first == 'adhan') {
        final candidate = parts.length > 1 ? parts[1] : '';
        if (candidate.isNotEmpty) {
          prayerName = candidate;
        }
      }
    }
    LoggingService.instance.info(
      'Handling adhan stop action',
      data: {
        'prayerName': prayerName ?? '',
        'notificationId': notificationId ?? -1,
      },
    );
    if (notificationId != null) {
      if (prayerName == 'Test') {
        await cancelTestAdhanNotification();
      } else {
        // Cancel just this occurrence/fallback (do not disable future prayer reminders).
        await AdhanAlarmService.cancel(notificationId);
      }
      // Best-effort: clear any flutter-local-notifications UI with the same id.
      await _plugin.cancel(notificationId);
    } else if (prayerName == 'Test') {
      await cancelTestAdhanNotification();
    }
    _adhanStopController.add(prayerName);
  }

  static Future<void> handleBackgroundNotificationResponse(
    NotificationResponse details,
    FlutterLocalNotificationsPlugin plugin,
  ) async {
    if (details.actionId != _adhanStopActionId) return;
    try {
      final id = details.id;
      if (id != null) {
        await plugin.cancel(id);
        return;
      }
      String? prayerName;
      final payload = details.payload;
      if (payload != null && payload.isNotEmpty) {
        final parts = payload.split('|');
        if (parts.isNotEmpty && parts.first == 'adhan') {
          final candidate = parts.length > 1 ? parts[1] : '';
          if (candidate.isNotEmpty) {
            prayerName = candidate;
          }
        }
      }
      if (prayerName != null) {
        if (prayerName == 'Test') {
          await plugin.cancel(_testAdhanNotificationId);
        } else {
          final prayerId = _legacyPrayerIds[prayerName];
          if (prayerId != null) {
            await plugin.cancel(prayerId);
          } else {
            await plugin.cancelAll();
          }
        }
      } else {
        await plugin.cancelAll();
      }
    } catch (_) {
      // Best-effort cancellation in background.
    }
  }

  static MediaNotificationAction? _mapNotificationAction(String? actionId) {
    switch (actionId) {
      case _mediaActionPrevious:
        return MediaNotificationAction.previous;
      case _mediaActionPlay:
        return MediaNotificationAction.play;
      case _mediaActionPause:
        return MediaNotificationAction.pause;
      case _mediaActionNext:
        return MediaNotificationAction.next;
      case _mediaActionStop:
        return MediaNotificationAction.stop;
    }
    return null;
  }

  static Future<void> showMediaPlayerNotification({
    required MediaItem item,
    required bool isPlaying,
  }) async {
    final primaryAction = AndroidNotificationAction(
      isPlaying ? _mediaActionPause : _mediaActionPlay,
      isPlaying ? 'Pause' : 'Play',
      showsUserInterface: false,
      contextual: false,
      cancelNotification: false,
      icon: isPlaying ? _pauseActionIcon : _playActionIcon,
    );

    final actions = <AndroidNotificationAction>[
      const AndroidNotificationAction(
        _mediaActionPrevious,
        'Previous',
        showsUserInterface: false,
        contextual: false,
        cancelNotification: false,
        icon: _prevActionIcon,
      ),
      primaryAction,
      const AndroidNotificationAction(
        _mediaActionNext,
        'Next',
        showsUserInterface: false,
        contextual: false,
        cancelNotification: false,
        icon: _nextActionIcon,
      ),
      const AndroidNotificationAction(
        _mediaActionStop,
        'Stop',
        showsUserInterface: false,
        contextual: false,
        cancelNotification: false,
        icon: _stopActionIcon,
      ),
    ];

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _mediaChannelId,
        _mediaChannelName,
        channelDescription: _mediaChannelDescription,
        importance: Importance.high,
        priority: Priority.high,
        ongoing: true,
        autoCancel: false,
        onlyAlertOnce: true,
        visibility: NotificationVisibility.public,
        category: AndroidNotificationCategory.transport,
        styleInformation: const MediaStyleInformation(),
        actions: actions,
        icon: 'ic_notification',
        largeIcon: const DrawableResourceAndroidBitmap('ic_notification'),
        color: const Color(0xFF000000),
        colorized: true,
        subText: item.album,
      ),
    );

    await _plugin.show(
      _mediaNotificationId,
      item.title,
      item.artist,
      details,
      payload: '$_mediaPayloadPrefix${item.id}',
    );
  }

  static Future<void> hideMediaPlayerNotification() async {
    await _plugin.cancel(_mediaNotificationId);
  }

  static Future<Map<String, bool>> _loadNotificationPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final data = <String, bool>{};
    var enabledCount = 0;
    for (final key in _prayerKeys) {
      // Default to true - all prayer notifications enabled by default
      final enabled = prefs.getBool('taqwa.notify.$key') ?? true;
      data[key] = enabled;
      if (enabled) {
        enabledCount += 1;
      }
    }
    if (enabledCount == 0 &&
        !(prefs.getBool(_prayerPrefsRecoveredDefaultsKey) ?? false)) {
      for (final key in _prayerKeys) {
        data[key] = true;
        await prefs.setBool('taqwa.notify.$key', true);
      }
      await prefs.setBool(_prayerPrefsRecoveredDefaultsKey, true);
      LoggingService.instance.warn(
        'Recovered prayer reminder preferences to defaults',
        data: {'restored': _prayerKeys.length},
      );
    }
    return data;
  }

  static Future<Map<String, bool>> loadPrayerNotificationPreferences() async {
    return _loadNotificationPrefs();
  }

  static Future<void> setPrayerNotificationEnabled(
    String prayer,
    bool value,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('taqwa.notify.$prayer', value);
    await prefs.setBool(_prayerPrefsRecoveredDefaultsKey, true);
  }

  static void _setActivePreviewKey(String? key) {
    if (_activePreviewKey == key) return;
    _activePreviewKey = key;
    _previewKeyController.add(key);
  }

  static void _ensurePlayerStateSubscription() {
    _playerStateSubscription ??= _previewPlayer.playerStateStream.listen(
      (state) {
        if (_activePreviewKey == null) return;
        final processing = state.processingState;
        if (!state.playing && processing == ProcessingState.completed) {
          _setActivePreviewKey(null);
        }
      },
      onError: (error) {
        LoggingService.instance.error(
          'Preview player state stream error',
          error: error,
        );
        _setActivePreviewKey(null);
      },
    );
  }

  static List<AdhanSound> get adhanSounds => List.unmodifiable(_adhanSounds);

  static Future<String> loadSelectedAdhanSound() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(adhanSoundPrefKey) ?? defaultAdhanSoundKey;
  }

  static Future<void> saveSelectedAdhanSound(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(adhanSoundPrefKey, key);
  }

  static Future<AdhanAlertPreferences> loadAdhanAlertPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final bypassSilent = prefs.getBool(adhanBypassSilentPrefKey) ?? false;
    final asAlarm = prefs.getBool(adhanAsAlarmPrefKey) ?? true;
    return AdhanAlertPreferences(
      bypassSilent: bypassSilent,
      asAlarm: asAlarm,
    );
  }

  static Future<void> setAdhanBypassSilent(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(adhanBypassSilentPrefKey, value);
  }

  static Future<void> setAdhanAsAlarm(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(adhanAsAlarmPrefKey, value);
  }

  static Future<void> vibrateFeedback({int durationMs = 60}) async {
    try {
      await AdhanAlarmService.vibrateOnce(
        durationMs: durationMs,
        alarmUsage: true,
      );
    } catch (_) {
      // Best-effort haptic feedback.
    }
  }

  static Future<Map<String, bool>> loadPrayerVibratePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final data = <String, bool>{};
    for (final key in _prayerKeys) {
      data[key] = prefs.getBool('$_adhanVibrateOnlyPrefix$key') ?? false;
    }
    return data;
  }

  static Future<bool> loadPrayerVibrateOnly(String prayer) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('$_adhanVibrateOnlyPrefix$prayer') ?? false;
  }

  static Future<void> setPrayerVibrateOnly(String prayer, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_adhanVibrateOnlyPrefix$prayer', value);
  }

  static Future<AdhanSound> _resolveSelectedSound() async {
    final key = await loadSelectedAdhanSound();
    for (final sound in _adhanSounds) {
      if (sound.key == key) {
        return sound;
      }
    }
    return _adhanSounds.first;
  }

  static Future<bool> areNotificationsEnabled() async {
    await ensureInitialized(requestPermissions: false);
    final prefs = await SharedPreferences.getInstance();
    final enabledPref = prefs.getBool(notificationsEnabledKey) ?? true;
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    final systemEnabled = await androidPlugin?.areNotificationsEnabled();
    final enabled = enabledPref && (systemEnabled ?? true);
    if (notificationsEnabledNotifier.value != enabledPref) {
      notificationsEnabledNotifier.value = enabledPref;
    }
    LoggingService.instance.info(
      'Notifications enabled check',
      data: {
        'userEnabled': enabledPref,
        'systemEnabled': systemEnabled ?? true,
        'effectiveEnabled': enabled,
      },
    );
    return enabled;
  }

  static Future<void> setNotificationsEnabled(bool value) async {
    await ensureInitialized(requestPermissions: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(notificationsEnabledKey, value);
    if (notificationsEnabledNotifier.value != value) {
      notificationsEnabledNotifier.value = value;
    }
    LoggingService.instance.info(
      'Notifications enabled updated',
      data: {'enabled': value},
    );
    if (value) {
      await _ensureAndroidPermissions(
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>(),
        requestNotifications: true,
        requestExactAlarms: true,
      );
    }
    if (!value) {
      await cancelAll();
    }
  }

  static Future<String?> getLaunchPayload() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp ?? false) {
        return details?.notificationResponse?.payload;
      }
    } catch (error) {
      LoggingService.instance.warn(
        'Failed to read notification launch payload',
        error: error,
      );
    }
    return null;
  }

  static Future<void> previewAdhanSound(
    String soundKey, {
    String? previewId,
  }) async {
    final sound = _adhanSounds.firstWhere(
      (item) => item.key == soundKey,
      orElse: () => _adhanSounds.first,
    );
    final assetPath = 'assets/audio/${sound.resource}.mp3';
    try {
      _ensurePlayerStateSubscription();
      await _previewPlayer.stop();
      _setActivePreviewKey(previewId ?? soundKey);
      await _previewPlayer.setAsset(assetPath);
      await _previewPlayer.play();
    } catch (error) {
      LoggingService.instance.error(
        'Unable to play adhan preview',
        data: {'soundKey': soundKey, 'assetPath': assetPath},
        error: error,
      );
      _setActivePreviewKey(null);
    }
  }

  static Future<void> stopPreviewAdhanSound() async {
    try {
      await _previewPlayer.stop();
    } catch (error) {
      LoggingService.instance.error(
        'Error stopping preview',
        error: error,
      );
    }
    _setActivePreviewKey(null);
  }
}

@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse details) async {
  // Background action handler for notification buttons.
  WidgetsFlutterBinding.ensureInitialized();
  const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
  const settings = InitializationSettings(android: androidSettings);
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(settings);
  await NotificationService.handleBackgroundNotificationResponse(
    details,
    plugin,
  );
}
