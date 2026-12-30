package vn.hitechcloud.authenticator

import android.app.Application
import android.content.Intent
import android.net.Uri
import android.nfc.NdefMessage
import android.nfc.NdefRecord
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 34], application = Application::class)
class NearTest {
    private var message: ByteArray? = null
    private var reads = 0
    private val tag = Type4Tag({ message }, { reads++ })
    private val offer = "htc2fa://pair?v=1&i=${"ab".repeat(16)}&k=${"A".repeat(43)}&p=${"B".repeat(43)}&m=${"C".repeat(43)}&b=1&n=M%C3%A1y+A"

    private fun hex(s: String) = s.replace(" ", "").chunked(2).map { it.toInt(16).toByte() }.toByteArray()
    private fun send(s: String) = tag.answer(hex(s))
    private fun ok(b: ByteArray) = b.takeLast(2) == listOf(0x90.toByte(), 0.toByte())
    private val selectApp = "00A40400 07 D2760000850101 00"

    /** Đọc như đầu đọc thật: chọn ứng dụng, đọc tệp mô tả, rồi đọc tệp NDEF theo cỡ mà tệp mô tả cho phép. */
    private fun readAll(): NdefMessage {
        assertTrue(ok(send(selectApp)))
        assertTrue(ok(send("00A4000C 02 E103")))
        val cc = send("00B00000 0F")
        assertEquals(17, cc.size)
        val most = (cc[3].toInt() and 0xFF shl 8) or (cc[4].toInt() and 0xFF)
        assertArrayEquals(hex("E104"), cc.copyOfRange(9, 11))
        assertEquals("cấm ghi", 0xFF.toByte(), cc[14])
        assertTrue(ok(send("00A4000C 02 E104")))
        val head = send("00B00000 02")
        val size = (head[0].toInt() and 0xFF shl 8) or (head[1].toInt() and 0xFF)
        assertEquals("mới đọc độ dài thì chưa tính là xong", 0, reads)
        var out = ByteArray(0)
        while (out.size < size) {
            val at = out.size + 2
            val part = send("00B0%04X%02X".format(at, minOf(most, size - out.size)))
            assertTrue(ok(part))
            out += part.copyOf(part.size - 2)
        }
        return NdefMessage(out)
    }

    @Test
    fun pairing() {
        assertArrayEquals("chưa mời thì như không có thẻ", Type4Tag.NOT_FOUND, send(selectApp))
        for (uri in listOf(offer, "$offer&u=https%3A%2F%2Frelay.example%2F${"x".repeat(200)}")) {
            message = Type4Tag.uriMessage(uri)
            reads = 0
            val read = readAll()
            assertEquals(Uri.parse(uri), read.records.single().toUri())
            assertEquals(uri, Near.textOf(read))
            assertEquals(1, reads)
        }
        message = null
        assertArrayEquals("đóng lời mời giữa chừng thì hết đọc được", Type4Tag.NOT_FOUND, send("00B00000 02"))
        message = Type4Tag.uriMessage(offer)
        assertArrayEquals("mở lại cũng phải chọn từ đầu", Type4Tag.NOT_ALLOWED, send("00B00000 02"))
    }

    @Test
    fun badCommands() {
        message = Type4Tag.uriMessage(offer)
        assertArrayEquals(Type4Tag.WRONG_LENGTH, tag.answer(null))
        assertArrayEquals(Type4Tag.WRONG_LENGTH, tag.answer(hex("00A4")))
        assertArrayEquals(Type4Tag.WRONG_LENGTH, send("00A40400 07 D276"))
        assertArrayEquals("chưa chọn ứng dụng", Type4Tag.NOT_FOUND, send("00A4000C 02 E104"))
        assertArrayEquals(Type4Tag.NOT_ALLOWED, send("00B00000 02"))
        assertArrayEquals(Type4Tag.NOT_FOUND, send("00A40400 05 A000000003"))
        assertTrue(ok(send(selectApp)))
        assertArrayEquals(Type4Tag.NOT_FOUND, send("00A4000C 02 E105"))
        assertArrayEquals(Type4Tag.WRONG_COMMAND, send("00D60000 02 0000"))
        assertArrayEquals(Type4Tag.WRONG_CLASS, send("80B00000 02"))
        assertTrue(ok(send("00A4000C 02 E104")))
        assertArrayEquals(Type4Tag.WRONG_OFFSET, send("00B07FFF 02"))
        tag.reset()
        assertArrayEquals("máy kia rời đi là quên hết", Type4Tag.NOT_ALLOWED, send("00B00000 02"))
        assertEquals(0, reads)
    }

    @Test
    fun tagContent() {
        val otp = "otpauth://totp/GitHub:an?secret=JBSWY3DPEHPK3PXP&issuer=GitHub"
        assertEquals(otp, Near.textOf(NdefMessage(NdefRecord.createUri(otp))))
        assertEquals("chữ thường cũng nhận", "HTCS-ABCD", Near.textOf(NdefMessage(NdefRecord.createTextRecord("vi", "HTCS-ABCD"))))
        val app = NdefRecord.createApplicationRecord("vn.hitechcloud.authenticator")
        assertEquals("bỏ qua bản ghi lạ đứng trước", otp, Near.textOf(NdefMessage(app, NdefRecord.createUri(otp))))
        assertNull(Near.textOf(null))
        val empty = NdefMessage(NdefRecord(NdefRecord.TNF_EMPTY, null, null, null))
        assertNull(Near.textOf(empty))
        assertTrue(Near.isBlank(empty))
        assertFalse(Near.isBlank(NdefMessage(app)))
    }

    @Test
    fun deviceName() {
        assertEquals("Pixel 9", Near.modelName("Google", "Pixel 9"))
        assertEquals("Samsung SM-S921B", Near.modelName("samsung", "SM-S921B"))
        assertEquals("Xiaomi 14", Near.modelName("Xiaomi", "Xiaomi 14"))
    }

    /** Chạm vào máy đang mời thì hệ thống mở đúng ứng dụng này; trang web thì không mở được loại địa chỉ đó. */
    @Test
    fun opensOnTap() {
        val c = RuntimeEnvironment.getApplication()
        fun opens(action: String, uri: String, vararg categories: String) = c.packageManager.queryIntentActivities(
            Intent(action, Uri.parse(uri)).setPackage(c.packageName).apply { categories.forEach(::addCategory) }, 0
        ).any { it.activityInfo.name == MainActivity::class.java.name }
        assertTrue(opens("android.nfc.action.NDEF_DISCOVERED", offer))
        assertTrue(opens("android.nfc.action.NDEF_DISCOVERED", "otpauth://totp/a?secret=AAAA"))
        assertFalse(opens(Intent.ACTION_VIEW, offer, Intent.CATEGORY_BROWSABLE))
    }
}
