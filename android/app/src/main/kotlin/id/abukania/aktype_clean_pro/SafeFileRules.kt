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
    private val protectedAnywhere = listOf("whatsapp", "backup", "cadangan", "documents", "dcim")
    private val apkExtensions = setOf("apk", "apks", "apkm", "xapk")
    private val logTempExtensions = setOf("log", "tmp", "temp")

    private val packageName = Regex("[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)+")
    private const val MEDIA_PARENT = "$STORAGE_ROOT/Android/media/"
    private val orphanParents =
        listOf("$STORAGE_ROOT/Android/data/", "$STORAGE_ROOT/Android/obb/", MEDIA_PARENT)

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
        val name = parts.last().lowercase()
        // Unduhan yang belum selesai, dan yang sudah ada di sampah Android.
        if (name.startsWith(".pending-") || name.startsWith(".trashed-")) return null
        val extension = name.substringAfterLast('.', "")
        return when {
            // Hanya Download di memori internal. APK di tempat lain dan di kartu SD disimpan
            // pengguna dengan sengaja, jadi tidak pernah dianggap sisa.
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

    /** Baris dari proses shell; null bila rusak, supaya satu baris tidak menggagalkan daftar. */
    fun orphan(line: String): JunkFile? {
        val parts = line.split('\t').takeIf { it.size == 4 } ?: return null
        val name = orphanPackage(parts[0]) ?: return null
        return JunkFile(
            path = parts[0],
            name = name,
            bytes = parts[1].toLongOrNull() ?: return null,
            kind = if (parts[0].startsWith(MEDIA_PARENT)) JunkKind.ORPHAN_MEDIA else JunkKind.ORPHAN,
            modifiedMs = parts[2].toLongOrNull() ?: return null,
            innerCount = parts[3].toLongOrNull() ?: return null,
        )
    }

    /** Sisa di Android/media bisa berisi foto pribadi, jadi isinya harus masih sama. */
    fun changed(before: JunkFile, now: JunkFile?): String? = when {
        now == null -> "Sudah tidak ada, atau aplikasinya terpasang lagi"
        now.bytes != before.bytes || now.innerCount != before.innerCount -> "Isinya berubah sejak dipindai"
        else -> null
    }

    /** Status file APK dibanding versi yang terpasang. Null berarti tidak ada atau tidak terbaca. */
    fun installerNote(file: Long?, installed: Long?): String = when {
        file == null -> "Tidak terbaca"
        installed == null -> "Belum terpasang"
        file == installed -> "Sudah terpasang"
        file < installed -> "Versi lebih lama dari yang terpasang"
        else -> "Lebih baru dari yang terpasang"
    }
}
