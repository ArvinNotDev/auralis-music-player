package dev.auralis.auralis

import com.ryanheise.audioservice.AudioServiceActivity
import dev.auralis.discovery.AuralisMediaDiscovery
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : AudioServiceActivity() {
    private var mediaDiscovery: AuralisMediaDiscovery? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        mediaDiscovery?.close()
        mediaDiscovery = AuralisMediaDiscovery(this, flutterEngine.dartExecutor.binaryMessenger)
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
        mediaDiscovery?.onRequestPermissionsResult(requestCode)
    }
}
