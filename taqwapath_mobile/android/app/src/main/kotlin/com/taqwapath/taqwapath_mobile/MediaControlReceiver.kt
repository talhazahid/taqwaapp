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
        
        // Use a singleton to communicate with MediaControlPlugin
        MediaControlPlugin.Companion.handleMediaAction(action)
        
        // Handle delete action to stop playback and clear notification
        if (action == ACTION_DELETE || action == ACTION_STOP) {
            MediaControlPlugin.Companion.handleMediaAction("stop")
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancel(NOTIFICATION_ID)
        }
    }
}
