import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import 'logging_service.dart';
import 'prayer_service.dart';
import 'widget_service.dart';

const String prayerRefreshTask = 'taqwa.prayer.refresh';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    await LoggingService.instance.initialize(
      enableUiHangTracking: false,
      enableLifecycleTracking: false,
      requestStoragePermission: false,
    );
    LoggingService.instance.info(
      'Background task started',
      data: {'task': task},
    );
    try {
      final service = PrayerService();
      final settings = await service.loadSettings();
      PrayerData? data;
      try {
        data = await service.fetchPrayerTimes(settings: settings);
        await service.ensureYearlyCache(settings: settings, data: data);
      } catch (error, stackTrace) {
        LoggingService.instance.warn(
          'Background task fetch failed, falling back to cache',
          error: error,
          stackTrace: stackTrace,
        );
        data = await service.loadCachedPrayerTimes(
          settings: settings,
          allowDifferentYear: true,
        );
        data ??= await service.loadAnyCachedPrayerTimes();
      }

      if (data == null) {
        LoggingService.instance.warn('Background task: no prayer data');
        return false;
      }

      await WidgetService.cachePrayerPayload(data);
      LoggingService.instance.info('Background task completed');
      return true;
    } catch (error, stackTrace) {
      LoggingService.instance.error(
        'Background task failed',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  });
}

class BackgroundTasks {
  static Future<void> initialize() async {
    LoggingService.instance.info('Initializing background tasks');
    await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
    await Workmanager().registerPeriodicTask(
      prayerRefreshTask,
      prayerRefreshTask,
      // Run often enough so when connectivity returns we refresh the cache without requiring app open.
      // WorkManager timing is inexact, but this is only used to refresh cached data (alarms are scheduled natively).
      frequency: const Duration(hours: 6),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
    );
  }
}
