package vn.hitechcloud.authenticator

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.PersistableBundle
import android.view.WindowManager.LayoutParams.FLAG_SECURE
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

/** Màn hình duy nhất. Tên `MainActivity` trong AndroidManifest.xml giờ là của biểu tượng gốc, xem [AppIcon]. */
class AppActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null

    /** Ảnh vừa được chia sẻ sang, chờ phần Dart lấy sau khi mở khoá. */
    private var shared: Uri? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Mở lại từ danh sách gần đây thì hệ thống đưa lại đúng ý định cũ, bỏ qua để không hỏi lần nữa.
        val fresh = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
        if (savedInstanceState == null && fresh) takeImage(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        takeImage(intent)
        if (shared != null) channel?.invokeMethod("shared", "")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Bật sẵn, để không kịp chụp được gì trước khi tuỳ chọn được đọc.
        window.addFlags(FLAG_SECURE)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vn.hitechcloud.authenticator/platform")
        channel.setMethodCallHandler { call, result ->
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
                "setQuick" -> {
                    QuickAccess.save(applicationContext, call.argument<List<String>>("ids")!!, call.argument<List<String>>("titles")!!)
                    result.success(null)
                }
                "appIcon" -> result.success(AppIcon.current(this))
                "setAppIcon" -> {
                    AppIcon.set(applicationContext, call.arguments as String)
                    result.success(null)
                }
                "takeShared" -> thread {
                    val image = runCatching { readShared() }.getOrNull()
                    runOnUiThread { result.success(image) }
                }
                else -> result.notImplemented()
            }
        }
        this.channel = channel
        Near(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    private fun takeImage(intent: Intent) {
        if (intent.action != Intent.ACTION_SEND) return
        @Suppress("DEPRECATION")
        val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        shared = uri?.takeIf { isForeign(it, packageName) }
    }

    private fun readShared(): ByteArray? {
        val uri = shared ?: return null
        shared = null
        return contentResolver.openInputStream(uri)?.use { input ->
            val out = ByteArrayOutputStream()
            val part = ByteArray(65536)
            var n = input.read(part)
            while (n >= 0 && out.size() <= MAX_IMAGE) {
                out.write(part, 0, n)
                n = input.read(part)
            }
            out.toByteArray().takeIf { n < 0 }
        }
    }

    private fun copySecret(text: String) {
        val clip = ClipData.newPlainText("", text)
        // Hằng EXTRA_IS_SENSITIVE chỉ có từ Android 13, nhưng tên khoá dùng được ở mọi bản.
        clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
        (getSystemService(CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(clip)
    }

    companion object {
        private const val MAX_IMAGE = 20 shl 20

        /**
         * Chỉ nhận nội dung ứng dụng khác cho mượn. Đường dẫn tệp hay kho của chính mình thì không, kẻo ứng dụng lạ
         * mượn quyền của ứng dụng này để đọc. Trước tên kho có thể có số người dùng, dạng `0@tên`.
         */
        fun isForeign(uri: Uri, own: String): Boolean =
            uri.scheme == "content" && uri.authority?.substringAfterLast('@')?.startsWith(own) == false
    }
}
