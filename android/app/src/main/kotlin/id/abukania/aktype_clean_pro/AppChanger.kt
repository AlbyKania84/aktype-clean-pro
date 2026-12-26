package id.abukania.aktype_clean_pro

import android.os.RemoteException
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** Keadaan aplikasi menurut Android, dipisah supaya pengamannya bisa diuji. */
interface AppDevice {
    val user: Int

    /** Null bila paketnya sama sekali tidak ada. */
    fun facts(packageName: String): AppFacts?
    fun label(packageName: String): String
}

/** Menghapus dan memulihkan aplikasi satu per satu, dengan pengaman dan catatan Riwayat. */
class AppChanger(
    private val device: AppDevice,
    private val list: () -> SafetyList,
    private val access: ShellAccess,
    private val gate: DeletionGate,
    private val remover: FileRemover,
    private val history: HistoryStore,
    private val turn: Mutex,
    private val onProgress: (done: Int, total: Int) -> Unit = { _, _ -> },
) {
    fun locked(app: AppFacts): String? =
        AppRules.locked(app, list()) { device.facts(it)?.installed == true }

    /** [consented] berisi paket berisiko yang disetujui satu per satu. */
    suspend fun remove(packages: List<String>, consented: Set<String>): AppActionReport {
        gate.refusal()?.let { throw FlutterError("mode", it) }
        return change(packages, HistorySource.APPS_REMOVED, FileOutcome.DELETED) { shell, name ->
            removalProblem(name, consented) ?: run {
                val reason = remover.app(device.user, name, shell)
                // Kode keluar dan balasan saja tidak dipercaya.
                if (settled(name, installed = false)) null else reason ?: "Masih terpasang setelah dihapus"
            }
        }
    }

    /** Boleh di kedua mode, karena tidak menghapus apa pun. */
    suspend fun restore(packages: List<String>): AppActionReport =
        change(packages, HistorySource.APPS_RESTORED, FileOutcome.RESTORED) { shell, name ->
            val app = device.facts(name)
            when {
                app == null -> "Sudah tidak ada di HP ini"
                app.installed -> "Sudah terpasang"
                !app.system -> "Bukan aplikasi bawaan. Pasang ulang dari sumbernya"
                else -> {
                    val reason = shell.restoreApp(device.user, name).ifEmpty { null }
                    if (settled(name, installed = true)) null else reason ?: "Belum terpasang setelah dipulihkan"
                }
            }
        }

    /** Dipanggil tepat sebelum tiap penghapusan; peran bawaan bisa berubah di antaranya. */
    private fun removalProblem(name: String, consented: Set<String>): String? {
        gate.refusal()?.let { return it }
        val app = device.facts(name)
        if (app == null || !app.installed) return "Sudah tidak terpasang"
        locked(app)?.let { return it }
        if (AppRules.needsOwnConsent(app, list()) && name !in consented) {
            return "Belum disetujui satu per satu"
        }
        return null
    }

    private suspend fun change(
        packages: List<String>,
        source: HistorySource,
        success: FileOutcome,
        act: (ShellOperations, String) -> String?,
    ): AppActionReport = turn.withLock {
        gate.session {
            withContext(Dispatchers.IO) {
                access.use { shell -> changeNow(packages.distinct(), source, success, shell, act) }
            }
        }
    }

    private fun changeNow(
        packages: List<String>,
        source: HistorySource,
        success: FileOutcome,
        shell: ShellOperations,
        act: (ShellOperations, String) -> String?,
    ): AppActionReport {
        val labels = packages.associateWith(device::label)
        val note = try {
            history.begin(
                source = source,
                mode = gate.mode,
                path = access.active,
                cacheIncluded = false,
                apps = labels.map { (name, label) -> HistoryApp(name, label, 0) },
                files = packages.map { HistoryFile(it, 0, FileOutcome.PENDING) },
            )
        } catch (_: IOException) {
            throw FlutterError("riwayat", "Riwayat tidak bisa ditulis, jadi tidak ada yang diubah")
        }
        try {
            val items = ArrayList<AppActionItem>()
            var stopped: String? = null
            for ((index, name) in packages.withIndex()) {
                onProgress(index, packages.size)
                val reason = try {
                    act(shell, name)
                } catch (e: IOException) {
                    stopped = e.message ?: "Jalurnya terputus"
                    break
                } catch (_: RemoteException) {
                    stopped = "Sambungan Shizuku terputus"
                    break
                } catch (_: RuntimeException) {
                    "Keadaan aplikasi ini tidak terbaca dari Android"
                }
                note.record(name, if (reason == null) success else FileOutcome.FAILED, reason)
                items += AppActionItem(name, labels.getValue(name), done = reason == null, reason = reason)
            }
            if (stopped != null) {
                // Perintah terakhir mungkin sempat berjalan, jadi keadaannya dibaca langsung.
                val name = packages[items.size]
                val wanted = success == FileOutcome.RESTORED
                val now = runCatching { device.facts(name)?.installed == true }.getOrNull()
                if (now == wanted) {
                    note.record(name, success)
                    items += AppActionItem(name, labels.getValue(name), done = true)
                }
                note.interrupt()
            } else {
                note.finish(emptyList())
            }
            return AppActionReport(items, stopped)
        } finally {
            note.close()
        }
    }

    /** Android kadang baru mengabarkan perubahan sesaat setelah perintahnya selesai. */
    private fun settled(name: String, installed: Boolean): Boolean {
        repeat(10) { attempt ->
            if ((device.facts(name)?.installed == true) == installed) return true
            if (attempt < 9) Thread.sleep(SETTLE_MS)
        }
        return false
    }

    private companion object {
        const val SETTLE_MS = 100L
    }
}
