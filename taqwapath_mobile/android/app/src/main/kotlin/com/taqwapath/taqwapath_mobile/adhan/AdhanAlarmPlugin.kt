package com.taqwapath.taqwapath_mobile.adhan

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class AdhanAlarmPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context

    companion object {
        private const val CHANNEL = "com.taqwapath/adhan_alarm"
        const val EXTRA_ID = "taqwa.adhan.id"
        const val EXTRA_TIME_MILLIS = "taqwa.adhan.time_millis"
        const val EXTRA_PAYLOAD = "taqwa.adhan.payload"
        const val EXTRA_TITLE = "taqwa.adhan.title"
        const val EXTRA_BODY = "taqwa.adhan.body"
        const val EXTRA_SOUND = "taqwa.adhan.sound"
        const val EXTRA_VIBRATE_ONLY = "taqwa.adhan.vibrate_only"
        const val EXTRA_BYPASS_SILENT = "taqwa.adhan.bypass_silent"
        const val EXTRA_AS_ALARM = "taqwa.adhan.as_alarm"
        const val EXTRA_VIBRATE_WITH_SOUND = "taqwa.adhan.vibrate_with_sound"
        const val EXTRA_SOURCE = "taqwa.adhan.source"
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL)
        channel.setMethodCallHandler(this)

        // Keep the rolling alarm schedule topped up in the background (even if user doesn't open the app).
        AdhanAlarmWorkScheduler.ensureScheduled(context)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "schedule" -> {
                val id = call.argument<Int>("id")
                val timeMillis = call.argument<Long>("timeMillis")
                val payload = call.argument<String>("payload")
                val title = call.argument<String>("title")
                val body = call.argument<String>("body")
                val soundKey = call.argument<String>("soundKey")
                val vibrateOnly = call.argument<Boolean>("vibrateOnly") ?: false
                val vibrateWithSound = call.argument<Boolean>("vibrateWithSound") ?: false
                val bypassSilent = call.argument<Boolean>("bypassSilent") ?: false
                val asAlarm = call.argument<Boolean>("adhanAsAlarm") ?: true

                if (id == null || timeMillis == null || payload == null || title == null || body == null || soundKey == null) {
                    result.error("INVALID_ARGS", "Missing required arguments", null)
                    return
                }

                scheduleAlarm(
                    id,
                    timeMillis,
                    payload,
                    title,
                    body,
                    soundKey,
                    vibrateOnly,
                    vibrateWithSound,
                    bypassSilent,
                    asAlarm
                )
                result.success(null)
            }
            "vibrateOnce" -> {
                val durationMs = call.argument<Int>("durationMs") ?: 60
                val alarmUsage = call.argument<Boolean>("alarmUsage") ?: true
                vibrateOnce(durationMs, alarmUsage)
                result.success(null)
            }
            "cancel" -> {
                val id = call.argument<Int>("id")
                if (id == null) {
                    result.error("INVALID_ARGS", "Missing id", null)
                    return
                }
                cancelAlarm(id)
                result.success(null)
            }
            "stopPlayback" -> {
                stopPlayback()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun scheduleAlarm(
        id: Int,
        timeMillis: Long,
        payload: String,
        title: String,
        body: String,
        soundKey: String,
        vibrateOnly: Boolean,
        vibrateWithSound: Boolean,
        bypassSilent: Boolean,
        asAlarm: Boolean,
    ) {
        val spec = AdhanAlarmSpec(
            id = id,
            timeMillis = timeMillis,
            payload = payload,
            title = title,
            body = body,
            soundKey = soundKey,
            vibrateOnly = vibrateOnly,
            vibrateWithSound = vibrateWithSound,
            bypassSilent = bypassSilent,
            asAlarm = asAlarm,
        )
        AdhanAlarmScheduler.schedule(context, spec)
    }

    private fun cancelAlarm(id: Int) {
        AdhanAlarmScheduler.cancel(context, id)
    }

    private fun stopPlayback() {
        val intent = Intent(context, AdhanPlaybackService::class.java).apply {
            action = AdhanPlaybackService.ACTION_STOP
        }
        context.startService(intent)
    }

    private fun vibrateOnce(durationMs: Int, alarmUsage: Boolean) {
        val vib = getVibrator() ?: return
        if (!vib.hasVibrator()) return
        val duration = durationMs.coerceAtLeast(10).toLong()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val attrs = VibrationAttributes.Builder()
                .setUsage(
                    if (alarmUsage) {
                        VibrationAttributes.USAGE_ALARM
                    } else {
                        VibrationAttributes.USAGE_TOUCH
                    }
                )
                .build()
            vib.vibrate(
                VibrationEffect.createOneShot(duration, VibrationEffect.DEFAULT_AMPLITUDE),
                attrs
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vib.vibrate(
                VibrationEffect.createOneShot(duration, VibrationEffect.DEFAULT_AMPLITUDE)
            )
        } else {
            @Suppress("DEPRECATION")
            vib.vibrate(duration)
        }
    }

    private fun getVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
            manager.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
    }
}
