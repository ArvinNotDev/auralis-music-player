package dev.auralis.auralis.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.view.KeyEvent
import android.widget.RemoteViews
import dev.auralis.auralis.MainActivity
import dev.auralis.auralis.R
import java.io.File
import java.io.InputStream
import kotlin.math.max
import kotlin.math.min

data class WidgetPalette(
    val accent: Int,
    val secondaryAccent: Int,
    val foreground: Int,
    val muted: Int,
    val layout: Int,
)

object WidgetPalettes {
    val obsidian = WidgetPalette(0xFF08D8E8.toInt(), 0xFF83B8FF.toInt(), 0xFFEAF5FA.toInt(), 0xFFA5BAC8.toInt(), R.layout.auralis_player_widget_obsidian)
    val amethyst = WidgetPalette(0xFFC6A4FF.toInt(), 0xFFEDB5F2.toInt(), 0xFFF3EAFB.toInt(), 0xFFC6B5D6.toInt(), R.layout.auralis_player_widget_amethyst)
    val porcelain = WidgetPalette(0xFF215F5A.toInt(), 0xFF4C837B.toInt(), 0xFF202C2A.toInt(), 0xFF667571.toInt(), R.layout.auralis_player_widget_porcelain)
    val sunset = WidgetPalette(0xFFFF9B72.toInt(), 0xFFFFC56B.toInt(), 0xFFFFF0E8.toInt(), 0xFFD6B6AA.toInt(), R.layout.auralis_player_widget_sunset)
    val spotify = WidgetPalette(0xFF1ED760.toInt(), 0xFF8FE3AA.toInt(), 0xFFF5FFF6.toInt(), 0xFFA0B1A2.toInt(), R.layout.auralis_player_widget_spotify)
    val soundCloud = WidgetPalette(0xFFFF6A1A.toInt(), 0xFFFFAE64.toInt(), 0xFFFFF3EA.toInt(), 0xFFC0B1A6.toInt(), R.layout.auralis_player_widget_soundcloud)
    val aurora = WidgetPalette(0xFF48D8E4.toInt(), 0xFF8B9CFF.toInt(), 0xFFEAF8FF.toInt(), 0xFFA0BACB.toInt(), R.layout.auralis_player_widget_aurora)
    val forest = WidgetPalette(0xFF88D498.toInt(), 0xFFD4C47A.toInt(), 0xFFEFF8F0.toInt(), 0xFF9FB5A5.toInt(), R.layout.auralis_player_widget_forest)
    val roseQuartz = WidgetPalette(0xFFFF83A8.toInt(), 0xFFC7A5FF.toInt(), 0xFFFFF0F6.toInt(), 0xFFC9AFC0.toInt(), R.layout.auralis_player_widget_rose_quartz)
}

