package id.abukania.aktype_clean_pro

import java.io.IOException
import java.nio.file.FileVisitResult
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.SimpleFileVisitor
import java.nio.file.attribute.BasicFileAttributes

/** Satu file atau folder hasil pembacaan nyata. Ukuran folder adalah jumlah isinya. */
class StorageNode(val name: String, val parent: StorageNode?, val isFolder: Boolean) {
    val children = if (isFolder) ArrayList<StorageNode>() else null
    private val bytesBy = if (isFolder) LongArray(StorageCategory.entries.size) else null
    private val filesBy = if (isFolder) IntArray(StorageCategory.entries.size) else null
    var category = StorageCategory.OTHER
        private set
    private var ownBytes = 0L
    var modifiedMs = 0L
    var readable = true

    /** Kosong untuk akar penyimpanan. */
    val relative: String
        get() = when {
            parent == null -> ""
            parent.parent == null -> name
            else -> "${parent.relative}/$name"
        }

    fun bytes(filter: StorageCategory? = null): Long = when {
        bytesBy == null -> if (filter == null || filter == category) ownBytes else 0
        filter == null -> bytesBy.sum()
        else -> bytesBy[filter.ordinal]
    }

    fun files(filter: StorageCategory? = null): Int = when {
        filesBy == null -> if (filter == null || filter == category) 1 else 0
        filter == null -> filesBy.sum()
        else -> filesBy[filter.ordinal]
    }

    fun setFile(bytes: Long, modified: Long) {
        ownBytes = bytes
        modifiedMs = modified
        category = StorageRules.categorize(relative)
        var folder = parent
        while (folder != null) {
            folder.bytesBy!![category.ordinal] += bytes
            folder.filesBy!![category.ordinal]++
            folder = folder.parent
        }
    }

    fun child(name: String): StorageNode? = children?.firstOrNull { it.name == name }

    /** Semua file di dalamnya, termasuk dirinya sendiri bila ia sebuah file. */
    fun eachFile(filter: StorageCategory? = null, action: (StorageNode) -> Unit) {
        if (children == null) {
            if (filter == null || filter == category) action(this)
        } else {
            children.forEach { it.eachFile(filter, action) }
        }
    }
}

class StorageTree private constructor(val root: StorageNode, val unreadable: Int) {
    fun find(relative: String): StorageNode? {
        if (relative.isEmpty()) return root
        return relative.split('/').fold(root as StorageNode?) { node, name -> node?.child(name) }
    }

    fun largest(limit: Int): List<StorageNode> {
        // Tumpukan kecil sudah cukup, tanpa mengurutkan seluruh isi penyimpanan.
        val heap = java.util.PriorityQueue<StorageNode>(compareBy { it.bytes() })
        root.eachFile { file ->
            heap += file
            if (heap.size > limit) heap.poll()
        }
        return heap.sortedByDescending { it.bytes() }
    }

    /**
     * File yang benar-benar terpilih, tanpa pengulangan walau folder dan isinya
     * sama-sama dipilih. Folder inti ditolak walau diminta.
     */
    fun resolve(relatives: List<String>, filter: StorageCategory?): Set<StorageNode> {
        val chosen = LinkedHashSet<StorageNode>()
        for (relative in relatives) {
            val node = find(relative) ?: continue
            require(!node.isFolder || StorageRules.mayDeleteFolder(relative)) {
                "Folder ini tidak boleh dihapus sekaligus"
            }
            node.eachFile(filter, chosen::add)
        }
        return chosen
    }

    companion object {
        /** Null bila dibatalkan. Tautan simbolik tidak diikuti dan tidak dihitung. */
        fun read(path: Path, isCancelled: () -> Boolean, onFile: (Int) -> Unit): StorageTree? {
            val root = StorageNode("", null, true)
            var current = root
            var count = 0
            var unreadable = 0
            var cancelled = false
            Files.walkFileTree(path, object : SimpleFileVisitor<Path>() {
                override fun preVisitDirectory(dir: Path, attrs: BasicFileAttributes): FileVisitResult {
                    if (dir == path) return FileVisitResult.CONTINUE
                    val node = StorageNode(dir.fileName.toString(), current, true)
                    if (node.relative in StorageRules.countedAsApps) return FileVisitResult.SKIP_SUBTREE
                    node.modifiedMs = attrs.lastModifiedTime().toMillis()
                    current.children!! += node
                    current = node
                    return FileVisitResult.CONTINUE
                }

                override fun visitFile(file: Path, attrs: BasicFileAttributes): FileVisitResult {
                    if (isCancelled()) {
                        cancelled = true
                        return FileVisitResult.TERMINATE
                    }
                    if (attrs.isRegularFile) {
                        val node = StorageNode(file.fileName.toString(), current, false)
                        node.setFile(attrs.size(), attrs.lastModifiedTime().toMillis())
                        current.children!! += node
                        onFile(++count)
                    }
                    return FileVisitResult.CONTINUE
                }

                override fun visitFileFailed(file: Path, exc: IOException): FileVisitResult {
                    if (file != path) {
                        val node = StorageNode(file.fileName.toString(), current, true)
                        // Android menutup Android/data dan obb; ukurannya sudah ada di Aplikasi.
                        if (node.relative in StorageRules.countedAsApps) return FileVisitResult.CONTINUE
                        node.readable = false
                        current.children!! += node
                    }
                    unreadable++
                    return FileVisitResult.CONTINUE
                }

                override fun postVisitDirectory(dir: Path, exc: IOException?): FileVisitResult {
                    if (exc != null) {
                        unreadable++
                        current.readable = false
                    }
                    current.parent?.let { current = it }
                    return FileVisitResult.CONTINUE
                }
            })
            return if (cancelled) null else StorageTree(root, unreadable)
        }
    }
}
