package com.example.iou_tracker

import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// A FragmentActivity so the app lock can show the system biometric prompt.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // "Hide in recent apps" setting: FLAG_SECURE blanks the app in the
        // app switcher and blocks screenshots and screen recording.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "iou_tracker/privacy")
            .setMethodCallHandler { call, result ->
                if (call.method == "setSecure") {
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                } else if (call.method == "setRecentsPreview") {
                    // App lock: leave the app out of the recent-apps preview
                    // without blocking screenshots (Android 13 and later).
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        setRecentsScreenshotEnabled(call.arguments == true)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
