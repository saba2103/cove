package com.app.cove

import android.content.Intent
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity: local_auth (the phone's lock for Documents, V3.8g)
// needs a FragmentActivity to show the system biometric / PIN prompt.
class MainActivity : FlutterFragmentActivity() {
    // V3.10h: "Share the link" opens the system share sheet with the link
    // text only (no package added for one intent).
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cove/share")
            .setMethodCallHandler { call, result ->
                if (call.method == "text") {
                    val send = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                    }
                    startActivity(Intent.createChooser(send, null))
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
        // V3.11f: while a paper is on screen the window is secure, so
        // screenshots, recording and the app switcher show a blank screen.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cove/secure")
            .setMethodCallHandler { call, result ->
                if (call.method == "set") {
                    val on = call.arguments as? Boolean ?: false
                    runOnUiThread {
                        if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
        // V3.19c: "Open settings" on Documents' No screen lock page opens the
        // security settings, or the general settings where that is missing.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cove/settings")
            .setMethodCallHandler { call, result ->
                if (call.method == "security") {
                    try {
                        startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS))
                    } catch (e: Exception) {
                        startActivity(Intent(Settings.ACTION_SETTINGS))
                    }
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
    }
}
