import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  Map<String, dynamic>? _calendarData;
  int _month = DateTime.now().month;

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

    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          onPressed: _goPreviousMonth,
        ),
        Expanded(
          child: Center(
            child: Text(
              '${monthNames[_month - 1]} 2026',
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
          onPressed: _goNextMonth,
        ),
      ],
    );
  }

  Widget _buildCalendarGrid(BuildContext context, Map<String, dynamic> data) {
    final monthData = (data[_month.toString()] as List<dynamic>?) ?? [];
    final today = DateTime.now();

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

      final isToday = today.year == 2026 && today.month == _month && today.day == day;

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
          Text(
            day.toString(),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: isToday ? AppColors.teal : AppColors.ink,
            ),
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
}

extension _FirstOrNull<E> on List<E> {
  E? get firstOrNull => isEmpty ? null : first;
}