open class AuralisPlayerWidgetProvider : AppWidgetProvider() {
    protected open val widgetPalette: WidgetPalette
        get() = WidgetPalettes.obsidian

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { appWidgetId ->
            renderWidget(context, appWidgetManager, appWidgetId, widgetPalette)
        }
    }

    companion object {
        private const val PREFERENCES = "auralis_home_widget"
        private const val KEY_TITLE = "title"
        private const val KEY_ARTIST = "artist"
        private const val KEY_ARTWORK = "artwork"
        private const val KEY_DURATION = "duration"
        private const val KEY_POSITION = "position"
        private const val KEY_PLAYING = "playing"

        private val providers: List<Pair<Class<out AuralisPlayerWidgetProvider>, WidgetPalette>> = listOf(
            Pair(ObsidianWidgetProvider::class.java, WidgetPalettes.obsidian),
            Pair(AmethystWidgetProvider::class.java, WidgetPalettes.amethyst),
            Pair(PorcelainWidgetProvider::class.java, WidgetPalettes.porcelain),
            Pair(SunsetWidgetProvider::class.java, WidgetPalettes.sunset),
            Pair(SpotifyWidgetProvider::class.java, WidgetPalettes.spotify),
            Pair(SoundCloudWidgetProvider::class.java, WidgetPalettes.soundCloud),
            Pair(AuroraWidgetProvider::class.java, WidgetPalettes.aurora),
            Pair(ForestWidgetProvider::class.java, WidgetPalettes.forest),
            Pair(RoseQuartzWidgetProvider::class.java, WidgetPalettes.roseQuartz),
        )

        fun updatePlayback(context: Context, data: Map<*, *>) {
            val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            val duration = max(0L, (data["durationMs"] as? Number)?.toLong() ?: 0L)
            val rawPosition = max(0L, (data["positionMs"] as? Number)?.toLong() ?: 0L)
            val position = if (duration > 0L) min(rawPosition, duration) else rawPosition
            preferences.edit()
                .putString(KEY_TITLE, data["title"] as? String ?: "")
                .putString(KEY_ARTIST, data["artist"] as? String ?: "")
                .putString(KEY_ARTWORK, data["artworkPath"] as? String ?: "")
                .putLong(KEY_DURATION, duration)
                .putLong(KEY_POSITION, position)
                .putBoolean(KEY_PLAYING, data["isPlaying"] as? Boolean ?: false)
                .apply()

            val manager = AppWidgetManager.getInstance(context)
            providers.forEach { entry ->
                val ids = manager.getAppWidgetIds(ComponentName(context, entry.first))
                ids.forEach { appWidgetId ->
                    renderWidget(context, manager, appWidgetId, entry.second)
                }
            }
        }

        private fun renderWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int,
            palette: WidgetPalette,
        ) {
            val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            val title = preferences.getString(KEY_TITLE, "").orEmpty()
            val artist = preferences.getString(KEY_ARTIST, "").orEmpty()
            val artworkPath = preferences.getString(KEY_ARTWORK, "").orEmpty()
            val duration = preferences.getLong(KEY_DURATION, 0L)
            val position = preferences.getLong(KEY_POSITION, 0L)
            val playing = preferences.getBoolean(KEY_PLAYING, false)
            val hasTrack = title.isNotBlank()

            val views = RemoteViews(context.packageName, palette.layout)
            views.setTextColor(R.id.widget_brand, palette.accent)
            views.setTextColor(R.id.widget_status, palette.muted)
            views.setTextColor(R.id.widget_title, palette.foreground)
            views.setTextColor(R.id.widget_artist, palette.muted)
            views.setInt(R.id.widget_brand_icon, "setColorFilter", palette.accent)
            views.setInt(R.id.widget_previous, "setColorFilter", palette.secondaryAccent)
            views.setInt(R.id.widget_next, "setColorFilter", palette.secondaryAccent)
            views.setInt(R.id.widget_play_pause, "setColorFilter", palette.accent)
            views.setInt(R.id.widget_artwork_placeholder, "setColorFilter", palette.accent)

            views.setTextViewText(
                R.id.widget_title,
                if (hasTrack) title else context.getString(R.string.widget_empty_title),
            )
            views.setTextViewText(
                R.id.widget_artist,
                if (hasTrack) artist.ifBlank { context.getString(R.string.widget_unknown_artist) }
                else context.getString(R.string.widget_empty_artist),
            )
            val status = when {
                !hasTrack -> R.string.widget_ready
                playing -> R.string.widget_playing
                else -> R.string.widget_paused
            }
            views.setTextViewText(R.id.widget_status, context.getString(status))
            views.setImageViewResource(
                R.id.widget_play_pause,
                if (playing) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )

            val bitmap = WidgetArtworkCache.load(context, artworkPath)
            if (bitmap == null) {
                views.setViewVisibility(R.id.widget_artwork, android.view.View.GONE)
                views.setViewVisibility(R.id.widget_artwork_placeholder, android.view.View.VISIBLE)
            } else {
                views.setImageViewBitmap(R.id.widget_artwork, bitmap)
                views.setViewVisibility(R.id.widget_artwork, android.view.View.VISIBLE)
                views.setViewVisibility(R.id.widget_artwork_placeholder, android.view.View.GONE)
            }

            val progress = if (duration > 0L) {
                ((position.coerceAtMost(duration).toDouble() / duration.toDouble()) * 1000.0).toInt()
            } else {
                0
            }
            views.setProgressBar(R.id.widget_progress, 1000, progress, false)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setColorStateList(
                    R.id.widget_progress,
                    "setProgressTintList",
                    ColorStateList.valueOf(palette.accent),
                )
                views.setColorStateList(
                    R.id.widget_progress,
                    "setProgressBackgroundTintList",
                    ColorStateList.valueOf(palette.muted and 0x55FFFFFF),
                )
            }

            val openIntent = Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            val openPendingIntent = PendingIntent.getActivity(
                context,
                100000 + appWidgetId,
                openIntent,
                pendingIntentFlags(),
            )
            views.setOnClickPendingIntent(R.id.widget_root, openPendingIntent)
            views.setOnClickPendingIntent(
                R.id.widget_previous,
                mediaButtonPendingIntent(context, appWidgetId, KeyEvent.KEYCODE_MEDIA_PREVIOUS),
            )
            views.setOnClickPendingIntent(
                R.id.widget_play_pause,
                mediaButtonPendingIntent(context, appWidgetId, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE),
            )
            views.setOnClickPendingIntent(
                R.id.widget_next,
                mediaButtonPendingIntent(context, appWidgetId, KeyEvent.KEYCODE_MEDIA_NEXT),
            )

            manager.updateAppWidget(appWidgetId, views)
        }

        private fun mediaButtonPendingIntent(
            context: Context,
            appWidgetId: Int,
            keyCode: Int,
        ): PendingIntent {
            val receiver = ComponentName(
                context,
                "com.ryanheise.audioservice.MediaButtonReceiver",
            )
            val intent = Intent(Intent.ACTION_MEDIA_BUTTON).apply {
                component = receiver
                putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, keyCode))
            }
            return PendingIntent.getBroadcast(
                context,
                (appWidgetId * 31) + keyCode,
                intent,
                pendingIntentFlags(),
            )
        }

        private fun pendingIntentFlags(): Int =
            PendingIntent.FLAG_UPDATE_CURRENT or (
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_IMMUTABLE
                } else {
                    0
                }
            )
    }
}

