package id.abukania.aktype_clean_pro

/**
 * Aturan tunggal yang menentukan file mana yang boleh dianggap sampah.
 * Dipakai saat memindai dan diperiksa lagi tepat sebelum menghapus.
 * Tanpa ketergantungan Android supaya bisa diuji di PC.
 */
object SafeFileRules {
    const val STORAGE_ROOT = "/storage/emulated/0"
    const val MIN_AGE_MS = 24L * 60 * 60 * 1000

    /** Folder teratas berisi foto, video, dokumen, atau data aplikasi lain. */
    private val protectedTopLevel = setOf(
        "android", "dcim", "pictures", "movies", "music", "documents", "recordings",
        "ringtones", "alarms", "notifications", "podcasts", "audiobooks", "books",
    )
    private val protectedAnywhere = listOf("whatsapp", "backup", "documents", "dcim")
    private val apkExtensions = setOf("apk", "apks", "apkm", "xapk")
    private val logTempExtensions = setOf("log", "tmp", "temp")

    private val packageName = Regex("[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)+")
    private val orphanParents = listOf("$STORAGE_ROOT/Android/data/", "$STORAGE_ROOT/Android/obb/")

    /** Bagian path di bawah penyimpanan bersama, atau null bila path tidak wajar. */
    private fun segments(path: String): List<String>? {
        if (!path.startsWith("$STORAGE_ROOT/")) return null
        val parts = path.removePrefix("$STORAGE_ROOT/").split('/')
        return parts.takeIf { list -> list.none { it.isEmpty() || it == "." || it == ".." } }
    }

    fun mayEnterDirectory(path: String): Boolean {
        val parts = segments(path) ?: return false
        if (parts.first().lowercase() in protectedTopLevel) return false
        return parts.none { part -> protectedAnywhere.any { it in part.lowercase() } }
    }

    fun classify(path: String, modifiedMs: Long, nowMs: Long): JunkKind? {
        val parts = segments(path) ?: return null
        if (parts.size > 1 && !mayEnterDirectory(path.substringBeforeLast('/'))) return null
        val extension = parts.last().substringAfterLast('.', "").lowercase()
        return when {
            extension in apkExtensions && parts.size > 1 && parts.first() == "Download" ->
                JunkKind.APK
            // File yang baru ditulis mungkin masih dipakai aplikasi lain.
            extension in logTempExtensions && modifiedMs > 0 && nowMs - modifiedMs >= MIN_AGE_MS ->
                JunkKind.LOG_TEMP
            else -> null
        }
    }

    /** Nama paket bila path tepat berupa folder data milik satu aplikasi. */
    fun orphanPackage(path: String): String? {
        val parent = orphanParents.firstOrNull { path.startsWith(it) } ?: return null
        val name = path.removePrefix(parent)
        if (!packageName.matches(name) || "whatsapp" in name.lowercase()) return null
        return name
    }

    /** Folder cache eksternal satu aplikasi. Hanya untuk dibaca, bukan dihapus. */
    fun cacheFolder(name: String): String? =
        if (packageName.matches(name)) "$STORAGE_ROOT/Android/data/$name/cache" else null

    fun isOrphan(path: String, knownPackages: Set<String>): Boolean {
        val name = orphanPackage(path) ?: return false
        return name !in knownPackages
    }
}
