package com.taqwapath.taqwapath_mobile.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock
import android.widget.RemoteViews
import com.taqwapath.taqwapath_mobile.MainActivity
import com.taqwapath.taqwapath_mobile.R
import java.time.Duration
import java.time.ZonedDateTime

class NextPrayerWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val ACTION_COUNTDOWN_TICK =
            "com.taqwapath.widget.action.NEXT_PRAYER_TICK"
        private const val COUNTDOWN_REQUEST_CODE = 101
        private const val LAUNCH_REQUEST_CODE = 201
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        if (appWidgetIds.isNotEmpty()) {
            updateWidgets(context, appWidgetManager, appWidgetIds)
        }
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        cancelCountdown(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action
        if (action == ACTION_COUNTDOWN_TICK ||
            action == WidgetConstants.ACTION_REFRESH_WIDGETS ||
            action == AppWidgetManager.ACTION_APPWIDGET_UPDATE ||
            action == Intent.ACTION_TIME_CHANGED ||
            action == Intent.ACTION_TIMEZONE_CHANGED ||
            action == Intent.ACTION_DATE_CHANGED
        ) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, NextPrayerWidgetProvider::class.java),
            )
            if (ids.isNotEmpty()) {
                updateWidgets(context, manager, ids)
            }
        }
    }

    private fun updateWidgets(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val payloadJson = WidgetDataHelper.getPrayerPayload(context)
        val payload = payloadJson?.let { PrayerWidgetPayload.from(it) }

        val views = if (payload != null) {
            buildRemoteViews(context, payload)
        } else {
            buildPlaceholderViews(context)
        }

        appWidgetIds.forEach { id ->
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    private fun buildPlaceholderViews(context: Context): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.next_prayer_widget)
        views.setTextViewText(R.id.widget_next_label, "Next prayer")
        views.setTextViewText(R.id.widget_next_prayer, "Open app")
        views.setTextViewText(R.id.widget_next_time, "to load")
        views.setTextViewText(R.id.widget_gregorian, "Tap to open TaqwaPath")
        views.setTextViewText(R.id.widget_hijri, "")
        views.setTextViewText(R.id.widget_location, "")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            views.setChronometerCountDown(R.id.widget_countdown_value, false)
        }
        views.setChronometer(
            R.id.widget_countdown_value,
            SystemClock.elapsedRealtime(),
            "%s",
            false,
        )
        views.setTextViewText(R.id.widget_countdown_value, "--:--:--")

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(WidgetConstants.EXTRA_WIDGET_TARGET, WidgetConstants.TARGET_NEXT)
        }
        val pendingLaunch = PendingIntent.getActivity(
            context,
            LAUNCH_REQUEST_CODE,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        views.setOnClickPendingIntent(R.id.widget_root, pendingLaunch)
        return views
    }

    private fun buildRemoteViews(
        context: Context,
        payload: PrayerWidgetPayload,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.next_prayer_widget)
        views.setTextViewText(R.id.widget_next_label, "Next prayer")
        val displayName = PrayerWidgetFormatter.formatPrayerName(
            payload.nextPrayer.name,
            payload.nextPrayer.time,
        )
        views.setTextViewText(R.id.widget_next_prayer, displayName)
        views.setTextViewText(
            R.id.widget_next_time,
            PrayerWidgetFormatter.formatTime(payload.nextPrayer.time),
        )
        views.setTextViewText(R.id.widget_gregorian, payload.dateLabels.gregorian)
        views.setTextViewText(R.id.widget_hijri, payload.dateLabels.hijri)
        views.setTextViewText(R.id.widget_location, payload.location)

        val remainingMillis =
            Duration.between(ZonedDateTime.now(payload.nextPrayer.time.zone), payload.nextPrayer.time)
                .toMillis()
                .coerceAtLeast(0L)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            views.setChronometerCountDown(R.id.widget_countdown_value, true)
            views.setChronometer(
                R.id.widget_countdown_value,
                SystemClock.elapsedRealtime() + remainingMillis,
                "%s",
                true,
            )
        } else {
            views.setChronometer(
                R.id.widget_countdown_value,
                SystemClock.elapsedRealtime(),
                "%s",
                false,
            )
            views.setTextViewText(
                R.id.widget_countdown_value,
                PrayerWidgetFormatter.formatCountdown(Duration.ofMillis(remainingMillis)),
            )
        }

        val launchIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(WidgetConstants.EXTRA_WIDGET_TARGET, WidgetConstants.TARGET_NEXT)
        }
        val pendingLaunch = PendingIntent.getActivity(
            context,
            LAUNCH_REQUEST_CODE,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        views.setOnClickPendingIntent(R.id.widget_root, pendingLaunch)

        scheduleNextTick(context, payload.nextPrayer.time)
        return views
    }

    private fun scheduleNextTick(context: Context, nextTime: ZonedDateTime) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val remaining = Duration.between(ZonedDateTime.now(), nextTime).seconds
        val interval = when {
            remaining <= 0 -> 3_000L
            remaining <= Duration.ofMinutes(2).seconds -> 5_000L
            remaining <= Duration.ofMinutes(15).seconds -> 15_000L
            else -> 60_000L
        }
        val triggerAt = System.currentTimeMillis() + interval
        val pending = createCountdownPendingIntent(context)
        try {
            // On Android 12+ exact alarms can be user-disabled. Widgets should degrade gracefully.
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
            } else {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, pending)
            }
        } catch (_: SecurityException) {
            alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAt, pending)
        }
    }

    private fun cancelCountdown(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        alarmManager.cancel(createCountdownPendingIntent(context))
    }

    private fun createCountdownPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, NextPrayerWidgetProvider::class.java).apply {
            action = ACTION_COUNTDOWN_TICK
        }
        return PendingIntent.getBroadcast(
            context,
            COUNTDOWN_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
