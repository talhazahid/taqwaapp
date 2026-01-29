import 'package:workmanager/workmanager.dart';

import 'notification_service.dart';
import 'prayer_service.dart';
import 'widget_service.dart';

const String prayerRefreshTask = 'taqwa.prayer.refresh';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    await NotificationService.initialize(requestPermissions: false);
    try {
      final service = PrayerService();
      final settings = await service.loadSettings();
      PrayerData? data;
      try {
        data = await service.fetchPrayerTimes(settings: settings);
        await service.ensureYearlyCache(settings: settings, data: data);
      } catch (_) {
        data = await service.loadCachedPrayerTimes(
          settings: settings,
          allowDifferentYear: true,
        );
        data ??= await service.loadAnyCachedPrayerTimes();
      }

      if (data == null) {
        return false;
      }

      await NotificationService.syncPrayerNotifications(data);
      await WidgetService.cachePrayerPayload(data);
      return true;
    } catch (_) {
      return false;
    }
  });
}

class BackgroundTasks {
  static Future<void> initialize() async {
    await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
    await Workmanager().registerPeriodicTask(
      prayerRefreshTask,
      prayerRefreshTask,
      frequency: const Duration(hours: 24),
      initialDelay: _nextDailyRefreshDelay(),
      constraints: Constraints(),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
    );
  }

  static Duration _nextDailyRefreshDelay() {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day, 0, 30);
    final scheduled = now.isBefore(next) ? next : next.add(const Duration(days: 1));
    return scheduled.difference(now);
  }
}
