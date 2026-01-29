import 'package:flutter/services.dart';

class MediaControlService {
  static const MethodChannel _channel =
      MethodChannel('com.taqwapath/media_control');

  static Future<void> playAdhan({
    required String prayerName,
    required String adhanAssetKey,
  }) async {
    try {
      await _channel.invokeMethod('playAdhan', {
        'prayerName': prayerName,
        'adhanAssetKey': adhanAssetKey,
      });
    } catch (e) {
      throw Exception('Failed to play Adhan: $e');
    }
  }

  static Future<void> stopAdhan() async {
    try {
      await _channel.invokeMethod('stopAdhan');
    } catch (e) {
      throw Exception('Failed to stop Adhan: $e');
    }
  }

  static Future<void> playQuran({
    required int surahNumber,
    required String surahName,
    required String reciterName,
    required String url,
  }) async {
    try {
      await _channel.invokeMethod('playQuran', {
        'surahNumber': surahNumber,
        'surahName': surahName,
        'reciterName': reciterName,
        'url': url,
      });
    } catch (e) {
      throw Exception('Failed to play Quran: $e');
    }
  }

  static Future<void> pauseQuran() async {
    try {
      await _channel.invokeMethod('pauseQuran');
    } catch (e) {
      throw Exception('Failed to pause Quran: $e');
    }
  }

  static Future<void> resumeQuran() async {
    try {
      await _channel.invokeMethod('resumeQuran');
    } catch (e) {
      throw Exception('Failed to resume Quran: $e');
    }
  }

  static Future<void> stopQuran() async {
    try {
      await _channel.invokeMethod('stopQuran');
    } catch (e) {
      throw Exception('Failed to stop Quran: $e');
    }
  }

  static Future<void> nextTrack() async {
    try {
      await _channel.invokeMethod('nextTrack');
    } catch (e) {
      throw Exception('Failed to skip to next track: $e');
    }
  }

  static Future<void> previousTrack() async {
    try {
      await _channel.invokeMethod('previousTrack');
    } catch (e) {
      throw Exception('Failed to skip to previous track: $e');
    }
  }

  static Future<void> seek({required int position}) async {
    try {
      await _channel.invokeMethod('seek', {'position': position});
    } catch (e) {
      throw Exception('Failed to seek: $e');
    }
  }
}
