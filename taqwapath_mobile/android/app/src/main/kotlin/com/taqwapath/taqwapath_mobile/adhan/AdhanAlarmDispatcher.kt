package com.taqwapath.taqwapath_mobile.adhan

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.taqwapath.taqwapath_mobile.MainActivity
import com.taqwapath.taqwapath_mobile.R

object AdhanAlarmDispatcher {
    private const val TAG = "TaqwaAdhan"
    private const val LATE_ALARM_WARN_MS = 20_000L

    private const val FALLBACK_VIBRATE_CHANNEL_ID = "prayer_times_vibrate_only"
    private const val FALLBACK_VIBRATE_CHANNEL_NAME = "Salah Times (Vibrate only)"

    fun handleAlarm(
        context: Context,
        intent: Intent,
        source: String,
    ) {
        val extras = intent.extras ?: return
        val id = extras.getInt(AdhanAlarmPlugin.EXTRA_ID, -1)
        if (id <= 0) return

        val scheduledTimeMillis = extras.getLong(AdhanAlarmPlugin.EXTRA_TIME_MILLIS, -1L)
        if (scheduledTimeMillis > 0L) {
            // Ignore stale alarms after a reschedule.
            if (!AdhanReliabilityStore.isExpected(context, id, scheduledTimeMillis)) {
                return
            }
            // If already delivered (main or fallback), don't start again.
            if (AdhanReliabilityStore.isDelivered(context, id, scheduledTimeMillis)) {
                return
            }
            val latenessMs = System.currentTimeMillis() - scheduledTimeMillis
            if (latenessMs > LATE_ALARM_WARN_MS) {
                Log.w(
                    TAG,
                    "Late adhan trigger id=$id source=$source latenessMs=$latenessMs",
                )
            }
        }

        val serviceIntent = Intent(context, AdhanPlaybackService::class.java).apply {
            action = AdhanPlaybackService.ACTION_START
            putExtras(extras)
            putExtra(AdhanAlarmPlugin.EXTRA_SOURCE, source)
        }

        AdhanAlarmWorkScheduler.enqueueImmediate(
            context = context,
            reason = "delivery_$source",
            replace = false,
        )

        try {
            ContextCompat.startForegroundService(context, serviceIntent)
        } catch (t: Throwable) {
            // Some OEMs / Android 12+ can block starting a foreground service from the background.
            // As a reliability fallback, post a normal notification immediately.
            Log.w(TAG, "Failed to start AdhanPlaybackService from $source", t)
            deliverNotificationDirectly(context, extras)
        }
    }

    private fun deliverNotificationDirectly(context: Context, extras: android.os.Bundle) {
        val id = extras.getInt(AdhanAlarmPlugin.EXTRA_ID, -1)
        if (id <= 0) return

        val title = extras.getString(AdhanAlarmPlugin.EXTRA_TITLE) ?: "Salah Reminder"
        val body = extras.getString(AdhanAlarmPlugin.EXTRA_BODY) ?: ""
        val payload = extras.getString(AdhanAlarmPlugin.EXTRA_PAYLOAD) ?: ""
        val soundKey = extras.getString(AdhanAlarmPlugin.EXTRA_SOUND) ?: "adhan_1"
        val vibrateOnly = extras.getBoolean(AdhanAlarmPlugin.EXTRA_VIBRATE_ONLY, false)
        val vibrateWithSound = extras.getBoolean(AdhanAlarmPlugin.EXTRA_VIBRATE_WITH_SOUND, false)
        val bypassSilent = extras.getBoolean(AdhanAlarmPlugin.EXTRA_BYPASS_SILENT, false)
        val asAlarm = extras.getBoolean(AdhanAlarmPlugin.EXTRA_AS_ALARM, true)
        val suppressAudioForDeviceState = !bypassSilent && isDeviceInSilentOrDnd(context)

        if (!canPostNotifications(context)) {
            return
        }

        val channelId = if (vibrateOnly || suppressAudioForDeviceState) {
            ensureVibrateOnlyChannel(context)
            FALLBACK_VIBRATE_CHANNEL_ID
        } else {
            val channelModeSuffix = if (bypassSilent) "alarm" else "notification"
            val computedChannelId = "prayer_times_${soundKey}_$channelModeSuffix"
            ensureSoundChannel(context, computedChannelId, soundKey, bypassSilent)
            computedChannelId
        }

        val mainIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("payload", payload)
        }
        val mainPending = PendingIntent.getActivity(
            context,
            id,
            mainIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val priority = if (asAlarm) NotificationCompat.PRIORITY_MAX else NotificationCompat.PRIORITY_HIGH
        val category = if (asAlarm) NotificationCompat.CATEGORY_ALARM else NotificationCompat.CATEGORY_REMINDER

        val builder = NotificationCompat.Builder(context, channelId)
            .setContentTitle(title)
            .setContentText(body)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentIntent(mainPending)
            .setAutoCancel(true)
            .setPriority(priority)
            .setCategory(category)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)

