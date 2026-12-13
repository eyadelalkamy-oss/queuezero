package com.example.queue_zero_app

import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // firebase_messaging reports every failure as "FCM Registration
        // failed!". This returns the real reason, which is in the cause.
        // https://github.com/firebase/flutterfire/issues/18997
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "queuezero/push")
            .setMethodCallHandler { call, result ->
                if (call.method != "failureReason") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
                    val causes = generateSequence<Throwable>(task.exception) { it.cause }
                        .mapNotNull { it.message?.substringAfterLast("Exception: ") }
                        .distinct()
                        .joinToString(" / ")
                    result.success(if (task.isSuccessful) null else "$causes\n${playServices()}")
                }
            }
    }

    private fun playServices(): String = try {
        val info = packageManager.getPackageInfo("com.google.android.gms", 0)
        "Google Play services ${info.versionName}"
    } catch (_: Exception) {
        "Google Play services is missing"
    }
}
