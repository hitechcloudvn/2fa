package vn.hitechcloud.authenticator

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/** Ô mở nhanh ứng dụng trong bảng cài đặt nhanh. Không hiện mã ở đó, vì bảng này kéo xuống được cả khi máy khoá. */
open class OpenTile : TileService() {
    override fun onStartListening() {
        qsTile?.apply {
            state = Tile.STATE_INACTIVE
            updateTile()
        }
    }

    override fun onClick() {
        if (isLocked) unlockAndRun(::open) else open()
    }

    protected open fun target(): Intent = Intent(this, AppActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    @SuppressLint("StartActivityAndCollapseDeprecated")
    private fun open() {
        val intent = target()
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE))
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }
}

/** Khoá ứng dụng từ bảng cài đặt nhanh. */
class LockTile : OpenTile() {
    override fun target(): Intent = QuickAccess.go(this, "lock")
}