        if (vibrateOnly || vibrateWithSound) {
            builder.setVibrate(longArrayOf(0, 500, 300, 500))
        }

        NotificationManagerCompat.from(context).notify(id, builder.build())

        val scheduledTimeMillis = extras.getLong(AdhanAlarmPlugin.EXTRA_TIME_MILLIS, -1L)
        if (scheduledTimeMillis > 0L) {
            AdhanReliabilityStore.markDelivered(context, id, scheduledTimeMillis, System.currentTimeMillis())
        }

        AdhanAlarmWorkScheduler.enqueueImmediate(
            context = context,
            reason = "direct_notification_fallback",
            replace = false,
        )
    }

    private fun ensureVibrateOnlyChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val existing = manager.getNotificationChannel(FALLBACK_VIBRATE_CHANNEL_ID)
        if (existing != null) return

        val channel = NotificationChannel(
            FALLBACK_VIBRATE_CHANNEL_ID,
            FALLBACK_VIBRATE_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Prayer time notifications (vibrate only)"
            setSound(null, null)
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 500, 300, 500)
        }
        manager.createNotificationChannel(channel)
    }

    private fun ensureSoundChannel(
        context: Context,
        channelId: String,
        soundKey: String,
        bypassSilent: Boolean,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val existing = manager.getNotificationChannel(channelId)
        if (existing != null) return

        val soundRes = when (soundKey) {
            "adhan_2" -> R.raw.adhan_2
            "adhan_3" -> R.raw.adhan_3
            else -> R.raw.adhan_1
        }
        val uri = android.net.Uri.parse("android.resource://${context.packageName}/$soundRes")
        val attrs = AudioAttributes.Builder()
            .setUsage(
                if (bypassSilent) {
                    AudioAttributes.USAGE_ALARM
                } else {
                    AudioAttributes.USAGE_NOTIFICATION
                },
            )
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val channelName = when (soundKey) {
            "adhan_2" -> "Salah Times (Adhan 2)"
            "adhan_3" -> "Salah Times (Adhan 3)"
            else -> "Salah Times (Adhan 1)"
        }
        val channel = NotificationChannel(
            channelId,
            channelName,
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Prayer time notifications with Adhan audio"
            setSound(uri, attrs)
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 500, 300, 500)
        }
        manager.createNotificationChannel(channel)
    }

    private fun canPostNotifications(context: Context): Boolean {
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) {
            return false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) return false
        }
        return true
    }

    private fun isDeviceInSilentOrDnd(context: Context): Boolean {
        val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val isSilent = audioManager.ringerMode != AudioManager.RINGER_MODE_NORMAL
        if (isSilent) return true

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val interruptionFilter = manager.currentInterruptionFilter
            if (interruptionFilter != NotificationManager.INTERRUPTION_FILTER_ALL) {
                return true
            }
        }
        return false
    }
}
