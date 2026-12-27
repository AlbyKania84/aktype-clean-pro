package id.abukania.aktype_clean_pro

import android.os.RemoteException
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** Satu jalur menuju hak shell atau root. */
interface ShellExecutor {
    /** Sudah disetujui pengguna, walau belum tentu bisa tersambung sekarang. */
    val isConfigured: Boolean

    /**
     * Menyambung bila perlu. [mayEnable] hanya benar saat pengguna sendiri yang memulai,
     * dan mengizinkan debugging nirkabel dinyalakan sebentar.
     */
    suspend fun connect(mayEnable: Boolean): ShellOperations

    /** Dipanggil setelah satu pemakaian selesai. */
    fun afterUse() = Unit
}

/** Memilih jalur dan menjalankan pekerjaan lewat jalur itu. */
class ShellAccess(
    private val executors: Map<ShellPath, ShellExecutor>,
    private val choice: () -> PathChoice,
) {
    /** Jalur terakhir yang benar-benar tersambung. */
    @Volatile var active: ShellPath? = null
        private set

    val isConfigured: Boolean get() = configured != null

    /** Jalur pertama yang akan dicoba. */
    val configured: ShellPath?
        get() = candidates(choice()) { executors[it]?.isConfigured == true }.firstOrNull()

    /** Null bila tersambung, selain itu alasannya. */
    suspend fun prepare(mayEnable: Boolean): String? = try {
        use(mayEnable) { }
        null
    } catch (e: IOException) {
        e.message ?: "Sambungan gagal"
    }

    /**
     * Jalur berikutnya hanya dicoba bila jalur sebelumnya gagal tersambung, tidak pernah di
     * tengah pekerjaan, supaya penghapusan tidak diam-diam diulang.
     */
    suspend fun <T> use(mayEnable: Boolean = true, block: (ShellOperations) -> T): T {
        var failure: IOException? = null
        for (path in candidates(choice()) { executors[it]?.isConfigured == true }) {
            val executor = executors.getValue(path)
            val operations = try {
                executor.connect(mayEnable)
            } catch (e: IOException) {
                if (failure == null) failure = e
                continue
            }
            active = path
            try {
                return withContext(Dispatchers.IO) { block(operations) }
            } catch (e: RemoteException) {
                // Layanan Shizuku mati di tengah perintah. Pemanggil hanya mengenal IOException.
                throw IOException("Sambungan Shizuku terputus", e)
            } finally {
                executor.afterUse()
            }
        }
        active = null
        throw failure ?: IOException("Belum ada jalur pembersih yang aktif")
    }

    companion object {
        /** Otomatis: Shizuku, lalu ADB bawaan, lalu root. Pilihan manual tidak pernah diganti. */
        fun candidates(choice: PathChoice, configured: (ShellPath) -> Boolean): List<ShellPath> = when (choice) {
            PathChoice.AUTO -> listOf(ShellPath.SHIZUKU, ShellPath.ADB, ShellPath.ROOT)
            PathChoice.SHIZUKU -> listOf(ShellPath.SHIZUKU)
            PathChoice.ADB -> listOf(ShellPath.ADB)
            PathChoice.ROOT -> listOf(ShellPath.ROOT)
        }.filter(configured)
    }
}
