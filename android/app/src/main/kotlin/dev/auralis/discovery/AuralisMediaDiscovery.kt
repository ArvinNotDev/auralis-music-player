package dev.auralis.discovery

import android.Manifest
import android.app.Activity
import android.content.ContentResolver
import android.content.ContentUris
import android.database.ContentObserver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.InputStream
import java.util.concurrent.Executors

/** Attach to the existing audio_service activity; do not replace its superclass. */
class AuralisMediaDiscovery(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        private const val REQUEST = 24679
        private const val LIMIT = 128
        private val audioExtensions = setOf("mp3", "flac", "wav", "m4a", "aac", "ogg", "opus", "wma", "mp4", "aiff", "aif", "amr", "mka", "oga", "weba")
    }

    private val channel = MethodChannel(messenger, "dev.auralis.music/discovery")
    private val worker = Executors.newSingleThreadExecutor()
    private val resolver = activity.contentResolver
    private val prefs = activity.getSharedPreferences("auralis.permissions", Context.MODE_PRIVATE)
    private var pending: MethodChannel.Result? = null
    private var closed = false
    private val observedUris = mutableSetOf<Uri>()
    private val mediaObserver = object : ContentObserver(Handler(Looper.getMainLooper())) {
        override fun onChange(selfChange: Boolean, uri: Uri?) {
            if (!closed) channel.invokeMethod("mediaChanged", uri?.toString())
        }
    }

    init { channel.setMethodCallHandler(::handle) }

    private fun startObserving() {
        if (closed) return
        val volumes = try {
            names()
        } catch (_: Exception) {
            return
        }
        for (volume in volumes) {
            val uri = MediaStore.Audio.Media.getContentUri(volume)
            if (uri !in observedUris) {
                try {
                    resolver.registerContentObserver(uri, true, mediaObserver)
                    observedUris.add(uri)
                } catch (_: Exception) {
                    // Automatic discovery remains available through the periodic scan.
                }
            }
        }
    }

    private val permission: String
        get() = if (Build.VERSION.SDK_INT >= 33) "android.permission.READ_MEDIA_AUDIO" else Manifest.permission.READ_EXTERNAL_STORAGE

    private fun access(): String = when {
        Build.VERSION.SDK_INT < 23 || activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED -> "granted"
        activity.shouldShowRequestPermissionRationale(permission) -> "denied"
        prefs.getBoolean(permission, false) -> "blocked"
        else -> "needed"
    }

    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST) return false
        val callback = pending ?: return false
        pending = null
        // Store a denial only after Android actually returns a request result.
        prefs.edit().putBoolean(permission, access() != "granted").apply()
        if (access() == "granted") startObserving()
        callback.success(access())
        return true
    }

    fun close() {
        closed = true
        if (observedUris.isNotEmpty()) {
            try { resolver.unregisterContentObserver(mediaObserver) } catch (_: Exception) {}
            observedUris.clear()
        }
        channel.setMethodCallHandler(null)
        pending?.error("detached", "Host activity detached", null)
        pending = null
        worker.shutdownNow()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "access" -> {
                val status = access()
                if (status == "granted") startObserving()
                result.success(status)
            }
            "request" -> {
                val status = access()
                if (status == "granted" || status == "blocked" || Build.VERSION.SDK_INT < 23) {
                    if (status == "granted") startObserving()
                    result.success(status)
                } else if (pending != null) {
                    result.error("busy", "Permission request already active", null)
                } else {
                    pending = result
                    try { activity.requestPermissions(arrayOf(permission), REQUEST) }
                    catch (e: Exception) { pending = null; result.error("permission", e.message, null) }
                }
            }
            "settings" -> try {
                activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null)))
                result.success(null)
            } catch (e: Exception) { result.error("settings", e.message, null) }
            "volumes", "page", "item", "items", "artwork", "sameFile" -> worker.execute {
                try {
                    check(access() == "granted") { "Audio permission unavailable" }
                    val data: Any? = when (call.method) {
                        "volumes" -> volumes()
                        "page", "item", "items" -> page(call)
                        "artwork" -> artwork(call)
                        else -> sameFile(call)
                    }
                    activity.runOnUiThread { result.success(data) }
                } catch (e: Exception) {
                    activity.runOnUiThread { result.error("media_store", e.message, null) }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun names(): Set<String> = if (Build.VERSION.SDK_INT >= 29) MediaStore.getExternalVolumeNames(activity) else setOf("external")

    private fun volumes(): List<Map<String, Any?>> = names().sorted().map { name ->
        mapOf("name" to name, "version" to when {
            Build.VERSION.SDK_INT >= 30 -> MediaStore.getVersion(activity, name)
            Build.VERSION.SDK_INT >= 29 -> MediaStore.getVersion(activity)
            else -> "legacy"
        }, "generation" to if (Build.VERSION.SDK_INT >= 30) MediaStore.getGeneration(activity, name) else null)
    }

    private fun page(call: MethodCall): List<Map<String, Any?>> {
        val volume = requireNotNull(call.argument<String>("volume"))
        require(volume in names()) { "Media volume unavailable" }
        val after = call.argument<Number>("after")?.toLong() ?: -1L
        val itemId = call.argument<Number>("id")?.toLong()
        val itemIds = call.argument<List<Number>>("ids")
            ?.map { it.toLong() }
            ?.takeIf { it.isNotEmpty() }
        val since = call.argument<Number>("since")?.toLong()
        val through = call.argument<Number>("through")?.toLong()
        val identities = call.argument<Boolean>("identities") == true
        val columns = mutableListOf("_id", "_display_name", "mime_type", "is_music")
        if (!identities) {
            columns += listOf("_data", "title", "artist", "album", "album_id", "duration", "track", "date_modified", "_size")
            if (Build.VERSION.SDK_INT >= 29) columns += "relative_path"
            if (Build.VERSION.SDK_INT >= 30) columns += listOf("generation_modified", "album_artist", "genre")
        }
        var selection = when {
            itemIds != null -> "_id IN (${itemIds.joinToString(",") { "?" }})"
            itemId != null -> "_id = ?"
            else -> "_id > ?"
        }
        val args = when {
            itemIds != null -> itemIds.map { it.toString() }.toMutableList()
            itemId != null -> mutableListOf(itemId.toString())
            else -> mutableListOf(after.toString())
        }
        if (Build.VERSION.SDK_INT >= 30 &&
            !identities &&
            itemId == null &&
            itemIds == null
        ) {
            if (since != null) { selection += " AND (generation_modified > ? OR generation_added > ?)"; args += since.toString(); args += since.toString() }
            if (through != null) { selection += " AND generation_modified <= ?"; args += through.toString() }
        }
        val base = MediaStore.Audio.Media.getContentUri(volume)
        fun query(projection: List<String>) = if (Build.VERSION.SDK_INT >= 26) {
            resolver.query(base, projection.toTypedArray(), Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
                putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, args.toTypedArray())
                putStringArray(ContentResolver.QUERY_ARG_SORT_COLUMNS, arrayOf("_id"))
                putInt(ContentResolver.QUERY_ARG_SORT_DIRECTION, ContentResolver.QUERY_SORT_DIRECTION_ASCENDING)
                putInt(ContentResolver.QUERY_ARG_LIMIT, LIMIT)
            }, null)
        } else resolver.query(base, projection.toTypedArray(), selection, args.toTypedArray(), "_id ASC")
        // Some OEM providers do not expose optional tag columns on their views.
        val cursor = try { query(columns) } catch (e: IllegalArgumentException) {
            query(columns.filterNot { it == "album_artist" || it == "genre" })
        } ?: error("MediaStore did not return a cursor")
        val result = ArrayList<Map<String, Any?>>(LIMIT)
        cursor.use { c ->
            fun text(name: String): String? = c.getColumnIndex(name).let { if (it < 0 || c.isNull(it)) null else c.getString(it) }
            fun number(name: String): Long? = c.getColumnIndex(name).let { if (it < 0 || c.isNull(it)) null else c.getLong(it) }
            while (result.size < LIMIT && c.moveToNext()) {
                val key = number("_id") ?: continue
                val name = text("_display_name")
                val mime = text("mime_type")
                val extension = name?.substringAfterLast('.', "")?.lowercase(java.util.Locale.ROOT) ?: ""
                val included = number("is_music") == 1L || extension in audioExtensions || mime?.startsWith("audio/") == true
                val uri = ContentUris.withAppendedId(base, key).toString()
                if (!included || identities) {
                    result.add(mapOf("key" to key, "uri" to if (included) uri else null))
                } else {
                    val track = number("track")?.rem(1000)
                    val path = text("_data")
                    result.add(mapOf("key" to key, "uri" to uri, "name" to name, "source" to path,
                        "folder" to (text("relative_path")?.trimEnd('/') ?: path?.substringBeforeLast('/', "")),
                        "title" to tag(text("title")), "artist" to tag(text("artist")), "album" to tag(text("album")),
                        "albumArtist" to tag(text("album_artist")), "genre" to tag(text("genre")),
                        "albumKey" to number("album_id"), "duration" to number("duration"),
                        "track" to track?.takeIf { it > 0 }, "modified" to number("date_modified"),
                        "size" to number("_size"), "generation" to number("generation_modified")))
                }
            }
        }
        return result
    }

    private fun tag(text: String?): String? = text?.trim()?.takeIf { it.isNotEmpty() && it != "<unknown>" }

    private fun contentUri(call: MethodCall): Uri {
        val uri = Uri.parse(requireNotNull(call.argument<String>("uri")))
        require(uri.scheme == "content" && uri.authority == "media" && uri.pathSegments.size == 4 &&
            uri.pathSegments[1] == "audio" && uri.pathSegments[2] == "media" && uri.lastPathSegment?.toLongOrNull() != null)
        return uri
    }

    private fun artwork(call: MethodCall): String? {
        val uri = contentUri(call)
        val dir = File(requireNotNull(call.argument<String>("directory"))).canonicalFile
        val appDir = File(activity.applicationInfo.dataDir).canonicalPath
        require(dir.path.startsWith(appDir + File.separator))
        if (!dir.isDirectory && !dir.mkdirs()) return null
        val modified = call.argument<Number>("modified")?.toLong() ?: 0
        val generation = call.argument<Number>("generation")?.toLong() ?: 0
        val volume = uri.pathSegments.first().replace(Regex("[^a-zA-Z0-9_-]"), "_")
        val version = call.argument<String>("version").orEmpty().hashCode().toUInt().toString(16)
        val target = File(dir, "$volume-${uri.lastPathSegment}-$version-$modified-$generation-cover.img")
        if (target.isFile && target.length() > 0) {
            val cached = decodeCover(target.readBytes())
            if (cached != null) {
                cached.recycle()
                return target.path
            }
            // A truncated cache entry from an interrupted write must not
            // permanently shadow the embedded image on the next scan.
            target.delete()
        }
        val reader = MediaMetadataRetriever()
        val embedded = try {
            reader.setDataSource(activity, uri)
            reader.embeddedPicture
        } catch (_: Exception) {
            null
        } finally {
            try { reader.release() } catch (_: Exception) {}
        }
        val bitmap = decodeCover(embedded) ?: decodeCover(albumArtwork(uri)) ?: return null
        var temp: File? = null
        return try {
            val output = File.createTempFile("cover-", ".tmp", dir)
            temp = output
            val format = if (bitmap.hasAlpha()) Bitmap.CompressFormat.PNG else Bitmap.CompressFormat.JPEG
            val written = output.outputStream().use { bitmap.compress(format, 88, it) }
            if (written && output.renameTo(target)) target.path else null
        } finally {
            bitmap.recycle()
            temp?.delete()
        }
    }

    private fun decodeCover(bytes: ByteArray?): Bitmap? {
        if (bytes == null || bytes.isEmpty() || bytes.size > 8 * 1024 * 1024) return null
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
        if (options.outWidth <= 0 || options.outHeight <= 0) return null
        val longest = maxOf(options.outWidth, options.outHeight)
        var sample = 1
        while (longest / sample > 1536) sample *= 2
        options.inJustDecodeBounds = false
        options.inSampleSize = sample
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
    }

    /** Fall back to the MediaStore album-art provider when tags contain no embedded image. */
    private fun albumArtwork(uri: Uri): ByteArray? {
        return try {
            val albumId = resolver.query(
                uri,
                arrayOf(MediaStore.Audio.Media.ALBUM_ID),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getLong(0) else null
            }?.takeIf { it > 0 } ?: return null
            val volume = uri.pathSegments.firstOrNull() ?: return null
            val artworkUri = Uri.parse("content://media/$volume/audio/albumart/$albumId")
            val input = resolver.openInputStream(artworkUri) ?: return null
            val output = java.io.ByteArrayOutputStream()
            input.use { stream ->
                val buffer = ByteArray(32 * 1024)
                var total = 0
                while (true) {
                    val count = stream.read(buffer)
                    if (count < 0) break
                    total += count
                    if (total > 8 * 1024 * 1024) return null
                    output.write(buffer, 0, count)
                }
            }
            output.toByteArray().takeIf { it.isNotEmpty() }
        } catch (_: Exception) {
            null
        }
    }

    private fun sameFile(call: MethodCall): Boolean {
        val uri = contentUri(call)
        val file = File(requireNotNull(call.argument<String>("path")))
        val size = call.argument<Number>("size")?.toLong() ?: -1L
        if (!file.isFile || size <= 0 || file.length() != size) return false
        return try {
            resolver.openInputStream(uri)?.buffered()?.use { source ->
                file.inputStream().buffered().use { copy -> equalBytes(source, copy) }
            } ?: false
        } catch (_: Exception) { false }
    }

    private fun equalBytes(a: InputStream, b: InputStream): Boolean {
        val left = ByteArray(65536)
        val right = ByteArray(65536)
        fun read(input: InputStream, bytes: ByteArray): Int {
            var offset = 0
            while (offset < bytes.size) {
                val count = input.read(bytes, offset, bytes.size - offset)
                if (count <= 0) break
                offset += count
            }
            return offset
        }
        while (!Thread.currentThread().isInterrupted) {
            val size = read(a, left)
            if (size != read(b, right)) return false
            for (i in 0 until size) if (left[i] != right[i]) return false
            if (size < left.size) return true
        }
        return false
    }
}
