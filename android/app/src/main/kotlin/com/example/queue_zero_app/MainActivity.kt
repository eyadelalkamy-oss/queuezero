package com.example.queue_zero_app

import android.content.Context
import android.content.Intent
import android.os.PowerManager
import androidx.core.content.FileProvider
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    // Keeping the engine lets the queue be followed after the app is swiped
    // away, for as long as the foreground service keeps the process alive.
    override fun provideFlutterEngine(context: Context): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        return cache.get(ENGINE) ?: FlutterEngine(context.applicationContext).also {
            cache.put(ENGINE, it)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val app = applicationContext
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "queuezero/android")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "failureReason" -> failureReason(app, result)
                    "keepAwake" -> {
                        keepAwake(app, call.arguments as Boolean)
                        result.success(null)
                    }
                    "build" -> result.success(
                        app.packageManager.getPackageInfo(app.packageName, 0).versionCode
                    )
                    "updateFile" -> {
                        val folder = File(app.cacheDir, "updates").apply { mkdirs() }
                        result.success(File(folder, "QueueZero.apk").path)
                    }
                    "install" -> {
                        install(app, File(call.arguments as String))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private companion object {
        const val ENGINE = "main"
        var wakeLock: PowerManager.WakeLock? = null

        /** Without this the phone sleeps and stops checking the queue. */
        fun keepAwake(app: Context, on: Boolean) {
            wakeLock?.let { if (it.isHeld) it.release() }
            wakeLock = null
            if (!on) return
            val power = app.getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "queuezero:queue")
                .apply { acquire(3 * 60 * 60 * 1000L) }
        }

        fun install(app: Context, file: File) {
            val uri = FileProvider.getUriForFile(app, "${app.packageName}.updates", file)
            app.startActivity(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, "application/vnd.android.package-archive")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            )
        }

        // firebase_messaging hides the real reason, which is in the cause.
        // https://github.com/firebase/flutterfire/issues/18997
        fun failureReason(app: Context, result: MethodChannel.Result) {
            FirebaseMessaging.getInstance().register().addOnCompleteListener { task ->
                val causes = generateSequence<Throwable>(task.exception) { it.cause }
                    .mapNotNull { it.message?.substringAfterLast("Exception: ") }
                    .distinct()
                    .joinToString(" / ")
                val services = try {
                    app.packageManager.getPackageInfo("com.google.android.gms", 0).versionName
                } catch (_: Exception) {
                    "missing"
                }
                result.success(
                    if (task.isSuccessful) null else "$causes\nGoogle Play services: $services"
                )
            }
        }
    }
}
