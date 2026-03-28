package com.taqwapath.taqwapath_mobile

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.core.app.NotificationCompat
import android.support.v4.media.MediaMetadataCompat
import android.support.v4.media.session.MediaSessionCompat
import android.support.v4.media.session.PlaybackStateCompat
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
    private var mediaSession: MediaSessionCompat? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    companion object {
        private const val CHANNEL = "com.taqwapath/media_control"
        private const val NOTIFICATION_CHANNEL_ID = "quran_playback_channel"
        private const val NOTIFICATION_ID = 1001

        // Static reference to handle media actions
        private var staticChannel: MethodChannel? = null
        private var staticInstance: MediaControlPlugin? = null

        fun isCurrentlyPlaying(): Boolean {
            return staticInstance?.isPlaying ?: false
        }

        fun handleMediaAction(action: String) {
            val channel = staticChannel ?: return
            val instance = staticInstance ?: return
            instance.runOnMain {
                when (action) {
                    "play" -> {
                        instance.isPlaying = true
                        instance.updateNotification()
                        channel.invokeMethod("onPlay", null)
                    }
                    "pause" -> {
                        instance.isPlaying = false
                        instance.updateNotification()
                        channel.invokeMethod("onPause", null)
                    }
                    "next" -> channel.invokeMethod("onNext", null)
                    "previous" -> channel.invokeMethod("onPrevious", null)
                    "stop", "delete" -> {
                        instance.isPlaying = false
                        instance.currentSurahName = null
                        instance.currentReciterName = null
                        instance.currentSurahNumber = null
                        instance.updateMediaSessionState()
                        instance.notificationManager?.cancel(NOTIFICATION_ID)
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
        initializeMediaSession()
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // Clear notification when plugin is destroyed
        notificationManager?.cancel(NOTIFICATION_ID)
        mediaSession?.release()
        mediaSession = null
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

    private fun initializeMediaSession() {
        if (mediaSession != null) return

        val intent =
            context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?: Intent(context, MainActivity::class.java)
        val sessionActivity = PendingIntent.getActivity(
            context,
            0,
            intent,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        )

        mediaSession = MediaSessionCompat(context, "TaqwaPathMediaSession").apply {
            setFlags(
                MediaSessionCompat.FLAG_HANDLES_MEDIA_BUTTONS or
                    MediaSessionCompat.FLAG_HANDLES_TRANSPORT_CONTROLS
            )
            setSessionActivity(sessionActivity)
            setCallback(object : MediaSessionCompat.Callback() {
                override fun onPlay() {
                    handleMediaAction("play")
                }

                override fun onPause() {
                    handleMediaAction("pause")
                }

                override fun onSkipToNext() {
                    handleMediaAction("next")
                }

                override fun onSkipToPrevious() {
                    handleMediaAction("previous")
                }

                override fun onStop() {
                    handleMediaAction("stop")
                }

                override fun onSeekTo(pos: Long) {
                    val channel = staticChannel ?: return
                    val safePos = pos.coerceAtLeast(0L).coerceAtMost(Int.MAX_VALUE.toLong()).toInt()
                    runOnMain {
                        channel.invokeMethod("onSeek", mapOf("position" to safePos))
                    }
                }
            })

            // Activate only once we have content to play.
            isActive = false
        }

        updateMediaSessionState()
    }

    private fun runOnMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post { block() }
        }
    }

    private fun updateNotification() {
        updateMediaSessionState()
        val notification = createMediaNotification()
        notificationManager?.notify(NOTIFICATION_ID, notification)
    }

    private fun updateMediaSessionState() {
        val session = mediaSession ?: return

        val hasItem = !currentSurahName.isNullOrEmpty()
        session.isActive = hasItem

        if (!hasItem) {
            session.setMetadata(null)
            session.setPlaybackState(
                PlaybackStateCompat.Builder()
                    .setActions(0L)
                    .setState(
                        PlaybackStateCompat.STATE_STOPPED,
                        PlaybackStateCompat.PLAYBACK_POSITION_UNKNOWN,
                        0.0f
                    )
                    .build()
            )
            return
        }

        val metadata = MediaMetadataCompat.Builder()
            .putString(MediaMetadataCompat.METADATA_KEY_TITLE, currentSurahName)
            .putString(MediaMetadataCompat.METADATA_KEY_ARTIST, currentReciterName ?: "Reciter")
            .putString(MediaMetadataCompat.METADATA_KEY_ALBUM, "Holy Quran")
            .putLong(
                MediaMetadataCompat.METADATA_KEY_TRACK_NUMBER,
                (currentSurahNumber ?: 0).toLong()
            )
            .build()
        session.setMetadata(metadata)

        val actions =
            PlaybackStateCompat.ACTION_PLAY or
                PlaybackStateCompat.ACTION_PAUSE or
                PlaybackStateCompat.ACTION_PLAY_PAUSE or
                PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
                PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
                PlaybackStateCompat.ACTION_STOP or
                PlaybackStateCompat.ACTION_SEEK_TO

        val state = if (isPlaying) PlaybackStateCompat.STATE_PLAYING else PlaybackStateCompat.STATE_PAUSED
        val speed = if (isPlaying) 1.0f else 0.0f
        session.setPlaybackState(
            PlaybackStateCompat.Builder()
                .setActions(actions)
                .setState(
                    state,
                    PlaybackStateCompat.PLAYBACK_POSITION_UNKNOWN,
                    speed
                )
                .build()
        )
    }

    private fun createMediaNotification(): Notification {
        val intent =
            context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?: Intent(context, MainActivity::class.java)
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
            .setOnlyAlertOnce(true)

        // Add media style - order: Previous, Play/Pause, Next, Close
        val style = androidx.media.app.NotificationCompat.MediaStyle()
            .setShowActionsInCompactView(0, 1, 3)
        mediaSession?.sessionToken?.let { token ->
            style.setMediaSession(token)
        }

        if (isPlaying) {
            builder.addAction(R.drawable.ic_media_previous_better, "Previous", createPendingIntent("previous"))
            builder.addAction(playPauseAction)
            builder.addAction(R.drawable.ic_media_next_better, "Next", createPendingIntent("next"))
            builder.addAction(R.drawable.ic_media_stop_better, "Close", createPendingIntent("stop"))
            builder.setStyle(style)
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
            builder.setStyle(style)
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
                updateMediaSessionState()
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
                    val session = mediaSession
                    if (session != null) {
                        // Update playback state position best-effort for car/head unit UIs.
                        val actions =
                            PlaybackStateCompat.ACTION_PLAY or
                                PlaybackStateCompat.ACTION_PAUSE or
                                PlaybackStateCompat.ACTION_PLAY_PAUSE or
                                PlaybackStateCompat.ACTION_SKIP_TO_NEXT or
                                PlaybackStateCompat.ACTION_SKIP_TO_PREVIOUS or
                                PlaybackStateCompat.ACTION_STOP or
                                PlaybackStateCompat.ACTION_SEEK_TO
                        val state =
                            if (isPlaying) PlaybackStateCompat.STATE_PLAYING else PlaybackStateCompat.STATE_PAUSED
                        val speed = if (isPlaying) 1.0f else 0.0f
                        session.setPlaybackState(
                            PlaybackStateCompat.Builder()
                                .setActions(actions)
                                .setState(state, position.toLong(), speed)
                                .build()
                        )
                    }
                    result.success(null)
                } else {
                    result.error("INVALID_ARGS", "Missing position argument", null)
                }
            }
            else -> result.notImplemented()
        }
    }
}
