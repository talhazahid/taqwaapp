package com.taqwapath.taqwapath_mobile

import android.app.KeyguardManager
import android.content.Intent
import android.os.PowerManager
import com.taqwapath.taqwapath_mobile.adhan.AdhanAlarmPlugin
import com.taqwapath.taqwapath_mobile.widget.WidgetBridgePlugin
import com.taqwapath.taqwapath_mobile.widget.WidgetConstants
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var widgetTarget: String? = null
    private var adhanPayload: String? = null
    private var navigationSink: EventChannel.EventSink? = null
    private var adhanSink: EventChannel.EventSink? = null
    private var lastLaunchWasLocked: Boolean? = null

    companion object {
        private const val NAV_CHANNEL = "com.taqwapath/navigation"
        private const val NAV_EVENT_CHANNEL = "com.taqwapath/navigation_events"
        private const val ADHAN_CHANNEL = "com.taqwapath/adhan_payload"
        private const val ADHAN_EVENT_CHANNEL = "com.taqwapath/adhan_events"
        private const val DEVICE_STATE_CHANNEL = "com.taqwapath/device_state"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(WidgetBridgePlugin())
        flutterEngine.plugins.add(MediaControlPlugin())
        flutterEngine.plugins.add(AdhanAlarmPlugin())

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NAV_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getWidgetTarget" -> result.success(consumeWidgetTarget())
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ADHAN_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "consumeAdhanPayload" -> result.success(consumeAdhanPayload())
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEVICE_STATE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isDeviceLocked" -> result.success(isDeviceLocked())
                    "consumeLaunchWasLocked" -> result.success(consumeLaunchWasLocked())
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, NAV_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    navigationSink = events
                }

                override fun onCancel(arguments: Any?) {
                    navigationSink = null
                }
            })

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, ADHAN_EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    adhanSink = events
                }

                override fun onCancel(arguments: Any?) {
                    adhanSink = null
                }
            })

        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        updateLaunchLockState()
        val target = intent?.getStringExtra(WidgetConstants.EXTRA_WIDGET_TARGET)
        if (!target.isNullOrEmpty()) {
            if (navigationSink != null) {
                navigationSink?.success(target)
                widgetTarget = null
            } else {
                widgetTarget = target
            }
        }
        val payload = intent?.getStringExtra("payload")
        if (!payload.isNullOrEmpty()) {
            if (adhanSink != null) {
                adhanSink?.success(payload)
                adhanPayload = null
            } else {
                adhanPayload = payload
            }
        }
    }

    private fun consumeWidgetTarget(): String? {
        val target = widgetTarget
        widgetTarget = null
        return target
    }

    private fun consumeAdhanPayload(): String? {
        val payload = adhanPayload
        adhanPayload = null
        return payload
    }

    private fun updateLaunchLockState() {
        lastLaunchWasLocked = isDeviceLocked()
    }

    private fun consumeLaunchWasLocked(): Boolean {
        val value = lastLaunchWasLocked ?: false
        lastLaunchWasLocked = null
        return value
    }

    private fun isDeviceLocked(): Boolean {
        val keyguardManager = getSystemService(KeyguardManager::class.java)
        val powerManager = getSystemService(PowerManager::class.java)
        val keyguardLocked = keyguardManager?.isKeyguardLocked ?: false
        val interactive = powerManager?.isInteractive ?: true
        return keyguardLocked || !interactive
    }

    override fun onStop() {
        super.onStop()
        if (isFinishing && !isChangingConfigurations) {
            MediaControlPlugin.handleMediaAction("stop")
        }
    }
}
