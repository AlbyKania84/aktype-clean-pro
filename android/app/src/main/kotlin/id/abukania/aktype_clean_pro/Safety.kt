package id.abukania.aktype_clean_pro

import android.annotation.SuppressLint
import android.content.Context
import java.io.File
import kotlinx.coroutines.sync.Mutex

/** Mode pembersihan dan Riwayat. Satu untuk seluruh proses, walau layarnya dibuat ulang. */
class Safety private constructor(context: Context) {
    private val store = context.getSharedPreferences("keamanan", Context.MODE_PRIVATE)

    val gate = DeletionGate(
        read = { store.getString(KEY_MODE, null) },
        write = { store.edit().putString(KEY_MODE, it).commit() },
    )
    val remover = FileRemover(gate)

    /** Semua jalur yang menghapus file bergiliran lewat kunci ini. */
    val turn = Mutex()
    val history = HistoryStore(File(context.noBackupFilesDir, "riwayat"))

    var welcomeSeen: Boolean
        get() = store.getBoolean(KEY_WELCOME, false)
        set(value) = store.edit().putBoolean(KEY_WELCOME, value).apply()

    companion object {
        private const val KEY_MODE = "mode"
        private const val KEY_WELCOME = "pembuka_1_5"

        @SuppressLint("StaticFieldLeak") // Hanya menyimpan konteks aplikasi.
        @Volatile private var shared: Safety? = null

        fun of(context: Context): Safety = shared ?: synchronized(this) {
            shared ?: Safety(context.applicationContext).also { shared = it }
        }
    }
}
