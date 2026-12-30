package vn.hitechcloud.authenticator

import android.view.WindowManager.LayoutParams.FLAG_SECURE
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Bật sẵn, để không kịp chụp được gì trước khi tuỳ chọn được đọc.
        window.addFlags(FLAG_SECURE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vn.hitechcloud.authenticator/platform")
            .setMethodCallHandler { call, result ->
                if (call.method == "setSecure") {
                    if (call.arguments == true) window.addFlags(FLAG_SECURE) else window.clearFlags(FLAG_SECURE)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
