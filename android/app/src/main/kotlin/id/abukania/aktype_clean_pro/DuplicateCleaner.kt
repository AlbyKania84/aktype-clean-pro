package id.abukania.aktype_clean_pro

import android.content.ContentUris
import android.net.Uri
import android.os.SystemClock
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** Mencari file duplikat dan menghapus salinan yang dipilih. Satu salinan tersisa, kecuali kelompok yang disetujui khusus. */
class DuplicateCleaner(
    private val analyzer: StorageAnalyzer,
    private val volumes: Volumes,
    private val trash: TrashBin,
    private val safety: Safety,
    private val onProgress: (AnalyzeProgress) -> Unit,
) {
    private class Plan(val id: Long, val choices: List<CopyChoice>, val media: Map<String, Uri>)

    private val mutex = Mutex()
    private var groups: List<CopyGroup> = emptyList()
    private var scanned: List<Volume> = emptyList()
    private var plan: Plan? = null
    private var lastPlan = 0L

    @Volatile private var cancelled = false

    fun cancel() {
        cancelled = true
    }

    /** Null bila dibatalkan. [fresh] salah berarti memakai hasil Analisis penyimpanan bila ada. */
    suspend fun find(fresh: Boolean): DuplicateResult? {
        cancelled = false
        return mutex.withLock {
            withContext(Dispatchers.IO) {
                val started = SystemClock.elapsedRealtime()
                val trees = analyzer.files(fresh) ?: return@withContext null
                fun gone() = trees.firstOrNull { !volumes.unchanged(it.first) }?.first
                val files = ArrayList<CopyFile>()
                for ((volume, tree) in trees) tree.root.eachFile {
                    if (it.bytes() > 0 && DuplicateRules.counts(it.relative, it.bytes())) {
                        files += CopyFile(volume, it.relative, it.bytes(), it.modifiedMs)
                    }
                }
                val found = DuplicateFinder({ cancelled || gone() != null }) { phase, done, total ->
                    onProgress(AnalyzeProgress(phase, done, total))
                }.find(files)
                if (cancelled) return@withContext null
                (gone() ?: trees.firstOrNull { !volumes.present(it.first) }?.first)?.let {
                    throw FlutterError("volume", "${it.label} dilepas saat dipindai, jadi hasilnya tidak dipakai")
                }
                if (found == null) return@withContext null
                scanned = trees.map { it.first }
                groups = found.groups
                plan = null
                result(files.size, found.unreadable, SystemClock.elapsedRealtime() - started)
            }
        }
    }

    /** Hasil terakhir tanpa salinan yang sudah dihapus atau yang volumenya dilepas. */
    suspend fun current(): DuplicateResult = mutex.withLock {
        withContext(Dispatchers.IO) {
            val here = scanned.filter(volumes::present)
            if (here.size < scanned.size) {
                scanned = here
                keepOnly { it.volume in here }
            }
            result(0, 0, 0)
        }
    }

    private fun keepOnly(stays: (CopyFile) -> Boolean) {
        groups = groups.map { CopyGroup(it.bytes, it.copies.filter(stays)) }
            .filter { it.copies.size > 1 }.sortedByDescending { it.savable }
    }

    private fun result(files: Int, unreadable: Int, durationMs: Long): DuplicateResult {
        val shown = groups.take(MAX_SHOWN)
        val media = trash.mediaUris(shown.flatMap { group -> group.copies.map { it.absolute } }).keys
        return DuplicateResult(
            groups = shown.map { group ->
                DuplicateGroup(
                    bytes = group.bytes,
                    copies = group.copies.map {
                        DuplicateCopy(
                            path = it.absolute,
                            modifiedMs = it.modifiedMs,
                            kind = StorageRules.kind(it.relative),
                            place = DuplicateRules.place(it.relative),
                            goesToTrash = it.absolute in media,
                        )
                    },
                )
            },
            totalGroups = groups.size.toLong(),
            savableBytes = groups.sumOf { it.savable },
            filesRead = files.toLong(),
            unreadable = unreadable.toLong(),
            durationMs = durationMs,
            volumes = scanned.map(volumes::info),
        )
    }

    suspend fun plan(paths: List<String>, emptied: List<String>): DuplicatePlan = mutex.withLock {
        withContext(Dispatchers.IO) {
            val choices = try {
                DuplicateRules.choose(groups, paths.toSet(), emptied.toSet())
            } catch (e: IllegalArgumentException) {
                throw FlutterError("salinan", e.message)
            }
            choices.firstNotNullOfOrNull { VolumeRules.readOnlyProblem(it.victim.volume) }
                ?.let { throw FlutterError("hanya_baca", it) }
            val media = trash.mediaUris(choices.map { it.victim.absolute })
            val made = Plan(++lastPlan, choices, media).also { plan = it }
            DuplicatePlan(
                id = made.id,
                items = choices.map {
                    DuplicatePlanItem(
                        path = it.victim.absolute,
                        keptPath = it.keepers.firstOrNull()?.absolute,
                        bytes = it.victim.bytes,
                        goesToTrash = it.victim.absolute in media,
                        place = DuplicateRules.place(it.victim.relative),
                        volume = it.victim.volume.name,
                        keptVolume = it.keepers.firstOrNull()?.volume?.name,
                    )
                },
            )
        }
    }

    suspend fun run(id: Long): DeleteReport = mutex.withLock {
        // Satu giliran untuk semua jalur, supaya jalur lain tidak menghapus salinan yang disimpan.
        safety.turn.withLock { safety.gate.session { withContext(Dispatchers.IO) { runNow(id) } } }
    }

    private suspend fun runNow(id: Long): DeleteReport {
        safety.gate.refusal()?.let { throw FlutterError("mode", it) }
        val approved = plan?.takeIf { it.id == id } ?: throw FlutterError("pilihan", "Pilihan berubah. Ulangi dari awal.")
        plan = null
        val note = try {
            safety.history.begin(
                source = HistorySource.DUPLICATES,
                mode = safety.gate.mode,
                path = null,
                cacheIncluded = false,
                apps = emptyList(),
                files = approved.choices.map {
                    HistoryFile(
                        it.victim.absolute, it.victim.bytes, FileOutcome.PENDING,
                        keptPath = it.keepers.firstOrNull()?.absolute,
                        volume = it.victim.volume.name,
                        keptVolume = it.keepers.firstOrNull()?.volume?.name,
                    )
                },
            )
        } catch (_: IOException) {
            throw FlutterError("riwayat", CleanerEngine.HISTORY_PROBLEM)
        }
        val gone = HashSet<CopyFile>()
        try {
            val touched = approved.choices.map { it.victim.volume }.distinct()
            val freeBefore = touched.associateWith(volumes::free)
            val totalBytes = approved.choices.sumOf { it.victim.bytes }
            var compared = 0L
            var shown = 0L
            val checker = CopyChecker { bytes ->
                compared += bytes
                if (compared - shown > REPORT_EVERY) {
                    shown = compared
                    onProgress(AnalyzeProgress(AnalyzePhase.VERIFY, compared.coerceAtMost(totalBytes), totalBytes))
                }
            }
            onProgress(AnalyzeProgress(AnalyzePhase.VERIFY, 0, totalBytes))
            val failed = mutableListOf<FailedItem>()
            val warnings = mutableListOf<String>()
            fun fail(choice: CopyChoice, reason: String) {
                // Gagal karena kartunya dilepas bukan kegagalan satu file.
                (choice.keepers + choice.victim).map { it.volume }.distinct().forEach(volumes::require)
                failed += FailedItem(choice.victim.absolute, reason)
                note.record(choice.victim.absolute, FileOutcome.FAILED, reason)
            }

            // Sampah lebih dulu: bila dialog Android ditolak, tidak ada yang dihapus.
            val (media, permanent) = approved.choices.partition { it.victim.absolute in approved.media }
            val proofs = media.associateWith(checker::prove)
            // Membandingkan bisa lama, jadi keadaannya dilihat lagi tepat sebelum dialog.
            val ready = proofs.filter { (choice, proof) ->
                val problem = proof.problem ?: checker.recheck(choice.victim, proof)
                if (problem != null) fail(choice, problem)
                problem == null
            }
            val accepted = ready.isEmpty() || trash.moveToTrash(ready.keys.map { uri(approved, it) })
            touched.forEach(volumes::require) // Kartu yang dilepas tampak seperti file yang sudah pindah.
            val (trashed, stayed) = ready.keys.partition { !it.victim.path.toFile().exists() }
            val expiries = trash.expiries(trashed.map { uri(approved, it) })
            for (choice in trashed) {
                val kept = ready.getValue(choice).kept
                note.record(
                    choice.victim.absolute, FileOutcome.TRASHED,
                    expiresMs = expiries[ContentUris.parseId(uri(approved, choice))], kept = kept,
                )
                gone += choice.victim
                kept?.let(checker::keptProblem)?.let {
                    warnings += "${choice.victim.relative} sudah di sampah, tetapi ${it.replaceFirstChar(Char::lowercase)}. " +
                        "Pulihkan dari sampah Android."
                }
            }
            if (accepted) {
                stayed.forEach { fail(it, "Tidak dipindahkan oleh Android") }
            } else {
                (stayed + permanent).forEach {
                    note.record(it.victim.absolute, FileOutcome.SKIPPED, "Dialog Android ditolak")
                }
            }

            var deleted = 0L
            var deletedBytes = 0L
            if (accepted) {
                for (choice in permanent) {
                    val proof = safety.remover.duplicate(checker, choice)
                    if (proof.problem == null) {
                        deleted++
                        deletedBytes += choice.victim.bytes
                        gone += choice.victim
                        note.record(choice.victim.absolute, FileOutcome.DELETED, kept = proof.kept)
                    } else {
                        fail(choice, proof.problem)
                    }
                }
                delay(700) // Ruang kosong baru terbarui sesaat setelah penghapusan.
            }
            val spaces = touched.map { SpaceChange(it.name, freeBefore.getValue(it), volumes.free(it)) }
            touched.forEach(volumes::require)
            note.finish(spaces)
            if (!accepted && trashed.isEmpty() && failed.isEmpty()) note.discard()
            return DeleteReport(
                deletedCount = deleted,
                deletedBytes = deletedBytes,
                trashedCount = trashed.size.toLong(),
                trashedBytes = trashed.sumOf { it.victim.bytes },
                failed = failed,
                spaces = spaces,
                cancelled = !accepted,
                warnings = warnings,
            )
        } catch (e: VolumeGone) {
            note.interrupt()
            throw FlutterError("volume", "${e.volume.label} dilepas saat menghapus. Hasilnya tercatat sebagai terputus di Riwayat.")
        } finally {
            keepOnly { it !in gone }
            note.close()
        }
    }

    private fun uri(plan: Plan, choice: CopyChoice) = plan.media.getValue(choice.victim.absolute)

    private companion object {
        const val MAX_SHOWN = 1000
        const val REPORT_EVERY = 4L * 1024 * 1024
    }
}
