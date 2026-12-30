package vn.hitechcloud.authenticator

import android.nfc.cardemulation.HostApduService
import android.os.Bundle

/** Hệ thống gọi khi có máy khác chạm vào. Chỉ trả lời khi trang hiện mã ghép máy đang mở, xem [Near]. */
class PairTagService : HostApduService() {
    private val tag = Type4Tag({ message }, { onRead?.invoke() })

    override fun processCommandApdu(apdu: ByteArray?, extras: Bundle?): ByteArray = tag.answer(apdu)

    override fun onDeactivated(reason: Int) = tag.reset()

    companion object {
        /** Lời mời đang mở. Null là không có gì để đọc. */
        @Volatile
        var message: ByteArray? = null

        @Volatile
        var onRead: (() -> Unit)? = null
    }
}
