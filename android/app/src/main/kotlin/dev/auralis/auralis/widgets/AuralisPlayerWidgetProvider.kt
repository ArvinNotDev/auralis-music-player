package dev.auralis.auralis.widgets

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.TypedValue
import android.view.KeyEvent
import android.view.View
import android.widget.RemoteViews
import dev.auralis.auralis.MainActivity
import dev.auralis.auralis.R
import java.io.File
import java.io.InputStream
import java.util.Locale
import kotlin.math.max
import kotlin.math.min

data class WidgetPalette(
    val layout: Int,
)

object WidgetPalettes {
    val obsidian = WidgetPalette(R.layout.auralis_player_widget_obsidian)
    val amethyst = WidgetPalette(R.layout.auralis_player_widget_amethyst)
    val porcelain = WidgetPalette(R.layout.auralis_player_widget_porcelain)
    val sunset = WidgetPalette(R.layout.auralis_player_widget_sunset)
    val spotify = WidgetPalette(R.layout.auralis_player_widget_spotify)
    val soundCloud = WidgetPalette(R.layout.auralis_player_widget_soundcloud)
    val aurora = WidgetPalette(R.layout.auralis_player_widget_aurora)
    val forest = WidgetPalette(R.layout.auralis_player_widget_forest)
    val roseQuartz = WidgetPalette(R.layout.auralis_player_widget_rose_quartz)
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
        synchronizeEqualizerAnimation(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        renderWidget(context, appWidgetManager, appWidgetId, widgetPalette)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        synchronizeEqualizerAnimation(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        synchronizeEqualizerAnimation(context)
    }

    companion object {
        const val ACTION_WIDGET_SEEK = "dev.auralis.auralis.widgets.action.SEEK_TO"
        const val EXTRA_WIDGET_SEEK_POSITION_MS = "dev.auralis.auralis.widgets.extra.POSITION_MS"
        const val ACTION_WIDGET_PLAY_PAUSE = "dev.auralis.auralis.widgets.action.PLAY_PAUSE"
        private const val PREFERENCES = "auralis_home_widget"
        private const val KEY_TITLE = "title"
        private const val KEY_ARTIST = "artist"
        private const val KEY_ARTWORK = "artwork"
        private const val KEY_DURATION = "duration"
        private const val KEY_POSITION = "position"
        private const val KEY_POSITION_UPDATED_AT = "position_updated_at"
        private const val KEY_PLAYING = "playing"
        private const val SEEK_ZONE_COUNT = 20
        private const val ANIMATION_INTERVAL_MS = 620L

        private val equalizerFrames = intArrayOf(
            R.drawable.widget_eq_frame_1,
            R.drawable.widget_eq_frame_2,
            R.drawable.widget_eq_frame_3,
            R.drawable.widget_eq_frame_4,
        )
        private val seekZoneIds = intArrayOf(
            R.id.widget_seek_zone_00,
            R.id.widget_seek_zone_01,
            R.id.widget_seek_zone_02,
            R.id.widget_seek_zone_03,
            R.id.widget_seek_zone_04,
            R.id.widget_seek_zone_05,
            R.id.widget_seek_zone_06,
            R.id.widget_seek_zone_07,
            R.id.widget_seek_zone_08,
            R.id.widget_seek_zone_09,
            R.id.widget_seek_zone_10,
            R.id.widget_seek_zone_11,
            R.id.widget_seek_zone_12,
            R.id.widget_seek_zone_13,
            R.id.widget_seek_zone_14,
            R.id.widget_seek_zone_15,
            R.id.widget_seek_zone_16,
            R.id.widget_seek_zone_17,
            R.id.widget_seek_zone_18,
            R.id.widget_seek_zone_19,
        )

        private val animationHandler = Handler(Looper.getMainLooper())
        private var animationRunnable: Runnable? = null
        private var animationFrame = 0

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
                .putLong(KEY_POSITION_UPDATED_AT, SystemClock.elapsedRealtime())
                .putBoolean(KEY_PLAYING, data["isPlaying"] as? Boolean ?: false)
                .apply()

            val manager = AppWidgetManager.getInstance(context)
            providers.forEach { entry ->
                val ids = manager.getAppWidgetIds(ComponentName(context, entry.first))
                ids.forEach { appWidgetId ->
                    renderWidget(context, manager, appWidgetId, entry.second)
                }
            }
            synchronizeEqualizerAnimation(context)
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
            val position = currentPosition(preferences)
            val playing = preferences.getBoolean(KEY_PLAYING, false)
            val hasTrack = title.isNotBlank()

            val views = RemoteViews(context.packageName, palette.layout)
            applyResponsiveControlSizing(manager, appWidgetId, views)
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
            views.setTextViewText(R.id.widget_position, formatTime(position))
            views.setTextViewText(R.id.widget_duration, formatTime(duration))
            views.setImageViewResource(
                R.id.widget_play_pause,
                if (playing) R.drawable.ic_widget_pause else R.drawable.ic_widget_play,
            )
            views.setImageViewResource(R.id.widget_equalizer, equalizerFrames[0])
            views.setViewVisibility(
                R.id.widget_equalizer,
                if (playing && hasTrack) View.VISIBLE else View.GONE,
            )

            val bitmap = WidgetArtworkCache.load(context, artworkPath)
            if (bitmap == null) {
                views.setViewVisibility(R.id.widget_artwork, View.GONE)
                views.setViewVisibility(R.id.widget_artwork_placeholder, View.VISIBLE)
            } else {
                views.setImageViewBitmap(R.id.widget_artwork, bitmap)
                views.setViewVisibility(R.id.widget_artwork, View.VISIBLE)
                views.setViewVisibility(R.id.widget_artwork_placeholder, View.GONE)
            }

            val progress = progressValue(position, duration)
            views.setProgressBar(R.id.widget_progress, 1000, progress, false)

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
                widgetPlayPausePendingIntent(context, appWidgetId),
            )
            views.setOnClickPendingIntent(
                R.id.widget_next,
                mediaButtonPendingIntent(context, appWidgetId, KeyEvent.KEYCODE_MEDIA_NEXT),
            )

            seekZoneIds.forEachIndexed { index, viewId ->
                views.setOnClickPendingIntent(
                    viewId,
                    seekPendingIntent(context, appWidgetId, index, duration),
                )
            }

            manager.updateAppWidget(appWidgetId, views)
        }

