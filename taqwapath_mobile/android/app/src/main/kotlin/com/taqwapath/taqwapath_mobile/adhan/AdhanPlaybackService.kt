package com.taqwapath.taqwapath_mobile.adhan

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.AudioFocusRequest
import android.media.MediaPlayer
import android.content.res.AssetFileDescriptor
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.VibrationAttributes
import android.os.Vibrator
import android.os.VibratorManager
import android.app.KeyguardManager
import android.content.pm.ServiceInfo
import androidx.core.app.NotificationCompat
import com.taqwapath.taqwapath_mobile.MainActivity
import com.taqwapath.taqwapath_mobile.R

class AdhanPlaybackService : Service() {
    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var lastUseAlarmAudio: Boolean = true
    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var hasAudioFocus: Boolean = false
    private var vibrator: Vibrator? = null
    private var isVibrating: Boolean = false
    private val vibrationStopHandler = Handler(Looper.getMainLooper())
    private var vibrationStopRunnable: Runnable? = null
    private val audioFocusListener = AudioManager.OnAudioFocusChangeListener { change ->
        when (change) {
            AudioManager.AUDIOFOCUS_LOSS,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                stopPlayback(removeNotification = true)
                stopSelf()
            }
        }
    }

    companion object {
        const val ACTION_START = "com.taqwapath.adhan.START"
        const val ACTION_STOP = "com.taqwapath.adhan.STOP"
        private const val CHANNEL_ID = "taqwa.adhan.playback.v2"
        private const val LEGACY_CHANNEL_ID = "taqwa.adhan.playback"
        private const val CHANNEL_NAME = "Salah Alerts"
        private const val MAX_VIBRATION_DURATION_MS = 10_000L
        @Volatile
        private var isPlaying = false
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopPlayback(removeNotification = true)
            stopSelf()
            return START_NOT_STICKY
        }

        val id = intent?.getIntExtra(AdhanAlarmPlugin.EXTRA_ID, 991) ?: 991
        val scheduledTimeMillisRaw =
            intent?.getLongExtra(AdhanAlarmPlugin.EXTRA_TIME_MILLIS, -1L) ?: -1L
        val scheduledTimeMillis =
            if (scheduledTimeMillisRaw > 0L &&
                AdhanReliabilityStore.isExpected(applicationContext, id, scheduledTimeMillisRaw)
            ) {
                scheduledTimeMillisRaw
            } else {
                -1L
            }
        val payload = intent?.getStringExtra(AdhanAlarmPlugin.EXTRA_PAYLOAD) ?: ""
        val title = intent?.getStringExtra(AdhanAlarmPlugin.EXTRA_TITLE) ?: "Salah Reminder"
        val body = intent?.getStringExtra(AdhanAlarmPlugin.EXTRA_BODY) ?: ""
        val soundKey = intent?.getStringExtra(AdhanAlarmPlugin.EXTRA_SOUND) ?: "adhan_1"
        val vibrateOnly = intent?.getBooleanExtra(AdhanAlarmPlugin.EXTRA_VIBRATE_ONLY, false) ?: false
        val vibrateWithSound = intent?.getBooleanExtra(AdhanAlarmPlugin.EXTRA_VIBRATE_WITH_SOUND, false) ?: false
        val bypassSilent = intent?.getBooleanExtra(AdhanAlarmPlugin.EXTRA_BYPASS_SILENT, false) ?: false
        val asAlarm = intent?.getBooleanExtra(AdhanAlarmPlugin.EXTRA_AS_ALARM, true) ?: true
        // Use alarm attributes for adhan-style playback so other media pauses reliably.
        // Audible playback still respects silent/DND unless bypass-silent is enabled.
        val useAlarmAudio = asAlarm || bypassSilent

        val notification = buildNotification(
            id,
            title,
            body,
            "$payload|service",
            vibrateOnly,
            asAlarm
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                id,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            )
        } else {
            startForeground(id, notification)
        }
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(id, notification)

        if (scheduledTimeMillis > 0L) {
            AdhanReliabilityStore.markDelivered(
                applicationContext,
                id,
                scheduledTimeMillis,
                System.currentTimeMillis(),
            )
        }
        val allowAudiblePlayback =
            bypassSilent || !isDeviceInSilentOrDnd()
        if (!vibrateOnly && !isPlaying && allowAudiblePlayback) {
            startPlayback(soundKey, useAlarmAudio)
        }
        val shouldVibrate = vibrateOnly || vibrateWithSound
        if (shouldVibrate) {
            startVibration()
        }

        return START_NOT_STICKY
    }

    private fun startPlayback(soundKey: String, useAlarmAudio: Boolean) {
        stopPlayback(removeNotification = false)
        acquireWakeLock()
        lastUseAlarmAudio = useAlarmAudio
        if (!requestAudioFocus(useAlarmAudio)) {
            releaseWakeLock()
            stopSelf()
            return
        }

        val soundRes = resolveSoundResource(soundKey)
        val player = createConfiguredPlayer(soundRes, useAlarmAudio)
        if (player == null) {
            abandonAudioFocus()
            stopSelf()
            return
        }
        mediaPlayer = player
        isPlaying = true

        player.setOnCompletionListener {
            stopPlayback(removeNotification = true)
            stopSelf()
        }
        player.setOnErrorListener { _, _, _ ->
            stopPlayback(removeNotification = true)
            stopSelf()
            true
        }

        player.start()
    }

    private fun stopPlayback(removeNotification: Boolean) {
        mediaPlayer?.stop()
        mediaPlayer?.release()
        mediaPlayer = null
        isPlaying = false
        stopVibration()
        abandonAudioFocus()
        releaseWakeLock()
        if (removeNotification) {
            stopForeground(true)
        }
    }

    override fun onDestroy() {
        stopPlayback(removeNotification = true)
        super.onDestroy()
    }

    private fun resolveSoundResource(soundKey: String): Int {
        return when (soundKey) {
            "adhan_2" -> R.raw.adhan_2
            "adhan_3" -> R.raw.adhan_3
            else -> R.raw.adhan_1
        }
    }

    private fun buildNotification(
        id: Int,
        title: String,
        body: String,
        payload: String,
        vibrateOnly: Boolean,
        asAlarm: Boolean,
    ): Notification {
        val mainIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("payload", payload)
        }
        val mainPending = PendingIntent.getActivity(
            this,
            id,
            mainIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val stopIntent = Intent(this, AdhanPlaybackService::class.java).apply {
            action = ACTION_STOP
        }
        val stopPending = PendingIntent.getService(
            this,
            id + 1000,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val priority =
            if (asAlarm) NotificationCompat.PRIORITY_MAX else NotificationCompat.PRIORITY_HIGH
        val category =
            if (asAlarm) NotificationCompat.CATEGORY_ALARM else NotificationCompat.CATEGORY_REMINDER

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(body)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentIntent(mainPending)
            .setAutoCancel(false)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setVibrate(longArrayOf(0, 120))
            .setPriority(priority)
            .setCategory(category)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .addAction(0, "Stop", stopPending)

        return builder.build()
    }

    private fun isDeviceInSilentOrDnd(): Boolean {
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val isSilent = audioManager.ringerMode != AudioManager.RINGER_MODE_NORMAL
        if (isSilent) return true

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val notificationManager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val interruptionFilter = notificationManager.currentInterruptionFilter
            if (interruptionFilter != NotificationManager.INTERRUPTION_FILTER_ALL) {
                return true
            }
        }
        return false
    }

    private fun isDeviceLocked(): Boolean {
        val keyguardManager = getSystemService(KeyguardManager::class.java)
        val powerManager = getSystemService(PowerManager::class.java)
        val keyguardLocked = keyguardManager?.isKeyguardLocked ?: false
        val interactive = powerManager?.isInteractive ?: true
        return keyguardLocked || !interactive
    }

    private fun createNotificationChannel() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                manager.deleteNotificationChannel(LEGACY_CHANNEL_ID)
            } catch (_: Exception) {
                // Ignore legacy channel delete failures.
            }
            val channel = NotificationChannel(
                CHANNEL_ID,
                CHANNEL_NAME,
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Salah alerts playback"
                setSound(null, null)
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 120)
                setShowBadge(true)
            }
            manager.createNotificationChannel(channel)
        }
    }

    private fun startVibration() {
        if (isVibrating) {
            scheduleVibrationStop()
            return
        }
        acquireWakeLock()
        val vib = getVibrator()
        if (vib == null) {
            releaseWakeLock()
            return
        }
        if (!vib.hasVibrator()) {
            releaseWakeLock()
            return
        }
        val pattern = longArrayOf(0, 500, 300, 500)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val attrs = VibrationAttributes.Builder()
                .setUsage(VibrationAttributes.USAGE_ALARM)
                .build()
            vib.vibrate(
                VibrationEffect.createWaveform(pattern, 0),
                attrs
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vib.vibrate(VibrationEffect.createWaveform(pattern, 0))
        } else {
            @Suppress("DEPRECATION")
            vib.vibrate(pattern, 0)
        }
        isVibrating = true
        scheduleVibrationStop()
    }

    private fun stopVibration() {
        cancelVibrationStop()
        if (!isVibrating) return
        val vib = getVibrator()
        vib?.cancel()
        isVibrating = false
        if (mediaPlayer == null) {
            releaseWakeLock()
        }
    }

    private fun scheduleVibrationStop() {
        cancelVibrationStop()
        val runnable = Runnable { stopVibration() }
        vibrationStopRunnable = runnable
        vibrationStopHandler.postDelayed(runnable, MAX_VIBRATION_DURATION_MS)
    }

    private fun cancelVibrationStop() {
        val runnable = vibrationStopRunnable ?: return
        vibrationStopHandler.removeCallbacks(runnable)
        vibrationStopRunnable = null
    }

    private fun getVibrator(): Vibrator? {
        if (vibrator != null) return vibrator
        vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
            manager.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        return vibrator
    }

    private fun createConfiguredPlayer(
        soundRes: Int,
        useAlarmAudio: Boolean,
    ): MediaPlayer? {
        val attrs = buildAudioAttributes(useAlarmAudio)
        val afd: AssetFileDescriptor = try {
            resources.openRawResourceFd(soundRes) ?: return null
        } catch (_: Throwable) {
            return null
        }
        return try {
            MediaPlayer().apply {
                setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
                setAudioAttributes(attrs)
                setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                isLooping = false
                prepare()
            }
        } catch (_: Throwable) {
            null
        } finally {
            try {
                afd.close()
            } catch (_: Throwable) {
                // Ignore close failures.
            }
        }
    }

    private fun requestAudioFocus(useAlarmAudio: Boolean): Boolean {
        val manager = audioManager ?: (getSystemService(Context.AUDIO_SERVICE) as AudioManager).also {
            audioManager = it
        }
        val attrs = buildAudioAttributes(useAlarmAudio)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            audioFocusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(attrs)
                .setOnAudioFocusChangeListener(audioFocusListener)
                .setAcceptsDelayedFocusGain(false)
                .build()
            val result = manager.requestAudioFocus(audioFocusRequest!!)
            hasAudioFocus = result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            return hasAudioFocus
        } else {
            @Suppress("DEPRECATION")
            val result = manager.requestAudioFocus(
                audioFocusListener,
                if (useAlarmAudio) AudioManager.STREAM_ALARM else AudioManager.STREAM_NOTIFICATION,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
            )
            hasAudioFocus = result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            return hasAudioFocus
        }
    }

    private fun abandonAudioFocus() {
        val manager = audioManager ?: return
        if (!hasAudioFocus) {
            audioFocusRequest = null
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = audioFocusRequest
            if (request != null) {
                manager.abandonAudioFocusRequest(request)
            }
        } else {
            @Suppress("DEPRECATION")
            manager.abandonAudioFocus(audioFocusListener)
        }
        hasAudioFocus = false
        audioFocusRequest = null
    }

    private fun buildAudioAttributes(useAlarmAudio: Boolean): AudioAttributes {
        return AudioAttributes.Builder()
            .setUsage(
                if (useAlarmAudio) {
                    AudioAttributes.USAGE_ALARM
                } else {
                    AudioAttributes.USAGE_NOTIFICATION
                }
            )
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()
    }

    private fun acquireWakeLock() {
        val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = powerManager.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "taqwa:adhan"
        ).apply { acquire(10 * 60 * 1000L) }
    }

    private fun releaseWakeLock() {
        wakeLock?.let {
            if (it.isHeld) it.release()
        }
        wakeLock = null
    }
}
