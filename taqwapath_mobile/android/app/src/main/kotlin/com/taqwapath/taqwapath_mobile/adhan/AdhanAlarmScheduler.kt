package com.taqwapath.taqwapath_mobile.adhan

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import com.taqwapath.taqwapath_mobile.MainActivity

object AdhanAlarmScheduler {
    private const val TAG = "TaqwaAdhan"
    private const val FALLBACK_REQUEST_CODE_OFFSET = 100_000
    private const val ALARM_CLOCK_SHOW_REQUEST_CODE_OFFSET = 200_000
    // Layered fallback checks: fast retry + medium + late safety net.
    private val FALLBACK_DELAYS_MS = longArrayOf(20_000L, 90_000L, 180_000L)

    fun schedule(context: Context, spec: AdhanAlarmSpec) {
        if (spec.id <= 0 || spec.timeMillis <= 0L) return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val exactAllowed = canScheduleExactAlarms(alarmManager)

        // Persist schedule for boot restore + delivery de-dup.
        AdhanAlarmStore.upsert(context, spec)
        AdhanReliabilityStore.markScheduled(context, spec.id, spec.timeMillis)

        // Main alarm at T.
        val mainIntent = Intent(context, AdhanAlarmReceiver::class.java).apply {
            putExtra(AdhanAlarmPlugin.EXTRA_ID, spec.id)
            putExtra(AdhanAlarmPlugin.EXTRA_TIME_MILLIS, spec.timeMillis)
            putExtra(AdhanAlarmPlugin.EXTRA_PAYLOAD, spec.payload)
            putExtra(AdhanAlarmPlugin.EXTRA_TITLE, spec.title)
            putExtra(AdhanAlarmPlugin.EXTRA_BODY, spec.body)
            putExtra(AdhanAlarmPlugin.EXTRA_SOUND, spec.soundKey)
            putExtra(AdhanAlarmPlugin.EXTRA_VIBRATE_ONLY, spec.vibrateOnly)
            putExtra(AdhanAlarmPlugin.EXTRA_VIBRATE_WITH_SOUND, spec.vibrateWithSound)
            putExtra(AdhanAlarmPlugin.EXTRA_BYPASS_SILENT, spec.bypassSilent)
            putExtra(AdhanAlarmPlugin.EXTRA_AS_ALARM, spec.asAlarm)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val mainPending = PendingIntent.getBroadcast(context, spec.id, mainIntent, flags)

        // "as alarm" remains user-controlled, but if exact alarms are unavailable we force
        // AlarmClock mode to preserve trigger reliability.
        val useAlarmClock = spec.asAlarm || !exactAllowed
        val usedAlarmClock = if (useAlarmClock) {
            scheduleAsAlarmClock(context, alarmManager, spec, mainPending)
        } else {
            false
        }
        if (!usedAlarmClock) {
            scheduleBestEffort(
                alarmManager = alarmManager,
                timeMillis = spec.timeMillis,
                operation = mainPending,
                preferExact = exactAllowed,
            )
        }

        for ((index, delayMs) in FALLBACK_DELAYS_MS.withIndex()) {
            val fallbackIntent = buildFallbackIntent(context, spec, index)
            val fallbackPending = PendingIntent.getBroadcast(
                context,
                fallbackRequestCode(spec.id, index),
                fallbackIntent,
                flags,
            )
            scheduleBestEffort(
                alarmManager = alarmManager,
                timeMillis = spec.timeMillis + delayMs,
                operation = fallbackPending,
                preferExact = exactAllowed,
            )
        }

        Log.i(
            TAG,
            "Scheduled Adhan id=${spec.id} at=${spec.timeMillis} " +
                "asAlarm=${spec.asAlarm} usedAlarmClock=$usedAlarmClock " +
                "exactAllowed=$exactAllowed fallbackChecks=${FALLBACK_DELAYS_MS.size}",
        )
    }

    fun cancel(context: Context, id: Int) {
        if (id <= 0) return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

        val intent = Intent(context, AdhanAlarmReceiver::class.java)
        val mainPending = PendingIntent.getBroadcast(context, id, intent, flags)
        alarmManager.cancel(mainPending)
        mainPending.cancel()

        val showIntent = Intent(context, MainActivity::class.java)
        val showPending = PendingIntent.getActivity(
            context,
            id + ALARM_CLOCK_SHOW_REQUEST_CODE_OFFSET,
            showIntent,
            flags,
        )
        showPending.cancel()

        for (index in FALLBACK_DELAYS_MS.indices) {
            val fallbackIntent = Intent(context, AdhanFallbackReceiver::class.java).apply {
                action = fallbackAction(index)
            }
            val fallbackPending = PendingIntent.getBroadcast(
                context,
                fallbackRequestCode(id, index),
                fallbackIntent,
                flags,
            )
            alarmManager.cancel(fallbackPending)
            fallbackPending.cancel()
        }

        AdhanAlarmStore.remove(context, id)
        AdhanReliabilityStore.clear(context, id)
    }

    private fun scheduleAsAlarmClock(
        context: Context,
        alarmManager: AlarmManager,
        spec: AdhanAlarmSpec,
        operation: PendingIntent,
    ): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) return false
        return try {
            val showIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("payload", spec.payload)
            }
            val showPending = PendingIntent.getActivity(
                context,
                spec.id + ALARM_CLOCK_SHOW_REQUEST_CODE_OFFSET,
                showIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val clockInfo = AlarmManager.AlarmClockInfo(spec.timeMillis, showPending)
            alarmManager.setAlarmClock(clockInfo, operation)
            true
        } catch (t: Throwable) {
            Log.w(TAG, "setAlarmClock failed for id=${spec.id}", t)
            false
        }
    }

    private fun scheduleBestEffort(
        alarmManager: AlarmManager,
        timeMillis: Long,
        operation: PendingIntent,
        preferExact: Boolean,
    ) {
        if (timeMillis <= 0L) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            if (preferExact) {
                try {
                    alarmManager.setExactAndAllowWhileIdle(
                        AlarmManager.RTC_WAKEUP,
                        timeMillis,
                        operation,
                    )
                    return
                } catch (_: Throwable) {
                    // Fall through.
                }
            }
            try {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timeMillis, operation)
                return
            } catch (_: Throwable) {
                // Fall through.
            }
        } else {
            try {
                alarmManager.setExact(AlarmManager.RTC_WAKEUP, timeMillis, operation)
                return
            } catch (_: Throwable) {
                // Fall through.
            }
        }
        alarmManager.set(AlarmManager.RTC_WAKEUP, timeMillis, operation)
    }

    private fun canScheduleExactAlarms(alarmManager: AlarmManager): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return try {
            alarmManager.canScheduleExactAlarms()
        } catch (_: Throwable) {
            false
        }
    }

    private fun buildFallbackIntent(
        context: Context,
        spec: AdhanAlarmSpec,
        index: Int,
    ): Intent {
        return Intent(context, AdhanFallbackReceiver::class.java).apply {
            action = fallbackAction(index)
            putExtra(AdhanAlarmPlugin.EXTRA_ID, spec.id)
            putExtra(AdhanAlarmPlugin.EXTRA_TIME_MILLIS, spec.timeMillis)
            putExtra(AdhanAlarmPlugin.EXTRA_PAYLOAD, spec.payload)
            putExtra(AdhanAlarmPlugin.EXTRA_TITLE, spec.title)
            putExtra(AdhanAlarmPlugin.EXTRA_BODY, spec.body)
            putExtra(AdhanAlarmPlugin.EXTRA_SOUND, spec.soundKey)
            putExtra(AdhanAlarmPlugin.EXTRA_VIBRATE_ONLY, spec.vibrateOnly)
            putExtra(AdhanAlarmPlugin.EXTRA_VIBRATE_WITH_SOUND, spec.vibrateWithSound)
            putExtra(AdhanAlarmPlugin.EXTRA_BYPASS_SILENT, spec.bypassSilent)
            putExtra(AdhanAlarmPlugin.EXTRA_AS_ALARM, spec.asAlarm)
        }
    }

    private fun fallbackAction(index: Int): String {
        return "com.taqwapath.adhan.FALLBACK_$index"
    }

    private fun fallbackRequestCode(id: Int, index: Int): Int {
        val computed = FALLBACK_REQUEST_CODE_OFFSET.toLong() + (id.toLong() * 10L) + index.toLong()
        if (computed in 1..Int.MAX_VALUE.toLong()) {
            return computed.toInt()
        }
        return id + FALLBACK_REQUEST_CODE_OFFSET + index
    }
}