        private data class WidgetControlSize(
            val sideWidth: Int,
            val playWidth: Int,
            val sideHeight: Int,
            val playHeight: Int,
            val spacing: Int,
        )

        private fun applyResponsiveControlSizing(
            manager: AppWidgetManager,
            appWidgetId: Int,
            views: RemoteViews,
        ) {
            // RemoteViews size overrides are available from Android 12.
            // Older versions use the compact dimensions defined in the layouts.
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return

            val widgetWidthDp = manager.getAppWidgetOptions(appWidgetId).getInt(
                AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,
                220,
            ).coerceAtLeast(220)

            val size = when {
                widgetWidthDp < 240 -> WidgetControlSize(24, 32, 24, 30, 4)
                widgetWidthDp < 260 -> WidgetControlSize(30, 38, 28, 34, 6)
                widgetWidthDp < 280 -> WidgetControlSize(36, 44, 32, 36, 8)
                else -> WidgetControlSize(40, 48, 36, 38, 12)
            }
            val dip = TypedValue.COMPLEX_UNIT_DIP

            views.setViewLayoutWidth(R.id.widget_previous, size.sideWidth.toFloat(), dip)
            views.setViewLayoutHeight(R.id.widget_previous, size.sideHeight.toFloat(), dip)
            views.setViewLayoutMargin(
                R.id.widget_previous,
                RemoteViews.MARGIN_END,
                size.spacing.toFloat(),
                dip,
            )
            views.setViewLayoutWidth(R.id.widget_play_pause, size.playWidth.toFloat(), dip)
            views.setViewLayoutHeight(R.id.widget_play_pause, size.playHeight.toFloat(), dip)
            views.setViewLayoutWidth(R.id.widget_next, size.sideWidth.toFloat(), dip)
            views.setViewLayoutHeight(R.id.widget_next, size.sideHeight.toFloat(), dip)
            views.setViewLayoutMargin(
                R.id.widget_next,
                RemoteViews.MARGIN_START,
                size.spacing.toFloat(),
                dip,
            )
        }

