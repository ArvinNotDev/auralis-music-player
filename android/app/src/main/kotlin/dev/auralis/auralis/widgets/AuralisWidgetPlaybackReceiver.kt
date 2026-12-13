package dev.auralis.auralis.widgets

import android.app.ActivityManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.KeyEvent

/**
 * Starts/resumes playback from the home-screen widget without opening the UI.
 *
 * audio_service can drop the first media-button callback while its headless
 * Flutter engine is still attaching the Dart AudioHandler. Persist a one-shot
 * play request before waking the service so Dart can replay it after restoring
 * the saved queue.
 */
class AuralisWidgetPlaybackReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != ACTION_PLAY_PAUSE) return

        val appContext = context.applicationContext
        val eventKeyCode = if (isAudioServiceRunning(appContext)) {
            // The service is already alive: let its current session toggle.
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
        } else {
            // Cold start: the current widget state may be stale after the app
            // process was removed, so this action must always mean "Play".
            appContext.getSharedPreferences(
                FLUTTER_PREFERENCES,
                Context.MODE_PRIVATE,
            ).edit()
                .putBoolean(PENDING_PLAY_KEY, true)
                .commit()

            // audio_service reserves KEYCODE_MUTE as its explicit Play action.
            KeyEvent.KEYCODE_MUTE
        }

        val mediaButtonIntent = Intent(Intent.ACTION_MEDIA_BUTTON).apply {
            component = ComponentName(
                appContext,
                MEDIA_BUTTON_RECEIVER,
            )
            putExtra(
                Intent.EXTRA_KEY_EVENT,
                KeyEvent(KeyEvent.ACTION_DOWN, eventKeyCode),
            )
        }
        appContext.sendBroadcast(mediaButtonIntent)
    }

    @Suppress("DEPRECATION")
    private fun isAudioServiceRunning(context: Context): Boolean {
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE)
            as? ActivityManager ?: return false
        return try {
            manager.getRunningServices(Int.MAX_VALUE).any { service ->
                service.service.packageName == context.packageName &&
                    service.service.className == AUDIO_SERVICE
            }
        } catch (_: SecurityException) {
            false
        }
    }

    companion object {
        const val ACTION_PLAY_PAUSE =
            "dev.auralis.auralis.widgets.action.PLAY_PAUSE"

        private const val FLUTTER_PREFERENCES = "FlutterSharedPreferences"
        private const val PENDING_PLAY_KEY = "flutter.widget_pending_play"
        private const val AUDIO_SERVICE = "com.ryanheise.audioservice.AudioService"
        private const val MEDIA_BUTTON_RECEIVER =
            "com.ryanheise.audioservice.MediaButtonReceiver"
    }
}
