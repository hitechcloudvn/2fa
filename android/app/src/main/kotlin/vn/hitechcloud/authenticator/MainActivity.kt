package vn.hitechcloud.authenticator

import android.content.ClipData
import android.content.ClipboardManager
import android.os.PersistableBundle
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
                when (call.method) {
                    "setSecure" -> {
                        if (call.arguments == true) window.addFlags(FLAG_SECURE) else window.clearFlags(FLAG_SECURE)
                        result.success(null)
                    }
                    "copySecret" -> {
                        copySecret(call.argument<String>("text")!!)
                        result.success(null)
                    }
                    "minimize" -> result.success(moveTaskToBack(true))
                    else -> result.notImplemented()
                }
            }
    }

    private fun copySecret(text: String) {
        val clip = ClipData.newPlainText("", text)
        // Hằng EXTRA_IS_SENSITIVE chỉ có từ Android 13, nhưng tên khoá dùng được ở mọi bản.
        clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
        (getSystemService(CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(clip)
    }
}
