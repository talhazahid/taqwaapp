package com.taqwapath.taqwapath_mobile.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.SystemClock
import android.widget.RemoteViews
import com.taqwapath.taqwapath_mobile.MainActivity
import com.taqwapath.taqwapath_mobile.R
import java.time.Duration
import java.time.ZonedDateTime

/**
 * Single 4x1 prayer widget provider.
 *
 * Note: despite the historical class name, this provider now renders a compact widget.
 */
class AllPrayerTimesWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val ACTION_WIDGET_TICK =
            "com.taqwapath.widget.action.PRAYER_WIDGET_TICK"

        private const val COUNTDOWN_REQUEST_CODE = 101
        private const val LAUNCH_REQUEST_CODE = 201
        private const val CONFIG_REQUEST_CODE_BASE = 3010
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

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        appWidgetIds.forEach { id ->
            PrayerWidgetPrefs.clear(context, id)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_WIDGET_TICK,
            WidgetConstants.ACTION_REFRESH_WIDGETS,
            AppWidgetManager.ACTION_APPWIDGET_UPDATE,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED -> {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(
                    ComponentName(context, AllPrayerTimesWidgetProvider::class.java),
                )
                if (ids.isNotEmpty()) {
                    updateWidgets(context, manager, ids)
                }
            }
        }
    }

    private fun updateWidgets(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val payload =
            WidgetDataHelper.getPrayerPayload(context)?.let { PrayerWidgetPayload.from(it) }
                ?: WidgetDataHelper.getCachedPrayerData(context)?.let { PrayerWidgetPayload.fromCached(it) }

        if (payload == null) {
            scheduleRetryTick(context)
        }

        appWidgetIds.forEach { id ->
            val views = if (payload != null) {
                buildRemoteViews(context, id, payload)
            } else {
                buildPlaceholderViews(context, id)
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    private fun buildPlaceholderViews(context: Context, appWidgetId: Int): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.all_prayer_widget)
        views.setTextViewText(R.id.widget_location, "Tap to open TaqwaPath")
        views.setTextViewText(R.id.widget_next_prayer, "Open app")
        views.setTextViewText(R.id.widget_next_time, "")
        views.setViewVisibility(R.id.widget_countdown_prefix, android.view.View.GONE)

        // Stop any previous ticking countdown from a prior RemoteViews update.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            views.setChronometerCountDown(R.id.widget_countdown_value, false)
        }
        views.setChronometer(R.id.widget_countdown_value, SystemClock.elapsedRealtime(), "%s", false)
        views.setTextViewText(R.id.widget_countdown_value, "--:--:--")

        views.setOnClickPendingIntent(R.id.widget_root, createLaunchPendingIntent(context))
        views.setOnClickPendingIntent(
            R.id.widget_settings,
            createConfigPendingIntent(context, appWidgetId),
        )
        applyWidgetStyle(context, appWidgetId, views)
        return views
    }

    private fun buildRemoteViews(
        context: Context,
        appWidgetId: Int,
        payload: PrayerWidgetPayload,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.all_prayer_widget)

        views.setTextViewText(R.id.widget_location, payload.location.ifEmpty { "TaqwaPath" })

        val displayName = PrayerWidgetFormatter.formatPrayerName(
            payload.nextPrayer.name,
            payload.nextPrayer.time,
        )
        views.setTextViewText(R.id.widget_next_prayer, displayName)
        views.setTextViewText(
            R.id.widget_next_time,
            PrayerWidgetFormatter.formatTime(payload.nextPrayer.time),
        )

        val now = ZonedDateTime.now(payload.nextPrayer.time.zone)
        val remainingMillis =
            Duration.between(now, payload.nextPrayer.time).toMillis().coerceAtLeast(0L)
        // Keep countdown deterministic and never negative, even if tick broadcasts are delayed.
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
        views.setViewVisibility(R.id.widget_countdown_prefix, android.view.View.VISIBLE)

        views.setOnClickPendingIntent(R.id.widget_root, createLaunchPendingIntent(context))
        views.setOnClickPendingIntent(
            R.id.widget_settings,
            createConfigPendingIntent(context, appWidgetId),
        )
        applyWidgetStyle(context, appWidgetId, views)

        scheduleNextTick(context, payload.nextPrayer.time)
        return views
    }

    private fun createLaunchPendingIntent(context: Context): PendingIntent {
        val immutableFlag = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_IMMUTABLE
        } else {
            0
        }
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(WidgetConstants.EXTRA_WIDGET_TARGET, WidgetConstants.TARGET_SALAH)
        }
        return PendingIntent.getActivity(
            context,
            LAUNCH_REQUEST_CODE,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or immutableFlag,
        )
    }

    private fun createConfigPendingIntent(context: Context, appWidgetId: Int): PendingIntent {
        val immutableFlag = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_IMMUTABLE
        } else {
            0
        }

        val intent = Intent(context, PrayerWidgetConfigActivity::class.java).apply {
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            action = "com.taqwapath.widget.action.CONFIGURE_$appWidgetId"
        }

        return PendingIntent.getActivity(
            context,
            CONFIG_REQUEST_CODE_BASE + appWidgetId,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or immutableFlag,
        )
    }

    private fun applyWidgetStyle(context: Context, appWidgetId: Int, views: RemoteViews) {
        val style = PrayerWidgetPrefs.getStyle(context, appWidgetId)
        if (!style.configured) {
            // Still tint the settings icon so it remains visible on the default background.
            views.setInt(R.id.widget_settings, "setColorFilter", 0xFF6D6458.toInt())
            return
        }

        val (effectiveBg, effectiveText) = if (style.dayNightMode) {
            val isNight =
                (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                    Configuration.UI_MODE_NIGHT_YES
            val bg = if (isNight) PrayerWidgetPrefs.BG_BLACK else PrayerWidgetPrefs.BG_WHITE
            val text = if (isNight) PrayerWidgetPrefs.TEXT_WHITE else PrayerWidgetPrefs.TEXT_BLACK
            bg to text
        } else {
            style.background to style.textColor
        }

        val backgroundRes = resolveBackgroundDrawable(effectiveBg, style.transparency)
        views.setInt(R.id.widget_card, "setBackgroundResource", backgroundRes)

        val primaryTextColor =
            if (effectiveText == PrayerWidgetPrefs.TEXT_WHITE) 0xFFFFFFFF.toInt() else 0xFF000000.toInt()
        val secondaryTextColor =
            if (effectiveText == PrayerWidgetPrefs.TEXT_WHITE) 0xB3FFFFFF.toInt() else 0xB3000000.toInt()

        views.setTextColor(R.id.widget_location, secondaryTextColor)
        views.setTextColor(R.id.widget_next_prayer, primaryTextColor)
        views.setTextColor(R.id.widget_next_time, primaryTextColor)
        views.setTextColor(R.id.widget_countdown_prefix, primaryTextColor)
        views.setTextColor(R.id.widget_countdown_value, primaryTextColor)
        views.setInt(R.id.widget_settings, "setColorFilter", secondaryTextColor)
    }

    private fun resolveBackgroundDrawable(background: Int, transparency: Int): Int {
        val t = when (transparency) {
            0, 20, 40, 60, 80, 100 -> transparency
            else -> 0
        }

        return when (background) {
            PrayerWidgetPrefs.BG_BLACK -> when (t) {
                20 -> R.drawable.widget_bg_black_20
                40 -> R.drawable.widget_bg_black_40
                60 -> R.drawable.widget_bg_black_60
                80 -> R.drawable.widget_bg_black_80
                100 -> R.drawable.widget_bg_black_100
                else -> R.drawable.widget_bg_black_0
            }
            else -> when (t) {
                20 -> R.drawable.widget_bg_white_20
                40 -> R.drawable.widget_bg_white_40
                60 -> R.drawable.widget_bg_white_60
                80 -> R.drawable.widget_bg_white_80
                100 -> R.drawable.widget_bg_white_100
                else -> R.drawable.widget_bg_white_0
            }
        }
    }

    private fun scheduleNextTick(context: Context, nextTime: ZonedDateTime) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val now = ZonedDateTime.now(nextTime.zone)
        val remainingMillis = Duration.between(now, nextTime).toMillis()

        // Keep battery usage low while far away, then increase refresh frequency near the
        // boundary so the widget flips to the next prayer quickly and avoids negative countdown UI.
        val intervalMillis = when {
            remainingMillis <= 0L -> 3_000L
            remainingMillis <= Duration.ofMinutes(2).toMillis() -> 5_000L
            remainingMillis <= Duration.ofMinutes(15).toMillis() -> 15_000L
            remainingMillis <= Duration.ofHours(2).toMillis() -> 60_000L
            else -> 5 * 60_000L
        }

        val safeTriggerAt = System.currentTimeMillis() + intervalMillis
        val pending = createCountdownPendingIntent(context)

        // Use exact alarms only for the final 2 minutes before prayer time (when available).
        // If exact alarms are not available, fall back to frequent inexact ticks.
        val canScheduleExact =
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S || alarmManager.canScheduleExactAlarms()
        val useExact = canScheduleExact && remainingMillis <= Duration.ofMinutes(2).toMillis()
        scheduleAlarm(
            context,
            safeTriggerAt,
            pending,
            exact = useExact,
            wakeUp = remainingMillis <= Duration.ofMinutes(2).toMillis(),
        )
    }

    private fun scheduleRetryTick(context: Context) {
        val triggerAt = System.currentTimeMillis() + 60_000L
        scheduleAlarm(
            context,
            triggerAt,
            createCountdownPendingIntent(context),
            exact = false,
            wakeUp = false,
        )
    }

    private fun scheduleAlarm(
        context: Context,
        triggerAtMillis: Long,
        pendingIntent: PendingIntent,
        exact: Boolean,
        wakeUp: Boolean,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val type = if (wakeUp) AlarmManager.RTC_WAKEUP else AlarmManager.RTC
        try {
            when {
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.M -> {
                    if (exact) {
                        alarmManager.setExactAndAllowWhileIdle(
                            type,
                            triggerAtMillis,
                            pendingIntent,
                        )
                    } else if (wakeUp) {
                        // Near prayer boundaries we still wake while idle to reduce stale countdown
                        // windows when exact alarms are unavailable.
                        alarmManager.setAndAllowWhileIdle(type, triggerAtMillis, pendingIntent)
                    } else {
                        // For regular widget ticks, avoid while-idle quotas that can delay refreshes
                        // by several minutes and make countdown rollover look stale.
                        alarmManager.set(type, triggerAtMillis, pendingIntent)
                    }
                }
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.KITKAT -> {
                    if (exact) {
                        alarmManager.setExact(type, triggerAtMillis, pendingIntent)
                    } else {
                        alarmManager.set(type, triggerAtMillis, pendingIntent)
                    }
                }
                else -> alarmManager.set(type, triggerAtMillis, pendingIntent)
            }
        } catch (_: SecurityException) {
            alarmManager.set(type, triggerAtMillis, pendingIntent)
        } catch (_: Exception) {
            // Defensive: avoid crashes if OEM AlarmManager implementation throws unexpectedly.
        }
    }

    private fun cancelCountdown(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        alarmManager.cancel(createCountdownPendingIntent(context))
    }

    private fun createCountdownPendingIntent(context: Context): PendingIntent {
        val immutableFlag = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_IMMUTABLE
        } else {
            0
        }
        val intent = Intent(context, AllPrayerTimesWidgetProvider::class.java).apply {
            action = ACTION_WIDGET_TICK
        }
        return PendingIntent.getBroadcast(
            context,
            COUNTDOWN_REQUEST_CODE,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or immutableFlag,
        )
    }

}
