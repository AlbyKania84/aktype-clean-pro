package id.abukania.aktype_clean_pro

import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.nio.file.Files
import java.nio.file.StandardCopyOption

/**
 * Catatan semua penghapusan, satu berkas per kejadian. Bentuk datanya ditulis sendiri, bukan
 * lewat Pigeon, supaya catatan lama tetap terbaca setelah aplikasi diperbarui.
 */
class HistoryStore(
    private val folder: File,
    private val maxEntries: Int = 100,
    private val maxFiles: Int = 5_000,
    private val now: () -> Long = System::currentTimeMillis,
) {
    private val active = HashSet<Long>()
    private val reserve = File(folder, "cadangan.bin")

    /**
     * Menulis niat ke disk sebelum ada yang dihapus. Melempar [IOException] bila gagal, dan
     * saat itu tidak boleh ada yang dihapus.
     */
    @Synchronized
    fun begin(
        source: HistorySource,
        mode: CleanMode,
        path: ShellPath?,
        cacheIncluded: Boolean,
        apps: List<HistoryApp>,
        files: List<HistoryFile>,
    ): HistoryNote {
        if (!folder.isDirectory && !folder.mkdirs()) throw IOException("Folder Riwayat tidak bisa dibuat")
        var id = now()
        while (file(id).exists() || id in active) id++
        val note = HistoryNote(this, id, source, mode, path, cacheIncluded, apps, files)
        try {
            write(note)
        } catch (_: IOException) {
            // Penyimpanan penuh justru saat pembersihan paling dibutuhkan.
            reserve.delete()
            write(note)
        }
        active += id
        ids().drop(maxEntries).filter { it !in active }.forEach { file(it).delete() }
        return note
    }

    @Synchronized
    fun list(): HistoryList {
        prepareReserve()
        val entries = ids().map { id -> runCatching { read(id, details = false).summary }.getOrNull() }
        return HistoryList(
            entries = entries.filterNotNull(),
            unreadable = entries.count { it == null }.toLong(),
            maxEntries = maxEntries.toLong(),
            maxFiles = maxFiles.toLong(),
        )
    }

    @Synchronized
    fun entry(id: Long): HistoryEntry? = runCatching { read(id, details = true) }.getOrNull()

    /** Hanya catatannya. Yang sedang berjalan dibiarkan. */
    @Synchronized
    fun clear(): Boolean {
        val removable = ids().filter { it !in active }
        removable.forEach { file(it).delete() }
        return removable.none { file(it).exists() }
    }

    @Synchronized
    internal fun save(note: HistoryNote) = write(note)

    @Synchronized
    internal fun close(note: HistoryNote) {
        active -= note.id
        prepareReserve()
    }

    private fun prepareReserve() {
        if (!reserve.exists() && (folder.isDirectory || folder.mkdirs())) {
            runCatching { reserve.writeBytes(ByteArray(RESERVE_BYTES)) }
        }
    }

    @Synchronized
    internal fun discard(note: HistoryNote) {
        file(note.id).delete()
        active -= note.id
    }

    private fun file(id: Long) = File(folder, "$id$SUFFIX")

    private fun ids(): List<Long> = folder.list().orEmpty()
        .filter { it.endsWith(SUFFIX) }
        .mapNotNull { it.removeSuffix(SUFFIX).toLongOrNull() }
        .sortedDescending()

    /** Berkas baru selesai ditulis sebelum mengganti yang lama, jadi tidak pernah setengah jadi. */
    private fun write(note: HistoryNote) {
        val bytes = ByteArrayOutputStream()
        DataOutputStream(bytes).use { encode(it, note) }
        val draft = File(folder, "${note.id}.baru")
        try {
            FileOutputStream(draft).use {
                bytes.writeTo(it)
                it.fd.sync()
            }
            Files.move(
                draft.toPath(), file(note.id).toPath(),
                StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING,
            )
        } catch (e: IOException) {
            draft.delete()
            throw e
        }
    }

    private fun encode(out: DataOutputStream, note: HistoryNote) = with(out) {
        val s = note.summary()
        writeInt(VERSION)
        writeUTF(s.source.name)
        writeUTF(s.mode.name)
        writeLong(s.startedMs)
        writeBoolean(s.cacheIncluded)
        writeBoolean(s.cacheMeasured)
        for (value in listOf(
            s.cacheFreedBytes, s.cacheApps, s.deletedCount, s.deletedBytes,
            s.trashedCount, s.trashedBytes, s.failedCount, s.pendingCount,
        )) writeLong(value)
        writeText(s.path?.name)
        writeNumber(s.finishedMs)
        writeInt(s.spaces.size)
        for (space in s.spaces) {
            writeText(space.volume)
            writeLong(space.before)
            writeLong(space.after)
        }
        writeText(s.cacheError)

        writeInt(note.apps.size)
        for (app in note.apps) {
            writeUTF(app.packageName)
            writeUTF(app.label)
            writeLong(app.beforeBytes)
            writeNumber(app.afterBytes)
        }
        val files = note.files
        val kept = if (files.size <= maxFiles) files else files.sortedByDescending { it.bytes }.take(maxFiles)
        writeInt(kept.size)
        for (file in kept) {
            writeUTF(file.path)
            writeLong(file.bytes)
            writeUTF(file.outcome.name)
            writeText(file.reason)
            writeNumber(file.expiresMs)
            writeBoolean(file.keptPath != null)
            file.keptPath?.let(::writeUTF)
            writeText(file.volume)
            writeText(file.keptVolume)
        }
        writeInt(files.size - kept.size)
    }

    private fun read(id: Long, details: Boolean): HistoryEntry =
        DataInputStream(file(id).inputStream().buffered()).use { input ->
            with(input) {
                val version = readInt()
                if (version !in 1..VERSION) throw IOException("Versi catatan tidak dikenal")
                val source = HistorySource.valueOf(readUTF())
                val mode = CleanMode.valueOf(readUTF())
                val started = readLong()
                val included = readBoolean()
                val measured = readBoolean()
                val n = LongArray(8) { readLong() }
                val path = readText()?.let(ShellPath::valueOf)
                val finished = readNumber()
                val summary = HistorySummary(
                    id = id, source = source, mode = mode, startedMs = started,
                    interrupted = finished == null && id !in active,
                    cacheIncluded = included, cacheMeasured = measured,
                    cacheFreedBytes = n[0], cacheApps = n[1], deletedCount = n[2], deletedBytes = n[3],
                    trashedCount = n[4], trashedBytes = n[5], failedCount = n[6], pendingCount = n[7],
                    path = path, finishedMs = finished,
                    spaces = if (version >= 3) {
                        List(readInt()) { SpaceChange(readText(), readLong(), readLong()) }
                    } else {
                        val before = readNumber()
                        val after = readNumber()
                        if (before != null && after != null) listOf(SpaceChange(null, before, after)) else emptyList()
                    },
                    cacheError = readText(),
                )
                if (!details) return HistoryEntry(summary, emptyList(), emptyList(), 0)
                val apps = List(readInt()) { HistoryApp(readUTF(), readUTF(), readLong(), readNumber()) }
                val files = List(readInt()) {
                    HistoryFile(
                        readUTF(), readLong(), FileOutcome.valueOf(readUTF()), readText(), readNumber(),
                        keptPath = if (version >= 2) readText() else null,
                        volume = if (version >= 3) readText() else null,
                        keptVolume = if (version >= 3) readText() else null,
                    )
                }
                HistoryEntry(summary, apps, files, readInt().toLong())
            }
        }

    private fun DataOutputStream.writeText(text: String?) {
        writeBoolean(text != null)
        if (text != null) writeUTF(text.take(MAX_TEXT))
    }

    private fun DataInputStream.readText(): String? = if (readBoolean()) readUTF() else null

    private fun DataOutputStream.writeNumber(value: Long?) {
        writeBoolean(value != null)
        if (value != null) writeLong(value)
    }

    private fun DataInputStream.readNumber(): Long? = if (readBoolean()) readLong() else null

    private companion object {
        const val VERSION = 3 // 2 menambah lokasi salinan yang disimpan, 3 menambah volume.
        const val SUFFIX = ".catatan"
        const val MAX_TEXT = 500
        const val RESERVE_BYTES = 512 * 1024
    }
}

