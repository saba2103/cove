package com.app.cove

import android.content.Intent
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
    }
}
