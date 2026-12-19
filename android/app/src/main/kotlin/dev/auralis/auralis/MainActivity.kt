package dev.auralis.auralis

import android.Manifest
import android.app.Activity
import android.app.RecoverableSecurityException
import android.content.ClipData
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.MediaScannerConnection
import android.media.RingtoneManager
import android.net.Uri
import android.os.Bundle
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import com.ryanheise.audioservice.AudioServiceActivity
import dev.auralis.discovery.AuralisMediaDiscovery
import dev.auralis.auralis.widgets.AuralisPlayerWidgetProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.InputStream

class MainActivity : AudioServiceActivity() {
    private var mediaDiscovery: AuralisMediaDiscovery? = null
    private var notificationPermissionResult: MethodChannel.Result? = null
    private var widgetChannel: MethodChannel? = null
    private var widgetBridgeReady = false
    private var pendingWidgetSeekMs: Long? = null

    private data class PendingSystemSound(
        val uri: Uri,
        val type: Int,
        val result: MethodChannel.Result,
    )

    private data class PendingDelete(
        val uri: Uri,
        val result: MethodChannel.Result,
        val retryAfterConsent: Boolean,
    )

    private data class BulkDeleteItem(
        val id: String,
        val uri: Uri?,
        val file: File?,
    )

    private data class PendingBulkDelete(
        val items: List<BulkDeleteItem>,
        val result: MethodChannel.Result,
        val deletedIds: MutableList<String> = mutableListOf(),
        var index: Int = 0,
        var requestDeletesMediaStoreItems: Boolean = false,
        var retryCurrentAfterConsent: Boolean = false,
    )

    private data class PendingLegacySystemSound(
        val location: String,
        val displayName: String,
        val mimeType: String,
        val type: Int,
        val result: MethodChannel.Result,
    )

    private data class PendingLegacyDelete(
        val uri: Uri,
        val result: MethodChannel.Result,
    )

