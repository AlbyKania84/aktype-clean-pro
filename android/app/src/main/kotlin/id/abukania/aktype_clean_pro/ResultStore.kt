package id.abukania.aktype_clean_pro

import android.content.Context
import java.io.File
import java.nio.ByteBuffer

/** Menyimpan hasil pembersihan terakhir di penyimpanan pribadi aplikasi. */
class ResultStore(context: Context) {
    // Nomor versi di nama file: bentuk data bisa berubah saat aplikasi diperbarui.
    private val file = File(context.filesDir, "hasil_terakhir_v3.bin")

    fun save(result: CleanResult) {
        val buffer = CleanerHostApi.codec.encodeMessage(result) ?: return
        buffer.flip()
        val bytes = ByteArray(buffer.remaining()).also(buffer::get)
        val draft = File(file.path + ".baru")
        draft.writeBytes(bytes)
        draft.renameTo(file)
    }

    fun load(): CleanResult? = try {
        if (file.exists()) CleanerHostApi.codec.decodeMessage(ByteBuffer.wrap(file.readBytes())) as? CleanResult else null
    } catch (_: Exception) {
        null // Data rusak atau dari versi lain: anggap belum ada hasil.
    }
}
