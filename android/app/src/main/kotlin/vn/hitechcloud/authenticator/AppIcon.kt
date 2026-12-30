package vn.hitechcloud.authenticator

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DEFAULT
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED
import android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED
import android.content.pm.PackageManager.DONT_KILL_APP

/** Đổi biểu tượng ứng dụng: mỗi biểu tượng là một activity-alias trong AndroidManifest.xml, lúc nào cũng bật đúng một cái. */
object AppIcon {
    /** Tên bên phần Dart (lib/src/ui/app_icon_tile.dart), chuỗi rỗng là biểu tượng gốc. */
    val aliases = mapOf("" to "MainActivity", "night" to "IconNight", "ocean" to "IconOcean", "jade" to "IconJade", "key" to "IconKey")

    private fun component(c: Context, alias: String) = ComponentName(c, "vn.hitechcloud.authenticator.$alias")

    fun current(c: Context): String = aliases.entries.firstOrNull { (name, alias) ->
        when (c.packageManager.getComponentEnabledSetting(component(c, alias))) {
            COMPONENT_ENABLED_STATE_ENABLED -> true
            COMPONENT_ENABLED_STATE_DEFAULT -> name.isEmpty()
            else -> false
        }
    }?.key ?: ""

    fun set(c: Context, name: String) {
        val chosen = requireNotNull(aliases[name])
        // Bật cái mới trước, để không có lúc nào ứng dụng biến mất khỏi màn hình chính.
        for (alias in listOf(chosen) + (aliases.values - chosen)) {
            val state = if (alias == chosen) COMPONENT_ENABLED_STATE_ENABLED else COMPONENT_ENABLED_STATE_DISABLED
            c.packageManager.setComponentEnabledSetting(component(c, alias), state, DONT_KILL_APP)
        }
        // Lối tắt gắn với biểu tượng vừa tắt, phải đăng lại cho biểu tượng mới.
        QuickAccess.updateShortcuts(c)
    }
}
