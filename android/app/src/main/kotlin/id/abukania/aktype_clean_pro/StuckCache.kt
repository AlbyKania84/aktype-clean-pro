package id.abukania.aktype_clean_pro

import android.content.Context

/**
 * Sebagian cache tetap ada setelah pembersihan karena Android tidak mau menghapusnya.
 * Ukurannya diingat per aplikasi supaya tidak terus ditawarkan sebagai sampah.
 */
class StuckCache(context: Context) {
    private val store = context.getSharedPreferences("stuck_cache", Context.MODE_PRIVATE)

    fun remember(remaining: List<AppCache>) {
        val editor = store.edit().clear()
        remaining.filter { it.cacheBytes > 0 }.forEach { editor.putLong(it.packageName, it.cacheBytes) }
        editor.apply()
    }

    fun withoutStuck(app: AppCache): AppCache {
        val free = reclaimable(app.cacheBytes, store.getLong(app.packageName, 0))
        return app.copy(cacheBytes = free, stuckBytes = app.cacheBytes - free)
    }

    companion object {
        fun reclaimable(current: Long, stuck: Long): Long = (current - stuck).coerceAtLeast(0)
    }
}
