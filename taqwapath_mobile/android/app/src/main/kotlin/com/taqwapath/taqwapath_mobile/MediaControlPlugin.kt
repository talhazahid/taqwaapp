package com.taqwapath.taqwapath_mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MediaControlPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private var notificationManager: NotificationManager? = null
    private var currentSurahName: String? = null
    private var currentReciterName: String? = null
    private var currentSurahNumber: Int? = null
    private var isPlaying = false

    companion object {
        private const val CHANNEL = "com.taqwapath/media_control"
        private const val NOTIFICATION_CHANNEL_ID = "quran_playback_channel"
        private const val NOTIFICATION_ID = 1001

        // Static reference to handle media actions
        private var staticChannel: MethodChannel? = null
        private var staticInstance: MediaControlPlugin? = null

        fun handleMediaAction(action: String) {
            staticChannel?.let { channel ->
                when (action) {
                    "play" -> {
                        staticInstance?.isPlaying = true
                        staticInstance?.updateNotification()
                        channel.invokeMethod("onPlay", null)
                    }
                    "pause" -> {
                        staticInstance?.isPlaying = false
                        staticInstance?.updateNotification()
                        channel.invokeMethod("onPause", null)
                    }
                    "next" -> {
                        channel.invokeMethod("onNext", null)
                    }
                    "previous" -> {
                        channel.invokeMethod("onPrevious", null)
                    }
                    "stop", "delete" -> {
                        staticInstance?.isPlaying = false
                        staticInstance?.notificationManager?.cancel(NOTIFICATION_ID)
                        staticInstance?.currentSurahName = null
                        staticInstance?.currentReciterName = null
                        staticInstance?.currentSurahNumber = null
                        channel.invokeMethod("onStop", null)
                    }
                }
            }
        }
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)

        // Store static reference for media actions
        staticChannel = channel
        staticInstance = this

        initializeNotificationChannel()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // Clear notification when plugin is destroyed
        notificationManager?.cancel(NOTIFICATION_ID)
        channel.setMethodCallHandler(null)
        staticChannel = null
        staticInstance = null
    }

    private fun initializeNotificationChannel() {
        notificationManager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                NOTIFICATION_CHANNEL_ID,
                "Quran Playback",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Media controls for Quran playback"
                setShowBadge(false)
                setSound(null, null)
                enableVibration(false)
            }
            notificationManager?.createNotificationChannel(channel)
        }
    }

    private fun updateNotification() {
        val notification = createMediaNotification()
        notificationManager?.notify(NOTIFICATION_ID, notification)
    }

    private fun createMediaNotification(): Notification {
        val intent = context.packageManager.getLaunchIntentForPackage(context.packageName)
        val pendingIntent = PendingIntent.getActivity(
            context, 0, intent, 
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        )

        // Create custom actions with better icons and reorder buttons
        val playPauseAction = NotificationCompat.Action.Builder(
            R.drawable.ic_media_pause_better,
            "Pause",
            createPendingIntent("pause")
        ).build()

        val builder = NotificationCompat.Builder(context, NOTIFICATION_CHANNEL_ID)
            .setContentTitle(currentSurahName ?: "Holy Quran")
            .setContentText(currentReciterName ?: "Reciter")
            .setSmallIcon(createSmallIcon())
            .setContentIntent(pendingIntent)
            .setOngoing(isPlaying)
            .setSilent(true)
            .setDeleteIntent(createDeleteIntent())
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_TRANSPORT)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)

        // Add media style - order: Previous, Play/Pause, Next, Close
        if (isPlaying) {
            builder.addAction(R.drawable.ic_media_previous_better, "Previous", createPendingIntent("previous"))
            builder.addAction(playPauseAction)
            builder.addAction(R.drawable.ic_media_next_better, "Next", createPendingIntent("next"))
            builder.addAction(R.drawable.ic_media_stop_better, "Close", createPendingIntent("stop"))
            builder.setStyle(
                androidx.media.app.NotificationCompat.MediaStyle()
                    .setShowActionsInCompactView(0, 1, 3)
            )
        } else {
            // When not playing, show Play button
            val playAction = NotificationCompat.Action.Builder(
                R.drawable.ic_media_play_better,
                "Play",
                createPendingIntent("play")
            ).build()
            builder.addAction(R.drawable.ic_media_previous_better, "Previous", createPendingIntent("previous"))
            builder.addAction(playAction)
            builder.addAction(R.drawable.ic_media_next_better, "Next", createPendingIntent("next"))
            builder.addAction(R.drawable.ic_media_stop_better, "Close", createPendingIntent("stop"))
            builder.setStyle(
                androidx.media.app.NotificationCompat.MediaStyle()
                    .setShowActionsInCompactView(0, 1, 3)
            )
        }

        return builder.build()
    }

    private fun createSmallIcon(): Int {
        return R.drawable.ic_media_play_better
    }

    private fun createPendingIntent(action: String): PendingIntent {
        val intent = Intent(context, MediaControlReceiver::class.java).apply {
            this.action = when (action) {
                "play" -> MediaControlReceiver.ACTION_PLAY
                "pause" -> MediaControlReceiver.ACTION_PAUSE
                "next" -> MediaControlReceiver.ACTION_NEXT
                "previous" -> MediaControlReceiver.ACTION_PREVIOUS
                "stop" -> MediaControlReceiver.ACTION_STOP
                else -> action
            }
        }
        return PendingIntent.getBroadcast(
            context, 
            when (action) {
                "play" -> 1
                "pause" -> 2
                "next" -> 3
                "previous" -> 4
                "stop" -> 5
                else -> 0
            }, 
            intent,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT else PendingIntent.FLAG_UPDATE_CURRENT
        )
    }

    private fun createDeleteIntent(): PendingIntent {
        val intent = Intent(context, MediaControlReceiver::class.java).apply {
            action = "delete"
        }
        return PendingIntent.getBroadcast(
            context, 
            5, 
            intent,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT else PendingIntent.FLAG_UPDATE_CURRENT
        )
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "playAdhan" -> {
                val prayerName = call.argument<String>("prayerName")
                val adhanAssetKey = call.argument<String>("adhanAssetKey")
                if (prayerName != null && adhanAssetKey != null) {
                    result.success(null)
                } else {
                    result.error("INVALID_ARGS", "Missing required arguments", null)
                }
            }
            "stopAdhan" -> {
                result.success(null)
            }
            "playQuran" -> {
                val surahNumber = call.argument<Int>("surahNumber")
                val surahName = call.argument<String>("surahName")
                val reciterName = call.argument<String>("reciterName")
                val url = call.argument<String>("url")
                if (surahNumber != null && surahName != null && reciterName != null && url != null) {
                    currentSurahName = surahName
                    currentReciterName = reciterName
                    currentSurahNumber = surahNumber
                    isPlaying = true
                    updateNotification()
                    
                    result.success(null)
                } else {
                    result.error("INVALID_ARGS", "Missing required arguments", null)
                }
            }
            "pauseQuran" -> {
                isPlaying = false
                updateNotification()
                result.success(null)
            }
            "resumeQuran" -> {
                isPlaying = true
                updateNotification()
                result.success(null)
            }
            "stopQuran" -> {
                notificationManager?.cancel(NOTIFICATION_ID)
                currentSurahName = null
                currentReciterName = null
                currentSurahNumber = null
                isPlaying = false
                result.success(null)
            }
            "nextTrack" -> {
                // Will be handled by Flutter
                result.success(null)
            }
            "previousTrack" -> {
                // Will be handled by Flutter
                result.success(null)
            }
            "seek" -> {
                val position = call.argument<Int>("position")
                if (position != null) {
                    result.success(null)
                } else {
                    result.error("INVALID_ARGS", "Missing position argument", null)
                }
            }
            else -> result.notImplemented()
        }
    }
}
