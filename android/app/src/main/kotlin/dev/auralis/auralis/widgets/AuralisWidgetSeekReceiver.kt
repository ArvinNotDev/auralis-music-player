package dev.auralis.auralis.widgets

import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.support.v4.media.MediaBrowserCompat
import android.support.v4.media.session.MediaControllerCompat

class AuralisWidgetSeekReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_SEEK_TO) return
        val targetPosition = intent.getLongExtra(EXTRA_POSITION_MS, -1L)
        if (targetPosition < 0L) return

        val appContext = context.applicationContext
        AuralisPlayerWidgetProvider.updateSeekPosition(appContext, targetPosition)

        val pendingResult = goAsync()
        val handler = Handler(Looper.getMainLooper())
        var browser: MediaBrowserCompat? = null
        var finished = false
        var timeout: Runnable? = null

        fun finish() {
            if (finished) return
            finished = true
            timeout?.let(handler::removeCallbacks)
            browser?.let { activeBrowser ->
                if (activeBrowser.isConnected) activeBrowser.disconnect()
            }
            pendingResult.finish()
        }

        val callback = object : MediaBrowserCompat.ConnectionCallback() {
            override fun onConnected() {
                try {
                    val activeBrowser = browser ?: return
                    val controller = MediaControllerCompat(
                        appContext,
                        activeBrowser.sessionToken,
                    )
                    controller.transportControls.seekTo(targetPosition)
                } catch (_: Exception) {
                    // Ignore a stale media session; the player remains usable.
                } finally {
                    finish()
                }
            }

            override fun onConnectionFailed() {
                finish()
            }

            override fun onConnectionSuspended() {
                finish()
            }
        }

        try {
            browser = MediaBrowserCompat(
                appContext,
                ComponentName(
                    appContext,
                    "com.ryanheise.audioservice.AudioService",
                ),
                callback,
                null,
            )
            timeout = Runnable { finish() }
            handler.postDelayed(timeout!!, CONNECTION_TIMEOUT_MS)
            browser?.connect()
        } catch (_: Exception) {
            finish()
        }
    }

    companion object {
        const val ACTION_SEEK_TO = "dev.auralis.auralis.widgets.action.SEEK_TO"
        const val EXTRA_POSITION_MS = "dev.auralis.auralis.widgets.extra.POSITION_MS"
        private const val CONNECTION_TIMEOUT_MS = 5000L
    }
}
