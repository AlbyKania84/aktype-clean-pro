package id.abukania.aktype_clean_pro

import android.app.usage.StorageStatsManager
import android.content.ContentUris
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Environment
import android.os.Process
import android.os.StatFs
import android.os.SystemClock
import android.os.storage.StorageManager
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
    private val trash: TrashBin,
    private val safety: Safety,
    private val hasUsageAccess: () -> Boolean,
    private val hasAllFiles: () -> Boolean,
    private val onProgress: (AnalyzeProgress) -> Unit,
) {
    private class Plan(val id: Long, val folders: List<String>, val files: Set<StorageNode>, val media: Map<StorageNode, Uri>)

    private val packages = context.packageManager
    private val stats = context.getSystemService(StorageStatsManager::class.java)
    private val root = File(SafeFileRules.STORAGE_ROOT)
    private val mutex = Mutex()
    private var tree: StorageTree? = null
    private var plan: Plan? = null
    private var lastPlan = 0L

    @Volatile private var cancelled = false

    @Volatile var apps: List<AppUsage> = emptyList()
        private set

    fun cancel() {
        cancelled = true
    }

    suspend fun analyze(): StorageOverview? {
        cancelled = false
        return mutex.withLock { withContext(Dispatchers.IO) { measure() } }
    }

    private suspend fun measure(): StorageOverview? {
        val started = SystemClock.elapsedRealtime()
        val measuredApps = if (hasUsageAccess()) measureApps() else null
        if (cancelled) return null
        val files = if (hasAllFiles()) readFiles() ?: return null else null
        if (cancelled) return null
        apps = measuredApps.orEmpty()
        tree = files
        plan = null

        val total = stats.getTotalBytes(StorageManager.UUID_DEFAULT)
        val free = freeSpace()
        val appBytes = apps.sumOf { it.appBytes + it.dataBytes + it.cacheBytes }
        val categories = StorageCategory.entries.map { category ->
            if (category == StorageCategory.APPS) {
                CategoryTotal(category, appBytes, apps.size.toLong())
            } else {
                CategoryTotal(category, files?.root?.bytes(category) ?: 0, (files?.root?.files(category) ?: 0).toLong())
            }
        }
        return StorageOverview(
            totalBytes = total,
            freeBytes = free,
            systemBytes = (total - free - categories.sumOf { it.bytes }).coerceAtLeast(0),
            categories = categories,
            appsMeasured = measuredApps != null,
            filesMeasured = files != null,
            unreadableFolders = (files?.unreadable ?: 0).toLong(),
            durationMs = SystemClock.elapsedRealtime() - started,
        )
    }

    /** Isi penyimpanan untuk pencari duplikat. Null bila dibatalkan. */
    suspend fun files(fresh: Boolean): StorageTree? {
        if (!hasAllFiles()) throw FlutterError("izin", "Akses semua file belum aktif")
        cancelled = false
        return mutex.withLock {
            tree.takeUnless { fresh } ?: withContext(Dispatchers.IO) { readFiles() }?.also {
                tree = it
                plan = null
            }
        }
    }

    private fun readFiles(): StorageTree? = StorageTree.read(root.toPath(), { cancelled }) { count ->
        if (count % 250 == 0) onProgress(AnalyzeProgress(AnalyzePhase.FILES, count.toLong(), 0))
    }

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

    private fun measureApp(app: ApplicationInfo): AppUsage? = try {
        val usage = stats.queryStatsForPackage(app.storageUuid, app.packageName, Process.myUserHandle())
        AppUsage(
            packageName = app.packageName,
            label = app.loadLabel(packages).toString(),
            appBytes = usage.appBytes,
            // Android memasukkan cache ke dalam data; dipisah supaya tidak terhitung dua kali.
            dataBytes = (usage.dataBytes - usage.cacheBytes).coerceAtLeast(0),
            cacheBytes = usage.cacheBytes,
        )
    } catch (_: PackageManager.NameNotFoundException) {
        null
    } catch (_: IOException) {
        null
    }

    suspend fun list(path: String, filter: StorageCategory?): List<StorageItem> = withContext(Dispatchers.Default) {
        val folder = tree?.find(relative(path)) ?: error("Folder ini sudah tidak ada. Ulangi analisis.")
        folder.children.orEmpty()
            .filter { filter == null || it.files(filter) > 0 }
            .map { item(it, filter) }
            .sortedByDescending { it.bytes }
    }

    suspend fun largest(limit: Int): List<StorageItem> = withContext(Dispatchers.Default) {
        tree?.largest(limit).orEmpty().map { item(it, null) }
    }

    private fun item(node: StorageNode, filter: StorageCategory?) = StorageItem(
        path = "${root.path}/${node.relative}",
        name = node.name,
        isFolder = node.isFolder,
        bytes = node.bytes(filter),
        fileCount = node.files(filter).toLong(),
        modifiedMs = node.modifiedMs,
        selectable = !node.isFolder || (node.files(filter) > 0 && StorageRules.mayDeleteFolder(node.relative)),
        readable = node.readable,
    )

    /** Menyusun isi persis yang akan dihapus. Yang disetujui dan yang dihapus selalu sama. */
    suspend fun plan(paths: List<String>, filter: StorageCategory?): DeletePlan = mutex.withLock {
        withContext(Dispatchers.IO) {
            val source = tree ?: error("Analisis belum selesai")
            val relatives = paths.map(::relative)
            val files = source.resolve(relatives, filter)
            val uris = trash.mediaUris(files.map(::absolute))
            val media = files.mapNotNull { node -> uris[absolute(node)]?.let { node to it } }.toMap()
            val folders = if (filter == null) relatives.filter { source.find(it)?.isFolder == true } else emptyList()
            val made = Plan(++lastPlan, folders, files, media).also { plan = it }
            val permanent = files - media.keys
            DeletePlan(
                id = made.id,
                trashCount = media.size.toLong(),
                trashBytes = media.keys.sumOf { it.bytes() },
                permanentCount = permanent.size.toLong(),
                permanentBytes = permanent.sumOf { it.bytes() },
                locations = files.map { it.parent?.relative.orEmpty() }.distinct().sorted(),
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
        val note = try {
            safety.history.begin(
                source = HistorySource.ANALYZER,
                mode = safety.gate.mode,
                path = null,
                cacheIncluded = false,
                apps = emptyList(),
                files = approved.files.map { HistoryFile(absolute(it), it.bytes(), FileOutcome.PENDING) },
            )
        } catch (_: IOException) {
            throw FlutterError("riwayat", CleanerEngine.HISTORY_PROBLEM)
        }
        try {
            val freeBefore = freeSpace()
            val failed = mutableListOf<FailedItem>()
            fun fail(path: String, reason: String) {
                failed += FailedItem(path, reason)
                note.record(path, FileOutcome.FAILED, reason)
            }
            fun check(node: StorageNode): Boolean {
                val reason = StorageRules.problem(root.toPath(), node.relative, node.bytes(), node.modifiedMs)
                if (reason != null) fail(absolute(node), reason)
                return reason == null
            }

            // Sampah lebih dulu: bila dialog Android ditolak, tidak ada yang dihapus.
            val media = approved.media.filterKeys(::check)
            val accepted = media.isEmpty() || trash.moveToTrash(media.values.toList())
            val (trashed, kept) = media.keys.partition { !File(absolute(it)).exists() }
            val expiries = trash.expiries(trashed.map(media::getValue))
            trashed.forEach {
                note.record(absolute(it), FileOutcome.TRASHED, expiresMs = expiries[ContentUris.parseId(media.getValue(it))])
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
                permanent.forEachIndexed { index, node ->
                    if (index % 20 == 0) {
                        onProgress(AnalyzeProgress(AnalyzePhase.DELETE, index.toLong(), permanent.size.toLong()))
                    }
                    if (!check(node)) return@forEachIndexed
                    val file = File(absolute(node))
                    val reason = safety.remover.file(file)
                    if (reason == null) {
                        deleted += node
                        note.record(file.path, FileOutcome.DELETED)
                    } else {
                        fail(file.path, reason)
                    }
                }
                approved.folders.forEach(::removeEmptyFolders)
                delay(700) // Ruang kosong baru terbarui sesaat setelah penghapusan.
            }
            val freeAfter = freeSpace()
            note.finish(freeBefore, freeAfter)
            if (!accepted && trashed.isEmpty() && failed.isEmpty()) note.discard()
            return DeleteReport(
                deletedCount = deleted.size.toLong(),
                deletedBytes = deleted.sumOf { it.bytes() },
                trashedCount = trashed.size.toLong(),
                trashedBytes = trashed.sumOf { it.bytes() },
                failed = failed,
                freeBefore = freeBefore,
                freeAfter = freeAfter,
                cancelled = !accepted,
                warnings = emptyList(),
            )
        } finally {
            note.close()
        }
    }

    /** Hanya folder yang sudah kosong yang hilang; delete() menolak folder berisi. */
    private fun removeEmptyFolders(relative: String) {
        if (!StorageRules.mayDeleteFolder(relative)) return
        fun visit(node: StorageNode) {
            node.children.orEmpty().filter { it.isFolder }.forEach(::visit)
            val folder = File(absolute(node))
            if (folder.canonicalPath == folder.path) safety.remover.emptyFolder(folder)
        }
        tree?.find(relative)?.let(::visit)
    }

    private fun absolute(node: StorageNode) = "${root.path}/${node.relative}"

    private fun relative(path: String): String {
        require(path == root.path || path.startsWith("${root.path}/")) { "Di luar penyimpanan bersama" }
        return path.removePrefix(root.path).removePrefix("/")
    }

    private fun freeSpace() = StatFs(Environment.getDataDirectory().path).availableBytes
}
