package com.taqwapath.taqwapath_mobile

import android.content.Intent
import com.taqwapath.taqwapath_mobile.widget.WidgetBridgePlugin
import com.taqwapath.taqwapath_mobile.widget.WidgetConstants
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var widgetTarget: String? = null
    private var navigationSink: EventChannel.EventSink? = null

    companion object {
        private const val NAV_CHANNEL = "com.taqwapath/navigation"
        private const val NAV_EVENT_CHANNEL = "com.taqwapath/navigation_events"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(WidgetBridgePlugin())
        flutterEngine.plugins.add(MediaControlPlugin())

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NAV_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getWidgetTarget" -> result.success(consumeWidgetTarget())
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

        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        val target = intent?.getStringExtra(WidgetConstants.EXTRA_WIDGET_TARGET)
        if (!target.isNullOrEmpty()) {
            widgetTarget = target
            navigationSink?.success(target)
        }
    }

    private fun consumeWidgetTarget(): String? {
        val target = widgetTarget
        widgetTarget = null
        return target
    }

    override fun onStop() {
        super.onStop()
        if (isFinishing && !isChangingConfigurations) {
            MediaControlPlugin.handleMediaAction("stop")
        }
    }
}
