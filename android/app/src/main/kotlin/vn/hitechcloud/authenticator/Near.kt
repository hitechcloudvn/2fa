package vn.hitechcloud.authenticator

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.nfc.FormatException
import android.nfc.NdefMessage
import android.nfc.NdefRecord
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.cardemulation.CardEmulation
import android.nfc.tech.Ndef
import android.nfc.tech.NdefFormatable
import android.os.Build
import android.provider.Settings
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

/**
 * NFC cho phần Dart (lib/src/platform/nfc.dart): đưa lời mời ghép máy qua một lần chạm, đọc và ghi thẻ.
 * Chỉ bật đầu đọc hoặc giả làm thẻ khi ứng dụng đang ở trước mặt và trang cần nó đang mở.
 */
class Near(private val activity: FlutterFragmentActivity, messenger: BinaryMessenger) : DefaultLifecycleObserver {
    private val channel = MethodChannel(messenger, "vn.hitechcloud.authenticator/near")
    private val adapter: NfcAdapter? = NfcAdapter.getDefaultAdapter(activity)
    private val canShare = activity.packageManager.hasSystemFeature(PackageManager.FEATURE_NFC_HOST_CARD_EMULATION)
    private var front = false

    /** Đang chờ thẻ: [write] null là đọc. */
    private var waiting: MethodChannel.Result? = null
    private var write: NdefMessage? = null
    private var replace = false

    init {
        channel.setMethodCallHandler(::on)
        activity.lifecycle.addObserver(this)
    }

