package com.taqwapath.taqwapath_mobile.adhan

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/**
 * Re-syncs Adhan alarms after reboot, app update, time changes, and exact-alarm permission changes.
 */
class AdhanBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: Intent.ACTION_BOOT_COMPLETED
        when (action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> {
                restoreStoredAlarms(context, action)
            }
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_USER_UNLOCKED -> {
                Log.i(TAG, "Received resync signal action=$action")
            }
            else -> {
                Log.i(TAG, "Ignoring unsupported action=$action")
                return
            }
        }

        AdhanAlarmWorkScheduler.ensureScheduled(context)
        if (AdhanStorage.isUserUnlocked(context)) {
            AdhanAlarmWorkScheduler.enqueueImmediate(
                context = context,
                reason = action,
                replace = true,
            )
        } else {
            Log.i(TAG, "User locked; deferred top-up action=$action")
        }
    }

    private fun restoreStoredAlarms(
        context: Context,
        action: String,
    ) {
        val now = System.currentTimeMillis()
        val specs = AdhanAlarmStore.loadAll(context)
        var restoredCount = 0
        for (spec in specs) {
            if (spec.timeMillis < now - 60_000L) {
                AdhanAlarmStore.remove(context, spec.id)
                AdhanReliabilityStore.clear(context, spec.id)
                continue
            }
            if (AdhanReliabilityStore.isDelivered(context, spec.id, spec.timeMillis)) {
                AdhanAlarmStore.remove(context, spec.id)
                continue
            }
            AdhanAlarmScheduler.schedule(context, spec)
            restoredCount += 1
        }
        AdhanAlarmStore.prunePast(context, now)
        Log.i(TAG, "Restored stored alarms action=$action count=$restoredCount")
    }

    companion object {
        private const val TAG = "TaqwaAdhan"
    }
}
