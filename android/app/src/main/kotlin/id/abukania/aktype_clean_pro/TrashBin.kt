package id.abukania.aktype_clean_pro

import android.app.Activity
import android.content.ContentUris
import android.net.Uri
import android.provider.MediaStore
import android.provider.MediaStore.Files.FileColumns
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Memindahkan foto, video, dan audio ke sampah Android lewat dialog resminya. */
class TrashBin(private val activity: Activity) {
    private var answer: CompletableDeferred<Boolean>? = null

    /** Hanya file yang dikenal MediaStore; sisanya tidak bisa masuk sampah. */
    fun mediaUris(paths: List<String>): Map<String, Uri> {
        val found = HashMap<String, Uri>()
        val table = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL)
        for (part in paths.chunked(500)) {
            activity.contentResolver.query(
                table,
                arrayOf(FileColumns._ID, FileColumns.DATA, FileColumns.MEDIA_TYPE),
                "${FileColumns.DATA} IN (${part.joinToString(",") { "?" }})",
                part.toTypedArray(),
                null,
            )?.use { rows ->
                while (rows.moveToNext()) {
                    val collection = when (rows.getInt(2)) {
                        FileColumns.MEDIA_TYPE_IMAGE -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                        FileColumns.MEDIA_TYPE_VIDEO -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                        FileColumns.MEDIA_TYPE_AUDIO -> MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                        else -> null
                    } ?: continue
                    found[rows.getString(1)] = ContentUris.withAppendedId(collection, rows.getLong(0))
                }
            }
        }
        return found
    }

    /** Benar bila pengguna menyetujui dialog Android untuk semua kelompok. */
    suspend fun moveToTrash(uris: List<Uri>): Boolean = withContext(Dispatchers.Main) {
        uris.chunked(1000).all { part ->
            val request = MediaStore.createTrashRequest(activity.contentResolver, part, true)
            val waiting = CompletableDeferred<Boolean>().also { answer = it }
            activity.startIntentSenderForResult(request.intentSender, REQUEST, null, 0, 0, 0)
            waiting.await()
        }
    }

    fun onResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST) return false
        answer?.complete(resultCode == Activity.RESULT_OK)
        answer = null
        return true
    }

    private companion object {
        const val REQUEST = 4107
    }
}
