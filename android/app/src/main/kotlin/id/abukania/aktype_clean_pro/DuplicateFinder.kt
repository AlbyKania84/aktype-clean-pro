package id.abukania.aktype_clean_pro

import java.io.IOException
import java.io.RandomAccessFile
import java.nio.file.Files
import java.nio.file.LinkOption.NOFOLLOW_LINKS
import java.nio.file.Path
import java.nio.file.attribute.BasicFileAttributes
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope

/**
 * Mencari file berisi sama persis: ukuran, lalu hash sebagian, lalu SHA-256 seluruh isi.
 * Isi file dibaca per blok, jadi file besar tidak memenuhi memori.
 */
class DuplicateFinder(
    private val root: Path,
    private val isCancelled: () -> Boolean,
    private val onProgress: (AnalyzePhase, Long, Long) -> Unit,
) {
    class Found(val groups: List<CopyGroup>, val unreadable: Int)

    private val unreadable = AtomicInteger()

    /** Null bila dibatalkan. */
    suspend fun find(files: List<CopyFile>): Found? {
        val sameSize = files.groupBy { it.bytes }.values.filter { it.size > 1 }.flatten()

        val done = AtomicLong()
        val samples = digest(sameSize) { file ->
            sample(file).also {
                val count = done.incrementAndGet()
                if (count % 20 == 0L) onProgress(AnalyzePhase.SAMPLE, count, sameSize.size.toLong())
            }
        } ?: return null

        val total = samples.sumOf { group -> group.sumOf { it.bytes } }
        val read = AtomicLong()
        val shown = AtomicLong()
        onProgress(AnalyzePhase.COMPARE, 0, total)
        val groups = digest(samples.flatten()) { file ->
            full(file) { bytes ->
                val now = read.addAndGet(bytes.toLong())
                val before = shown.get()
                if (now - before > REPORT_EVERY && shown.compareAndSet(before, now)) {
                    onProgress(AnalyzePhase.COMPARE, now, total)
                }
            }
        } ?: return null
        return Found(
            groups.map(::withoutAliases).filter { it.size > 1 }
                .map { copies -> CopyGroup(copies.first().bytes, copies.sortedWith(compareBy({ it.modifiedMs }, { it.relative }))) }
                .sortedByDescending { it.savable },
            unreadable.get(),
        )
    }

    /** Kelompok berukuran dan berhash sama yang isinya lebih dari satu. */
    private suspend fun digest(files: List<CopyFile>, work: (CopyFile) -> String?): List<List<CopyFile>>? {
        val hashes = arrayOfNulls<String>(files.size)
        val next = AtomicInteger()
        coroutineScope {
            List(WORKERS) {
                async(Dispatchers.IO) {
                    while (!isCancelled()) {
                        val index = next.getAndIncrement()
                        if (index >= files.size) break
                        hashes[index] = try {
                            work(files[index])
                        } catch (_: IOException) {
                            null
                        }
                        if (hashes[index] == null && !isCancelled()) unreadable.incrementAndGet()
                    }
                }
            }.awaitAll()
        }
        if (isCancelled()) return null
        return files.indices.filter { hashes[it] != null }
            .groupBy({ files[it].bytes to hashes[it]!! }, { files[it] })
            .values.filter { it.size > 1 }
    }

    /** Awal, tengah, dan akhir file: cukup untuk menyisihkan kebanyakan file yang berbeda. */
    private fun sample(file: CopyFile): String? = open(file) { input ->
        val hash = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(SAMPLE)
        for (start in listOf(0, file.bytes / 2, file.bytes - SAMPLE).map { it.coerceAtLeast(0) }.distinct()) {
            input.seek(start)
            var filled = 0
            while (filled < SAMPLE) {
                val count = input.read(buffer, filled, SAMPLE - filled)
                if (count < 0) break
                filled += count
            }
            hash.update(buffer, 0, filled)
        }
        hash.digest().hex()
    }

    private fun full(file: CopyFile, onBytes: (Int) -> Unit): String? = open(file) { input ->
        val hash = MessageDigest.getInstance("SHA-256")
        val buffer = ByteArray(BLOCK)
        var size = 0L
        while (true) {
            if (isCancelled()) return@open null
            val count = input.read(buffer)
            if (count < 0) break
            hash.update(buffer, 0, count)
            size += count
            onBytes(count)
        }
        if (size == file.bytes) hash.digest().hex() else null
    }

    /** Dilewati bila sudah berubah sejak dibaca, atau bila ternyata tautan. */
    private fun open(file: CopyFile, read: (RandomAccessFile) -> String?): String? {
        if (StorageRules.problem(root, file.relative, file.bytes, file.modifiedMs) != null) return null
        return RandomAccessFile(root.resolve(file.relative).toFile(), "r").use(read)
    }

    /** Dua lokasi yang menunjuk ke file yang sama hanya dihitung sekali. */
    private fun withoutAliases(copies: List<CopyFile>): List<CopyFile> {
        val seen = HashMap<Any, CopyFile>()
        return copies.filter { file ->
            val path = root.resolve(file.relative)
            try {
                val key = Files.readAttributes(path, BasicFileAttributes::class.java, NOFOLLOW_LINKS).fileKey()
                    ?: path.toRealPath()
                val earlier = seen.putIfAbsent(key, file)
                earlier == null || !Files.isSameFile(path, root.resolve(earlier.relative))
            } catch (_: IOException) {
                false
            }
        }
    }

    private fun ByteArray.hex() = joinToString("") { "%02x".format(it) }

    private companion object {
        const val WORKERS = 4
        const val SAMPLE = 16 * 1024
        const val BLOCK = 256 * 1024
        const val REPORT_EVERY = 4L * 1024 * 1024
    }
}
