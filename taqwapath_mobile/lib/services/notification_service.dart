import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:taqwapath_mobile/models/media_item.dart';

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

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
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
  static void Function(String?)? _onNotificationTap;

  static const String _channelDescription =
      'Prayer time notifications with Adhan audio';
  static const String adhanSoundPrefKey = 'taqwa.adhan.sound';
  static const String defaultAdhanSoundKey = 'adhan_1';
  static const String notificationsEnabledKey = 'taqwa.notifications.enabled';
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

  static const Map<String, int> _prayerIds = {
    'Fajr': 201,
    'Sunrise': 202,
    'Dhuhr': 203,
    'Asr': 204,
    'Maghrib': 205,
    'Isha': 206,
  };

  static Future<void> initialize({
    bool requestPermissions = true,
    void Function(String?)? onNotificationTap,
  }) async {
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
    );
    await _configureLocalTimeZone();
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await _createChannels(androidPlugin);
    if (requestPermissions) {
      await _ensureAndroidPermissions(
        androidPlugin,
        requestNotifications: true,
        requestExactAlarms: true,
      );
    }
    _initialized = true;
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
  }) async {
    await ensureInitialized(requestPermissions: false);
    await _ensureAndroidPermissions(
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>(),
      requestNotifications: false,
      requestExactAlarms: true,
    );
    final id = _prayerIds[name];
    if (id == null) return;
    final now = DateTime.now();
    final scheduleTime = time.isAfter(now)
        ? time
        : time.add(const Duration(days: 1));
    final tzTime = tz.TZDateTime.from(scheduleTime, tz.local);
    final timeStr = DateFormat.jm().format(time);
    final payload = 'adhan|$name|$timeStr|${location ?? ''}';
    final sound = await _resolveSelectedSound();
    final scheduleMode = await _resolveScheduleMode();

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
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
        fullScreenIntent: true,
      ),
    );

    await _plugin.zonedSchedule(
      id,
      'Salah Reminder',
      'It is time for $name',
      tzTime,
      details,
      payload: payload,
      androidScheduleMode: scheduleMode,
    );
  }

  static Future<void> scheduleTestAdhanNotification({
    Duration delay = const Duration(minutes: 1),
  }) async {
    await ensureInitialized(requestPermissions: false);
    await _ensureAndroidPermissions(
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>(),
      requestNotifications: true,
      requestExactAlarms: true,
    );
    final now = DateTime.now();
    final scheduleTime = now.add(delay);
    final tzTime = tz.TZDateTime.from(scheduleTime, tz.local);
    final timeStr = DateFormat.jm().format(scheduleTime);
    final sound = await _resolveSelectedSound();
    final scheduleMode = await _resolveScheduleMode();

    final details = NotificationDetails(
      android: AndroidNotificationDetails(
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
        fullScreenIntent: true,
      ),
    );

    await _plugin.cancel(_testAdhanNotificationId);
    await _plugin.zonedSchedule(
      _testAdhanNotificationId,
      'Test Adhan',
      'It is time for Test',
      tzTime,
      details,
      payload: 'adhan|Test|$timeStr|Test',
      androidScheduleMode: scheduleMode,
    );
  }

  static Future<void> cancelTestAdhanNotification() async {
    await _plugin.cancel(_testAdhanNotificationId);
  }

  static Future<List<PendingNotificationRequest>>
      pendingNotificationRequests() async {
    return _plugin.pendingNotificationRequests();
  }

  static int get testAdhanNotificationId => _testAdhanNotificationId;

  static Future<void> cancelPrayerNotification(String name) async {
    final id = _prayerIds[name];
    if (id == null) return;
    await _plugin.cancel(id);
  }

  static Future<void> cancelAll() async {
    await _plugin.cancelAll();
  }

  static Future<void> syncPrayerNotifications(
    PrayerData data, {
    Map<String, bool>? preferences,
  }) async {
    final prefs = preferences ?? await _loadNotificationPrefs();
    for (final entry in prefs.entries) {
      final name = entry.key;
      final enabled = entry.value;
      final time = data.times[name];
      if (time == null) continue;
      if (enabled) {
        await schedulePrayerNotification(
          name,
          time,
          location: data.locationLabel,
        );
      } else {
        await cancelPrayerNotification(name);
      }
    }
  }

  static Future<void> _configureLocalTimeZone() async {
    tz.initializeTimeZones();
    try {
      final timeZoneInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZoneInfo.identifier));
    } catch (error) {
      debugPrint('Failed to set local timezone, falling back to UTC: $error');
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
  }

  static Future<void> _ensureAndroidPermissions(
    AndroidFlutterLocalNotificationsPlugin? androidPlugin, {
    required bool requestNotifications,
    required bool requestExactAlarms,
  }) async {
    if (androidPlugin == null) return;
    if (requestNotifications) {
      if (!_notificationsPermissionChecked) {
        _notificationsPermissionChecked = true;
        final enabled = await androidPlugin.areNotificationsEnabled();
        if (enabled == false) {
          await androidPlugin.requestNotificationsPermission();
        }
      }
    }
    if (requestExactAlarms) {
      if (!_exactAlarmPermissionChecked) {
        _exactAlarmPermissionChecked = true;
        final canExact = await androidPlugin.canScheduleExactNotifications();
        if (canExact == false) {
          await androidPlugin.requestExactAlarmsPermission();
        }
      }
    }
  }

  static Future<AndroidScheduleMode> _resolveScheduleMode() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    final canExact = await androidPlugin?.canScheduleExactNotifications();
    if (canExact == false) {
      return AndroidScheduleMode.inexactAllowWhileIdle;
    }
    return AndroidScheduleMode.exactAllowWhileIdle;
  }

  static void _handleNotificationResponse(NotificationResponse details) {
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
    const keys = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
    final data = <String, bool>{};
    for (final key in keys) {
      // Default to true - all prayer notifications enabled by default
      data[key] = prefs.getBool('taqwa.notify.$key') ?? true;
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
        debugPrint('Player state stream error: $error');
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
    return enabled;
  }

  static Future<void> setNotificationsEnabled(bool value) async {
    await ensureInitialized(requestPermissions: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(notificationsEnabledKey, value);
    if (notificationsEnabledNotifier.value != value) {
      notificationsEnabledNotifier.value = value;
    }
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
      debugPrint('Failed to read notification launch payload: $error');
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
      debugPrint('Unable to play adhan preview: $error');
      _setActivePreviewKey(null);
    }
  }

  static Future<void> stopPreviewAdhanSound() async {
    try {
      await _previewPlayer.stop();
    } catch (error) {
      debugPrint('Error stopping preview: $error');
    }
    _setActivePreviewKey(null);
  }
}
