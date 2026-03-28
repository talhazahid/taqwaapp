package com.taqwapath.taqwapath_mobile.adhan

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Runs shortly after the main alarm time to verify that the Adhan notification was delivered.
 * If delivery didn't happen (e.g., main alarm/service start was throttled), we re-trigger it.
 */
class AdhanFallbackReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AdhanAlarmDispatcher.handleAlarm(context, intent, source = "fallback_check")
    }
}

