package vn.hitechcloud.authenticator

/**
 * Thẻ NFC Forum Type 4 chỉ đọc, đóng giả bằng phần mềm: máy kia hỏi từng lệnh APDU, ở đây trả lời từng lệnh.
 * [message] cho gói NDEF đang mở, null là lúc không có lời mời nào: khi đó thẻ coi như không tồn tại.
 */
class Type4Tag(private val message: () -> ByteArray?, private val onRead: () -> Unit) {
    private var file: ByteArray? = null
    private var opened = false

    /** Máy kia đã rời đi, hoặc chuyển sang ứng dụng khác. */
    fun reset() {
        file = null
        opened = false
    }

    fun answer(apdu: ByteArray?): ByteArray {
        if (apdu == null || apdu.size < 4) return WRONG_LENGTH
        val ndef = message()?.takeIf { it.size <= MAX_NDEF } ?: return NOT_FOUND.also { reset() }
        if (apdu[0] != 0.toByte()) return WRONG_CLASS
        return when (apdu[1].toInt() and 0xFF) {
            0xA4 -> select(apdu, ndef)
            0xB0 -> read(apdu)
            else -> WRONG_COMMAND
        }
    }

    private fun select(apdu: ByteArray, ndef: ByteArray): ByteArray {
        val length = apdu.getOrNull(4)?.toInt()?.and(0xFF) ?: return WRONG_LENGTH
        if (apdu.size < 5 + length) return WRONG_LENGTH
        val name = apdu.copyOfRange(5, 5 + length)
        if (apdu[2].toInt() == 4) {
            reset()
            if (!name.contentEquals(AID)) return NOT_FOUND
            opened = true
            return OK
        }
        if (!opened) return NOT_FOUND
        file = when {
            name.contentEquals(CC_ID) -> container(ndef.size)
            name.contentEquals(NDEF_ID) -> byteArrayOf((ndef.size shr 8).toByte(), ndef.size.toByte()) + ndef
            else -> return NOT_FOUND
        }
        return OK
    }

    private fun read(apdu: ByteArray): ByteArray {
        val from = file ?: return NOT_ALLOWED
        if (apdu.size < 5) return WRONG_LENGTH
        val at = (apdu[2].toInt() and 0x7F shl 8) or (apdu[3].toInt() and 0xFF)
        val want = (apdu[4].toInt() and 0xFF).let { if (it == 0) 256 else it }
        if (at > from.size) return WRONG_OFFSET
        val end = minOf(at + want, from.size, at + MAX_READ)
        // Đọc tới byte cuối của tệp NDEF mới tính là máy kia đã lấy xong lời mời.
        if (end == from.size && from.size > CC_SIZE) onRead()
        return from.copyOfRange(at, end) + OK
    }

    companion object {
        private const val CC_SIZE = 15
        private const val MAX_READ = 0xF0
        const val MAX_NDEF = 4096
        val AID = bytes(0xD2, 0x76, 0x00, 0x00, 0x85, 0x01, 0x01)
        val CC_ID = bytes(0xE1, 0x03)
        val NDEF_ID = bytes(0xE1, 0x04)
        val OK = bytes(0x90, 0x00)
        val NOT_FOUND = bytes(0x6A, 0x82)
        val WRONG_LENGTH = bytes(0x67, 0x00)
        val WRONG_OFFSET = bytes(0x6B, 0x00)
        val NOT_ALLOWED = bytes(0x69, 0x86)
        val WRONG_COMMAND = bytes(0x6D, 0x00)
        val WRONG_CLASS = bytes(0x6E, 0x00)

        /** Tệp mô tả thẻ: bản 2.0, một tệp NDEF, đọc tự do, không cho ghi. */
        private fun container(size: Int): ByteArray {
            val room = size + 2
            return bytes(0, CC_SIZE, 0x20, 0, MAX_READ, 0, 0x34, 0x04, 0x06, 0xE1, 0x04, room shr 8, room and 0xFF, 0x00, 0xFF)
        }

        private fun bytes(vararg b: Int) = ByteArray(b.size) { b[it].toByte() }

        /** Gói NDEF có đúng một bản ghi địa chỉ. */
        fun uriMessage(uri: String): ByteArray {
            // Byte đầu là số hiệu tiền tố rút gọn. Các địa chỉ của ứng dụng không có tiền tố nào trong bảng.
            val payload = byteArrayOf(0) + uri.toByteArray()
            val short = payload.size < 256
            val length = if (short) byteArrayOf(payload.size.toByte()) else ByteArray(4) { (payload.size shr (24 - 8 * it)).toByte() }
            return byteArrayOf((if (short) 0xD1 else 0xC1).toByte(), 1) + length + byteArrayOf('U'.code.toByte()) + payload
        }
    }
}
