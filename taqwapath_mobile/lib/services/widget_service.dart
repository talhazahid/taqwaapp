import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'prayer_service.dart';

class WidgetService {
  static const _channel = MethodChannel('com.taqwapath/widget');
  static const _payloadKey = 'taqwa.widget.payload';

  static final _gregorianFormat = DateFormat('EEE, MMM d');
  static const _prayerOrder = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];

  static Future<void> updatePrayerWidget(PrayerData data) async {
    final payload = _buildPayload(data);
    await _savePayload(payload);
    await _refreshWidgets();
  }

  static Future<void> cachePrayerPayload(PrayerData data) async {
    final payload = _buildPayload(data);
    await _savePayload(payload);
  }

  static Future<void> _refreshWidgets() async {
    try {
      await _channel.invokeMethod('refreshWidgets');
    } catch (error) {
      debugPrint('Failed to refresh widgets: $error');
    }
  }

  static Future<void> _savePayload(Map<String, dynamic> payload) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_payloadKey, jsonEncode(payload));
  }

  static Map<String, dynamic> _buildPayload(PrayerData data) {
    final moment = PrayerService.computeNextMoment(data.times);
    final hijri = HijriCalendar.fromDate(DateTime.now());
    final hijriLabel = '${hijri.hDay} ${hijri.longMonthName} ${hijri.hYear}';
    final gregorianLabel = _gregorianFormat.format(DateTime.now());

    return {
      'times': data.times.map(
        (name, value) => MapEntry(name, value.toIso8601String()),
      ),
      'location': data.locationLabel,
      'timezone': data.timezone,
      'fetchedAt': data.fetchedAt.toIso8601String(),
      'next': {
        'name': moment.nextName,
        'time': moment.nextTime.toIso8601String(),
      },
      'date': {
        'gregorian': gregorianLabel,
        'hijri': hijriLabel,
      },
      'order': _prayerOrder,
    };
  }
}
