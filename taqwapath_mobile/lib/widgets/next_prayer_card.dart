import 'package:flutter/material.dart';

import '../services/prayer_service.dart';
import '../theme/app_theme.dart';

class NextPrayerCard extends StatelessWidget {
  const NextPrayerCard({
    super.key,
    required this.loading,
    required this.prayerData,
    this.moment,
    this.countdown,
    this.onTap,
  });

  final bool loading;
  final PrayerData? prayerData;
  final PrayerMoment? moment;
  final Duration? countdown;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return _buildCard(
        child: const SizedBox(
          height: 120,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (prayerData == null) {
      return _buildCard(
        child: const SizedBox(
          height: 120,
          child: Center(child: Text('Unable to load prayer times.')),
        ),
      );
    }

    final resolvedMoment =
        moment ?? PrayerService.computeNextMoment(prayerData!.times);
    final resolvedCountdown =
        countdown ?? resolvedMoment.nextTime.difference(DateTime.now());
    final nextTime = PrayerService.formatTime(resolvedMoment.nextTime);
    final nextName = PrayerService.displayPrayerName(
      resolvedMoment.nextName,
      date: resolvedMoment.nextTime,
    );
    final countdownText = PrayerService.formatCountdown(resolvedCountdown);
    final progress = _calculateProgress(resolvedMoment);

    final card = _buildCard(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [
            AppColors.teal.withOpacity(0.15),
            AppColors.gold.withOpacity(0.15),
          ],
        ),
        border: Border.all(color: AppColors.teal.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Next prayer - $nextName',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  letterSpacing: 1,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            nextTime,
            style: Theme.of(context)
                .textTheme
                .displaySmall
                ?.copyWith(fontSize: 18),
          ),
          const SizedBox(height: 2),
          Text(
            'Starts in $countdownText',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: AppColors.inkMuted),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: AppColors.teal.withOpacity(0.15),
              color: AppColors.teal,
            ),
          ),
        ],
      ),
    );

    if (onTap == null) {
      return card;
    }
    return GestureDetector(onTap: onTap, child: card);
  }

  Widget _buildCard({
    required Widget child,
    BoxDecoration? decoration,
    EdgeInsets? padding,
  }) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: decoration ??
          BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withOpacity(0.08),
                blurRadius: 18,
                offset: const Offset(0, 10),
              ),
            ],
          ),
      child: child,
    );
  }

  double _calculateProgress(PrayerMoment moment) {
    final now = DateTime.now();
    final total = moment.nextTime.difference(moment.previousTime).inSeconds;
    if (total <= 0) return 0;
    final elapsed = now.difference(moment.previousTime).inSeconds;
    return (elapsed / total).clamp(0.0, 1.0);
  }
}
