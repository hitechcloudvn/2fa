package vn.hitechcloud.authenticator

import android.app.Application
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ShortcutManager
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.TextView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [24, 34], application = Application::class)
class QuickAccessTest {
    private val c: Context = RuntimeEnvironment.getApplication()
    private val manager = AppWidgetManager.getInstance(c)
    private val rows = intArrayOf(R.id.row1, R.id.row2, R.id.row3, R.id.row4, R.id.row5, R.id.row6, R.id.row7, R.id.row8)

    private fun shown(id: Int): List<String> {
        val v = shadowOf(manager).getViewFor(id)
        return rows.map { v.findViewById<TextView>(it) }.filter { it.visibility == View.VISIBLE }.map { it.text.toString() }
    }

    private fun save(n: Int) = QuickAccess.save(c, List(n) { "id$it" }, List(n) { "Dịch vụ $it" })

    @Test
    fun widget() {
        val id = shadowOf(manager).createWidget(QuickWidget::class.java, R.layout.quick_widget)
        assertEquals("chưa có gì thì chỉ hiện lời mời", emptyList<String>(), shown(id))
        assertEquals(View.VISIBLE, shadowOf(manager).getViewFor(id).findViewById<View>(R.id.empty).visibility)

        save(8)
        assertEquals("chưa biết cao bao nhiêu thì hiện ba hàng", listOf("Dịch vụ 0", "Dịch vụ 1", "Dịch vụ 2"), shown(id))
        for ((height, count) in listOf(40 to 1, 110 to 2, 200 to 4, 900 to 8)) {
            manager.updateAppWidgetOptions(id, Bundle().apply { putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, height) })
            QuickWidget.draw(c, manager, id)
            assertEquals("$height dp", count, shown(id).size)
        }

        manager.updateAppWidgetOptions(id, Bundle().apply {
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 320)
        })
        QuickWidget.draw(c, manager, id)
        assertEquals("đủ rộng thì chia hai cột", List(4) { "Dịch vụ $it" }, shown(id))

        shadowOf(manager).getViewFor(id).findViewById<View>(R.id.row2).performClick()
        val opened = shadowOf(RuntimeEnvironment.getApplication()).nextStartedActivity
        assertEquals(Uri.parse("hitechcloud-2fa://copy/id1"), opened.data)
        assertEquals(AppActivity::class.java.name, opened.component?.className)

        save(0)
        assertEquals("tắt đi là không còn tên nào", emptyList<String>(), shown(id))
    }

    @Test
    fun bar() {
        val id = shadowOf(manager).createWidget(BarWidget::class.java, R.layout.bar_widget)
        val v = shadowOf(manager).getViewFor(id)
        for ((button, action) in listOf(R.id.scan to "scan", R.id.password to "password", R.id.lock to "lock")) {
            v.findViewById<View>(button).performClick()
            assertEquals(Uri.parse("hitechcloud-2fa://$action"), shadowOf(RuntimeEnvironment.getApplication()).nextStartedActivity.data)
        }
    }

    /** Lúc nào cũng có đúng một biểu tượng, và biểu tượng gốc giữ tên cũ để cập nhật không làm mất lối tắt đã đặt. */
    @Test
    fun appIcon() {
        val pm = c.packageManager
        fun name(alias: String) = ComponentName(c, "vn.hitechcloud.authenticator.$alias")
        fun icons() = AppIcon.aliases.values.filter { pm.getComponentEnabledSetting(name(it)) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED }
        for (alias in AppIcon.aliases.values) {
            val info = pm.getActivityInfo(name(alias), PackageManager.MATCH_DISABLED_COMPONENTS)
            assertEquals(alias, AppActivity::class.java.name, info.targetActivity)
            assertEquals(alias, alias == "MainActivity", info.enabled)
        }
        assertEquals("", AppIcon.current(c))
        for ((name, alias) in AppIcon.aliases) {
            AppIcon.set(c, name)
            assertEquals(listOf(alias), icons())
            assertEquals(name, AppIcon.current(c))
        }
        assertThrows(IllegalArgumentException::class.java) { AppIcon.set(c, "la") }
    }

    @Test
    @Config(sdk = [34])
    fun shortcuts() {
        val m = c.getSystemService(ShortcutManager::class.java)
        save(8)
        assertEquals(listOf("id0", "id1", "id2"), m.dynamicShortcuts.sortedBy { it.rank }.map { it.id })
        assertEquals(Intent.ACTION_VIEW, m.dynamicShortcuts.first().intent!!.action)
        save(1)
        assertEquals(listOf("id0"), m.dynamicShortcuts.map { it.id })
        save(0)
        assertTrue(m.dynamicShortcuts.isEmpty())
    }

    @Test
    fun sharedImage() {
        fun ok(s: String) = AppActivity.isForeign(Uri.parse(s), "vn.hitechcloud.authenticator")
        assertTrue(ok("content://media/external/images/1"))
        assertFalse(ok("file:///data/data/vn.hitechcloud.authenticator/files/vault.json"))
        assertFalse(ok("content://vn.hitechcloud.authenticator.provider/x"))
        assertFalse(ok("content://0@vn.hitechcloud.authenticator.provider/x"))
    }
}
