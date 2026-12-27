package id.abukania.aktype_clean_pro

/** Pengelompokan dan perbandingan ukuran folder, tanpa ketergantungan Android. */
object CacheFolders {
    private const val MAX_FOLDERS = 60

    /** Folder terbesar tetap terpisah; sisanya digabung supaya data tidak membengkak. */
    fun limit(folders: List<FolderSize>, root: String, max: Int = MAX_FOLDERS): List<FolderSize> {
        val sorted = folders.sortedByDescending { it.bytes }
        if (sorted.size <= max) return sorted
        val rest = sorted.drop(max)
        return sorted.take(max) +
            FolderSize("$root/*", rest.sumOf { it.bytes }, rest.sumOf { it.fileCount })
    }

    fun parse(lines: List<String>): Map<String, List<FolderSize>> = lines
        .map { it.split('\t') }
        .filter { it.size == 4 }
        .groupBy({ it[0] }, { FolderSize(it[1], it[2].toLong(), it[3].toLong()) })

    fun compare(before: List<FolderSize>, after: List<FolderSize>): List<FolderChange> {
        val old = before.associateBy { it.path }
        val new = after.associateBy { it.path }
        return (old.keys + new.keys).map { path ->
            FolderChange(
                path = path,
                beforeBytes = old[path]?.bytes ?: 0,
                afterBytes = new[path]?.bytes ?: 0,
                beforeFiles = old[path]?.fileCount ?: 0,
                afterFiles = new[path]?.fileCount ?: 0,
            )
        }.sortedByDescending { maxOf(it.beforeBytes, it.afterBytes) }
    }

    fun compareApps(before: List<AppCache>, after: List<AppCache>): List<AppChange> {
        val new = after.associateBy { it.packageName }
        return before.map { old ->
            val now = new[old.packageName]
            AppChange(
                packageName = old.packageName,
                label = old.label,
                beforeBytes = old.cacheBytes,
                afterBytes = now?.cacheBytes ?: 0,
                internalBefore = old.internalBytes,
                internalAfter = now?.internalBytes ?: 0,
                folders = compare(old.folders, now?.folders.orEmpty()),
            )
        }.filter { it.beforeBytes > 0 || it.afterBytes > 0 }
    }

    /**
     * [before] berisi file sisa yang dikenal; file baru setelahnya tidak ikut dihitung. Yang gagal
     * dihapus bisa hilang dari pemindaian ulang karena bukan sisa lagi, tetapi tetap ada.
     */
    fun compareFiles(before: List<JunkFile>, after: List<JunkFile>, failed: Set<String> = emptySet()): List<KindChange> {
        val new = after.associateBy { it.path }
        return before.groupBy { it.kind }.map { (kind, files) ->
            val kept = files.mapNotNull { file -> new[file.path] ?: file.takeIf { it.path in failed } }
            KindChange(
                kind = kind,
                beforeBytes = files.sumOf { it.bytes },
                afterBytes = kept.sumOf { it.bytes },
                folders = compare(byFolder(files), byFolder(kept)),
            )
        }
    }

    private fun byFolder(files: List<JunkFile>) = files
        .groupBy { if (it.kind == JunkKind.ORPHAN || it.kind == JunkKind.ORPHAN_MEDIA) it.path else it.path.substringBeforeLast('/') }
        .map { (path, items) -> FolderSize(path, items.sumOf { it.bytes }, items.size.toLong()) }
}
