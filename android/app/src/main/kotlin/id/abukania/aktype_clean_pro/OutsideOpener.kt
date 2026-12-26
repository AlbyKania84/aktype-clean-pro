package id.abukania.aktype_clean_pro

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.Bitmap
import android.media.ThumbnailUtils
import android.net.Uri
import android.util.Size
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException

/** Alamat yang boleh dibuka dari halaman Dukung pengembang. Selain ini ditolak. */
object SupportLinks {
    val allowed = setOf(
        "https://saweria.co/Doniiskha",
        "https://www.facebook.com/share/1CtaFm7FfV/",
        "https://www.instagram.com/doniiskha",
        "https://github.com/AlbyKania84/aktype-clean-pro",
    )
}

/** Pratinjau file, dan membuka file atau tautan di aplikasi lain. */
class OutsideOpener(private val activity: Activity, private val volumes: () -> List<Volume>) {
    /** Salah bila alamatnya tidak dikenal atau tidak ada aplikasi yang bisa membukanya. */
    fun link(address: String): Boolean =
        address in SupportLinks.allowed && start(Intent(Intent.ACTION_VIEW, Uri.parse(address)))

    /** Null bila terbuka, selain itu alasannya. */
    fun file(path: String): String? {
        val file = inside(path) ?: return "File sudah tidak ada"
        val extension = file.extension.lowercase()
        if (extension == "apk") return "File APK tidak dibuka dari sini"
        val type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension) ?: "*/*"
        val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.lihat", file)
        val view = Intent(Intent.ACTION_VIEW).setDataAndType(uri, type).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return if (start(view)) null else "Tidak ada aplikasi untuk membuka file ini"
    }

    /** JPEG kecil untuk foto dan video; null bila tidak bisa dibuat. */
    fun preview(path: String, size: Int): ByteArray? {
        val file = inside(path) ?: return null
        val area = Size(size, size)
        return try {
            val image = when (StorageRules.kind(file.name)) {
                StorageCategory.PHOTOS -> ThumbnailUtils.createImageThumbnail(file, area, null)
                StorageCategory.VIDEOS -> ThumbnailUtils.createVideoThumbnail(file, area, null)
                else -> return null
            }
            ByteArrayOutputStream().also { image.compress(Bitmap.CompressFormat.JPEG, 82, it) }.toByteArray()
        } catch (_: IOException) {
            null
        } catch (_: RuntimeException) {
            null // Berkas rusak bisa membuat dekodernya gagal.
        }
    }

    private fun inside(path: String): File? =
        File(path).takeIf { VolumeRules.find(volumes(), path) != null && it.canonicalPath == path && it.isFile }

    private fun start(intent: Intent): Boolean = try {
        activity.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }
}