class ObsidianWidgetProvider : AuralisPlayerWidgetProvider() {
    override val widgetPalette: WidgetPalette get() = WidgetPalettes.obsidian
}
class AmethystWidgetProvider : AuralisPlayerWidgetProvider() {
    override val widgetPalette: WidgetPalette get() = WidgetPalettes.amethyst
}
class PorcelainWidgetProvider : AuralisPlayerWidgetProvider() {
    override val widgetPalette: WidgetPalette get() = WidgetPalettes.porcelain
}
class SunsetWidgetProvider : AuralisPlayerWidgetProvider() {
    override val widgetPalette: WidgetPalette get() = WidgetPalettes.sunset
}
class SpotifyWidgetProvider : AuralisPlayerWidgetProvider() {
    override val widgetPalette: WidgetPalette get() = WidgetPalettes.spotify
}
class SoundCloudWidgetProvider : AuralisPlayerWidgetProvider() {
    override val widgetPalette: WidgetPalette get() = WidgetPalettes.soundCloud
}
class AuroraWidgetProvider : AuralisPlayerWidgetProvider() {
    override val widgetPalette: WidgetPalette get() = WidgetPalettes.aurora
}
class ForestWidgetProvider : AuralisPlayerWidgetProvider() {
    override val widgetPalette: WidgetPalette get() = WidgetPalettes.forest
}
class RoseQuartzWidgetProvider : AuralisPlayerWidgetProvider() {
    override val widgetPalette: WidgetPalette get() = WidgetPalettes.roseQuartz
}

private object WidgetArtworkCache {
    @Volatile private var cachedPath: String? = null
    @Volatile private var cachedBitmap: Bitmap? = null

    @Synchronized
    fun load(context: Context, path: String): Bitmap? {
        if (path.isBlank()) return null
        if (cachedPath == path) return cachedBitmap

        cachedPath = path
        cachedBitmap = null
        try {
            fun openStream(): InputStream? {
                val uri = Uri.parse(path)
                return when (uri.scheme) {
                    "content", "file" -> context.contentResolver.openInputStream(uri)
                    else -> File(path).takeIf { it.isFile }?.inputStream()
                }
            }

            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            openStream()?.use { BitmapFactory.decodeStream(it, null, bounds) }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

            val longestSide = max(bounds.outWidth, bounds.outHeight)
            var sampleSize = 1
            while (longestSide / sampleSize > 320) sampleSize *= 2
            val options = BitmapFactory.Options().apply {
                inSampleSize = sampleSize
                inPreferredConfig = Bitmap.Config.ARGB_8888
            }
            val bitmap = openStream()?.use { BitmapFactory.decodeStream(it, null, options) }
            cachedBitmap = bitmap
            return bitmap
        } catch (_: Exception) {
            return null
        }
    }
}
