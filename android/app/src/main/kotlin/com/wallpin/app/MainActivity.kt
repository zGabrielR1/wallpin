package com.wallpin.app

import android.content.Context
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.workDataOf
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val networkRequired = Constraints.Builder()
        .setRequiredNetworkType(NetworkType.CONNECTED)
        .build()

    /**
     * Android 12+ recreates the activity when a new wallpaper changes the
     * system colors, i.e. in the middle of every roll. The engine has to
     * outlive that, or Dart is killed before it records the wallpaper.
     */
    override fun provideFlutterEngine(context: Context): FlutterEngine =
        engine ?: FlutterEngine(context.applicationContext).also { engine = it }

    override fun onDestroy() {
        super.onDestroy()
        if (isFinishing) {
            engine?.destroy()
            engine = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "wallpin/wallpaper").setMethodCallHandler(::onWallpaperCall)
        MethodChannel(messenger, "wallpin/scheduler").setMethodCallHandler(::onSchedulerCall)
    }

    private fun onWallpaperCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "setWallpaper") {
            result.notImplemented()
            return
        }
        val path = call.argument<String>("path")
        if (path == null) {
            result.error("ARG", "Missing path", null)
            return
        }
        val location = call.argument<Int>("location") ?: WallpaperSetter.BOTH
        // Decoding takes long enough to freeze the UI; channel results must
        // still be sent from the main thread.
        thread(name = "set-wallpaper") {
            val error = try {
                WallpaperSetter.apply(applicationContext, path, location)
                null
            } catch (e: Exception) {
                e
            }
            runOnUiThread {
                if (error == null) result.success(true) else result.error("WALLPAPER", error.message, null)
            }
        }
    }

    private fun onSchedulerCall(call: MethodCall, result: MethodChannel.Result) {
        val workManager = WorkManager.getInstance(this)
        when (call.method) {
            "schedule" -> {
                // WorkManager minimum interval is 15 min; our UI min is 1h.
                val hours = (call.argument<Int>("hours") ?: 24).coerceIn(1, 24 * 30)
                val request = PeriodicWorkRequestBuilder<WallpaperWorker>(hours.toLong(), TimeUnit.HOURS)
                    .setConstraints(networkRequired)
                    .setInputData(cacheLimits(call))
                    .build()
                workManager.enqueueUniquePeriodicWork(AUTO_WORK_NAME, ExistingPeriodicWorkPolicy.UPDATE, request)
            }
            "cancel" -> workManager.cancelUniqueWork(AUTO_WORK_NAME)
            "runNow" -> {
                val request = OneTimeWorkRequestBuilder<WallpaperWorker>()
                    .setConstraints(networkRequired)
                    .setInputData(cacheLimits(call))
                    .build()
                workManager.enqueueUniqueWork("$AUTO_WORK_NAME.once", ExistingWorkPolicy.REPLACE, request)
            }
            else -> {
                result.notImplemented()
                return
            }
        }
        result.success(true)
    }

    private fun cacheLimits(call: MethodCall) = workDataOf(
        WallpaperWorker.KEY_MAX to (call.argument<Int>("maxEntries") ?: 10),
        WallpaperWorker.KEY_RETENTION to (call.argument<Int>("retentionDays") ?: 30),
    )

    private companion object {
        const val AUTO_WORK_NAME = "wallpin.autoChange"
        var engine: FlutterEngine? = null
    }
}
