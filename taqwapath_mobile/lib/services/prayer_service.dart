import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PrayerSettings {
  const PrayerSettings({
    required this.city,
    required this.country,
    required this.method,
    required this.school,
    this.methodSettings,
    required this.latitude,
    required this.longitude,
  });

  final String city;
  final String country;
  final int method;
  final int school;
  final String? methodSettings;
  final double? latitude;
  final double? longitude;

  PrayerSettings copyWith({
    String? city,
    String? country,
    int? method,
    int? school,
    String? methodSettings,
    double? latitude,
    double? longitude,
  }) {
    return PrayerSettings(
      city: city ?? this.city,
      country: country ?? this.country,
      method: method ?? this.method,
      school: school ?? this.school,
      methodSettings: methodSettings ?? this.methodSettings,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }
}

class PrayerData {
  const PrayerData({
    required this.times,
    required this.locationLabel,
    required this.timezone,
    required this.fetchedAt,
    required this.monthly,
  });

  final Map<String, DateTime> times;
  final String locationLabel;
  final String timezone;
  final DateTime fetchedAt;
  final List<MonthlyPrayerDay> monthly;
}

class MonthlyPrayerDay {
  const MonthlyPrayerDay({required this.dateLabel, required this.times});

  final String dateLabel;
  final Map<String, String> times;
}

class PrayerMoment {
  const PrayerMoment({
    required this.nextName,
    required this.nextTime,
    required this.previousTime,
  });

  final String nextName;
  final DateTime nextTime;
  final DateTime previousTime;
}

class PrayerService {
  static const _baseUrl = 'https://api.aladhan.com/v1';
  static const _defaultCity = 'Karachi';
  static const _defaultCountry = 'Pakistan';
  static const int defaultMethod = 3;
  static const int defaultSchool = 1;
  static const int customMethodId = 99;
  // We schedule a rolling window of offline alarms, but prayer calendars are cached per-year.
  // Prefetch next year close enough to year-end so alarms never stop on Jan 1st if the user
  // doesn't open the app.
  static const int _yearlyCachePrefetchDays = 60;
  static const _jumuahLabel = "Jumu'ah";

  static const _prefCity = 'taqwa.city';
  static const _prefCountry = 'taqwa.country';
  static const _prefMethod = 'taqwa.method';
  static const _prefSchool = 'taqwa.school';
  static const _prefMethodSettings = 'taqwa.method.settings';
  static const _prefLat = 'taqwa.latitude';
  static const _prefLng = 'taqwa.longitude';
  static const _prefCachedPrayer = 'taqwa.cached.prayer';
  static const _prefCachedPrayerYearly = 'taqwa.cached.prayer.yearly';
  static const _prefCachedPrayerYearlyV2 = 'taqwa.cached.prayer.yearly.v2';
  static const double _bogusLat = 8.8888888;
  static const double _bogusLng = 7.7777777;

  static String displayPrayerName(
    String name, {
    DateTime? date,
  }) {
    if (name == 'Dhuhr' && date != null && date.weekday == DateTime.friday) {
      return _jumuahLabel;
    }
    return name;
  }

  Future<PrayerSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final rawLat = prefs.getDouble(_prefLat);
    final rawLng = prefs.getDouble(_prefLng);
    final sanitized =
        _isBogusCoords(rawLat, rawLng) ? null : {'lat': rawLat, 'lng': rawLng};
    return PrayerSettings(
      city: prefs.getString(_prefCity) ?? _defaultCity,
      country: prefs.getString(_prefCountry) ?? _defaultCountry,
      method: prefs.getInt(_prefMethod) ?? defaultMethod,
      school: prefs.getInt(_prefSchool) ?? defaultSchool,
      methodSettings: prefs.getString(_prefMethodSettings),
      latitude: sanitized?['lat'],
      longitude: sanitized?['lng'],
    );
  }

  Future<void> saveSettings(PrayerSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCity, settings.city);
    await prefs.setString(_prefCountry, settings.country);
    await prefs.setInt(_prefMethod, settings.method);
    await prefs.setInt(_prefSchool, settings.school);
    final methodSettings = settings.methodSettings?.trim();
    if (methodSettings != null && methodSettings.isNotEmpty) {
      await prefs.setString(_prefMethodSettings, methodSettings);
    } else {
      await prefs.remove(_prefMethodSettings);
    }
    if (settings.latitude != null) {
      await prefs.setDouble(_prefLat, settings.latitude!);
    } else {
      await prefs.remove(_prefLat);
    }
    if (settings.longitude != null) {
      await prefs.setDouble(_prefLng, settings.longitude!);
    } else {
      await prefs.remove(_prefLng);
    }
  }

  Future<PrayerData> fetchPrayerTimes({PrayerSettings? settings}) async {
    final resolved = settings ?? await loadSettings();
    try {
      if (resolved.latitude != null && resolved.longitude != null) {
        return fetchByCoords(resolved.latitude!, resolved.longitude!, resolved);
      }
      return fetchByCity(resolved.city, resolved.country, resolved);
    } catch (error) {
      try {
        final yearly = await _loadCachedYearlyPrayerData(
          resolved,
          allowDifferentYear: true,
        );
        if (yearly != null) {
          debugPrint('Falling back to yearly cached prayer times: $error');
          return yearly;
        }
      } catch (cacheError) {
        debugPrint('Yearly cache load failed: $cacheError');
      }
      try {
        final cached = await _loadCachedPrayerData(settings: resolved);
        if (cached != null) {
          debugPrint('Falling back to cached prayer times: $error');
          return cached;
        }
      } catch (cacheError) {
        debugPrint('Cached prayer load failed: $cacheError');
      }
      rethrow;
    }
  }

  Future<PrayerData?> loadCachedPrayerTimes({
    PrayerSettings? settings,
    bool allowDifferentYear = true,
  }) async {
    final resolved = settings ?? await loadSettings();
    final yearly = await _loadCachedYearlyPrayerData(
      resolved,
      allowDifferentYear: allowDifferentYear,
    );
    if (yearly != null) {
      return yearly;
    }
    return _loadCachedPrayerData(settings: resolved);
  }

  Future<PrayerData?> loadAnyCachedPrayerTimes() async {
    final yearly = await _loadAnyYearlyPrayerData();
    if (yearly != null) {
      return yearly;
    }
    return _loadCachedPrayerData();
  }

  /// Loads cached prayer times for a specific Gregorian date.
  ///
  /// Preference order:
  /// 1) Yearly cache (most accurate offline).
  /// 2) Monthly cache from the last successful fetch.
  ///
  /// Returns null if we don't have reliable cached data for that date.
  Future<Map<String, DateTime>?> loadPrayerTimesForDate(
    DateTime date, {
    PrayerSettings? settings,
    bool allowDifferentYear = false,
  }) async {
    final resolved = settings ?? await loadSettings();
    final prefs = await SharedPreferences.getInstance();
    final currentPrimary = _buildPrimarySignature(resolved);
    final currentFallback = _buildFallbackSignature(resolved);

    // 1) Yearly cache.
    try {
      final payload = await _loadYearlyCacheEntry(
        prefs: prefs,
        year: date.year,
        currentPrimary: currentPrimary,
        currentFallback: currentFallback,
        allowDifferentYear: allowDifferentYear,
      );
      if (payload != null) {
        final months = payload['months'] as Map<String, dynamic>?;
        final monthEntries = months?['${date.month}'] as List<dynamic>?;
        if (monthEntries != null && monthEntries.isNotEmpty) {
          final entry = _findEntryForDay(monthEntries, date.day);
          if (entry != null) {
            final timings = entry['timings'] as Map<String, dynamic>? ?? {};
            final times = _parseTimes(timings, date);
            return times;
          }
        }
      }
    } catch (_) {
      // Ignore yearly cache failures and continue to monthly fallback.
    }

    // 2) Monthly cache from last fetch.
    try {
      final cached = await _loadCachedPrayerData(settings: resolved);
      final monthly = cached?.monthly ?? const <MonthlyPrayerDay>[];
      if (monthly.isNotEmpty) {
        final fromMonthly = _timesFromMonthlyCache(monthly, date);
        if (fromMonthly != null) {
          return fromMonthly;
        }
      }
    } catch (_) {
      // Ignore cache failures.
    }

    return null;
  }

  Future<PrayerData> fetchByCity(
    String city,
    String country,
    PrayerSettings settings,
  ) async {
    final encodedCity = Uri.encodeComponent(city.trim());
    final encodedCountry = Uri.encodeComponent(country.trim());
    final methodSettingsQuery = _methodSettingsQuery(settings);
    final timingUrl = Uri.parse(
      '$_baseUrl/timingsByCity?city=$encodedCity&country=$encodedCountry&method=${settings.method}&school=${settings.school}$methodSettingsQuery',
    );
    final calendarUrl = Uri.parse(
      '$_baseUrl/calendarByCity?city=$encodedCity&country=$encodedCountry&method=${settings.method}&school=${settings.school}$methodSettingsQuery&month=${DateTime.now().month}&year=${DateTime.now().year}',
    );

    final timingResponse = await http.get(timingUrl);
    if (timingResponse.statusCode != 200) {
      throw Exception('Unable to fetch prayer times.');
    }

    final timingPayload =
        jsonDecode(timingResponse.body) as Map<String, dynamic>;

    final data = timingPayload['data'] as Map<String, dynamic>;
    final timings = data['timings'] as Map<String, dynamic>;
    final meta = data['meta'] as Map<String, dynamic>;
    final timezone = meta['timezone']?.toString() ?? 'Local';
    final updatedSettings = settings;

    List<MonthlyPrayerDay> monthly = await _loadMonthlyFallback(updatedSettings);
    var prayerData = PrayerData(
      times: _parseTimes(timings, DateTime.now()),
      locationLabel: '$city, $country',
      timezone: timezone,
      fetchedAt: DateTime.now(),
      monthly: monthly,
    );
    await _cachePrayerData(prayerData, settings: updatedSettings);

    try {
      final calendarResponse = await http
          .get(calendarUrl)
          .timeout(const Duration(seconds: 5));
      if (calendarResponse.statusCode == 200) {
        final calendarPayload =
            jsonDecode(calendarResponse.body) as Map<String, dynamic>;
        monthly = _parseMonthly(calendarPayload['data'] as List<dynamic>);
        prayerData = PrayerData(
          times: prayerData.times,
          locationLabel: prayerData.locationLabel,
          timezone: prayerData.timezone,
          fetchedAt: prayerData.fetchedAt,
          monthly: monthly,
        );
        await _cachePrayerData(prayerData, settings: updatedSettings);
      }
    } catch (_) {}
    unawaited(
      _refreshYearlyCacheForCity(
        city: city,
        country: country,
        settings: updatedSettings,
        locationLabel: prayerData.locationLabel,
        timezone: timezone,
      ),
    );
    return prayerData;
  }

  Future<PrayerData> fetchByCoords(
    double latitude,
    double longitude,
    PrayerSettings settings,
  ) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final methodSettingsQuery = _methodSettingsQuery(settings);
    final timingUrl = Uri.parse(
      '$_baseUrl/timings/$timestamp?latitude=$latitude&longitude=$longitude&method=${settings.method}&school=${settings.school}$methodSettingsQuery',
    );
    final calendarUrl = Uri.parse(
      '$_baseUrl/calendar?latitude=$latitude&longitude=$longitude&method=${settings.method}&school=${settings.school}$methodSettingsQuery&month=${DateTime.now().month}&year=${DateTime.now().year}',
    );

    final timingResponse = await http.get(timingUrl);
    if (timingResponse.statusCode != 200) {
      throw Exception('Unable to fetch prayer times.');
    }

    final timingPayload =
        jsonDecode(timingResponse.body) as Map<String, dynamic>;

    final data = timingPayload['data'] as Map<String, dynamic>;
    final timings = data['timings'] as Map<String, dynamic>;
    final meta = data['meta'] as Map<String, dynamic>;
    final timezone = meta['timezone']?.toString() ?? 'Local';

    await saveSettings(
      settings.copyWith(latitude: latitude, longitude: longitude),
    );
    final updatedSettings = settings.copyWith(
      latitude: latitude,
      longitude: longitude,
    );

    List<MonthlyPrayerDay> monthly = await _loadMonthlyFallback(updatedSettings);
    var prayerData = PrayerData(
      times: _parseTimes(timings, DateTime.now()),
      locationLabel: 'Detected location',
      timezone: timezone,
      fetchedAt: DateTime.now(),
      monthly: monthly,
    );
    await _cachePrayerData(prayerData, settings: updatedSettings);

    try {
      final calendarResponse = await http
          .get(calendarUrl)
          .timeout(const Duration(seconds: 5));
      if (calendarResponse.statusCode == 200) {
        final calendarPayload =
            jsonDecode(calendarResponse.body) as Map<String, dynamic>;
        monthly = _parseMonthly(calendarPayload['data'] as List<dynamic>);
        prayerData = PrayerData(
          times: prayerData.times,
          locationLabel: prayerData.locationLabel,
          timezone: prayerData.timezone,
          fetchedAt: prayerData.fetchedAt,
          monthly: monthly,
        );
        await _cachePrayerData(prayerData, settings: updatedSettings);
      }
    } catch (_) {}
    unawaited(
      _refreshYearlyCacheForCoords(
        latitude: latitude,
        longitude: longitude,
        settings: updatedSettings,
        locationLabel: prayerData.locationLabel,
        timezone: timezone,
      ),
    );
    return prayerData;
  }

  Future<void> ensureYearlyCache({
    PrayerSettings? settings,
    PrayerData? data,
  }) async {
    final resolved = settings ?? await loadSettings();
    final locationLabel =
        data?.locationLabel ?? '${resolved.city}, ${resolved.country}';
    final timezone = data?.timezone ?? 'Local';
    final now = DateTime.now();
    final horizon = now.add(const Duration(days: _yearlyCachePrefetchDays));
    final years = <int>{now.year, horizon.year};
    if (resolved.latitude != null && resolved.longitude != null) {
      for (final year in years) {
        await _refreshYearlyCacheForCoords(
          latitude: resolved.latitude!,
          longitude: resolved.longitude!,
          settings: resolved,
          locationLabel: locationLabel,
          timezone: timezone,
          year: year,
        );
      }
      return;
    }
    for (final year in years) {
      await _refreshYearlyCacheForCity(
        city: resolved.city,
        country: resolved.country,
        settings: resolved,
        locationLabel: locationLabel,
        timezone: timezone,
        year: year,
      );
    }
  }

  Map<String, DateTime> _parseTimes(
    Map<String, dynamic> timings,
    DateTime date,
  ) {
    DateTime parse(String time) {
      final clean = time.split(' ').first;
      final parts = clean.split(':');
      final hour = int.tryParse(parts[0]) ?? 0;
      final minute = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
      return DateTime(date.year, date.month, date.day, hour, minute);
    }

    return {
      'Fajr': parse(timings['Fajr']?.toString() ?? '00:00'),
      'Sunrise': parse(timings['Sunrise']?.toString() ?? '00:00'),
      'Dhuhr': parse(timings['Dhuhr']?.toString() ?? '00:00'),
      'Asr': parse(timings['Asr']?.toString() ?? '00:00'),
      'Maghrib': parse(timings['Maghrib']?.toString() ?? '00:00'),
      'Isha': parse(timings['Isha']?.toString() ?? '00:00'),
    };
  }

  Map<String, DateTime>? _timesFromMonthlyCache(
    List<MonthlyPrayerDay> monthly,
    DateTime date,
  ) {
    if (monthly.isEmpty) return null;
    final targetMonth = _monthShortEnglishFromNumber(date.month).toLowerCase();
    MonthlyPrayerDay? dayEntry;
    for (final entry in monthly) {
      final parts = entry.dateLabel.trim().split(RegExp(r'\\s+'));
      if (parts.length < 2) continue;
      final day = int.tryParse(parts[0]) ?? -1;
      final month = parts[1].toLowerCase();
      if (day == date.day && month == targetMonth) {
        dayEntry = entry;
        break;
      }
    }
    if (dayEntry == null) return null;
    final result = <String, DateTime>{};
    for (final item in dayEntry.times.entries) {
      final parsed = _parseMonthlyClock(item.value, date);
      if (parsed != null) {
        result[item.key] = parsed;
      }
    }
    return result.isEmpty ? null : result;
  }

  String _monthShortEnglishFromNumber(int month) {
    const months = <String>[
      '',
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    if (month < 1 || month > 12) return '';
    return months[month];
  }

  DateTime? _parseMonthlyClock(String value, DateTime date) {
    final raw = value
        .replaceAll('\\u202f', ' ')
        .replaceAll('\\u00a0', ' ')
        .trim();
    if (raw.isEmpty || raw == '--') return null;
    final match = RegExp(r'(\\d{1,2})\\s*:\\s*(\\d{1,2})').firstMatch(raw);
    if (match == null) return null;
    var hour = int.tryParse(match.group(1) ?? '') ?? 0;
    final minute = int.tryParse(match.group(2) ?? '') ?? 0;
    final upper = raw.toUpperCase();
    final hasPm = upper.contains('PM');
    final hasAm = upper.contains('AM');
    if (hasPm && hour < 12) hour += 12;
    if (hasAm && hour == 12) hour = 0;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  List<MonthlyPrayerDay> _parseMonthly(List<dynamic> days) {
    return days.map((entry) {
      final data = entry as Map<String, dynamic>;
      final date = data['date'] as Map<String, dynamic>;
      final gregorian = date['gregorian'] as Map<String, dynamic>;
      final day = gregorian['day']?.toString() ?? '';
      final month = gregorian['month']?['en']?.toString() ?? '';
      final monthShort = month.length > 3 ? month.substring(0, 3) : month;
      final dateLabel = '$day $monthShort';
      final timings = data['timings'] as Map<String, dynamic>;
      return MonthlyPrayerDay(
        dateLabel: dateLabel,
        times: {
          'Fajr': _formatTime(timings['Fajr']?.toString() ?? '--'),
          'Dhuhr': _formatTime(timings['Dhuhr']?.toString() ?? '--'),
          'Asr': _formatTime(timings['Asr']?.toString() ?? '--'),
          'Maghrib': _formatTime(timings['Maghrib']?.toString() ?? '--'),
          'Isha': _formatTime(timings['Isha']?.toString() ?? '--'),
        },
      );
    }).toList();
  }

  Future<List<MonthlyPrayerDay>> _loadMonthlyFallback(
    PrayerSettings settings,
  ) async {
    final yearly = await _loadCachedYearlyPrayerData(
      settings,
      allowDifferentYear: true,
    );
    if (yearly != null && yearly.monthly.isNotEmpty) {
      return yearly.monthly;
    }
    final cached = await _loadCachedPrayerData(settings: settings);
    if (cached != null && cached.monthly.isNotEmpty) {
      return cached.monthly;
    }
    return [];
  }

  Future<void> _cachePrayerData(
    PrayerData data, {
    PrayerSettings? settings,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = {
      'times': data.times.map(
        (key, value) => MapEntry(key, value.toIso8601String()),
      ),
      'locationLabel': data.locationLabel,
      'timezone': data.timezone,
      'fetchedAt': data.fetchedAt.toIso8601String(),
      'monthly': data.monthly
          .map((day) => {'dateLabel': day.dateLabel, 'times': day.times})
          .toList(),
    };
    if (settings != null) {
      payload['signature'] = _buildPrimarySignature(settings);
      payload['fallbackSignature'] = _buildFallbackSignature(settings);
    }
    await prefs.setString(_prefCachedPrayer, jsonEncode(payload));
  }

  String _buildCitySignature({
    required String city,
    required String country,
    required int method,
    required int school,
    String? methodSettings,
  }) {
    final cityKey = city.trim().toLowerCase();
    final countryKey = country.trim().toLowerCase();
    final suffix = _methodSettingsSignatureSuffix(
      method: method,
      methodSettings: methodSettings,
    );
    return 'city:$cityKey|country:$countryKey|method:$method|school:$school$suffix';
  }

  String _buildCoordsSignature({
    required double latitude,
    required double longitude,
    required int method,
    required int school,
    String? methodSettings,
  }) {
    final latKey = latitude.toStringAsFixed(4);
    final lngKey = longitude.toStringAsFixed(4);
    final suffix = _methodSettingsSignatureSuffix(
      method: method,
      methodSettings: methodSettings,
    );
    return 'coords:$latKey,$lngKey|method:$method|school:$school$suffix';
  }

  String _buildPrimarySignature(PrayerSettings settings) {
    final lat = settings.latitude;
    final lng = settings.longitude;
    if (lat != null && lng != null) {
      return _buildCoordsSignature(
        latitude: lat,
        longitude: lng,
        method: settings.method,
        school: settings.school,
        methodSettings: settings.methodSettings,
      );
    }
    return _buildCitySignature(
      city: settings.city,
      country: settings.country,
      method: settings.method,
      school: settings.school,
      methodSettings: settings.methodSettings,
    );
  }

  String _buildFallbackSignature(PrayerSettings settings) {
    return _buildCitySignature(
      city: settings.city,
      country: settings.country,
      method: settings.method,
      school: settings.school,
      methodSettings: settings.methodSettings,
    );
  }

  String? _normalizeMethodSettings(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parts = trimmed.split(',');
    return parts.map((part) {
      final value = part.trim();
      return value.isEmpty ? 'null' : value;
    }).join(',');
  }

  String? _resolveMethodSettings(PrayerSettings settings) {
    if (settings.method != customMethodId) return null;
    return _normalizeMethodSettings(settings.methodSettings);
  }

  String _methodSettingsQuery(PrayerSettings settings) {
    final resolved = _resolveMethodSettings(settings);
    if (resolved == null) return '';
    return '&methodSettings=${Uri.encodeQueryComponent(resolved)}';
  }

  String _methodSettingsSignatureSuffix({
    required int method,
    String? methodSettings,
  }) {
    if (method != customMethodId) return '';
    final resolved = _normalizeMethodSettings(methodSettings);
    if (resolved == null) return '';
    return '|methodSettings:$resolved';
  }

  bool _isBogusCoords(double? latitude, double? longitude) {
    if (latitude == null || longitude == null) return false;
    return (latitude - _bogusLat).abs() < 0.0001 &&
        (longitude - _bogusLng).abs() < 0.0001;
  }

  bool _signaturesMatch({
    required String cachedPrimary,
    required String cachedFallback,
    required String currentPrimary,
    required String currentFallback,
  }) {
    return cachedPrimary == currentPrimary ||
        cachedPrimary == currentFallback ||
        cachedFallback == currentPrimary ||
        cachedFallback == currentFallback;
  }

  Future<Map<String, dynamic>?> _loadYearlyPayloadIfMatch({
    required SharedPreferences prefs,
    required int year,
    required String currentPrimary,
    required String currentFallback,
  }) {
    return _loadYearlyCacheEntry(
      prefs: prefs,
      year: year,
      currentPrimary: currentPrimary,
      currentFallback: currentFallback,
      allowDifferentYear: false,
    );
  }

  Future<List<Map<String, dynamic>>> _loadYearlyCacheEntries(
    SharedPreferences prefs,
  ) async {
    final rawV2 = prefs.getString(_prefCachedPrayerYearlyV2);
    if (rawV2 != null) {
      try {
        final payload = jsonDecode(rawV2);
        if (payload is List) {
          return payload
              .whereType<Map<String, dynamic>>()
              .map((entry) => Map<String, dynamic>.from(entry))
              .toList();
        }
        if (payload is Map<String, dynamic>) {
          final entries = payload['entries'];
          if (entries is List) {
            return entries
                .whereType<Map<String, dynamic>>()
                .map((entry) => Map<String, dynamic>.from(entry))
                .toList();
          }
        }
      } catch (_) {
        // Ignore cache parse failures.
      }
    }

    final legacyRaw = prefs.getString(_prefCachedPrayerYearly);
    if (legacyRaw == null) return [];
    try {
      final legacy = jsonDecode(legacyRaw) as Map<String, dynamic>;
      if (!legacy.containsKey('year') || !legacy.containsKey('months')) {
        return [];
      }
      final entry = Map<String, dynamic>.from(legacy);
      entry['updatedAt'] = entry['updatedAt'] ?? DateTime.now().toIso8601String();
      final entries = [entry];
      await prefs.setString(
        _prefCachedPrayerYearlyV2,
        jsonEncode({'entries': entries}),
      );
      return entries;
    } catch (_) {
      return [];
    }
  }

  Map<String, dynamic>? _findYearlyEntry({
    required List<Map<String, dynamic>> entries,
    required int year,
    required String currentPrimary,
    required String currentFallback,
    bool allowDifferentYear = false,
  }) {
    Map<String, dynamic>? bestEntry;
    int? bestYear;

    for (final entry in entries) {
      final entryYear = entry['year'] as int?;
      if (entryYear == null) continue;
      final cachedPrimary = entry['signature'] as String? ?? '';
      final cachedFallback = entry['fallbackSignature'] as String? ?? '';
      if (!_signaturesMatch(
        cachedPrimary: cachedPrimary,
        cachedFallback: cachedFallback,
        currentPrimary: currentPrimary,
        currentFallback: currentFallback,
      )) {
        continue;
      }
      if (entryYear == year) {
        return entry;
      }
      if (allowDifferentYear) {
        if (bestEntry == null || (bestYear != null && entryYear > bestYear)) {
          bestEntry = entry;
          bestYear = entryYear;
        }
      }
    }
    return bestEntry;
  }

  Future<Map<String, dynamic>?> _loadYearlyCacheEntry({
    required SharedPreferences prefs,
    required int year,
    required String currentPrimary,
    required String currentFallback,
    required bool allowDifferentYear,
  }) async {
    final entries = await _loadYearlyCacheEntries(prefs);
    if (entries.isEmpty) return null;
    return _findYearlyEntry(
      entries: entries,
      year: year,
      currentPrimary: currentPrimary,
      currentFallback: currentFallback,
      allowDifferentYear: allowDifferentYear,
    );
  }

  bool _isMonthCached(Map<String, dynamic> months, int month) {
    final entry = months['$month'];
    return entry is List && entry.isNotEmpty;
  }

  bool _isYearCacheComplete(Map<String, dynamic> months) {
    for (var month = 1; month <= 12; month++) {
      if (!_isMonthCached(months, month)) {
        return false;
      }
    }
    return true;
  }

  Future<void> _persistYearlyCache({
    required SharedPreferences prefs,
    required int year,
    required String signature,
    required String fallbackSignature,
    required String locationLabel,
    required String timezone,
    required Map<String, dynamic> months,
  }) async {
    final yearlyPayload = {
      'year': year,
      'signature': signature,
      'fallbackSignature': fallbackSignature,
      'locationLabel': locationLabel,
      'timezone': timezone,
      'months': months,
      'updatedAt': DateTime.now().toIso8601String(),
    };
    final entries = await _loadYearlyCacheEntries(prefs);
    final index = entries.indexWhere((entry) {
      final entryYear = entry['year'] as int?;
      if (entryYear != year) return false;
      final cachedPrimary = entry['signature'] as String? ?? '';
      final cachedFallback = entry['fallbackSignature'] as String? ?? '';
      return _signaturesMatch(
        cachedPrimary: cachedPrimary,
        cachedFallback: cachedFallback,
        currentPrimary: signature,
        currentFallback: fallbackSignature,
      );
    });
    if (index >= 0) {
      entries[index] = Map<String, dynamic>.from(yearlyPayload);
    } else {
      entries.add(Map<String, dynamic>.from(yearlyPayload));
    }
    await prefs.setString(
      _prefCachedPrayerYearlyV2,
      jsonEncode({'entries': entries}),
    );
    await prefs.setString(_prefCachedPrayerYearly, jsonEncode(yearlyPayload));
  }

  Future<void> _refreshYearlyCacheForCity({
    required String city,
    required String country,
    required PrayerSettings settings,
    required String locationLabel,
    required String timezone,
    int? year,
  }) async {
    final cacheYear = year ?? DateTime.now().year;
    final prefs = await SharedPreferences.getInstance();
    final currentPrimary = _buildPrimarySignature(settings);
    final currentFallback = _buildCitySignature(
      city: city,
      country: country,
      method: settings.method,
      school: settings.school,
      methodSettings: settings.methodSettings,
    );

    final cached = await _loadYearlyPayloadIfMatch(
      prefs: prefs,
      year: cacheYear,
      currentPrimary: currentPrimary,
      currentFallback: currentFallback,
    );
    final months = <String, dynamic>{};
    if (cached != null) {
      final cachedMonths = cached['months'] as Map<String, dynamic>?;
      if (cachedMonths != null) {
        months.addAll(cachedMonths);
      }
      if (_isYearCacheComplete(months)) {
        return;
      }
    }

    try {
      final encodedCity = Uri.encodeComponent(city.trim());
      final encodedCountry = Uri.encodeComponent(country.trim());
      for (var month = 1; month <= 12; month++) {
        if (_isMonthCached(months, month)) {
          continue;
        }
        final calendarUrl = Uri.parse(
          '$_baseUrl/calendarByCity?city=$encodedCity&country=$encodedCountry&method=${settings.method}&school=${settings.school}${_methodSettingsQuery(settings)}&month=$month&year=$cacheYear',
        );
        final response = await http.get(calendarUrl);
        if (response.statusCode != 200) {
          throw Exception('Unable to fetch yearly calendar.');
        }
        final payload = jsonDecode(response.body) as Map<String, dynamic>;
        final data = payload['data'] as List<dynamic>;
        months['$month'] = data
            .map((entry) => _simplifyCalendarEntry(entry, month, cacheYear))
            .toList();
        await _persistYearlyCache(
          prefs: prefs,
          year: cacheYear,
          signature: currentPrimary,
          fallbackSignature: currentFallback,
          locationLabel: locationLabel,
          timezone: timezone,
          months: months,
        );
      }
    } catch (error) {
      debugPrint('Failed to cache yearly prayer data: $error');
    }
  }

  Future<void> _refreshYearlyCacheForCoords({
    required double latitude,
    required double longitude,
    required PrayerSettings settings,
    required String locationLabel,
    required String timezone,
    int? year,
  }) async {
    final cacheYear = year ?? DateTime.now().year;
    final prefs = await SharedPreferences.getInstance();
    final currentPrimary = _buildPrimarySignature(settings);
    final currentFallback = _buildFallbackSignature(settings);

    final cached = await _loadYearlyPayloadIfMatch(
      prefs: prefs,
      year: cacheYear,
      currentPrimary: currentPrimary,
      currentFallback: currentFallback,
    );
    final months = <String, dynamic>{};
    if (cached != null) {
      final cachedMonths = cached['months'] as Map<String, dynamic>?;
      if (cachedMonths != null) {
        months.addAll(cachedMonths);
      }
      if (_isYearCacheComplete(months)) {
        return;
      }
    }

    try {
      for (var month = 1; month <= 12; month++) {
        if (_isMonthCached(months, month)) {
          continue;
        }
        final calendarUrl = Uri.parse(
          '$_baseUrl/calendar?latitude=$latitude&longitude=$longitude&method=${settings.method}&school=${settings.school}${_methodSettingsQuery(settings)}&month=$month&year=$cacheYear',
        );
        final response = await http.get(calendarUrl);
        if (response.statusCode != 200) {
          throw Exception('Unable to fetch yearly calendar.');
        }
        final payload = jsonDecode(response.body) as Map<String, dynamic>;
        final data = payload['data'] as List<dynamic>;
        months['$month'] = data
            .map((entry) => _simplifyCalendarEntry(entry, month, cacheYear))
            .toList();
        await _persistYearlyCache(
          prefs: prefs,
          year: cacheYear,
          signature: currentPrimary,
          fallbackSignature: currentFallback,
          locationLabel: locationLabel,
          timezone: timezone,
          months: months,
        );
      }
    } catch (error) {
      debugPrint('Failed to cache yearly prayer data: $error');
    }
  }

  Map<String, dynamic> _simplifyCalendarEntry(
    dynamic entry,
    int month,
    int year,
  ) {
    final data = entry as Map<String, dynamic>;
    final date = data['date'] as Map<String, dynamic>? ?? {};
    final gregorian = date['gregorian'] as Map<String, dynamic>? ?? {};
    final day = gregorian['day']?.toString() ?? '';
    final monthInfo = gregorian['month'] as Map<String, dynamic>? ?? {};
    final monthName = monthInfo['en']?.toString() ?? '';
    final monthNumber = monthInfo['number'] ?? month;
    final yearValue = gregorian['year']?.toString() ?? year.toString();
    final timings = data['timings'] as Map<String, dynamic>? ?? {};
    return {
      'day': day,
      'month': monthNumber,
      'monthName': monthName,
      'year': yearValue,
      'timings': {
        'Fajr': timings['Fajr']?.toString() ?? '--',
        'Sunrise': timings['Sunrise']?.toString() ?? '--',
        'Dhuhr': timings['Dhuhr']?.toString() ?? '--',
        'Asr': timings['Asr']?.toString() ?? '--',
        'Maghrib': timings['Maghrib']?.toString() ?? '--',
        'Isha': timings['Isha']?.toString() ?? '--',
      },
    };
  }

  Future<PrayerData?> _loadCachedYearlyPrayerData(
    PrayerSettings settings, {
    bool allowDifferentYear = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final currentPrimary = _buildPrimarySignature(settings);
    final currentFallback = _buildFallbackSignature(settings);
    final payload = await _loadYearlyCacheEntry(
      prefs: prefs,
      year: DateTime.now().year,
      currentPrimary: currentPrimary,
      currentFallback: currentFallback,
      allowDifferentYear: allowDifferentYear,
    );
    if (payload == null) return null;
    final months = payload['months'] as Map<String, dynamic>?;
    if (months == null) return null;
    final now = DateTime.now();
    List<dynamic>? monthEntries = months['${now.month}'] as List<dynamic>?;
    if (monthEntries == null || monthEntries.isEmpty) {
      final keys = months.keys.toList();
      keys.sort((a, b) {
        final aNum = int.tryParse(a) ?? 0;
        final bNum = int.tryParse(b) ?? 0;
        return aNum.compareTo(bNum);
      });
      for (final key in keys) {
        final fallbackEntries = months[key] as List<dynamic>?;
        if (fallbackEntries != null && fallbackEntries.isNotEmpty) {
          monthEntries = fallbackEntries;
          break;
        }
      }
    }
    if (monthEntries == null || monthEntries.isEmpty) return null;
    final entry = _findEntryForDay(monthEntries, now.day) ??
        (monthEntries.first as Map<String, dynamic>?);
    if (entry == null) return null;
    final timings = entry['timings'] as Map<String, dynamic>? ?? {};
    final times = _parseTimes(timings, now);
    final monthly = _monthlyFromYearCache(monthEntries);
    final locationLabel = payload['locationLabel'] as String? ?? '';
    final timezone = payload['timezone'] as String? ?? 'Local';
    return PrayerData(
      times: times,
      locationLabel: locationLabel,
      timezone: timezone,
      fetchedAt: DateTime.now(),
      monthly: monthly,
    );
  }

  Future<PrayerData?> _loadAnyYearlyPrayerData() async {
    final prefs = await SharedPreferences.getInstance();
    final entries = await _loadYearlyCacheEntries(prefs);
    if (entries.isEmpty) return null;
    int yearOf(Map<String, dynamic> entry) {
      final value = entry['year'];
      if (value is int) return value;
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    entries.sort((a, b) => yearOf(b).compareTo(yearOf(a)));
    final now = DateTime.now();

    for (final entry in entries) {
      try {
        final months = entry['months'] as Map<String, dynamic>?;
        if (months == null || months.isEmpty) {
          continue;
        }

        List<dynamic>? monthEntries =
            months['${now.month}'] as List<dynamic>?;
        if (monthEntries == null || monthEntries.isEmpty) {
          final keys = months.keys.toList();
          keys.sort((a, b) {
            final aNum = int.tryParse(a) ?? 0;
            final bNum = int.tryParse(b) ?? 0;
            return aNum.compareTo(bNum);
          });
          for (final key in keys) {
            final fallbackEntries = months[key] as List<dynamic>?;
            if (fallbackEntries != null && fallbackEntries.isNotEmpty) {
              monthEntries = fallbackEntries;
              break;
            }
          }
        }
        if (monthEntries == null || monthEntries.isEmpty) {
          continue;
        }

        final dayEntry = _findEntryForDay(monthEntries, now.day) ??
            (monthEntries.first as Map<String, dynamic>?);
        if (dayEntry == null) {
          continue;
        }

        final timings = dayEntry['timings'] as Map<String, dynamic>? ?? {};
        final times = _parseTimes(timings, now);
        final monthly = _monthlyFromYearCache(monthEntries);
        final locationLabel = entry['locationLabel'] as String? ?? '';
        final timezone = entry['timezone'] as String? ?? 'Local';
        return PrayerData(
          times: times,
          locationLabel: locationLabel,
          timezone: timezone,
          fetchedAt: DateTime.now(),
          monthly: monthly,
        );
      } catch (_) {
        // Skip invalid cache entries and try the next one.
        continue;
      }
    }
    return null;
  }

  Map<String, dynamic>? _findEntryForDay(List<dynamic> entries, int day) {
    final target = day.toString().padLeft(2, '0');
    for (final entry in entries) {
      final map = entry as Map<String, dynamic>;
      final entryDay = map['day']?.toString().padLeft(2, '0') ?? '';
      if (entryDay == target) {
        return map;
      }
    }
    return null;
  }

  List<MonthlyPrayerDay> _monthlyFromYearCache(List<dynamic> entries) {
    return entries.map((entry) {
      final map = entry as Map<String, dynamic>;
      final day = map['day']?.toString() ?? '';
      final monthName = map['monthName']?.toString() ?? '';
      final monthNumber = map['month'] is int
          ? map['month'] as int
          : int.tryParse(map['month']?.toString() ?? '');
      final resolvedMonthName = monthName.isNotEmpty
          ? monthName
          : (monthNumber != null ? _monthShortFromNumber(monthNumber) : '');
      final monthShort =
          resolvedMonthName.length > 3 ? resolvedMonthName.substring(0, 3) : resolvedMonthName;
      final dateLabel = '$day $monthShort';
      final timings = map['timings'] as Map<String, dynamic>? ?? {};
      return MonthlyPrayerDay(
        dateLabel: dateLabel,
        times: {
          'Fajr': _formatTime(timings['Fajr']?.toString() ?? '--'),
          'Dhuhr': _formatTime(timings['Dhuhr']?.toString() ?? '--'),
          'Asr': _formatTime(timings['Asr']?.toString() ?? '--'),
          'Maghrib': _formatTime(timings['Maghrib']?.toString() ?? '--'),
          'Isha': _formatTime(timings['Isha']?.toString() ?? '--'),
        },
      );
    }).toList();
  }

  String _monthShortFromNumber(int month) {
    final date = DateTime(0, month, 1);
    return DateFormat('MMM').format(date);
  }

  Future<PrayerData?> _loadCachedPrayerData({PrayerSettings? settings}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefCachedPrayer);
    if (raw == null) return null;
    final payload = jsonDecode(raw) as Map<String, dynamic>;
    if (settings != null) {
      final cachedPrimary = payload['signature']?.toString() ?? '';
      final cachedFallback = payload['fallbackSignature']?.toString() ?? '';
      if (cachedPrimary.isNotEmpty || cachedFallback.isNotEmpty) {
        final currentPrimary = _buildPrimarySignature(settings);
        final currentFallback = _buildFallbackSignature(settings);
        if (!_signaturesMatch(
          cachedPrimary: cachedPrimary,
          cachedFallback: cachedFallback,
          currentPrimary: currentPrimary,
          currentFallback: currentFallback,
        )) {
          return null;
        }
      } else {
        final locationLabel =
            payload['locationLabel']?.toString().toLowerCase() ?? '';
        final cityKey = settings.city.trim().toLowerCase();
        if (cityKey.isEmpty || !locationLabel.contains(cityKey)) {
          return null;
        }
      }
    }
    final timesMap = (payload['times'] as Map<String, dynamic>).map(
      (key, value) =>
          MapEntry(key, DateTime.tryParse(value as String) ?? DateTime.now()),
    );
    final monthly = (payload['monthly'] as List<dynamic>).map((entry) {
      final map = entry as Map<String, dynamic>;
      final dayTimes = (map['times'] as Map<String, dynamic>).map(
        (name, timeValue) => MapEntry(name, timeValue as String),
      );
      return MonthlyPrayerDay(
        dateLabel: map['dateLabel'] as String? ?? '',
        times: Map<String, String>.from(dayTimes),
      );
    }).toList();
    final locationLabel = payload['locationLabel'] as String? ?? '';
    final timezone = payload['timezone'] as String? ?? 'Local';
    final fetchedAt =
        DateTime.tryParse(payload['fetchedAt'] as String? ?? '') ??
        DateTime.now();
    return PrayerData(
      times: timesMap,
      locationLabel: locationLabel,
      timezone: timezone,
      fetchedAt: fetchedAt,
      monthly: monthly,
    );
  }

  static String _formatTime(String raw) {
    final clean = raw.split(' ').first;
    final parts = clean.split(':');
    final hour = int.tryParse(parts[0]) ?? 0;
    final minute = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    final date = DateTime(0, 1, 1, hour, minute);
    return DateFormat('h:mm a').format(date);
  }

  static PrayerMoment computeNextMoment(Map<String, DateTime> times) {
    final order = ['Fajr', 'Sunrise', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];
    final now = DateTime.now();
    DateTime? previous;
    for (final name in order) {
      final time = times[name];
      if (time == null) continue;
      if (time.isAfter(now)) {
        previous ??= times[order[(order.indexOf(name) - 1) % order.length]];
        previous ??= time.subtract(const Duration(hours: 1));
        return PrayerMoment(
          nextName: name,
          nextTime: time,
          previousTime: previous,
        );
      }
      previous = time;
    }
    final next =
        times['Fajr']?.add(const Duration(days: 1)) ??
        now.add(const Duration(hours: 6));
    final prev = times['Isha'] ?? now.subtract(const Duration(hours: 1));
    return PrayerMoment(nextName: 'Fajr', nextTime: next, previousTime: prev);
  }

  static String formatTime(DateTime date) {
    return DateFormat('h:mm a').format(date);
  }

  static String formatCountdown(Duration duration) {
    final totalSeconds = duration.inSeconds;
    final safeSeconds = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = safeSeconds ~/ 3600;
    final minutes = (safeSeconds % 3600) ~/ 60;
    final seconds = safeSeconds % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
}
