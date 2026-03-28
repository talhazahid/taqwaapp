package com.taqwapath.taqwapath_mobile

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.KeyEvent

class MediaButtonEventReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val event: KeyEvent? =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_KEY_EVENT, KeyEvent::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_KEY_EVENT)
            }

        if (event == null || event.action != KeyEvent.ACTION_DOWN) return

        when (event.keyCode) {
            KeyEvent.KEYCODE_MEDIA_PLAY -> MediaControlPlugin.handleMediaAction("play")
            KeyEvent.KEYCODE_MEDIA_PAUSE -> MediaControlPlugin.handleMediaAction("pause")
            KeyEvent.KEYCODE_MEDIA_NEXT -> MediaControlPlugin.handleMediaAction("next")
            KeyEvent.KEYCODE_MEDIA_PREVIOUS -> MediaControlPlugin.handleMediaAction("previous")
            KeyEvent.KEYCODE_MEDIA_STOP -> MediaControlPlugin.handleMediaAction("stop")
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
            KeyEvent.KEYCODE_HEADSETHOOK -> {
                if (MediaControlPlugin.isCurrentlyPlaying()) {
                    MediaControlPlugin.handleMediaAction("pause")
                } else {
                    MediaControlPlugin.handleMediaAction("play")
                }
            }
        }
    }
}