    private var pendingSystemSound: PendingSystemSound? = null
    private var pendingDelete: PendingDelete? = null
    private var pendingBulkDelete: PendingBulkDelete? = null
    private var pendingLegacySystemSound: PendingLegacySystemSound? = null
    private var pendingLegacyDelete: PendingLegacyDelete? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        installSplashScreen()
        captureWidgetSeek(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onResume() {
        super.onResume()
        setVolumeControlStream(AudioManager.STREAM_MUSIC)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    private fun captureWidgetSeek(intent: Intent?) {
        if (intent?.action != AuralisPlayerWidgetProvider.ACTION_WIDGET_SEEK) return
        val position = intent.getLongExtra(
            AuralisPlayerWidgetProvider.EXTRA_WIDGET_SEEK_POSITION_MS,
            -1L,
        )
        if (position < 0L) return
        pendingWidgetSeekMs = position
        dispatchPendingWidgetSeek()
    }

    private fun dispatchPendingWidgetSeek() {
        val position = pendingWidgetSeekMs ?: return
        val channel = widgetChannel ?: return
        if (!widgetBridgeReady) return

        pendingWidgetSeekMs = null
        channel.invokeMethod(
            "seekTo",
            mapOf("positionMs" to position),
            object : MethodChannel.Result {
                override fun success(result: Any?) = Unit

                override fun error(
                    errorCode: String,
                    errorMessage: String?,
                    errorDetails: Any?,
                ) {
                    pendingWidgetSeekMs = position
                }

                override fun notImplemented() {
                    pendingWidgetSeekMs = position
                }
            },
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        mediaDiscovery?.close()
        mediaDiscovery = AuralisMediaDiscovery(this, flutterEngine.dartExecutor.binaryMessenger)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NOTIFICATION_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> requestNotificationPermission(result)
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SYSTEM_VOLUME_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "showSystemVolumeUi" -> {
                    try {
                        val audioManager = getSystemService(AudioManager::class.java)
                            ?: throw IllegalStateException("Android audio service is unavailable.")
                        audioManager.adjustStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            AudioManager.ADJUST_SAME,
                            AudioManager.FLAG_SHOW_UI,
                        )
                        result.success(true)
                    } catch (error: Exception) {
                        result.error(
                            "volume_ui_unavailable",
                            error.message ?: "Android could not show the system volume controls.",
                            null,
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }

        val widgetMethodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            WIDGET_CHANNEL,
        )
        widgetChannel = widgetMethodChannel
        widgetMethodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "widgetBridgeReady" -> {
                    widgetBridgeReady = true
                    dispatchPendingWidgetSeek()
                    result.success(null)
                }
                "updatePlayback" -> {
                    val data = call.arguments as? Map<*, *>
                    if (data == null) {
                        result.error("invalid_widget_state", "Playback widget data is missing.", null)
                    } else {
                        try {
                            AuralisPlayerWidgetProvider.updatePlayback(this, data)
                            result.success(null)
                        } catch (error: Exception) {
                            result.error(
                                "widget_update_failed",
                                error.message ?: "Could not update the Auralis widgets.",
                                null,
                            )
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EXTERNAL_LINK_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openDeveloperProfile" -> openDeveloperProfile(result)
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TRACK_ACTION_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method !in TRACK_ACTION_METHODS) {
                result.notImplemented()
            } else if (call.method == "shareTracks") {
                val tracks = call.argument<List<Map<String, String>>>("tracks")
                if (tracks.isNullOrEmpty()) {
                    result.error("invalid_tracks", "No audio files were selected.", null)
                } else {
                    try {
                        shareTracks(tracks, result)
                    } catch (error: Exception) {
                        result.error(
                            "share_failed",
                            error.message ?: "The selected audio files could not be shared.",
                            null,
                        )
                    }
                }
            } else if (call.method == "deleteTracks") {
                val tracks = call.argument<List<Map<String, String>>>("tracks")
                if (tracks.isNullOrEmpty()) {
                    result.error("invalid_tracks", "No audio files were selected.", null)
                } else {
                    try {
                        deleteTracks(tracks, result)
                    } catch (error: Exception) {
                        result.error(
                            "delete_failed",
                            error.message ?: "The selected audio files could not be deleted.",
                            null,
                        )
                    }
                }
            } else {
                val location = call.argument<String>("location")
                val displayName = call.argument<String>("displayName") ?: "Auralis audio"
                if (location.isNullOrBlank()) {
                    result.error("invalid_track", "The selected audio file has no valid location.", null)
                } else {
                    try {
                        when (call.method) {
                            "shareTrack" -> shareTrack(location, displayName, result)
                            "setAsRingtone" -> setSystemSound(
                                location,
                                displayName,
                                call.argument<String>("mimeType"),
                                RingtoneManager.TYPE_RINGTONE,
                                result,
                            )
                            "setAsNotification" -> setSystemSound(
                                location,
                                displayName,
                                call.argument<String>("mimeType"),
                                RingtoneManager.TYPE_NOTIFICATION,
                                result,
                            )
                            "deleteTrack" -> deleteTrack(location, result)
                        }
                    } catch (error: Exception) {
                        result.error(
                            "track_action_failed",
                            error.message ?: "The audio action failed.",
                            null,
                        )
                    }
                }
            }
        }
    }

    private fun openDeveloperProfile(result: MethodChannel.Result) {
        try {
            startActivity(
                Intent(Intent.ACTION_VIEW, Uri.parse(DEVELOPER_GITHUB_URL)),
            )
            result.success(true)
        } catch (error: Exception) {
            result.error("open_failed", "Could not open the developer GitHub profile.", null)
        }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        if (notificationPermissionResult != null) {
            result.error("request_in_progress", "A notification permission request is already in progress.", null)
            return
        }
        notificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST_CODE,
        )
    }

    private fun shareTrack(
        location: String,
        displayName: String,
        result: MethodChannel.Result,
    ) {
        val parsed = Uri.parse(location)
        val contentUri = if (parsed.scheme == "content") {
            parsed
        } else {
            val file = sourceFile(location)
            if (!file.isFile) {
                result.error("file_missing", "The audio file is no longer available.", null)
                return
            }
            FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
        }

        val send = Intent(Intent.ACTION_SEND).apply {
            type = "audio/*"
            putExtra(Intent.EXTRA_STREAM, contentUri)
            clipData = ClipData.newUri(contentResolver, displayName, contentUri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            startActivity(Intent.createChooser(send, "Share audio"))
            result.success(true)
        } catch (error: Exception) {
            result.error("share_failed", "No app can share this audio file.", null)
        }
    }

    private fun shareTracks(
        tracks: List<Map<String, String>>,
        result: MethodChannel.Result,
    ) {
        val items = tracks.map { track ->
            val location = track["location"]
                ?.takeIf { it.isNotBlank() }
                ?: throw IllegalArgumentException("A selected audio file has no valid location.")
            val displayName = track["displayName"] ?: "Auralis audio"
            val parsed = Uri.parse(location)
            val uri = if (parsed.scheme == "content") {
                parsed
            } else {
                val file = sourceFile(location)
                if (!file.isFile) {
                    throw IllegalStateException("An audio file is no longer available.")
                }
                FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            }
            displayName to uri
        }

        val clip = ClipData.newUri(contentResolver, items.first().first, items.first().second)
        for ((name, uri) in items.drop(1)) {
            clip.addItem(ClipData.Item(uri))
        }
        val send = Intent(Intent.ACTION_SEND_MULTIPLE).apply {
            type = "audio/*"
            putParcelableArrayListExtra(
                Intent.EXTRA_STREAM,
                ArrayList(items.map { it.second }),
            )
            clipData = clip
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        try {
            startActivity(Intent.createChooser(send, "Share audio"))
            result.success(true)
        } catch (error: Exception) {
            result.error("share_failed", "No app can share these audio files.", null)
        }
    }

    private fun deleteTracks(
        tracks: List<Map<String, String>>,
        result: MethodChannel.Result,
    ) {
        if (hasPendingTrackAction()) {
            result.error("action_in_progress", "Another file action is already running.", null)
            return
        }

        val items = tracks.map { track ->
            val id = track["id"]?.takeIf { it.isNotBlank() }
                ?: throw IllegalArgumentException("A selected track has no valid identifier.")
            val location = track["location"]?.takeIf { it.isNotBlank() }
                ?: throw IllegalArgumentException("A selected audio file has no valid location.")
            val mediaUri = resolveMediaUri(location)
            if (mediaUri != null) {
                BulkDeleteItem(id = id, uri = mediaUri, file = null)
            } else {
                val file = sourceFile(location)
                if (!file.isFile || !isAppOwnedFile(file)) {
                    throw IllegalStateException(
                        "Android could not safely resolve one of the selected files for deletion.",
                    )
                }
                BulkDeleteItem(id = id, uri = null, file = file)
            }
        }.distinctBy { it.id }

        if (items.isEmpty()) {
            result.success(emptyList<String>())
            return
        }

        val pending = PendingBulkDelete(items = items, result = result)
        val mediaUris = items.mapNotNull { it.uri }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && mediaUris.isNotEmpty()) {
            try {
                val request = MediaStore.createDeleteRequest(contentResolver, mediaUris)
                pending.requestDeletesMediaStoreItems = true
                pendingBulkDelete = pending
                startIntentSenderForResult(
                    request.intentSender,
                    DELETE_MEDIA_REQUEST_CODE,
                    null,
                    0,
                    0,
                    0,
                )
            } catch (error: Exception) {
                pendingBulkDelete = null
                result.error(
                    "delete_request_failed",
                    "Android could not request permission to delete the selected tracks.",
                    null,
                )
            }
            return
        }

        pendingBulkDelete = pending
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
            mediaUris.isNotEmpty() &&
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
                PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(
                arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                LEGACY_WRITE_PERMISSION_REQUEST_CODE,
            )
            return
        }
        continueBulkDelete(pending)
    }

    private fun continueBulkDelete(pending: PendingBulkDelete) {
        while (pending.index < pending.items.size) {
            val item = pending.items[pending.index]
            try {
                val deleted = if (item.uri != null) {
                    contentResolver.delete(item.uri, null, null) > 0
                } else {
                    val file = item.file ?: return finishBulkDelete(pending)
                    !file.exists() || file.delete()
                }
                if (deleted) pending.deletedIds.add(item.id)
                pending.index++
            } catch (error: RecoverableSecurityException) {
                pending.retryCurrentAfterConsent = true
                pendingBulkDelete = pending
                try {
                    startIntentSenderForResult(
                        error.userAction.actionIntent.intentSender,
                        DELETE_MEDIA_REQUEST_CODE,
                        null,
                        0,
                        0,
                        0,
                    )
                } catch (launchError: Exception) {
                    finishBulkDelete(pending)
                }
                return
            } catch (error: Exception) {
                pending.index++
            }
        }
        finishBulkDelete(pending)
    }

    private fun finishBulkDelete(pending: PendingBulkDelete) {
        if (pendingBulkDelete === pending) pendingBulkDelete = null
        pending.result.success(pending.deletedIds.toList())
    }

    private fun setSystemSound(
        location: String,
        displayName: String,
        requestedMimeType: String?,
        type: Int,
        result: MethodChannel.Result,
    ) {
        if (hasPendingTrackAction()) {
            result.error("action_in_progress", "Another audio action is already running.", null)
            return
        }

        val mime = resolveMimeType(displayName, requestedMimeType)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val uri = copyToMediaStore(location, displayName, mime, type)
            applySystemSound(uri, type, result)
        } else if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            pendingLegacySystemSound = PendingLegacySystemSound(
                location,
                displayName,
                mime,
                type,
                result,
            )
            requestPermissions(
                arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                LEGACY_WRITE_PERMISSION_REQUEST_CODE,
            )
        } else {
            createLegacySystemSound(location, displayName, mime, type, result)
        }
    }

    private fun hasPendingTrackAction(): Boolean =
        pendingSystemSound != null ||
            pendingDelete != null ||
            pendingBulkDelete != null ||
            pendingLegacySystemSound != null ||
            pendingLegacyDelete != null

    private fun copyToMediaStore(
        location: String,
        displayName: String,
        mime: String,
        type: Int,
    ): Uri {
        val ringtone = type == RingtoneManager.TYPE_RINGTONE
        val safeName = safeAudioName(displayName, mime)
        val folder = if (ringtone) {
            Environment.DIRECTORY_RINGTONES
        } else {
            Environment.DIRECTORY_NOTIFICATIONS
        }
        val values = ContentValues().apply {
            put(MediaStore.Audio.Media.DISPLAY_NAME, safeName)
            put(MediaStore.Audio.Media.MIME_TYPE, mime)
            put(MediaStore.Audio.Media.RELATIVE_PATH, "$folder/Auralis")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val collection = MediaStore.Audio.Media.getContentUri(
            MediaStore.VOLUME_EXTERNAL_PRIMARY,
        )
        val uri = contentResolver.insert(collection, values)
            ?: throw IllegalStateException("Android could not create the system sound file.")

        try {
            val input = openAudioInput(location)
            val output = contentResolver.openOutputStream(uri, "w")
                ?: throw IllegalStateException("Android could not write the system sound file.")
            input.use { source -> output.use { destination -> source.copyTo(destination) } }
            val ready = ContentValues().apply {
                put(MediaStore.MediaColumns.IS_PENDING, 0)
            }
            contentResolver.update(uri, ready, null, null)
            return uri
        } catch (error: Exception) {
            contentResolver.delete(uri, null, null)
            throw error
        }
    }

    private fun createLegacySystemSound(
        location: String,
        displayName: String,
        mime: String,
        type: Int,
        result: MethodChannel.Result,
    ) {
        val directoryName = if (type == RingtoneManager.TYPE_RINGTONE) {
            Environment.DIRECTORY_RINGTONES
        } else {
            Environment.DIRECTORY_NOTIFICATIONS
        }
        val directory = File(
            Environment.getExternalStoragePublicDirectory(directoryName),
            "Auralis",
        )
        if (!directory.exists() && !directory.mkdirs()) {
            result.error("storage_unavailable", "Could not create the system sound folder.", null)
            return
        }

        val target = uniqueFile(directory, safeAudioName(displayName, mime))
        try {
            openAudioInput(location).use { input ->
                target.outputStream().use { output -> input.copyTo(output) }
            }
        } catch (error: Exception) {
            target.delete()
            result.error("copy_failed", "Could not copy the audio file.", null)
            return
        }

        MediaScannerConnection.scanFile(
            this,
            arrayOf(target.absolutePath),
            arrayOf(mime),
        ) { _, uri ->
            runOnUiThread {
                if (uri == null) {
                    target.delete()
                    result.error("media_scan_failed", "Android could not index the system sound.", null)
                } else {
                    applySystemSound(uri, type, result)
                }
            }
        }
    }

    private fun applySystemSound(
        uri: Uri,
        type: Int,
        result: MethodChannel.Result,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.System.canWrite(this)) {
            pendingSystemSound = PendingSystemSound(uri, type, result)
            try {
                startActivityForResult(
                    Intent(
                        Settings.ACTION_MANAGE_WRITE_SETTINGS,
                        Uri.parse("package:$packageName"),
                    ),
                    SYSTEM_SETTINGS_REQUEST_CODE,
                )
            } catch (error: Exception) {
                pendingSystemSound = null
                contentResolver.delete(uri, null, null)
                result.error("settings_unavailable", "Could not open system sound settings.", null)
            }
            return
        }

        try {
            RingtoneManager.setActualDefaultRingtoneUri(this, type, uri)
            result.success(true)
        } catch (error: Exception) {
            contentResolver.delete(uri, null, null)
            result.error("set_sound_failed", "Android could not set the selected system sound.", null)
        }
    }

    private fun openAudioInput(location: String): InputStream {
        val parsed = Uri.parse(location)
        if (parsed.scheme == "content") {
            return contentResolver.openInputStream(parsed)
                ?: throw IllegalStateException("The selected audio file cannot be opened.")
        }
        return FileInputStream(sourceFile(location))
    }

    private fun sourceFile(location: String): File {
        val parsed = Uri.parse(location)
        return if (parsed.scheme == "file") {
            File(requireNotNull(parsed.path))
        } else {
            File(location)
        }
    }

    private fun resolveMimeType(displayName: String, requested: String?): String {
        if (!requested.isNullOrBlank() && requested.startsWith("audio/")) return requested
        val extension = displayName.substringAfterLast('.', "").lowercase()
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension) ?: "audio/mpeg"
    }

