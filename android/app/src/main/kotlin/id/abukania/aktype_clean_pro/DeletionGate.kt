package id.abukania.aktype_clean_pro

import java.io.File
import java.io.IOException
import java.nio.file.DirectoryNotEmptyException
import java.nio.file.Files
import java.nio.file.LinkOption.NOFOLLOW_LINKS
import java.nio.file.Path

/**
 * Penentu tunggal apakah file boleh dihapus. Dalam mode Hanya cache semua penghapusan file
 * ditolak di sini, apa pun yang diminta layar. Tanpa ketergantungan Android supaya bisa diuji.
 */
class DeletionGate(private val read: () -> String?, private val write: (String) -> Boolean) {
    private var running = 0

    /** Mode yang tidak terbaca, rusak, atau belum pernah dipilih dianggap Hanya cache. */
    val mode: CleanMode
        get() = if (runCatching(read).getOrNull() == FULL) CleanMode.FULL else CleanMode.CACHE_ONLY

    /** Null bila file boleh dihapus. Dibaca ulang tepat sebelum setiap penghapusan. */
    fun refusal(): String? =
        if (mode == CleanMode.FULL) null else "Mode Hanya cache aktif, jadi tidak ada yang dihapus"

    /** Selama [block] berjalan mode tidak bisa diganti. */
    suspend fun <T> session(block: suspend () -> T): T {
        synchronized(this) { running++ }
        try {
            return block()
        } finally {
            synchronized(this) { running-- }
        }
    }

    /** Menjalankan [action] hanya bila tidak ada penghapusan yang berjalan. */
    fun whenIdle(action: () -> String?): String? = synchronized(this) {
        if (running > 0) "Tunggu sampai pembersihan selesai" else action()
    }

    /** Null bila berhasil, selain itu alasannya. */
    fun change(mode: CleanMode, understood: Boolean): String? = whenIdle {
        if (mode == CleanMode.FULL && !understood) return@whenIdle "Mode Lengkap perlu persetujuan Anda"
        val saved = runCatching { write(if (mode == CleanMode.FULL) FULL else CACHE_ONLY) }.getOrDefault(false)
        if (saved && this.mode == mode) null else "Mode tidak bisa disimpan"
    }

    private companion object {
        const val FULL = "lengkap"
        const val CACHE_ONLY = "hanya_cache"
    }
}

/** Satu-satunya tempat di proses aplikasi yang menghapus file pengguna. */
class FileRemover(private val gate: DeletionGate) {
    /** Null bila terhapus, selain itu alasannya. */
    fun file(file: File): String? = gate.refusal()
        ?: if (file.delete() && !file.exists()) null else "Ditolak oleh sistem"

    /**
     * Satu salinan file kembar. Isinya dibandingkan lagi dengan salinan yang disimpan tepat
     * sebelum dihapus, bergiliran, jadi dua permintaan tidak bisa menghabiskan semua salinan.
     * Hanya kelompok yang disetujui tanpa sisa yang tidak dibandingkan.
     */
    @Synchronized
    fun duplicate(checker: CopyChecker, choice: CopyChoice): CopyProof {
        gate.refusal()?.let { return CopyProof(null, it) }
        val proof = checker.prove(choice)
        if (proof.problem != null) return proof
        return CopyProof(proof.kept, file(choice.victim.path.toFile()))
    }

    /** Hanya folder kosong yang hilang; delete() menolak folder berisi. */
    fun emptyFolder(folder: File) {
        if (gate.refusal() == null && folder.isDirectory) folder.delete()
    }

    /**
     * Susunan folder kosong, dari yang terdalam. Satu per satu dan tidak pernah beserta isinya:
     * sistem menolak menghapus folder yang berisi, jadi file yang baru muncul tetap ada.
     */
    fun emptyTree(folders: List<Path>): String? {
        for (folder in folders) {
            gate.refusal()?.let { return it }
            if (!Files.isDirectory(folder, NOFOLLOW_LINKS)) return "Folder sudah berubah"
            try {
                Files.delete(folder)
            } catch (_: DirectoryNotEmptyException) {
                return "Folder sudah berisi sesuatu"
            } catch (_: IOException) {
                return "Ditolak oleh sistem"
            }
        }
        return null
    }

    /** Folder aplikasi yang sudah dicopot, dihapus proses shell. */
    fun orphan(path: String, shell: ShellOperations): String? =
        gate.refusal() ?: shell.deleteOrphan(path).ifEmpty { null }

    /** Aplikasi untuk satu pengguna, dihapus proses shell. */
    fun app(user: Int, packageName: String, shell: ShellOperations): String? =
        gate.refusal() ?: shell.removeApp(user, packageName).ifEmpty { null }

    /** Benar bila semua kelompok disetujui. [ask] membuka dialog sampah Android. */
    suspend fun <T> trash(items: List<T>, ask: suspend (List<T>) -> Boolean): Boolean =
        items.chunked(1000).all { part -> gate.refusal() == null && ask(part) }
}
