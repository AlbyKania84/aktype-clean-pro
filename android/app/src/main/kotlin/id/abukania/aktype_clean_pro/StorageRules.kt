package id.abukania.aktype_clean_pro

import java.io.IOException
import java.nio.file.Files
import java.nio.file.LinkOption.NOFOLLOW_LINKS
import java.nio.file.NoSuchFileException
import java.nio.file.Path
import java.nio.file.attribute.BasicFileAttributes

/** Pengelompokan file dan batas penghapusan untuk penganalisis penyimpanan. */
object StorageRules {
    /** Isinya sudah dihitung Android sebagai data aplikasi, jadi tidak dipindai lagi. */
    val countedAsApps = setOf("Android/data", "Android/obb")

    private val coreFolders = setOf(
        "android", "dcim", "pictures", "movies", "music", "documents", "download", "recordings",
        "ringtones", "alarms", "notifications", "podcasts", "audiobooks", "books",
    )

    private val extensions = mapOf(
        StorageCategory.PHOTOS to "jpg jpeg png gif webp bmp heic heif avif dng raw svg tif tiff",
        StorageCategory.VIDEOS to "mp4 mkv webm 3gp avi mov m4v ts flv wmv mpg mpeg",
        StorageCategory.AUDIO to "mp3 m4a aac ogg opus wav flac amr wma mid midi 3ga",
        StorageCategory.DOCUMENTS to "pdf doc docx xls xlsx ppt pptx txt rtf csv odt ods odp epub md json xml html",
    ).flatMap { (category, names) -> names.split(' ').map { it to category } }.toMap()

    /** Tiap file masuk tepat satu kategori. Isi folder Download selalu dihitung Unduhan. */
    fun categorize(relative: String): StorageCategory {
        if (relative.substringBefore('/').equals("Download", ignoreCase = true) && '/' in relative) {
            return StorageCategory.DOWNLOADS
        }
        return kind(relative)
    }

    /** Jenis menurut akhiran nama saja, tanpa melihat foldernya. */
    fun kind(relative: String): StorageCategory {
        val extension = relative.substringAfterLast('/').substringAfterLast('.', "").lowercase()
        return extensions[extension] ?: StorageCategory.OTHER
    }

    /** Folder inti, semua di bawah Android, sampah Android, dan folder WhatsApp hanya bisa dipilih isinya. */
    fun mayDeleteFolder(relative: String): Boolean {
        val parts = relative.split('/')
        if (parts.any { it.isEmpty() || it == "." || it == ".." }) return false
        if (parts.any { "whatsapp" in it.lowercase() }) return false
        if (parts.first().lowercase() in setOf("android", ".trash-storage")) return false
        return parts.size > 1 || parts.first().lowercase() !in coreFolders
    }

    /** Diperiksa tepat sebelum menghapus. Null berarti file masih sama dan aman dihapus. */
    fun problem(root: Path, relative: String, bytes: Long, modifiedMs: Long): String? {
        if (relative.split('/').any { it.isEmpty() || it == "." || it == ".." }) return "Lokasi tidak wajar"
        if (countedAsApps.any { relative.startsWith("$it/") }) return "Milik aplikasi lain"
        val file = root.resolve(relative)
        return try {
            val now = Files.readAttributes(file, BasicFileAttributes::class.java, NOFOLLOW_LINKS)
            when {
                now.isSymbolicLink || !now.isRegularFile -> "Bukan file biasa"
                // Folder induk yang diganti tautan akan membawa ke lokasi lain.
                file.toRealPath() != root.toRealPath().resolve(relative) -> "Lokasinya berpindah"
                now.size() != bytes || now.lastModifiedTime().toMillis() != modifiedMs ->
                    "File berubah sejak dianalisis"
                else -> null
            }
        } catch (_: NoSuchFileException) {
            "File sudah tidak ada"
        } catch (e: IOException) {
            "Tidak bisa dibaca"
        }
    }
}
