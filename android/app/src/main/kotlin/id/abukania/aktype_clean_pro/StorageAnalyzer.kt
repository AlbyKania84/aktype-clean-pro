package id.abukania.aktype_clean_pro

import android.app.usage.StorageStatsManager
import android.content.ContentUris
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Process
import android.os.SystemClock
import java.io.File
import java.io.IOException
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext

class StorageAnalyzer(
    context: Context,
    private val volumes: Volumes,
    private val trash: TrashBin,
    private val safety: Safety,
    private val hasUsageAccess: () -> Boolean,
    private val hasAllFiles: () -> Boolean,
    private val onDeleted: (DeleteProgress) -> Unit,
    private val onProgress: (AnalyzeProgress) -> Unit,
) {
    private class Plan(
        val id: Long,
        val volume: Volume,
        val folders: List<String>,
        val files: List<StorageNode>,
        val media: Map<StorageNode, Uri>,
    )

    private class Loaded(val volume: Volume, val tree: StorageTree)

    private val packages = context.packageManager
    private val stats = context.getSystemService(StorageStatsManager::class.java)
    private val mutex = Mutex()
    @Volatile private var trees: Map<String, Loaded> = emptyMap()
    private var plan: Plan? = null
    private var lastPlan = 0L

    @Volatile private var cancelled = false

    @Volatile var apps: List<AppUsage> = emptyList()
        private set

    fun cancel() {
        cancelled = true
    }

    suspend fun analyze(root: String): StorageOverview? {
        cancelled = false
        return mutex.withLock {
            withContext(Dispatchers.IO) {
                val volume = volumes.of(root)
                try {
                    measure(volume)
                } catch (_: VolumeGone) {
                    throw goneWhileReading(volume)
                }
            }
        }
    }

    private fun goneWhileReading(volume: Volume) =
        FlutterError("volume", "${volume.label} dilepas saat dipindai, jadi hasilnya tidak dipakai")

    private suspend fun measure(volume: Volume): StorageOverview? {
        val started = SystemClock.elapsedRealtime()
        // Aplikasi tidak pernah terpasang di kartu yang bisa dilepas.
        val holdsApps = volume.kind == VolumeKind.INTERNAL
        val measuredApps = if (holdsApps && hasUsageAccess()) measureApps() else null
        if (cancelled) return null
        val files = if (hasAllFiles()) readFiles(volume) ?: return null else null
        if (cancelled) return null
        if (holdsApps) apps = measuredApps.orEmpty()
        remember(volume, files)

        val space = volumes.info(volume)
        volumes.require(volume)
        val appBytes = apps.sumOf { it.appBytes + it.dataBytes + it.cacheBytes }
        val categories = StorageCategory.entries.filter { holdsApps || it != StorageCategory.APPS }.map { category ->
            if (category == StorageCategory.APPS) {
                CategoryTotal(category, appBytes, apps.size.toLong())
            } else {
                CategoryTotal(category, files?.root?.bytes(category) ?: 0, (files?.root?.files(category) ?: 0).toLong())
            }
        }
        return StorageOverview(
            totalBytes = space.totalBytes,
            freeBytes = space.freeBytes,
            systemBytes = (space.totalBytes - space.freeBytes - categories.sumOf { it.bytes }).coerceAtLeast(0),
            categories = categories,
            appsMeasured = !holdsApps || measuredApps != null,
            filesMeasured = files != null,
            unreadableFolders = (files?.unreadable ?: 0).toLong(),
            durationMs = SystemClock.elapsedRealtime() - started,
            downloadsPath = files?.root?.children?.firstOrNull { it.isFolder && it.name.equals("Download", ignoreCase = true) }
                ?.let { volume.absolute(it.relative) },
        )
    }

    /** Isi semua volume yang terpasang untuk pencari duplikat. Null bila dibatalkan. */
    suspend fun files(fresh: Boolean): List<Pair<Volume, StorageTree>>? {
        if (!hasAllFiles()) throw FlutterError("izin", "Akses semua file belum aktif")
        cancelled = false
        return mutex.withLock {
            withContext(Dispatchers.IO) {
                var before = 0
                val found = ArrayList<Pair<Volume, StorageTree>>()
                for (volume in volumes.list()) {
                    val tree = loaded(volume).takeUnless { fresh } ?: try {
                        readFiles(volume, before) ?: return@withContext null
                    } catch (_: VolumeGone) {
                        throw goneWhileReading(volume)
                    }.also { remember(volume, it) }
                    before += tree.root.files()
                    found += volume to tree
                }
                found
            }
        }
    }

    /** Null bila dibatalkan. Isi yang terbaca sebagian karena kartunya dilepas tidak dipakai. */
    private fun readFiles(volume: Volume, before: Int = 0): StorageTree? {
        val tree = StorageTree.read(volume.path, { cancelled || !volumes.unchanged(volume) }) { count ->
            if (count % 250 == 0) onProgress(AnalyzeProgress(AnalyzePhase.FILES, (before + count).toLong(), 0))
        }
        if (cancelled) return null
        volumes.require(volume)
        return tree
    }

    private fun remember(volume: Volume, tree: StorageTree?) {
        val kept = trees.filterValues { it.volume.root != volume.root && volumes.unchanged(it.volume) }
        trees = if (tree == null) kept else kept + (volume.root to Loaded(volume, tree))
        plan = null
    }

    /** Hasil baca terakhir, kecuali volumenya sempat dilepas sejak itu. */
    private fun loaded(volume: Volume): StorageTree? =
        trees[volume.root]?.takeIf { it.volume.key == volume.key && it.volume.session == volume.session }?.tree

    private suspend fun measureApps(): List<AppUsage> = coroutineScope {
        val installed = packages.getInstalledApplications(0)
        val done = AtomicInteger()
        val slots = Semaphore(4)
        installed.map { app ->
            async {
                slots.withPermit {
                    val usage = if (cancelled) null else measureApp(app)
                    val count = done.incrementAndGet()
                    if (count % 10 == 0) {
                        onProgress(AnalyzeProgress(AnalyzePhase.APPS, count.toLong(), installed.size.toLong()))
                    }
                    usage
                }
            }
        }.awaitAll().filterNotNull().sortedByDescending { it.appBytes + it.dataBytes + it.cacheBytes }
    }

    private fun measureApp(app: ApplicationInfo): AppUsage {
        val label = AppReading.label(packages, app)
        val usage = AppReading.size(stats, app)
            ?: return AppUsage(app.packageName, label, appBytes = 0, dataBytes = 0, cacheBytes = 0, unread = true)
        return AppUsage(
            packageName = app.packageName,
            label = label,
            appBytes = usage.appBytes,
            // Android memasukkan cache ke dalam data; dipisah supaya tidak terhitung dua kali.
            dataBytes = (usage.dataBytes - usage.cacheBytes).coerceAtLeast(0),
            cacheBytes = usage.cacheBytes,
            unread = false,
        )
    }

    suspend fun list(path: String, filter: StorageCategory?): List<StorageItem> = withContext(Dispatchers.Default) {
        val volume = volumes.of(path)
        val folder = loaded(volume)?.find(volume.relative(path)) ?: error("Folder ini sudah tidak ada. Ulangi analisis.")
        folder.children.orEmpty()
            .filter { filter == null || it.files(filter) > 0 }
            .map { item(volume, it, filter) }
            .sortedByDescending { it.bytes }
    }

    suspend fun largest(root: String, limit: Int): List<StorageItem> = withContext(Dispatchers.Default) {
        val volume = volumes.of(root)
        loaded(volume)?.largest(limit).orEmpty().map { item(volume, it, null) }
    }

    private fun item(volume: Volume, node: StorageNode, filter: StorageCategory?) = StorageItem(
        path = volume.absolute(node.relative),
        name = node.name,
        isFolder = node.isFolder,
        bytes = node.bytes(filter),
        fileCount = node.files(filter).toLong(),
        modifiedMs = node.modifiedMs,
        selectable = !volume.readOnly &&
            (!node.isFolder || (node.files(filter) > 0 && StorageRules.mayDeleteFolder(node.relative))),
        readable = node.readable,
    )

    /** Menyusun isi persis yang akan dihapus. Yang disetujui dan yang dihapus selalu sama. */
    suspend fun plan(paths: List<String>, filter: StorageCategory?): DeletePlan = mutex.withLock {
        withContext(Dispatchers.IO) {
            val volume = paths.map(volumes::of).distinct().singleOrNull() ?: error("Pilih file dari satu penyimpanan saja")
            VolumeRules.readOnlyProblem(volume)?.let { throw FlutterError("hanya_baca", it) }
            val source = loaded(volume) ?: error("Analisis belum selesai")
            val relatives = paths.map(volume::relative)
            val found = source.resolve(relatives, filter)
            val uris = trash.mediaUris(found.map { volume.absolute(it.relative) })
            val files = DeleteTally.order(found.toList(), { it.bytes() }) { volume.absolute(it.relative) in uris }
            val media = files.mapNotNull { node -> uris[volume.absolute(node.relative)]?.let { node to it } }.toMap()
            val folders = if (filter == null) relatives.filter { source.find(it)?.isFolder == true } else emptyList()
            val made = Plan(++lastPlan, volume, folders, files, media).also { plan = it }
            val permanent = files - media.keys
            DeletePlan(
                id = made.id,
                trashCount = media.size.toLong(),
                trashBytes = media.keys.sumOf { it.bytes() },
                permanentCount = permanent.size.toLong(),
                permanentBytes = permanent.sumOf { it.bytes() },
                locations = files.map { it.parent?.relative.orEmpty() }.distinct().sorted(),
                largest = DeleteTally.shown(files) { it.bytes() }
                    .map { PlannedFile(volume.absolute(it.relative), it.bytes(), StorageRules.kind(it.relative)) },
                volume = volume.name,
            )
        }
    }

    suspend fun delete(id: Long): DeleteReport = mutex.withLock {
        safety.turn.withLock { safety.gate.session { withContext(Dispatchers.IO) { deleteNow(id) } } }
    }

    private suspend fun deleteNow(id: Long): DeleteReport {
        safety.gate.refusal()?.let { throw FlutterError("mode", it) }
        val approved = plan?.takeIf { it.id == id }
            ?: throw FlutterError("pilihan", "Pilihan berubah. Ulangi dari awal.")
        plan = null
        val volume = approved.volume
        fun absolute(node: StorageNode) = volume.absolute(node.relative)
        VolumeRules.readOnlyProblem(volumes.of(volume.root))?.let { throw FlutterError("hanya_baca", it) }
        if (!volumes.present(volume)) throw FlutterError("volume", "${volume.label} dilepas. Tidak ada yang dihapus.")
        val note = try {
            safety.history.begin(
                source = HistorySource.ANALYZER,
                mode = safety.gate.mode,
                path = null,
                cacheIncluded = false,
                apps = emptyList(),
                files = approved.files.map { HistoryFile(absolute(it), it.bytes(), FileOutcome.PENDING, volume = volume.name) },
            )
        } catch (_: IOException) {
            throw FlutterError("riwayat", CleanerEngine.HISTORY_PROBLEM)
        }
        try {
            val freeBefore = volumes.free(volume)
            val failed = mutableListOf<FailedItem>()
            val shown = DeleteTally.shown(approved.files) { it.bytes() }.mapTo(HashSet(), ::absolute)
            val tally = DeleteTally(id, shown, SystemClock::elapsedRealtime, onDeleted)
            fun fail(path: String, reason: String) {
                volumes.require(volume) // Gagal karena kartunya dilepas bukan kegagalan satu file.
                failed += FailedItem(path, reason)
                note.record(path, FileOutcome.FAILED, reason)
                tally.failed(path, reason)
            }
            fun check(node: StorageNode): Boolean {
                val reason = StorageRules.problem(volume.path, node.relative, node.bytes(), node.modifiedMs)
                if (reason != null) fail(absolute(node), reason)
                return reason == null
            }

            // Sampah lebih dulu: bila dialog Android ditolak, tidak ada yang dihapus.
            val media = approved.media.filterKeys(::check)
            val accepted = media.isEmpty() || trash.moveToTrash(media.values.toList())
            volumes.require(volume) // Tanpa ini, kartu yang dilepas tampak seperti file yang sudah pindah.
            val (trashed, kept) = media.keys.partition { !File(absolute(it)).exists() }
            val expiries = trash.expiries(trashed.map(media::getValue))
            trashed.forEach {
                note.record(absolute(it), FileOutcome.TRASHED, expiresMs = expiries[ContentUris.parseId(media.getValue(it))])
                tally.gone(absolute(it), it.bytes())
            }
            if (accepted) {
                kept.forEach { fail(absolute(it), "Tidak dipindahkan oleh Android") }
            } else {
                val untouched = kept + (approved.files - approved.media.keys)
                untouched.forEach { note.record(absolute(it), FileOutcome.SKIPPED, "Dialog Android ditolak") }
            }

            val deleted = mutableListOf<StorageNode>()
            if (accepted) {
                val permanent = approved.files - approved.media.keys
                for (node in permanent) {
                    if (!check(node)) continue
                    val file = File(absolute(node))
                    val reason = safety.remover.file(file)
                    if (reason == null) {
                        deleted += node
                        note.record(file.path, FileOutcome.DELETED)
                        tally.gone(file.path, node.bytes())
                    } else {
                        fail(file.path, reason)
                    }
                }
                tally.flush()
                approved.folders.forEach { removeEmptyFolders(volume, it) }
                delay(700) // Ruang kosong baru terbarui sesaat setelah penghapusan.
            }
            val spaces = listOf(SpaceChange(volume.name, freeBefore, volumes.free(volume)))
            volumes.require(volume)
            note.finish(spaces)
            if (!accepted && trashed.isEmpty() && failed.isEmpty()) note.discard()
            return DeleteReport(
                deletedCount = deleted.size.toLong(),
                deletedBytes = deleted.sumOf { it.bytes() },
                trashedCount = trashed.size.toLong(),
                trashedBytes = trashed.sumOf { it.bytes() },
                failed = failed,
                spaces = spaces,
                cancelled = !accepted,
                warnings = emptyList(),
            )
        } catch (_: VolumeGone) {
            note.interrupt()
            throw FlutterError("volume", "${volume.label} dilepas saat menghapus. Hasilnya tercatat sebagai terputus di Riwayat.")
        } finally {
            note.close()
        }
    }

    /** Hanya folder yang sudah kosong yang hilang; delete() menolak folder berisi. */
    private fun removeEmptyFolders(volume: Volume, relative: String) {
        if (!StorageRules.mayDeleteFolder(relative)) return
        fun visit(node: StorageNode) {
            node.children.orEmpty().filter { it.isFolder }.forEach(::visit)
            val folder = File(volume.absolute(node.relative))
            if (folder.canonicalPath == folder.path) safety.remover.emptyFolder(folder)
        }
        loaded(volume)?.find(relative)?.let(::visit)
    }
}
