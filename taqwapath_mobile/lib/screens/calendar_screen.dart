import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';
import '../services/prayer_service.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static const _calendarCachePrefix = 'taqwa.calendar.cache.v1';
  static const _calendarUpdatedPrefix = 'taqwa.calendar.updated.v1';
  static const _calendarSource = 'https://api.aladhan.com/v1';

  Map<String, dynamic>? _calendarData;
  int _month = DateTime.now().month;
  bool _refreshing = false;
  final PrayerService _prayerService = PrayerService();

  @override
  void initState() {
    super.initState();
    _loadCalendar();
  }

  Future<void> _loadCalendar() async {
    final raw = await rootBundle.loadString('assets/data/calendar_2026.json');
    final payload = jsonDecode(raw) as Map<String, dynamic>;
    setState(() {
      _calendarData = payload['months'] as Map<String, dynamic>;
    });
    await _refreshMonthIfNeeded(month: _month);
  }

  @override
  Widget build(BuildContext context) {
    final data = _calendarData;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Islamic Calendar'),
      ),
      body: data == null
          ? const Center(child: CircularProgressIndicator())
          : GestureDetector(
              onHorizontalDragEnd: (details) {
                final velocity = details.primaryVelocity ?? 0;
                if (velocity.abs() < 300) return;
                if (velocity < 0) {
                  _goNextMonth();
                } else {
                  _goPreviousMonth();
                }
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildMonthHeader(context),
                  const SizedBox(height: 16),
                  _buildCalendarGrid(context, data),
                  const SizedBox(height: 20),
                  _buildHighlightList(context, data),
                ],
              ),
            ),
    );
  }

  Widget _buildMonthHeader(BuildContext context) {
    const monthNames = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final currentYear = DateTime.now().year;

    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed: () {
            _goPreviousMonth();
            _refreshMonthIfNeeded(month: _month);
          },
        ),
        Expanded(
          child: Center(
            child: Text(
              '${monthNames[_month - 1]} $currentYear',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ) ??
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          onPressed: () {
            _goNextMonth();
            _refreshMonthIfNeeded(month: _month);
          },
        ),
        if (_refreshing)
          const Padding(
            padding: EdgeInsets.only(left: 6),
            child: SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          ),
      ],
    );
  }

  Widget _buildCalendarGrid(BuildContext context, Map<String, dynamic> data) {
    final monthData = (data[_month.toString()] as List<dynamic>?) ?? [];
    final today = DateTime.now();
    final currentYear = DateTime.now().year;

    final cells = <Widget>[];
    for (final entry in monthData) {
      final item = entry as Map<String, dynamic>;
      final gregorian = item['gregorian'] as Map<String, dynamic>;
      final hijri = item['hijri'] as Map<String, dynamic>;
      final day = int.tryParse(gregorian['day'].toString()) ?? 0;
      final hijriDay = int.tryParse(hijri['day'].toString()) ?? 0;
      final hijriMonth = hijri['month']?['en']?.toString() ?? '';
      final hijriYear = hijri['year']?.toString() ?? '';
      final holidays = _filteredHolidays(hijri['holidays'] as List<dynamic>?);
      final holiday = holidays.firstOrNull ?? '';

      final isToday = today.year == currentYear && today.month == _month && today.day == day;

      cells.add(
        _buildDayCell(
          day: day,
          hijriText: '$hijriDay $hijriMonth $hijriYear',
          isToday: isToday,
          holiday: holiday,
        ),
      );
    }

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.15,
      children: cells,
    );
  }

  Widget _buildHighlightList(BuildContext context, Map<String, dynamic> data) {
    final monthData = (data[_month.toString()] as List<dynamic>?) ?? [];
    final highlights = monthData.where((entry) {
      final hijri = (entry as Map<String, dynamic>)['hijri'] as Map<String, dynamic>;
      return _filteredHolidays(hijri['holidays'] as List<dynamic>?).isNotEmpty;
    }).toList();

    if (highlights.isEmpty) {
      return _buildCard(
        child: const Text('No major dates found for this month.'),
      );
    }

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.2,
      children: highlights.map((entry) {
        final item = entry as Map<String, dynamic>;
        final gregorian = item['gregorian'] as Map<String, dynamic>;
        final hijri = item['hijri'] as Map<String, dynamic>;
        final holidays = _filteredHolidays(hijri['holidays'] as List<dynamic>?);
        if (holidays.isEmpty) {
          return const SizedBox.shrink();
        }
        final day = gregorian['day'].toString();
        final month = gregorian['month']?['en']?.toString() ?? '';
        final holiday = holidays.first;
        final hijriDay = int.tryParse(hijri['day'].toString()) ?? 0;
        final hijriMonth = hijri['month']?['en']?.toString() ?? '';
        final hijriYear = hijri['year']?.toString() ?? '';

        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                holiday,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                '$day $month',
                style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
              ),
              Text(
                '$hijriDay $hijriMonth $hijriYear',
                style: const TextStyle(fontSize: 10, color: AppColors.inkMuted),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDayCell({
    required int day,
    required String hijriText,
    required bool isToday,
    required String holiday,
  }) {
    final highlight = holiday.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: highlight ? AppColors.gold.withOpacity(0.18) : AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: highlight ? AppColors.gold : AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                day.toString(),
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: isToday ? AppColors.teal : AppColors.ink,
                ),
              ),
              if (isToday) ...[
                const SizedBox(width: 6),
                Text(
                  'Today',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: AppColors.tealDark,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            hijriText,
            style: const TextStyle(fontSize: 9, color: AppColors.inkMuted),
          ),
          if (highlight)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                holiday,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: AppColors.goldStrong),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }

  List<String> _filteredHolidays(List<dynamic>? raw) {
    if (raw == null || raw.isEmpty) return [];
    final cleaned = raw
        .map((entry) => entry.toString().trim())
        .where((entry) => entry.isNotEmpty)
        .where((entry) {
          final lower = entry.toLowerCase();
          if (lower.contains('birth')) return false;
          if (lower.contains('urs')) return false;
          return true;
        })
        .toList();
    return cleaned;
  }

  void _goNextMonth() {
    setState(() {
      _month = _month == 12 ? 1 : _month + 1;
    });
  }

  void _goPreviousMonth() {
    setState(() {
      _month = _month == 1 ? 12 : _month - 1;
    });
  }

  Future<void> _refreshMonthIfNeeded({required int month, bool force = false}) async {
    final year = DateTime.now().year;
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final prefs = await SharedPreferences.getInstance();
    final cacheKey = '$_calendarCachePrefix.$year.$month';
    final updatedKey = '$_calendarUpdatedPrefix.$year.$month';
    final lastUpdated = prefs.getString(updatedKey);
    final cachedRaw = prefs.getString(cacheKey);

    if (!force && lastUpdated == today && cachedRaw != null) {
      final cached = jsonDecode(cachedRaw) as List<dynamic>;
      _applyMonthOverride(month, cached);
      return;
    }

    setState(() {
      _refreshing = true;
    });

    try {
      final fresh = await _fetchCalendarMonth(month: month, year: year);
      if (!mounted || fresh == null || fresh.isEmpty) return;
      await prefs.setString(cacheKey, jsonEncode(fresh));
      await prefs.setString(updatedKey, today);
      _applyMonthOverride(month, fresh);
    } finally {
      if (mounted) {
        setState(() {
          _refreshing = false;
        });
      }
    }
  }

  void _applyMonthOverride(int month, List<dynamic> entries) {
    final normalized = _normalizeMonth(entries);
    setState(() {
      _calendarData = {
        ...?_calendarData,
        '$month': normalized,
      };
    });
  }

  Future<List<dynamic>?> _fetchCalendarMonth({
    required int month,
    required int year,
  }) async {
    try {
      final settings = await _prayerService.loadSettings();
      final methodSettingsQuery = _methodSettingsQuery(
        method: settings.method,
        methodSettings: settings.methodSettings,
      );
      final uri = settings.latitude != null && settings.longitude != null
          ? Uri.parse(
              '$_calendarSource/calendar?latitude=${settings.latitude}&longitude=${settings.longitude}&method=${settings.method}&school=${settings.school}$methodSettingsQuery&month=$month&year=$year',
            )
          : Uri.parse(
              '$_calendarSource/calendarByCity?city=${Uri.encodeComponent(settings.city)}&country=${Uri.encodeComponent(settings.country)}&method=${settings.method}&school=${settings.school}$methodSettingsQuery&month=$month&year=$year',
            );
      final response = await http.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final data = payload['data'];
      if (data is List) return data;
      return null;
    } catch (_) {
      return null;
    }
  }

  String _methodSettingsQuery({
    required int method,
    String? methodSettings,
  }) {
    if (method != PrayerService.customMethodId) return '';
    final trimmed = methodSettings?.trim();
    if (trimmed == null || trimmed.isEmpty) return '';
    final parts = trimmed.split(',');
    final normalized = parts.map((part) {
      final value = part.trim();
      return value.isEmpty ? 'null' : value;
    }).join(',');
    return '&methodSettings=${Uri.encodeQueryComponent(normalized)}';
  }

  List<Map<String, dynamic>> _normalizeMonth(List<dynamic> raw) {
    return raw.map((entry) {
      final map = entry as Map<String, dynamic>;
      final date = map['date'] as Map<String, dynamic>? ?? {};
      final gregorian = date['gregorian'] as Map<String, dynamic>? ?? {};
      final hijri = date['hijri'] as Map<String, dynamic>? ?? {};
      final hijriMonth = hijri['month'] as Map<String, dynamic>? ?? {};
      return {
        'gregorian': {
          'day': gregorian['day']?.toString() ?? '',
        },
        'hijri': {
          'day': hijri['day']?.toString() ?? '',
          'month': {
            'en': hijriMonth['en']?.toString() ?? '',
          },
          'year': hijri['year']?.toString() ?? '',
          'holidays': (hijri['holidays'] as List<dynamic>?) ?? const [],
        },
      };
    }).toList();
  }
}

extension _FirstOrNull<E> on List<E> {
  E? get firstOrNull => isEmpty ? null : first;
}