/** Satu penghapusan yang sedang berjalan. */
class HistoryNote internal constructor(
    private val store: HistoryStore,
    val id: Long,
    private val source: HistorySource,
    private val mode: CleanMode,
    private val path: ShellPath?,
    private val cacheIncluded: Boolean,
    internal var apps: List<HistoryApp>,
    files: List<HistoryFile>,
) {
    private val byPath = files.associateByTo(LinkedHashMap()) { it.path }
    private val cacheKnown = cacheIncluded && apps.isNotEmpty()
    private var savedAt = System.nanoTime()
    private var finishedMs: Long? = null
    private var spaces: List<SpaceChange> = emptyList()
    private var cacheError: String? = null

    internal val files: List<HistoryFile> get() = byPath.values.toList()

    fun record(
        path: String,
        outcome: FileOutcome,
        reason: String? = null,
        expiresMs: Long? = null,
        kept: CopyFile? = null,
    ) {
        val file = byPath[path] ?: HistoryFile(path, 0, outcome)
        byPath[path] = file.copy(
            outcome = outcome, reason = reason, expiresMs = expiresMs,
            keptPath = kept?.absolute ?: file.keptPath,
            keptVolume = if (kept != null) kept.volume.name else file.keptVolume,
        )
        // Disimpan berkala, supaya proses yang terputus tetap punya sebagian hasil.
        if (System.nanoTime() - savedAt > SAVE_EVERY_NS) {
            runCatching { store.save(this) }
            savedAt = System.nanoTime()
        }
    }

    /** [after] berisi ukuran cache terukur per paket; null bila tidak terukur. */
    fun finish(spaces: List<SpaceChange>, after: Map<String, Long>? = null, cacheError: String? = null) {
        if (after != null) apps = apps.map { it.copy(afterBytes = after[it.packageName]) }
        this.spaces = spaces
        this.cacheError = cacheError
        finishedMs = System.currentTimeMillis()
        // Gagal menulis di sini membiarkan catatan niatnya, yang tampil sebagai Terputus.
        runCatching { store.save(this) }
    }

    /** Menyimpan yang sudah diketahui tanpa menandainya selesai, jadi tampil sebagai Terputus. */
    fun interrupt() {
        runCatching { store.save(this) }
    }

    /** Wajib dipanggil di akhir, berhasil atau tidak. */
    fun close() = store.close(this)

    /** Hanya bila pengguna membatalkan sebelum ada yang dihapus. */
    fun discard() = store.discard(this)

    internal fun summary(): HistorySummary {
        val shrunk = apps.filter { it.afterBytes != null && it.afterBytes < it.beforeBytes }
        val groups = byPath.values.groupBy { it.outcome }
        fun count(outcome: FileOutcome) = groups[outcome].orEmpty().size.toLong()
        fun bytes(outcome: FileOutcome) = groups[outcome].orEmpty().sumOf { it.bytes }
        return HistorySummary(
            id = id, source = source, mode = mode, startedMs = id, interrupted = false,
            cacheIncluded = cacheIncluded,
            cacheMeasured = cacheKnown && apps.any { it.afterBytes != null },
            cacheFreedBytes = shrunk.sumOf { it.beforeBytes - it.afterBytes!! },
            cacheApps = shrunk.size.toLong(),
            // Aplikasi yang dipulihkan ikut dihitung di sini; sumber catatannya membedakan keduanya.
            deletedCount = count(FileOutcome.DELETED) + count(FileOutcome.RESTORED), deletedBytes = bytes(FileOutcome.DELETED),
            trashedCount = count(FileOutcome.TRASHED), trashedBytes = bytes(FileOutcome.TRASHED),
            failedCount = count(FileOutcome.FAILED), pendingCount = count(FileOutcome.PENDING),
            path = path, finishedMs = finishedMs,
            spaces = spaces, cacheError = cacheError,
        )
    }

    private companion object {
        const val SAVE_EVERY_NS = 1_500_000_000L
    }
}
