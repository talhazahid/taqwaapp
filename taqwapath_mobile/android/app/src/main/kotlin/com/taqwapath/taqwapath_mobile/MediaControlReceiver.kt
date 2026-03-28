package com.taqwapath.taqwapath_mobile

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class MediaControlReceiver : BroadcastReceiver() {
    
    companion object {
        const val ACTION_PLAY = "play"
        const val ACTION_PAUSE = "pause"
        const val ACTION_NEXT = "next"
        const val ACTION_PREVIOUS = "previous"
        const val ACTION_STOP = "stop"
        const val ACTION_DELETE = "delete"
        private const val NOTIFICATION_ID = 1001
    }
    
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        
        // Use a singleton to communicate with MediaControlPlugin.
        // Avoid double-dispatching stop/delete events.
        if (action == ACTION_DELETE) {
            MediaControlPlugin.handleMediaAction("stop")
        } else {
            MediaControlPlugin.handleMediaAction(action)
        }

        // Ensure notification is cleared on stop/delete even if Flutter isn't available.
        if (action == ACTION_DELETE || action == ACTION_STOP) {
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancel(NOTIFICATION_ID)
        }
    }
}
