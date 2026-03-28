package com.taqwapath.taqwapath_mobile.adhan

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class AdhanAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AdhanAlarmDispatcher.handleAlarm(context, intent, source = "scheduled_alarm")
    }
}