        private fun seekPendingIntent(
            context: Context,
            appWidgetId: Int,
            zoneIndex: Int,
            durationMs: Long,
        ): PendingIntent {
            val target = if (durationMs <= 0L) {
                0L
            } else {
                (durationMs.toDouble() * (zoneIndex + 0.5) / SEEK_ZONE_COUNT).toLong()
            }
            val intent = Intent(context, MainActivity::class.java).apply {
                action = ACTION_WIDGET_SEEK
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP,
                )
                putExtra(EXTRA_WIDGET_SEEK_POSITION_MS, target)
            }
            return PendingIntent.getActivity(
                context,
                500000 + (appWidgetId * SEEK_ZONE_COUNT) + zoneIndex,
                intent,
                pendingIntentFlags(),
            )
        }

        private fun widgetPlayPausePendingIntent(
            context: Context,
            appWidgetId: Int,
        ): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = ACTION_WIDGET_PLAY_PAUSE
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP,
                )
            }
            return PendingIntent.getActivity(
                context,
                800000 + appWidgetId,
                intent,
                pendingIntentFlags(),
            )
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

        private fun synchronizeEqualizerAnimation(context: Context) {
            val appContext = context.applicationContext
            val preferences = appContext.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            val manager = AppWidgetManager.getInstance(appContext)
            val hasWidgets = providers.any { (providerClass, _) ->
                manager.getAppWidgetIds(ComponentName(appContext, providerClass)).isNotEmpty()
            }
            val shouldAnimate = preferences.getBoolean(KEY_PLAYING, false) && hasWidgets
            if (!shouldAnimate) {
                animationRunnable?.let(animationHandler::removeCallbacks)
                animationRunnable = null
                return
            }
            if (animationRunnable != null) return

            val task = object : Runnable {
                override fun run() {
                    val currentPreferences = appContext.getSharedPreferences(
                        PREFERENCES,
                        Context.MODE_PRIVATE,
                    )
                    val stillPlaying = currentPreferences.getBoolean(KEY_PLAYING, false)
                    if (!stillPlaying) {
                        animationRunnable = null
                        return
                    }

                    animationFrame = (animationFrame + 1) % equalizerFrames.size
                    val position = currentPosition(currentPreferences)
                    val duration = max(0L, currentPreferences.getLong(KEY_DURATION, 0L))
                    val progress = progressValue(position, duration)

                    providers.forEach { (providerClass, palette) ->
                        val ids = manager.getAppWidgetIds(ComponentName(appContext, providerClass))
                        if (ids.isNotEmpty()) {
                            val partialViews = RemoteViews(appContext.packageName, palette.layout)
                            partialViews.setImageViewResource(
                                R.id.widget_equalizer,
                                equalizerFrames[animationFrame],
                            )
                            partialViews.setProgressBar(R.id.widget_progress, 1000, progress, false)
                            partialViews.setTextViewText(R.id.widget_position, formatTime(position))
                            partialViews.setTextViewText(R.id.widget_duration, formatTime(duration))
                            manager.partiallyUpdateAppWidget(ids, partialViews)
                        }
                    }
                    animationHandler.postDelayed(this, ANIMATION_INTERVAL_MS)
                }
            }
            animationRunnable = task
            animationHandler.post(task)
        }

        private fun currentPosition(preferences: android.content.SharedPreferences): Long {
            val savedPosition = max(0L, preferences.getLong(KEY_POSITION, 0L))
            if (!preferences.getBoolean(KEY_PLAYING, false)) return savedPosition
            val updatedAt = preferences.getLong(KEY_POSITION_UPDATED_AT, 0L)
            val elapsed = max(0L, SystemClock.elapsedRealtime() - updatedAt)
            val duration = max(0L, preferences.getLong(KEY_DURATION, 0L))
            val extrapolated = savedPosition + elapsed
            return if (duration > 0L) min(extrapolated, duration) else extrapolated
        }

        private fun formatTime(positionMs: Long): String {
            val totalSeconds = max(0L, positionMs) / 1000L
            val seconds = totalSeconds % 60L
            val totalMinutes = totalSeconds / 60L
            return if (totalMinutes >= 60L) {
                String.format(
                    Locale.US,
                    "%d:%02d:%02d",
                    totalMinutes / 60L,
                    totalMinutes % 60L,
                    seconds,
                )
            } else {
                String.format(Locale.US, "%d:%02d", totalMinutes, seconds)
            }
        }

        private fun progressValue(positionMs: Long, durationMs: Long): Int {
            if (durationMs <= 0L) return 0
            return ((min(max(0L, positionMs), durationMs).toDouble() /
                durationMs.toDouble()) * 1000.0).toInt().coerceIn(0, 1000)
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
        if (path.isBlank()) {
            cachedPath = null
            cachedBitmap = null
            return null
        }
        // Retry failed decodes: media artwork may become readable after the first update.
        if (cachedPath == path && cachedBitmap != null) return cachedBitmap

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
            cachedBitmap = null
            return null
        } catch (_: OutOfMemoryError) {
            cachedBitmap = null
            return null
        }
    }
}
