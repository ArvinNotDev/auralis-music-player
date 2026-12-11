package dev.auralis.auralis

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.content.pm.PackageManager
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import dev.auralis.discovery.AuralisMediaDiscovery
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var mediaDiscovery: AuralisMediaDiscovery? = null
    private var notificationPermissionResult: MethodChannel.Result? = null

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
            EXTERNAL_LINK_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "openDeveloperProfile" -> openDeveloperProfile(result)
                else -> result.notImplemented()
            }
        }
    }

    private fun openDeveloperProfile(result: MethodChannel.Result) {
        try {
            startActivity(
                Intent(
                    Intent.ACTION_VIEW,
                    Uri.parse(DEVELOPER_GITHUB_URL),
                ),
            )
            result.success(true)
        } catch (error: Exception) {
            result.error(
                "open_failed",
                "Could not open the developer GitHub profile.",
                null,
            )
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
            result.error(
                "request_in_progress",
                "A notification permission request is already in progress.",
                null,
            )
            return
        }

        notificationPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            NOTIFICATION_PERMISSION_REQUEST_CODE,
        )
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        mediaDiscovery?.close()
        mediaDiscovery = null
        super.cleanUpFlutterEngine(flutterEngine)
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

        mediaDiscovery?.onRequestPermissionsResult(requestCode)
    }

    private companion object {
        const val NOTIFICATION_CHANNEL = "dev.auralis.auralis/notifications"
        const val EXTERNAL_LINK_CHANNEL = "dev.auralis.auralis/external_links"
        const val DEVELOPER_GITHUB_URL = "https://github.com/ArvinNotDev"
        const val NOTIFICATION_PERMISSION_REQUEST_CODE = 4107
    }
}
