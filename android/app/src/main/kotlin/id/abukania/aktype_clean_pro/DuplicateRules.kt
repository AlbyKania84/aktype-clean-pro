package id.abukania.aktype_clean_pro

import java.io.IOException
import java.io.InputStream
import java.nio.file.Files
import java.nio.file.LinkOption.NOFOLLOW_LINKS
import java.nio.file.Path
import java.nio.file.attribute.BasicFileAttributes

/** Satu file nyata, dengan lokasi relatif terhadap akar volumenya sendiri. */
data class CopyFile(val volume: Volume, val relative: String, val bytes: Long, val modifiedMs: Long) {
    val absolute: String get() = volume.absolute(relative)
    val path: Path get() = volume.path.resolve(relative)
}

/** File yang isinya terbukti sama persis lewat SHA-256 penuh. */
class CopyGroup(val bytes: Long, val copies: List<CopyFile>) {
    val savable: Long get() = bytes * (copies.size - 1)
}

/**
 * Satu salinan yang akan dihapus, dan salinan sekelompok yang tidak dipilih.
 * [leavesNone] hanya benar bila pengguna menyetujui kelompok ini dihapus tanpa sisa.
 */
class CopyChoice(val victim: CopyFile, val keepers: List<CopyFile>, val leavesNone: Boolean = false)

object DuplicateRules {
    /**
     * File kosong dilewati. Isi tempat sampah juga: salinan di sana akan hilang sendiri,
     * jadi tidak boleh dianggap sebagai salinan yang disimpan.
     */
    fun counts(relative: String, bytes: Long): Boolean {
        if (bytes <= 0 || StorageRules.countedAsApps.any { relative.startsWith("$it/") }) return false
        return relative.lowercase().split('/').none {
            it.startsWith(".pending-") || (it.startsWith(".") && ("trash" in it || "recycle" in it))
        }
    }

    fun place(relative: String): CopyPlace = when {
        "whatsapp" in relative.substringBeforeLast('/', "").lowercase() -> CopyPlace.WHATSAPP
        relative.startsWith("Android/", ignoreCase = true) -> CopyPlace.APP_FOLDER
        else -> CopyPlace.NORMAL
    }

    /**
     * Menolak seluruh permintaan bila ada kelompok yang tidak menyisakan satu salinan pun,
     * kecuali kelompok yang salah satu lokasinya ada di [emptied].
     */
    fun choose(groups: List<CopyGroup>, chosen: Set<String>, emptied: Set<String> = emptySet()): List<CopyChoice> {
        val choices = groups.flatMap { group ->
            val (victims, keepers) = group.copies.partition { it.absolute in chosen }
            val leavesNone = victims.isNotEmpty() && keepers.isEmpty()
            require(!leavesNone || victims.any { it.absolute in emptied }) {
                "Menghapus semua salinan perlu persetujuan untuk tiap kelompok"
            }
            victims.map { CopyChoice(it, keepers, leavesNone) }
        }
        require(choices.size == chosen.size) { "Pilihan berubah. Pindai lagi." }
        return choices
    }
}

/** Hasil pemeriksaan: salinan yang terbukti tetap ada, atau alasan menolak. Keduanya null bila disetujui tanpa sisa. */
class CopyProof(val kept: CopyFile?, val problem: String?)

/** Membandingkan byte demi byte dengan salinan yang disimpan. Tidak menghapus apa pun. */
class CopyChecker(private val onBytes: (Int) -> Unit = {}) {
    /** Cukup satu salinan simpanan yang lolos. */
    fun prove(choice: CopyChoice): CopyProof {
        val victim = choice.victim
        victimProblem(victim)?.let { return CopyProof(null, it) }
        if (choice.leavesNone) return CopyProof(null, null)
        var reason = "Tidak ada salinan yang disimpan"
        for (keeper in choice.keepers) {
            val problem = compare(victim, keeper)
            if (problem == null) {
                val now = modified(keeper) ?: continue
                val proof = CopyProof(keeper.copy(modifiedMs = now), null)
                val changed = recheck(victim, proof) ?: return proof
                reason = changed
            } else {
                reason = problem
            }
        }
        return CopyProof(null, reason)
    }

    /** Pemeriksaan singkat setelah [prove], tanpa membaca isinya lagi. */
    fun recheck(victim: CopyFile, proof: CopyProof): String? = victimProblem(victim) ?: proof.kept?.let(::keptProblem)

    fun keptProblem(kept: CopyFile): String? =
        problem(kept)?.let { "$KEPT: $it" }

    private fun victimProblem(victim: CopyFile) = VolumeRules.readOnlyProblem(victim.volume) ?: problem(victim)

    private fun problem(file: CopyFile) =
        StorageRules.problem(file.volume.path, file.relative, file.bytes, file.modifiedMs)

    private fun modified(file: CopyFile): Long? = try {
        Files.readAttributes(file.path, BasicFileAttributes::class.java, NOFOLLOW_LINKS)
            .lastModifiedTime().toMillis()
    } catch (_: IOException) {
        null
    }

    private fun compare(victim: CopyFile, keeper: CopyFile): String? {
        val now = modified(keeper) ?: return "$KEPT: File sudah tidak ada"
        keptProblem(keeper.copy(modifiedMs = now))?.let { return it }
        val a = victim.path
        val b = keeper.path
        return try {
            Files.newInputStream(a).use { left ->
                Files.newInputStream(b).use { right ->
                    when {
                        // Dua nama untuk file yang sama: menghapus satu bisa menghilangkan isinya.
                        Files.isSameFile(a, b) -> "Keduanya menunjuk ke file yang sama"
                        !sameBytes(left, right) -> "$KEPT: Isinya sudah tidak sama"
                        else -> null
                    }
                }
            }
        } catch (_: IOException) {
            "$KEPT: Tidak bisa dibaca"
        } catch (_: SecurityException) {
            "$KEPT: Tidak bisa dibaca"
        }
    }

    private fun sameBytes(left: InputStream, right: InputStream): Boolean {
        val a = ByteArray(BLOCK)
        val b = ByteArray(BLOCK)
        while (true) {
            val read = left.readNBytes(a, 0, BLOCK)
            if (read != right.readNBytes(b, 0, BLOCK)) return false
            if (!java.util.Arrays.equals(a, 0, read, b, 0, read)) return false
            if (read == 0) return true
            onBytes(read)
        }
    }

    private companion object {
        const val BLOCK = 256 * 1024
        const val KEPT = "Salinan yang disimpan"
    }
}
