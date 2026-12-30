package vn.hitechcloud.authenticator

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject

/**
 * Tài khoản hay dùng ở tiện ích màn hình chính và khi nhấn giữ biểu tượng. Chỉ cất mã số và tên, bấm vào là
 * mở ứng dụng để lấy mã, nên máy đang khoá thì không ai lấy được gì.
 */
object QuickAccess {
    private const val SHORTCUTS = 3
    private fun store(c: Context) = c.getSharedPreferences("quick", Context.MODE_PRIVATE)

    fun items(c: Context): List<Pair<String, String>> {
        val a = JSONArray(store(c).getString("items", "[]"))
        return List(a.length()) { a.getJSONObject(it).run { getString("id") to getString("title") } }
    }

    fun save(c: Context, ids: List<String>, titles: List<String>) {
        val a = JSONArray(ids.zip(titles) { id, title -> JSONObject().put("id", id).put("title", title) })
        store(c).edit().putString("items", a.toString()).apply()
        updateShortcuts(c)
        val m = AppWidgetManager.getInstance(c)
        for (id in m.getAppWidgetIds(ComponentName(c, QuickWidget::class.java))) QuickWidget.draw(c, m, id)
    }

    fun open(c: Context, id: String?): Intent = go(c, id?.let { "copy/$it" })

    /** Mở ứng dụng để làm [action], đọc ở lib/src/app.dart. */
    fun go(c: Context, action: String?): Intent = Intent(c, AppActivity::class.java)
        .setAction(Intent.ACTION_VIEW)
        .apply { if (action != null) data = Uri.parse("hitechcloud-2fa://$action") }
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

    fun updateShortcuts(c: Context) {
        if (Build.VERSION.SDK_INT < 25) return
        val m = c.getSystemService(ShortcutManager::class.java) ?: return
        val now = items(c).take(minOf(SHORTCUTS, m.maxShortcutCountPerActivity - m.manifestShortcuts.size))
        // Người dùng có thể đã kéo lối tắt ra màn hình chính: cái nào không còn trong danh sách thì tắt đi.
        val gone = m.pinnedShortcuts.filter { it.isDynamic || !it.isDeclaredInManifest }.map { it.id } - now.map { it.first }.toSet()
        m.dynamicShortcuts = now.mapIndexed { i, (id, title) ->
            ShortcutInfo.Builder(c, id)
                .setShortLabel(title)
                .setIcon(Icon.createWithResource(c, R.drawable.ic_key))
                .setIntent(open(c, id))
                .setRank(i)
                .build()
        }
        if (gone.isNotEmpty()) m.disableShortcuts(gone)
        if (now.isNotEmpty()) m.enableShortcuts(now.map { it.first })
    }
}

class QuickWidget : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) = ids.forEach { draw(c, m, it) }

    override fun onAppWidgetOptionsChanged(c: Context, m: AppWidgetManager, id: Int, options: Bundle) = draw(c, m, id)

    companion object {
        private val rows = intArrayOf(R.id.row1, R.id.row2, R.id.row3, R.id.row4, R.id.row5, R.id.row6, R.id.row7, R.id.row8)

        fun draw(c: Context, m: AppWidgetManager, id: Int) {
            val items = QuickAccess.items(c)
            val options = m.getAppWidgetOptions(id)
            val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
            // Đủ rộng thì chia hai cột, tên vẫn đọc được.
            val wide = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) >= 300
            // Lần đầu có màn hình chính chưa báo kích thước. Mỗi hàng cao 44dp, lề hai đầu 16dp.
            val fits = (if (height == 0) 3 else ((height - 16) / 44).coerceIn(1, rows.size)) * (if (wide) 2 else 1)
            val v = RemoteViews(c.packageName, if (wide) R.layout.quick_widget_wide else R.layout.quick_widget)
            rows.forEachIndexed { i, row ->
                val item = items.getOrNull(i)?.takeIf { i < fits }
                v.setViewVisibility(row, if (item == null) View.GONE else View.VISIBLE)
                if (item != null) {
                    v.setTextViewText(row, item.second)
                    v.setOnClickPendingIntent(row, tap(c, i + 1, QuickAccess.open(c, item.first)))
                }
            }
            v.setViewVisibility(R.id.empty, if (items.isEmpty()) View.VISIBLE else View.GONE)
            v.setOnClickPendingIntent(R.id.empty, tap(c, 0, QuickAccess.open(c, null)))
            m.updateAppWidget(id, v)
        }

        fun tap(c: Context, code: Int, intent: Intent): PendingIntent =
            PendingIntent.getActivity(c, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
}

/** Hàng nút: quét mã, tạo mật khẩu, khoá ứng dụng. Không có tên tài khoản nào nên không cần bật gì trong Cài đặt. */
class BarWidget : AppWidgetProvider() {
    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) {
        val v = RemoteViews(c.packageName, R.layout.bar_widget)
        for ((i, x) in listOf(R.id.scan to "scan", R.id.password to "password", R.id.lock to "lock").withIndex()) {
            v.setOnClickPendingIntent(x.first, QuickWidget.tap(c, 20 + i, QuickAccess.go(c, x.second)))
        }
        ids.forEach { m.updateAppWidget(it, v) }
    }
}
