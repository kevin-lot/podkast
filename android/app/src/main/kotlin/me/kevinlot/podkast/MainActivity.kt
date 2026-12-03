package me.kevinlot.podkast

import android.os.StatFs
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Shares the FlutterEngine with audio_service so playback survives
// the activity being destroyed.
class MainActivity : AudioServiceActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Free space where downloads are saved (DeviceStorageSpace).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "podkast/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "freeBytes" -> try {
                        val path = call.argument<String>("path") ?: filesDir.path
                        result.success(StatFs(existingParent(path)).availableBytes)
                    } catch (e: IllegalArgumentException) {
                        result.error("unavailable", e.message, null)
                    }
                    else -> result.notImplemented()
                }
            }
        // The foreground service while episodes download (DownloadKeepAlive).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "podkast/downloads")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hold" -> try {
                        DownloadService.hold(applicationContext, call.argument<Int>("count") ?: 1)
                        result.success(null)
                    } catch (e: IllegalStateException) {
                        // ForegroundServiceStartNotAllowedException: in the background.
                        result.error("refused", e.message, null)
                    }
                    "release" -> {
                        DownloadService.release(applicationContext)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// The folder may not exist yet: its parent is on the same disk.
    private fun existingParent(path: String): String {
        var file = java.io.File(path)
        while (!file.exists() && file.parentFile != null) file = file.parentFile!!
        return file.path
    }
}
