package id.abukania.aktype_clean_pro

import java.io.IOException
import java.nio.file.Files
import java.nio.file.LinkOption.NOFOLLOW_LINKS
import java.nio.file.Path
import java.nio.file.attribute.BasicFileAttributes

/** Folder tanpa satu file pun di dalamnya. [folders] termasuk dirinya sendiri. */
class EmptyFolder(val path: Path, val folders: Int, val modifiedMs: Long)

/** Folder yang akan dihapus, dari yang terdalam, atau alasan menolak. */
class EmptyPlan(val folders: List<Path>, val problem: String?)

/**
 * Mencari folder kosong di memori internal. Tidak menghapus apa pun. Yang tidak terbaca,
 * dilindungi, tersembunyi, atau berupa tautan membuat folder di atasnya dianggap berisi.
 */
object EmptyFolders {
    private const val MAX_DEPTH = 60

    private val standard = setOf(
        "android", "dcim", "pictures", "movies", "music", "documents", "download", "recordings",
        "ringtones", "alarms", "notifications", "podcasts", "audiobooks", "books",
    )
    private val protectedNames = listOf("whatsapp", "backup", "cadangan")

    fun children(folder: Path): List<Path> = Files.newDirectoryStream(folder).use { it.toList() }

    /** Induk teratas dari tiap susunan folder kosong. */
    fun find(root: Path, nowMs: Long, list: (Path) -> List<Path> = ::children): List<EmptyFolder> {
        val found = mutableListOf<EmptyFolder>()

        /** Mengembalikan foldernya bila kosong; bila tidak, cabang kosongnya masuk [found]. */
        fun visit(folder: Path, parts: List<String>): EmptyFolder? {
            val inside = try {
                list(folder)
            } catch (_: Exception) {
                return null
            }
            var empty = true
            val branches = mutableListOf<EmptyFolder>()
            for (child in inside) {
                val names = parts + child.fileName.toString()
                val branch = if (mayEnter(names) && isFolder(child)) visit(child, names) else null
                if (branch == null) empty = false else branches += branch
            }
            val modified = modified(folder)
            if (empty && mayDelete(parts) && isOld(modified, nowMs)) {
                return EmptyFolder(folder, 1 + branches.sumOf { it.folders }, modified!!)
            }
            found += branches
            return null
        }
        visit(root, emptyList())
        return found
    }

    /** Diperiksa ulang tepat sebelum menghapus. */
    fun plan(root: Path, folder: Path, nowMs: Long): EmptyPlan {
        fun refuse(reason: String) = EmptyPlan(emptyList(), reason)
        if (!folder.startsWith(root) || folder != folder.normalize()) return refuse("Lokasi tidak wajar")
        val parts = root.relativize(folder).map { it.toString() }
        if (!mayDelete(parts) || parts.indices.any { !mayEnter(parts.take(it + 1)) }) {
            return refuse("Folder ini tidak boleh dihapus")
        }
        val order = mutableListOf<Path>()

        fun visit(dir: Path): String? {
            if (!isFolder(dir)) return "Folder sudah berisi sesuatu"
            if (!isOld(modified(dir), nowMs)) return "Folder baru saja diubah"
            for (child in children(dir)) {
                if (!mayEnter(root.relativize(child).map { it.toString() })) return "Folder sudah berisi sesuatu"
                visit(child)?.let { return it }
            }
            order.add(dir)
            return null
        }
        return try {
            when {
                !Files.exists(folder, NOFOLLOW_LINKS) -> refuse("Folder sudah tidak ada")
                // Folder induk yang diganti tautan akan membawa ke lokasi lain.
                folder.toRealPath() != root.toRealPath().resolve(root.relativize(folder)) ->
                    refuse("Lokasinya berpindah")
                else -> visit(folder)?.let(::refuse) ?: EmptyPlan(order, null)
            }
        } catch (_: Exception) {
            refuse("Tidak bisa dibaca")
        }
    }

    private fun mayDelete(parts: List<String>): Boolean = when (parts.size) {
        0 -> false
        1 -> parts[0].lowercase() !in standard
        // Folder kamera dibuat dan dipakai langsung oleh aplikasi kamera.
        2 -> !(parts[0].equals("DCIM", true) && parts[1].equals("Camera", true))
        else -> true
    }

    private fun mayEnter(parts: List<String>): Boolean {
        val name = parts.last().lowercase()
        if (parts.size > MAX_DEPTH || name.startsWith(".")) return false
        if (parts.size == 1 && name == "android") return false
        // Nama media dan dokumen dianggap file tanpa ditanyakan ke sistem, supaya cepat.
        if (StorageRules.kind(name) != StorageCategory.OTHER) return false
        return protectedNames.none { it in name }
    }

    private fun isFolder(path: Path): Boolean = attributes(path)?.let { it.isDirectory && !it.isOther } ?: false

    private fun modified(path: Path): Long? = attributes(path)?.lastModifiedTime()?.toMillis()

    private fun isOld(modified: Long?, now: Long) =
        modified != null && modified > 0 && now - modified >= SafeFileRules.MIN_AGE_MS

    private fun attributes(path: Path): BasicFileAttributes? = try {
        Files.readAttributes(path, BasicFileAttributes::class.java, NOFOLLOW_LINKS)
    } catch (_: IOException) {
        null
    }
}
