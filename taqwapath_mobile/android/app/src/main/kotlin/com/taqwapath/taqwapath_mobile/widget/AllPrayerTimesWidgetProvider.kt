package com.taqwapath.taqwapath_mobile.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.widget.RemoteViews
import com.taqwapath.taqwapath_mobile.MainActivity
import com.taqwapath.taqwapath_mobile.R

class AllPrayerTimesWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val ACTION_PERIODIC_UPDATE =
            "com.taqwapath.widget.action.PERIODIC_ALL_PRAYER_UPDATE"
        private const val UPDATE_INTERVAL = 30 * 60 * 1000L

        private val ROW_IDS = mapOf(
            "Fajr" to R.id.row_fajr,
            "Dhuhr" to R.id.row_dhuhr,
            "Asr" to R.id.row_asr,
            "Maghrib" to R.id.row_maghrib,
            "Isha" to R.id.row_isha,
        )

        private val LABEL_IDS = mapOf(
            "Fajr" to R.id.label_fajr,
            "Dhuhr" to R.id.label_dhuhr,
            "Asr" to R.id.label_asr,
            "Maghrib" to R.id.label_maghrib,
            "Isha" to R.id.label_isha,
        )

        private val TIME_IDS = mapOf(
            "Fajr" to R.id.time_fajr,
            "Dhuhr" to R.id.time_dhuhr,
            "Asr" to R.id.time_asr,
            "Maghrib" to R.id.time_maghrib,
            "Isha" to R.id.time_isha,
        )

        private val DEFAULT_TEXT_COLOR = Color.parseColor("#1D1A16")
        private val HIGHLIGHT_TEXT_COLOR = Color.parseColor("#1F6A55")
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        schedulePeriodicUpdate(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        cancelPeriodicUpdate(context)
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
        schedulePeriodicUpdate(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_PERIODIC_UPDATE,
            AppWidgetManager.ACTION_APPWIDGET_UPDATE,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED -> {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(
                    ComponentName(context, AllPrayerTimesWidgetProvider::class.java)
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
        val payloadJson = WidgetDataHelper.getPrayerPayload(context)
        val payload = payloadJson?.let { PrayerWidgetPayload.from(it) }

        val views = if (payload != null) {
            buildRemoteViews(context, payload, payload.nextPrayer.name)
        } else {
            buildPlaceholderViews(context)
        }

        appWidgetIds.forEach { id ->
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    private fun buildPlaceholderViews(context: Context): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.all_prayer_widget)
        views.setTextViewText(R.id.widget_gregorian, "Tap to open TaqwaPath")
        views.setTextViewText(R.id.widget_hijri, "")
        views.setTextViewText(R.id.widget_location, "")

        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(WidgetConstants.EXTRA_WIDGET_TARGET, WidgetConstants.TARGET_SALAH)
        }
        val pending = PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        views.setOnClickPendingIntent(R.id.widget_root, pending)

        // Show placeholder times
        listOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha").forEach { name ->
            val labelId = LABEL_IDS[name] ?: return@forEach
            val timeId = TIME_IDS[name] ?: return@forEach
            val rowId = ROW_IDS[name] ?: return@forEach
            views.setTextViewText(labelId, name)
            views.setTextViewText(timeId, "--:--")
            views.setInt(rowId, "setBackgroundResource", R.drawable.prayer_row_default)
            views.setTextColor(labelId, DEFAULT_TEXT_COLOR)
            views.setTextColor(timeId, DEFAULT_TEXT_COLOR)
        }
        return views
    }

    private fun buildRemoteViews(
        context: Context,
        payload: PrayerWidgetPayload,
        nextName: String,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.all_prayer_widget)
        views.setTextViewText(R.id.widget_gregorian, payload.dateLabels.gregorian)
        views.setTextViewText(R.id.widget_hijri, payload.dateLabels.hijri)
        views.setTextViewText(R.id.widget_location, payload.location)
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(WidgetConstants.EXTRA_WIDGET_TARGET, WidgetConstants.TARGET_SALAH)
        }
        val pending = PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        views.setOnClickPendingIntent(R.id.widget_root, pending)

        payload.order.forEach { name ->
            if (!ROW_IDS.containsKey(name)) return@forEach
            val rowId = ROW_IDS[name]!!
            val labelId = LABEL_IDS[name]!!
            val timeId = TIME_IDS[name]!!
            views.setTextViewText(labelId, name)
            val timeText = payload.times[name]?.let {
                PrayerWidgetFormatter.formatTime(it)
            } ?: "--:--"
            views.setTextViewText(timeId, timeText)
            if (name == nextName) {
                views.setInt(rowId, "setBackgroundResource", R.drawable.prayer_row_highlight)
                views.setTextColor(labelId, HIGHLIGHT_TEXT_COLOR)
                views.setTextColor(timeId, HIGHLIGHT_TEXT_COLOR)
            } else {
                views.setInt(rowId, "setBackgroundResource", R.drawable.prayer_row_default)
                views.setTextColor(labelId, DEFAULT_TEXT_COLOR)
                views.setTextColor(timeId, DEFAULT_TEXT_COLOR)
            }
        }
        return views
    }

    private fun schedulePeriodicUpdate(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pending = createPeriodicPendingIntent(context)
        alarmManager.setInexactRepeating(
            AlarmManager.RTC_WAKEUP,
            System.currentTimeMillis() + UPDATE_INTERVAL,
            UPDATE_INTERVAL,
            pending,
        )
    }

    private fun cancelPeriodicUpdate(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pending = createPeriodicPendingIntent(context)
        alarmManager.cancel(pending)
    }

    private fun createPeriodicPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, AllPrayerTimesWidgetProvider::class.java).apply {
            action = ACTION_PERIODIC_UPDATE
        }
        return PendingIntent.getBroadcast(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
