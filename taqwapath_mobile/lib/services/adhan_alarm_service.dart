import 'package:flutter/services.dart';

class AdhanAlarmService {
  static const MethodChannel _channel = MethodChannel('com.taqwapath/adhan_alarm');

  static Future<void> schedule({
    required int id,
    required DateTime scheduledTime,
    required String payload,
    required String title,
    required String body,
    required String soundKey,
    bool vibrateOnly = false,
    bool vibrateWithSound = false,
    bool bypassSilent = false,
    bool adhanAsAlarm = true,
  }) async {
    await _channel.invokeMethod('schedule', {
      'id': id,
      'timeMillis': scheduledTime.millisecondsSinceEpoch,
      'payload': payload,
      'title': title,
      'body': body,
      'soundKey': soundKey,
      'vibrateOnly': vibrateOnly,
      'vibrateWithSound': vibrateWithSound,
      'bypassSilent': bypassSilent,
      'adhanAsAlarm': adhanAsAlarm,
    });
  }

  static Future<void> vibrateOnce({
    int durationMs = 60,
    bool alarmUsage = true,
  }) async {
    await _channel.invokeMethod('vibrateOnce', {
      'durationMs': durationMs,
      'alarmUsage': alarmUsage,
    });
  }

  static Future<void> cancel(int id) async {
    await _channel.invokeMethod('cancel', {'id': id});
  }

  static Future<void> stopPlayback() async {
    await _channel.invokeMethod('stopPlayback');
  }
}
