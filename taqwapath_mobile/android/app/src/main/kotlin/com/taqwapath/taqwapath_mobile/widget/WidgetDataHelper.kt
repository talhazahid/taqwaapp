package com.taqwapath.taqwapath_mobile.widget

import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.appwidget.AppWidgetManager
import org.json.JSONObject

object WidgetDataHelper {
    private const val PREFS_NAME = "FlutterSharedPreferences"
    // Flutter SharedPreferences adds "flutter." prefix to all keys
    private const val KEY_PAYLOAD = "flutter.taqwa.widget.payload"

    fun savePrayerData(context: Context, data: String) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_PAYLOAD, data).apply()
        refreshWidgets(context)
    }

    fun getPrayerPayload(context: Context): JSONObject? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_PAYLOAD, null) ?: return null
        return try {
            JSONObject(raw)
        } catch (ex: Exception) {
            null
        }
    }

    fun refreshWidgets(context: Context) {
        val nextIntent = Intent(context, NextPrayerWidgetProvider::class.java).apply {
            action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
        }
        context.sendBroadcast(nextIntent)

        val allIntent = Intent(context, AllPrayerTimesWidgetProvider::class.java).apply {
            action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
        }
        context.sendBroadcast(allIntent)
    }
}
