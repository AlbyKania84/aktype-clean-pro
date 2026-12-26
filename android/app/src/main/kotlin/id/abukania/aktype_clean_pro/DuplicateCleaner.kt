package id.abukania.aktype_clean_pro

import android.content.ContentUris
import android.net.Uri
import android.os.Environment
import android.os.StatFs
import android.os.SystemClock
import java.io.File
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** Mencari file duplikat dan menghapus salinan yang dipilih, dengan satu salinan selalu tersisa. */
class DuplicateCleaner(
    private val analyzer: StorageAnalyzer,
    private val trash: TrashBin,
    private val safety: Safety,
    private val onProgress: (AnalyzeProgress) -> Unit,
) {
    private class Plan(val id: Long, val choices: List<CopyChoice>, val media: Map<String, Uri>)

    private val root = File(SafeFileRules.STORAGE_ROOT)
    private val mutex = Mutex()
    private var groups: List<CopyGroup> = emptyList()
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
                val tree = analyzer.files(fresh) ?: return@withContext null
                val files = ArrayList<CopyFile>()
                tree.root.eachFile {
                    if (it.bytes() > 0 && DuplicateRules.counts(it.relative, it.bytes())) {
                        files += CopyFile(it.relative, it.bytes(), it.modifiedMs)
                    }
                }
                val found = DuplicateFinder(root.toPath(), { cancelled }) { phase, done, total ->
                    onProgress(AnalyzeProgress(phase, done, total))
                }.find(files) ?: return@withContext null
                groups = found.groups
                plan = null
                result(files.size, found.unreadable, SystemClock.elapsedRealtime() - started)
            }
        }
    }

    /** Hasil terakhir tanpa salinan yang sudah dihapus. */
    suspend fun current(): DuplicateResult = mutex.withLock { withContext(Dispatchers.IO) { result(0, 0, 0) } }

    private fun result(files: Int, unreadable: Int, durationMs: Long): DuplicateResult {
        val shown = groups.take(MAX_SHOWN)
        val media = trash.mediaUris(shown.flatMap { group -> group.copies.map(::absolute) }).keys
        return DuplicateResult(
            groups = shown.map { group ->
                DuplicateGroup(
                    bytes = group.bytes,
                    copies = group.copies.map {
                        DuplicateCopy(
                            path = absolute(it),
                            modifiedMs = it.modifiedMs,
                            kind = StorageRules.kind(it.relative),
                            place = DuplicateRules.place(it.relative),
                            goesToTrash = absolute(it) in media,
                        )
                    },
                )
            },
            totalGroups = groups.size.toLong(),
            savableBytes = groups.sumOf { it.savable },
            filesRead = files.toLong(),
            unreadable = unreadable.toLong(),
            durationMs = durationMs,
        )
    }

    suspend fun plan(paths: List<String>): DuplicatePlan = mutex.withLock {
        withContext(Dispatchers.IO) {
            val choices = try {
                DuplicateRules.choose(groups, paths.map { it.removePrefix("${root.path}/") }.toSet())
            } catch (e: IllegalArgumentException) {
                throw FlutterError("salinan", e.message)
            }
            val media = trash.mediaUris(choices.map { absolute(it.victim) })
            val made = Plan(++lastPlan, choices, media).also { plan = it }
            DuplicatePlan(
                id = made.id,
                items = choices.map {
                    DuplicatePlanItem(
                        path = absolute(it.victim),
                        keptPath = absolute(it.keepers.first()),
                        bytes = it.victim.bytes,
                        goesToTrash = absolute(it.victim) in media,
                        place = DuplicateRules.place(it.victim.relative),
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
                        absolute(it.victim), it.victim.bytes, FileOutcome.PENDING,
                        keptPath = absolute(it.keepers.first()),
                    )
                },
            )
        } catch (_: IOException) {
            throw FlutterError("riwayat", CleanerEngine.HISTORY_PROBLEM)
        }
        try {
            val freeBefore = freeSpace()
            val totalBytes = approved.choices.sumOf { it.victim.bytes }
            var compared = 0L
            var shown = 0L
            val checker = CopyChecker(root.toPath()) { bytes ->
                compared += bytes
                if (compared - shown > REPORT_EVERY) {
                    shown = compared
                    onProgress(AnalyzeProgress(AnalyzePhase.VERIFY, compared.coerceAtMost(totalBytes), totalBytes))
                }
            }
            onProgress(AnalyzeProgress(AnalyzePhase.VERIFY, 0, totalBytes))
            val failed = mutableListOf<FailedItem>()
            val warnings = mutableListOf<String>()
            val gone = HashSet<String>()
            fun fail(choice: CopyChoice, reason: String) {
                failed += FailedItem(absolute(choice.victim), reason)
                note.record(absolute(choice.victim), FileOutcome.FAILED, reason)
            }

            // Sampah lebih dulu: bila dialog Android ditolak, tidak ada yang dihapus.
            val (media, permanent) = approved.choices.partition { absolute(it.victim) in approved.media }
            val proofs = media.associateWith(checker::prove)
            // Membandingkan bisa lama, jadi keadaannya dilihat lagi tepat sebelum dialog.
            val ready = proofs.filter { (choice, proof) ->
                val problem = proof.problem ?: checker.recheck(choice.victim, proof)
                if (problem != null) fail(choice, problem)
                problem == null
            }
            val accepted = ready.isEmpty() || trash.moveToTrash(ready.keys.map { uri(approved, it) })
            val (trashed, stayed) = ready.keys.partition { !File(absolute(it.victim)).exists() }
            val expiries = trash.expiries(trashed.map { uri(approved, it) })
            for (choice in trashed) {
                val kept = ready.getValue(choice).kept!!
                note.record(
                    absolute(choice.victim), FileOutcome.TRASHED,
                    expiresMs = expiries[ContentUris.parseId(uri(approved, choice))], keptPath = absolute(kept),
                )
                gone += choice.victim.relative
                checker.keptProblem(kept)?.let {
                    warnings += "${choice.victim.relative} sudah di sampah, tetapi ${it.replaceFirstChar(Char::lowercase)}. " +
                        "Pulihkan dari sampah Android."
                }
            }
            if (accepted) {
                stayed.forEach { fail(it, "Tidak dipindahkan oleh Android") }
            } else {
                (stayed + permanent).forEach {
                    note.record(absolute(it.victim), FileOutcome.SKIPPED, "Dialog Android ditolak")
                }
            }

            var deleted = 0L
            var deletedBytes = 0L
            if (accepted) {
                for (choice in permanent) {
                    val proof = safety.remover.duplicate(checker, root.toPath(), choice)
                    if (proof.problem == null) {
                        deleted++
                        deletedBytes += choice.victim.bytes
                        gone += choice.victim.relative
                        note.record(absolute(choice.victim), FileOutcome.DELETED, keptPath = absolute(proof.kept!!))
                    } else {
                        fail(choice, proof.problem)
                    }
                }
                delay(700) // Ruang kosong baru terbarui sesaat setelah penghapusan.
            }
            groups = groups.map { group -> CopyGroup(group.bytes, group.copies.filter { it.relative !in gone }) }
                .filter { it.copies.size > 1 }.sortedByDescending { it.savable }
            val freeAfter = freeSpace()
            note.finish(freeBefore, freeAfter)
            if (!accepted && trashed.isEmpty() && failed.isEmpty()) note.discard()
            return DeleteReport(
                deletedCount = deleted,
                deletedBytes = deletedBytes,
                trashedCount = trashed.size.toLong(),
                trashedBytes = trashed.sumOf { it.victim.bytes },
                failed = failed,
                freeBefore = freeBefore,
                freeAfter = freeAfter,
                cancelled = !accepted,
                warnings = warnings,
            )
        } finally {
            note.close()
        }
    }

    private fun uri(plan: Plan, choice: CopyChoice) = plan.media.getValue(absolute(choice.victim))

    private fun absolute(file: CopyFile) = "${root.path}/${file.relative}"

    private fun freeSpace() = StatFs(Environment.getDataDirectory().path).availableBytes

    private companion object {
        const val MAX_SHOWN = 1000
        const val REPORT_EVERY = 4L * 1024 * 1024
    }
}
