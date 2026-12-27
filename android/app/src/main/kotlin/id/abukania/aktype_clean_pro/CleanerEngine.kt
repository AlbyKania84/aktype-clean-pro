package id.abukania.aktype_clean_pro

import android.app.AppOpsManager
import android.app.usage.StorageStatsManager
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Environment
import android.os.Process
import android.os.StatFs
import android.os.SystemClock
import android.os.storage.StorageManager
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.util.concurrent.atomic.AtomicInteger
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext

class CleanerEngine(
    private val context: Context,
    private val access: ShellAccess,
    private val safety: Safety,
    private val onProgress: (WorkProgress) -> Unit,
) {
    private val packages = context.packageManager
    private val stats = context.getSystemService(StorageStatsManager::class.java)
    private val mutex = Mutex()
    private val stuckCache = StuckCache(context)
    private val resultStore = ResultStore(context)

    /** Hasil pindai terakhir. Hanya file di sini yang boleh diminta untuk dihapus. */
    private var known: Map<String, JunkFile> = emptyMap()

    @Volatile private var lastProgress = WorkProgress(WorkPhase.MEASURE, 0, 0)
    @Volatile private var freedSoFar: Long? = null

    /** Null bila jalur pembersih tersambung, selain itu alasannya. */
    private var shellProblem: String? = null

    val hasUsageAccess: Boolean
        get() = context.getSystemService(AppOpsManager::class.java).unsafeCheckOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS,
            Process.myUid(),
            context.packageName,
        ) == AppOpsManager.MODE_ALLOWED

    val hasAllFiles: Boolean
        get() = Environment.isExternalStorageManager()

    /** [mayEnable] hanya benar bila pengguna sendiri yang memulai pemindaian. */
    suspend fun scan(mayEnable: Boolean): ScanResult = mutex.withLock {
        withContext(Dispatchers.IO) {
            shellProblem = access.prepare(mayEnable)
            val measured = measureCaches(WorkPhase.SCAN_APPS)
            val foldersMeasured = measured != null && shellProblem == null
            val apps = measured?.map(stuckCache::withoutStuck)
            val files = if (hasAllFiles) scanFiles().map(::describe) + scanEmptyFolders() else null
            val orphans = scanOrphans()
            val all = files.orEmpty() + orphans.orEmpty()
            known = all.associateBy { it.path }
            ScanResult(
                apps = apps.orEmpty().filter { it.cacheBytes > 0 }.sortedByDescending { it.cacheBytes },
                files = all.sortedByDescending { it.bytes },
                storage = storage(),
                unreadApps = if (apps == null) 0 else unreadApps.toLong(),
                stuckCacheBytes = apps.orEmpty().sumOf { it.stuckBytes },
                cacheMeasured = apps != null,
                filesMeasured = files != null,
                orphansMeasured = orphans != null,
                foldersMeasured = foldersMeasured,
            )
        }
    }

    suspend fun clean(request: CleanRequest): CleanResult = mutex.withLock {
        safety.turn.withLock { safety.gate.session { withContext(Dispatchers.IO) { cleanNow(request) } } }
    }

    private suspend fun cleanNow(request: CleanRequest): CleanResult {
        freedSoFar = null
        shellProblem = access.prepare(mayEnable = true)
        val path = access.active
        val cacheBefore = measureCaches(WorkPhase.MEASURE)
        val note = beginNote(request, path, cacheBefore)
        try {
            // Ruang kosong diukur serapat mungkin di sekitar penghapusan, supaya tulisan
            // aplikasi lain selama pengukuran cache tidak mengurangi angkanya.
            val before = storage()

            var commandMs: Long? = null
            val (trimmed, failed) = coroutineScope {
                val watcher = launch { watchFreeSpace(before.freeBytes) }
                val started = SystemClock.elapsedRealtime()
                val outcome = if (request.clearCache) trimCaches() else null to null
                if (request.clearCache) commandMs = SystemClock.elapsedRealtime() - started
                val undeleted = deleteSelected(request.paths, note)
                // Ruang kosong baru terbarui sesaat setelah sistem berkas selesai menulis.
                delay(700)
                watcher.cancel()
                outcome to undeleted
            }
            val (cacheError, commandOutput) = trimmed
            val after = storage()
            freedSoFar = after.freeBytes - before.freeBytes
            val cacheAfter = measureCaches(WorkPhase.MEASURE)
            if (request.clearCache && cacheError == null && cacheAfter != null) {
                stuckCache.remember(cacheAfter)
            }
            note.finish(
                spaces = listOf(SpaceChange(null, before.freeBytes, after.freeBytes)),
                // Tanpa perintah hapus, perubahan ukuran bukan hasil aplikasi ini.
                after = cacheAfter.takeIf { shellProblem == null }?.associate { it.packageName to it.cacheBytes },
                cacheError = cacheError,
            )
            return CleanResult(
                finishedAtMs = System.currentTimeMillis(),
                before = before,
                after = after,
                cacheBefore = cacheBefore?.sumOf { it.cacheBytes },
                cacheAfter = cacheAfter?.sumOf { it.cacheBytes },
                deletedCount = (request.paths.size - failed.size).toLong(),
                failed = failed,
                apps = if (request.clearCache && cacheBefore != null && cacheAfter != null) {
                    CacheFolders.compareApps(cacheBefore, cacheAfter)
                } else {
                    emptyList()
                },
                kinds = if (request.paths.isEmpty()) emptyList() else compareFiles(failed),
                cacheError = cacheError,
                commandOutput = commandOutput,
                path = path,
                commandMs = commandMs,
            ).also(resultStore::save)
        } finally {
            note.close()
            freedSoFar = null
        }
    }

    /** Niat dicatat ke disk lebih dulu. Tanpa catatan itu tidak ada yang dihapus. */
    private fun beginNote(request: CleanRequest, path: ShellPath?, cache: List<AppCache>?): HistoryNote = try {
        safety.history.begin(
            source = HistorySource.CLEAN,
            mode = safety.gate.mode,
            path = path,
            cacheIncluded = request.clearCache,
            apps = if (request.clearCache) {
                cache.orEmpty().filter { it.cacheBytes > 0 }
                    .map { HistoryApp(it.packageName, it.label, it.cacheBytes) }
            } else {
                emptyList()
            },
            files = request.paths.map { HistoryFile(it, known[it]?.bytes ?: 0, FileOutcome.PENDING) },
        )
    } catch (_: IOException) {
        throw FlutterError("riwayat", HISTORY_PROBLEM)
    }

    /** Mengirim kenaikan ruang kosong yang benar-benar terukur selama penghapusan. */
    private suspend fun watchFreeSpace(freeBefore: Long) {
        while (true) {
            freedSoFar = freeSpace() - freeBefore
            onProgress(lastProgress.copy(freedBytes = freedSoFar))
            delay(200)
        }
    }

    suspend fun lastResult(): CleanResult? = withContext(Dispatchers.IO) { resultStore.load() }

    private suspend fun compareFiles(failed: List<FailedItem>): List<KindChange> {
        val files = if (hasAllFiles) scanFiles() + scanEmptyFolders() else return emptyList()
        val hasOrphans = known.values.any(::needsShell)
        val orphans = if (hasOrphans) scanOrphans() else emptyList()
        // Tanpa pemindaian ulang yang berhasil, folder sisa tidak boleh terlihat terhapus.
        val before = known.values.filter { orphans != null || !needsShell(it) }
        return CacheFolders.compareFiles(before, files + orphans.orEmpty(), failed.map { it.path }.toSet())
    }

    // StorageStatsManager.getFreeBytes ikut menghitung cache sebagai ruang kosong,
    // jadi nilainya tidak akan berubah. StatFs memberi ruang kosong yang sebenarnya.
    private fun storage() = StorageInfo(
        totalBytes = stats.getTotalBytes(StorageManager.UUID_DEFAULT),
        freeBytes = freeSpace(),
    )

    private fun freeSpace() = StatFs(Environment.getDataDirectory().path).availableBytes

    /** Aplikasi yang ukurannya tidak terbaca pada pengukuran terakhir. */
    @Volatile private var unreadApps = 0

    /** Mengukur beberapa aplikasi sekaligus karena tiap permintaan menunggu sistem. */
    private suspend fun measureCaches(phase: WorkPhase): List<AppCache>? {
        if (!hasUsageAccess) return null
        val installed = packages.getInstalledApplications(0)
        val done = AtomicInteger()
        val slots = Semaphore(4)
        val sizes = coroutineScope {
            installed.map { app ->
                async {
                    slots.withPermit {
                        val measured = measureCache(app)
                        val count = done.incrementAndGet()
                        if (count % 10 == 0) report(phase, count, installed.size)
                        measured
                    }
                }
            }.awaitAll().filterNotNull()
        }
        if (phase == WorkPhase.SCAN_APPS) report(WorkPhase.READ_FOLDERS, 0, 0)
        unreadApps = installed.size - sizes.size
        val folders = readCacheFolders(sizes.filter { it.cacheBytes > 0 }.map { it.packageName })
        return sizes.map { it.copy(folders = folders[it.packageName].orEmpty()) }
    }

    private suspend fun readCacheFolders(names: List<String>): Map<String, List<FolderSize>> {
        if (shellProblem != null) return emptyMap()
        return try {
            // Dibagi beberapa panggilan karena satu jawaban Binder dibatasi sekitar 1 MB.
            val lines = access.use { cleaner ->
                names.chunked(20).flatMap(cleaner::listCacheFolders)
            }
            CacheFolders.parse(lines)
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            emptyMap()
        }
    }

    private fun measureCache(app: ApplicationInfo): AppCache? {
        val usage = AppReading.size(stats, app) ?: return null
        val external = if (Build.VERSION.SDK_INT >= 31) usage.externalCacheBytes else 0
        return AppCache(
            packageName = app.packageName,
            label = AppReading.label(packages, app),
            cacheBytes = usage.cacheBytes,
            stuckBytes = 0,
            internalBytes = (usage.cacheBytes - external).coerceAtLeast(0),
            folders = emptyList(),
        )
    }

    private fun scanFiles(): List<JunkFile> {
        report(WorkPhase.SCAN_FILES, 0, 0)
        val now = System.currentTimeMillis()
        val found = mutableListOf<JunkFile>()
        File(SafeFileRules.STORAGE_ROOT).walkTopDown()
            .maxDepth(12)
            .onEnter {
                it.path == SafeFileRules.STORAGE_ROOT ||
                    (SafeFileRules.mayEnterDirectory(it.path) && !Files.isSymbolicLink(it.toPath()))
            }
            .filter { it.isFile }
            .forEach { file ->
                val kind = SafeFileRules.classify(file.path, file.lastModified(), now)
                if (kind != null) {
                    found += JunkFile(file.path, file.name, file.length(), kind, file.lastModified())
                }
            }
        return found
    }

    private fun needsShell(item: JunkFile) = item.kind == JunkKind.ORPHAN || item.kind == JunkKind.ORPHAN_MEDIA

    /** Hanya memori internal. Ukurannya nol karena menghapusnya merapikan, bukan menambah ruang. */
    private fun scanEmptyFolders(): List<JunkFile> =
        EmptyFolders.find(File(SafeFileRules.STORAGE_ROOT).toPath(), System.currentTimeMillis()).map {
            JunkFile(
                path = it.path.toString(),
                name = it.path.fileName.toString(),
                bytes = 0,
                kind = JunkKind.EMPTY_FOLDER,
                modifiedMs = it.modifiedMs,
                innerCount = it.folders.toLong(),
            )
        }

    /** Nama, versi, dan status pemasangan dari isi APK. File yang rusak tetap tampil. */
    private fun describe(item: JunkFile): JunkFile {
        if (item.kind != JunkKind.APK) return item
        val info = runCatching { packages.getPackageArchiveInfo(item.path, 0) }.getOrNull()
        val installed = info?.let {
            runCatching { packages.getPackageInfo(it.packageName, 0).longVersionCode }.getOrNull()
        }
        val title = info?.let {
            val label = it.applicationInfo?.let { app ->
                app.sourceDir = item.path
                app.publicSourceDir = item.path
                AppReading.label(packages, app)
            } ?: it.packageName
            listOfNotNull(label, it.versionName).joinToString(" ")
        }
        return item.copy(title = title, note = SafeFileRules.installerNote(info?.longVersionCode, installed))
    }

    private suspend fun scanOrphans(): List<JunkFile>? {
        if (shellProblem != null) return null
        val installed = packages
            .getInstalledApplications(PackageManager.MATCH_UNINSTALLED_PACKAGES)
            .map { it.packageName }
        return try {
            access.use { it.listOrphans(installed) }.mapNotNull(SafeFileRules::orphan)
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            null
        }
    }

    /** Mengembalikan pesan kesalahan, bila ada, dan keluaran asli perintahnya. */
    private suspend fun trimCaches(): Pair<String?, String?> {
        report(WorkPhase.TRIM_CACHE, 0, 0)
        shellProblem?.let { return it to null }
        return try {
            val output = access.use { it.trimCaches() }
            // Pesan "gagal" biasa terjadi walau cache terhapus; penolakan izin tidak.
            output.takeIf { "SecurityException" in it || "Waktu habis" in it } to output
        } catch (e: Exception) {
            if (e is CancellationException) throw e
            (e.message ?: "Sambungan terputus") to null
        }
    }

    private suspend fun deleteSelected(paths: List<String>, note: HistoryNote): List<FailedItem> {
        val failed = mutableListOf<FailedItem>()
        paths.forEachIndexed { index, path ->
            report(WorkPhase.DELETE_FILES, index, paths.size)
            val item = known[path]
            val reason = when {
                item == null -> "Tidak ada di hasil pindai terakhir"
                item.kind == JunkKind.ORPHAN -> deleteOrphan(path)
                item.kind == JunkKind.ORPHAN_MEDIA ->
                    SafeFileRules.changed(item, scanOrphans()?.find { it.path == path }) ?: deleteOrphan(path)
                item.kind == JunkKind.EMPTY_FOLDER -> deleteEmpty(path)
                else -> deleteFile(item)
            }
            if (reason != null) failed += FailedItem(path, reason)
            note.record(path, if (reason == null) FileOutcome.DELETED else FileOutcome.FAILED, reason)
        }
        return failed
    }

    private suspend fun deleteOrphan(path: String): String? = try {
        access.use { safety.remover.orphan(path, it) }
    } catch (e: Exception) {
        if (e is CancellationException) throw e
        e.message ?: "Sambungan terputus"
    }

    private fun deleteEmpty(path: String): String? {
        val root = File(SafeFileRules.STORAGE_ROOT).toPath()
        val plan = EmptyFolders.plan(root, File(path).toPath(), System.currentTimeMillis())
        return plan.problem ?: safety.remover.emptyTree(plan.folders)
    }

    private fun deleteFile(item: JunkFile): String? {
        val file = File(item.path)
        return when {
            !file.exists() -> "File sudah tidak ada"
            Files.isSymbolicLink(file.toPath()) || !file.isFile -> "Bukan file biasa"
            file.length() != item.bytes || file.lastModified() != item.modifiedMs ->
                "File berubah sejak dipindai"
            SafeFileRules.classify(item.path, item.modifiedMs, System.currentTimeMillis()) != item.kind ->
                "Tidak lolos aturan file aman"
            else -> safety.remover.file(file)
        }
    }

    private fun report(phase: WorkPhase, done: Int, total: Int) {
        lastProgress = WorkProgress(phase, done.toLong(), total.toLong(), freedSoFar)
        onProgress(lastProgress)
    }

    companion object {
        const val HISTORY_PROBLEM = "Riwayat tidak bisa ditulis, jadi tidak ada yang dihapus"
    }
}