    private fun on(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> result.success(if (adapter == null) "none" else if (adapter.isEnabled) "on" else "off")
            "model" -> result.success(modelName(Build.MANUFACTURER, Build.MODEL))
            "settings" -> {
                activity.startActivity(Intent(Settings.ACTION_NFC_SETTINGS))
                result.success(null)
            }
            "share" -> {
                val uri = call.arguments as String?
                PairTagService.message = uri?.takeIf { canShare }?.let(Type4Tag::uriMessage)
                PairTagService.onRead = { activity.runOnUiThread { channel.invokeMethod("tapped", null) } }
                refresh()
                result.success(PairTagService.message != null && adapter?.isEnabled == true)
            }
            "read" -> wait(result, null, false)
            "write" -> wait(result, NdefMessage(arrayOf(NdefRecord.createUri(call.argument<String>("uri")!!))), call.argument<Boolean>("replace") == true)
            "stop" -> {
                finish(null)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun wait(result: MethodChannel.Result, message: NdefMessage?, replace: Boolean) {
        finish(null)
        waiting = result
        write = message
        this.replace = replace
        refresh()
    }

    /** Trả lời phần Dart đúng một lần rồi tắt đầu đọc. */
    private fun finish(answer: String?) {
        val to = waiting ?: return
        waiting = null
        write = null
        refresh()
        to.success(answer)
    }

    override fun onResume(owner: LifecycleOwner) {
        front = true
        refresh()
    }

    override fun onPause(owner: LifecycleOwner) {
        front = false
        refresh()
    }

    override fun onDestroy(owner: LifecycleOwner) {
        PairTagService.message = null
        PairTagService.onRead = null
        channel.setMethodCallHandler(null)
    }

    private fun refresh() {
        val nfc = adapter ?: return
        val state = activity.lifecycle.currentState
        if (state == androidx.lifecycle.Lifecycle.State.DESTROYED) return
        val sharing = PairTagService.message != null
        runCatching {
            if (front && waiting != null) {
                nfc.enableReaderMode(activity, ::onTag, READER, null)
            } else {
                nfc.disableReaderMode(activity)
            }
        }
        if (!canShare) return
        runCatching {
            // Đang mời thì lần chạm vào tay ứng dụng này, dù máy có ứng dụng khác cũng giả thẻ kiểu này.
            val cards = CardEmulation.getInstance(nfc)
            if (front && sharing) {
                cards.setPreferredService(activity, ComponentName(activity, PairTagService::class.java))
            } else if (front) {
                cards.unsetPreferredService(activity)
            }
            // Hai máy cùng quét thì không biết máy nào đọc máy nào: máy mời thôi quét. Chỉ có từ Android 15.
            if (Build.VERSION.SDK_INT >= 35 && front && waiting == null) {
                if (sharing) {
                    nfc.setDiscoveryTechnology(activity, NfcAdapter.FLAG_READER_DISABLE, NfcAdapter.FLAG_LISTEN_KEEP)
                } else {
                    nfc.resetDiscoveryTechnology(activity)
                }
            }
        }
    }

    /** Hệ thống gọi ở luồng riêng. */
    private fun onTag(tag: Tag) {
        val message = write
        val answer = if (message == null) readTag(tag) else writeTag(tag, message, replace)
        // Tắt đầu đọc khi thẻ còn áp vào máy thì hệ thống đọc lại và mở ứng dụng lần nữa: bỏ qua tới khi thẻ rời đi.
        runCatching { adapter?.ignore(tag, 1500, null, null) }
        activity.runOnUiThread { finish(answer) }
    }

    private fun readTag(tag: Tag): String {
        val ndef = Ndef.get(tag) ?: return "!empty"
        val message = ndef.cachedNdefMessage ?: runCatching { ndef.use { it.connect(); it.ndefMessage } }.getOrNull()
        return textOf(message) ?: "!empty"
    }

    companion object {
        private const val READER = NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_B or
            NfcAdapter.FLAG_READER_NFC_F or NfcAdapter.FLAG_READER_NFC_V

        /** Nội dung đầu tiên dùng được trên thẻ: địa chỉ, hoặc chữ thường. */
        fun textOf(message: NdefMessage?): String? = message?.records?.firstNotNullOfOrNull { r ->
            // Android đổi cả bản ghi riêng của ứng dụng khác thành địa chỉ `vnd.android.nfc://ext/…`: không phải nội dung thẻ.
            if (r.tnf == NdefRecord.TNF_EXTERNAL_TYPE) null else r.toUri()?.toString() ?: plainText(r)
        }

        private fun plainText(r: NdefRecord): String? {
            if (r.tnf != NdefRecord.TNF_WELL_KNOWN || !r.type.contentEquals(NdefRecord.RTD_TEXT) || r.payload.isEmpty()) return null
            val head = r.payload[0].toInt()
            val from = 1 + (head and 0x3F)
            if (from > r.payload.size) return null
            return String(r.payload, from, r.payload.size - from, if (head and 0x80 == 0) Charsets.UTF_8 else Charsets.UTF_16)
        }

        /** Trả về `ok`, hoặc lý do bắt đầu bằng dấu chấm than. Thẻ đã có nội dung thì chỉ ghi đè khi [replace]. */
        fun writeTag(tag: Tag, message: NdefMessage, replace: Boolean): String = try {
            val ndef = Ndef.get(tag)
            if (ndef != null) {
                ndef.use {
                    it.connect()
                    val now = it.ndefMessage
                    when {
                        !it.isWritable -> "!locked"
                        it.maxSize < message.byteArrayLength -> "!small"
                        !replace && now != null && !isBlank(now) && now != message -> "!used"
                        else -> {
                            it.writeNdefMessage(message)
                            if (it.ndefMessage == message) "ok" else "!failed"
                        }
                    }
                }
            } else {
                val blank = NdefFormatable.get(tag)
                if (blank == null) {
                    "!locked"
                } else {
                    blank.use {
                        it.connect()
                        it.format(message)
                    }
                    "ok"
                }
            }
        } catch (_: IOException) {
            "!failed"
        } catch (_: FormatException) {
            "!failed"
        } catch (_: SecurityException) {
            // Thẻ đã rời máy.
            "!failed"
        }

        fun isBlank(m: NdefMessage) = m.records.all { it.tnf == NdefRecord.TNF_EMPTY }

        /** `Pixel 9`, `Samsung SM-S921B`. */
        fun modelName(maker: String, model: String): String {
            val m = maker.replaceFirstChar { it.uppercase() }
            return if (model.startsWith(maker, ignoreCase = true) || maker.equals("Google", ignoreCase = true)) model.replaceFirstChar { it.uppercase() } else "$m $model"
        }
    }
}
