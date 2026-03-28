package com.taqwapath.taqwapath_mobile.widget

import android.content.Context

object PrayerWidgetPrefs {
    private const val PREFS_NAME = "PrayerWidgetPrefs"

    const val BG_BLACK = 0
    const val BG_WHITE = 1

    const val TEXT_BLACK = 0
    const val TEXT_WHITE = 1

    data class Style(
        val configured: Boolean,
        val dayNightMode: Boolean,
        val background: Int,
        val textColor: Int,
        val transparency: Int, // 0,20,40,60,80,100 (%)
    )

    fun getStyle(context: Context, appWidgetId: Int): Style {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val configured = prefs.getBoolean(key(appWidgetId, "configured"), false)
        val dayNight = prefs.getBoolean(key(appWidgetId, "dayNight"), false)
        val background = prefs.getInt(key(appWidgetId, "bg"), BG_WHITE)
        val textColor = prefs.getInt(key(appWidgetId, "text"), TEXT_BLACK)
        val transparency = normalizeTransparency(prefs.getInt(key(appWidgetId, "transparency"), 0))
        return Style(
            configured = configured,
            dayNightMode = dayNight,
            background = background,
            textColor = textColor,
            transparency = transparency,
        )
    }

    fun saveStyle(context: Context, appWidgetId: Int, style: Style) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putBoolean(key(appWidgetId, "configured"), true)
            .putBoolean(key(appWidgetId, "dayNight"), style.dayNightMode)
            .putInt(key(appWidgetId, "bg"), style.background)
            .putInt(key(appWidgetId, "text"), style.textColor)
            .putInt(key(appWidgetId, "transparency"), normalizeTransparency(style.transparency))
            .apply()
    }

    fun clear(context: Context, appWidgetId: Int) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .remove(key(appWidgetId, "configured"))
            .remove(key(appWidgetId, "dayNight"))
            .remove(key(appWidgetId, "bg"))
            .remove(key(appWidgetId, "text"))
            .remove(key(appWidgetId, "transparency"))
            .apply()
    }

    private fun key(appWidgetId: Int, suffix: String): String {
        return "widget_${appWidgetId}_$suffix"
    }

    private fun normalizeTransparency(value: Int): Int {
        return when (value) {
            0, 20, 40, 60, 80, 100 -> value
            else -> {
                val clamped = value.coerceIn(0, 100)
                // Snap to the nearest supported bucket.
                val buckets = intArrayOf(0, 20, 40, 60, 80, 100)
                var best = 0
                var bestDiff = Int.MAX_VALUE
                for (b in buckets) {
                    val d = kotlin.math.abs(clamped - b)
                    if (d < bestDiff) {
                        best = b
                        bestDiff = d
                    }
                }
                best
            }
        }
    }
}

