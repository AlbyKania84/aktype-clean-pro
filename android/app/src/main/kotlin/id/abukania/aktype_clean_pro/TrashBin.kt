package id.abukania.aktype_clean_pro

import android.app.Activity
import android.content.ContentResolver
import android.content.ContentUris
import android.net.Uri
import android.os.Bundle
import android.provider.MediaStore
import android.provider.MediaStore.Files.FileColumns
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Memindahkan foto, video, dan audio ke sampah Android lewat dialog resminya. */
class TrashBin(private val activity: Activity, private val remover: () -> FileRemover) {
    private var answer: CompletableDeferred<Boolean>? = null

    /** Hanya file yang dikenal MediaStore; sisanya tidak bisa masuk sampah. */
    fun mediaUris(paths: List<String>): Map<String, Uri> {
        val found = HashMap<String, Uri>()
        val table = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL)
        for (part in paths.chunked(500)) {
            activity.contentResolver.query(
                table,
                arrayOf(FileColumns._ID, FileColumns.DATA, FileColumns.MEDIA_TYPE, FileColumns.VOLUME_NAME),
                "${FileColumns.DATA} IN (${part.joinToString(",") { "?" }})",
                part.toTypedArray(),
                null,
            )?.use { rows ->
                while (rows.moveToNext()) {
                    // Kartu SD punya nama volume sendiri di MediaStore.
                    val volume = rows.getString(3) ?: continue
                    val collection = when (rows.getInt(2)) {
                        FileColumns.MEDIA_TYPE_IMAGE -> MediaStore.Images.Media.getContentUri(volume)
                        FileColumns.MEDIA_TYPE_VIDEO -> MediaStore.Video.Media.getContentUri(volume)
                        FileColumns.MEDIA_TYPE_AUDIO -> MediaStore.Audio.Media.getContentUri(volume)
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
        remover().trash(uris) { part ->
            val request = MediaStore.createTrashRequest(activity.contentResolver, part, true)
            val waiting = CompletableDeferred<Boolean>().also { answer = it }
            activity.startIntentSenderForResult(request.intentSender, REQUEST, null, 0, 0, 0)
            waiting.await()
        }
    }

    /**
     * Tanggal kedaluwarsa menurut MediaStore, hanya untuk yang memang tercatat di sampah.
     * Nilainya null bila tanggalnya tidak terbaca.
     */
    fun expiries(uris: Collection<Uri>): Map<Long, Long?> {
        val found = HashMap<Long, Long?>()
        val table = MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL)
        for (part in uris.map(ContentUris::parseId).chunked(500)) {
            val query = Bundle().apply {
                putString(ContentResolver.QUERY_ARG_SQL_SELECTION, "${FileColumns._ID} IN (${part.joinToString(",")})")
                putInt(MediaStore.QUERY_ARG_MATCH_TRASHED, MediaStore.MATCH_INCLUDE)
            }
            val columns = arrayOf(FileColumns._ID, FileColumns.IS_TRASHED, FileColumns.DATE_EXPIRES)
            try {
                activity.contentResolver.query(table, columns, query, null)?.use { rows ->
                    while (rows.moveToNext()) {
                        if (rows.getInt(1) != 1) continue
                        val seconds = if (rows.isNull(2)) 0 else rows.getLong(2)
                        found[rows.getLong(0)] = if (seconds > 0) seconds * 1000 else null
                    }
                }
            } catch (_: RuntimeException) {
                // Tidak terbaca: Riwayat menulis tanpa tanggal.
            }
        }
        return found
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