    private fun safeAudioName(displayName: String, mime: String): String {
        val base = displayName
            .substringAfterLast('/')
            .substringAfterLast('\\')
            .replace("/", " ")
            .replace("\\", " ")
            .replace(":", " ")
            .replace("*", " ")
            .replace("?", " ")
            .replace("\"", " ")
            .replace("<", " ")
            .replace(">", " ")
            .replace("|", " ")
            .filterNot { it.isISOControl() }
            .trim()
            .take(100)
            .ifBlank { "Auralis audio" }
        if (base.contains('.') && base.substringAfterLast('.').isNotBlank()) return base
        val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime) ?: "mp3"
        return "$base.$extension"
    }

    private fun uniqueFile(directory: File, name: String): File {
        val candidate = File(directory, name)
        if (!candidate.exists()) return candidate
        val stem = name.substringBeforeLast('.', name)
        val extension = name.substringAfterLast('.', "")
        var index = 2
        while (true) {
            val suffix = if (extension.isEmpty()) "" else ".$extension"
            val next = File(directory, "$stem ($index)$suffix")
            if (!next.exists()) return next
            index++
        }
    }

    private fun deleteTrack(location: String, result: MethodChannel.Result) {
        if (hasPendingTrackAction()) {
            result.error("action_in_progress", "Another file action is already running.", null)
            return
        }
        val uri = resolveMediaUri(location)
        if (uri == null) {
            val file = sourceFile(location)
            if (file.isFile && isAppOwnedFile(file) && file.delete()) {
                result.success(true)
            } else {
                result.error(
                    "delete_not_supported",
                    "Android could not safely resolve this file for deletion. Rescan the library and try again.",
                    null,
                )
            }
            return
        }

        when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.R -> {
                pendingDelete = PendingDelete(uri, result, retryAfterConsent = false)
                try {
                    val request = MediaStore.createDeleteRequest(contentResolver, listOf(uri))
                    startIntentSenderForResult(
                        request.intentSender,
                        DELETE_MEDIA_REQUEST_CODE,
                        null,
                        0,
                        0,
                        0,
                    )
                } catch (error: Exception) {
                    pendingDelete = null
                    result.error("delete_request_failed", "Android could not request permission to delete this track.", null)
                }
            }
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q -> {
                try {
                    val deleted = contentResolver.delete(uri, null, null)
                    result.success(deleted > 0)
                } catch (error: RecoverableSecurityException) {
                    pendingDelete = PendingDelete(uri, result, retryAfterConsent = true)
                    try {
                        startIntentSenderForResult(
                            error.userAction.actionIntent.intentSender,
                            DELETE_MEDIA_REQUEST_CODE,
                            null,
                            0,
                            0,
                            0,
                        )
                    } catch (launchError: Exception) {
                        pendingDelete = null
                        result.error("delete_request_failed", "Android could not request permission to delete this track.", null)
                    }
                }
            }
            else -> {
                if (checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) !=
                    PackageManager.PERMISSION_GRANTED
                ) {
                    pendingLegacyDelete = PendingLegacyDelete(uri, result)
                    requestPermissions(
                        arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                        LEGACY_WRITE_PERMISSION_REQUEST_CODE,
                    )
                } else {
                    deleteMediaItem(uri, result)
                }
            }
        }
    }

    private fun resolveMediaUri(location: String): Uri? {
        val parsed = Uri.parse(location)
        if (parsed.scheme == "content") {
            return parsed.takeIf { it.authority == "media" }
        }

        val file = sourceFile(location)
        if (!file.exists()) return null
        val path = try {
            file.canonicalPath
        } catch (_: Exception) {
            file.absolutePath
        }
        val projection = arrayOf(MediaStore.Audio.Media._ID)
        return contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            projection,
            "${MediaStore.MediaColumns.DATA} = ?",
            arrayOf(path),
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                Uri.withAppendedPath(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                    cursor.getLong(0).toString(),
                )
            } else {
                null
            }
        }
    }

    private fun isAppOwnedFile(file: File): Boolean {
        val path = try {
            file.canonicalPath
        } catch (_: Exception) {
            return false
        }
        val roots = listOfNotNull(
            filesDir,
            cacheDir,
            noBackupFilesDir,
            externalCacheDir,
            getExternalFilesDir(null),
        )
        return roots.any { root ->
            val rootPath = try {
                root.canonicalPath.trimEnd(File.separatorChar) + File.separator
            } catch (_: Exception) {
                return@any false
            }
            path.startsWith(rootPath)
        }
    }

    private fun deleteMediaItem(uri: Uri, result: MethodChannel.Result) {
        try {
            result.success(contentResolver.delete(uri, null, null) > 0)
        } catch (error: Exception) {
            result.error("delete_failed", "Android could not delete the selected audio file.", null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            SYSTEM_SETTINGS_REQUEST_CODE -> {
                val pending = pendingSystemSound ?: return
                pendingSystemSound = null
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                    Settings.System.canWrite(this)
                ) {
                    try {
                        RingtoneManager.setActualDefaultRingtoneUri(this, pending.type, pending.uri)
                        pending.result.success(true)
                    } catch (error: Exception) {
                        contentResolver.delete(pending.uri, null, null)
                        pending.result.error("set_sound_failed", "Android could not set the selected system sound.", null)
                    }
                } else {
                    contentResolver.delete(pending.uri, null, null)
                    pending.result.error(
                        "settings_denied",
                        "Allow Auralis to modify system settings, then try again.",
                        null,
                    )
                }
            }
            DELETE_MEDIA_REQUEST_CODE -> {
                val bulk = pendingBulkDelete
                if (bulk != null) {
                    if (resultCode != Activity.RESULT_OK) {
                        finishBulkDelete(bulk)
                        return
                    }
                    if (bulk.requestDeletesMediaStoreItems) {
                        for (item in bulk.items) {
                            if (item.uri != null) {
                                bulk.deletedIds.add(item.id)
                            } else {
                                val file = item.file
                                if (file != null && (!file.exists() || file.delete())) {
                                    bulk.deletedIds.add(item.id)
                                }
                            }
                        }
                        bulk.index = bulk.items.size
                        finishBulkDelete(bulk)
                    } else if (bulk.retryCurrentAfterConsent) {
                        bulk.retryCurrentAfterConsent = false
                        continueBulkDelete(bulk)
                    }
                    return
                }

                val pending = pendingDelete ?: return
                pendingDelete = null
                if (resultCode != Activity.RESULT_OK) {
                    pending.result.success(false)
                } else if (pending.retryAfterConsent) {
                    deleteMediaItem(pending.uri, pending.result)
                } else {
                    pending.result.success(true)
                }
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
            notificationPermissionResult?.success(granted)
            notificationPermissionResult = null
        }

        if (requestCode == LEGACY_WRITE_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
            val pendingSound = pendingLegacySystemSound
            val pendingFileDelete = pendingLegacyDelete
            val pendingBulk = pendingBulkDelete
            pendingLegacySystemSound = null
            pendingLegacyDelete = null
            if (pendingBulk != null) {
                if (granted) {
                    continueBulkDelete(pendingBulk)
                } else {
                    finishBulkDelete(pendingBulk)
                }
            } else if (granted && pendingSound != null) {
                createLegacySystemSound(
                    pendingSound.location,
                    pendingSound.displayName,
                    pendingSound.mimeType,
                    pendingSound.type,
                    pendingSound.result,
                )
            } else if (granted && pendingFileDelete != null) {
                deleteMediaItem(pendingFileDelete.uri, pendingFileDelete.result)
            } else {
                pendingSound?.result?.error(
                    "storage_permission_denied",
                    "Storage permission is required to create a system sound on this Android version.",
                    null,
                )
                pendingFileDelete?.result?.error(
                    "storage_permission_denied",
                    "Storage permission is required to delete this audio file.",
                    null,
                )
            }
        }

        mediaDiscovery?.onRequestPermissionsResult(requestCode)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        widgetChannel = null
        widgetBridgeReady = false
        mediaDiscovery?.close()
        mediaDiscovery = null
        pendingSystemSound?.result?.error("detached", "Host activity detached.", null)
        pendingDelete?.result?.error("detached", "Host activity detached.", null)
        pendingBulkDelete?.result?.error("detached", "Host activity detached.", null)
        pendingLegacySystemSound?.result?.error("detached", "Host activity detached.", null)
        pendingLegacyDelete?.result?.error("detached", "Host activity detached.", null)
        pendingSystemSound = null
        pendingDelete = null
        pendingBulkDelete = null
        pendingLegacySystemSound = null
        pendingLegacyDelete = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private companion object {
        const val NOTIFICATION_CHANNEL = "dev.auralis.auralis/notifications"
        const val SYSTEM_VOLUME_CHANNEL = "dev.auralis.auralis/system_volume"
        const val WIDGET_CHANNEL = "dev.auralis.auralis/widgets"
        const val EXTERNAL_LINK_CHANNEL = "dev.auralis.auralis/external_links"
        const val TRACK_ACTION_CHANNEL = "dev.auralis.auralis/track_actions"
        const val DEVELOPER_GITHUB_URL = "https://github.com/ArvinNotDev"
        const val NOTIFICATION_PERMISSION_REQUEST_CODE = 4107
        const val SYSTEM_SETTINGS_REQUEST_CODE = 4108
        const val DELETE_MEDIA_REQUEST_CODE = 4109
        const val LEGACY_WRITE_PERMISSION_REQUEST_CODE = 4110
        val TRACK_ACTION_METHODS = setOf(
            "shareTrack",
            "shareTracks",
            "setAsRingtone",
            "setAsNotification",
            "deleteTrack",
            "deleteTracks",
        )
    }
}
