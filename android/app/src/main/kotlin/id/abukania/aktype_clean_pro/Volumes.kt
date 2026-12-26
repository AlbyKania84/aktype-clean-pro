package id.abukania.aktype_clean_pro

import android.app.usage.StorageStatsManager
import android.content.Context
import android.os.Environment
import android.os.StatFs
import android.os.storage.StorageManager
import android.os.storage.StorageVolume
import java.io.File
import java.io.IOException
import java.nio.file.Path
import java.util.UUID

/** Satu penyimpanan yang sedang terpasang. [session] berganti setiap kali dilepas. */
data class Volume(
    val key: String,
    val root: String,
    val label: String,
    val kind: VolumeKind,
    val readOnly: Boolean = false,
    val session: Int = 0,
) {
    val path: Path get() = File(root).toPath()

    /** Untuk Riwayat dan konfirmasi; null berarti memori internal. */
    val name: String? get() = label.takeIf { kind != VolumeKind.INTERNAL }

    fun absolute(relative: String) = if (relative.isEmpty()) root else "$root/$relative"

    fun relative(absolute: String) = absolute.removePrefix(root).removePrefix("/")
}

/** Penyimpanan dilepas di tengah pekerjaan, jadi hasilnya tidak bisa dipercaya. */
class VolumeGone(val volume: Volume) : IOException("${volume.label} dilepas")

/** Bagian yang bisa diuji tanpa Android. */
object VolumeRules {
    /**
     * Volume tempat [path] berada. Hanya akar dari daftar Android yang diterima, dan lokasi
     * dengan titik-titik atau garis miring ganda ditolak.
     */
    fun find(volumes: List<Volume>, path: String): Volume? {
        val volume = volumes.firstOrNull { path == it.root || path.startsWith("${it.root}/") } ?: return null
        if (path == volume.root) return volume
        return volume.takeIf { v -> v.relative(path).split('/').none { it.isEmpty() || it == "." || it == ".." } }
    }

    /** Android tidak menyediakan jenisnya secara terbuka, hanya nama seperti "Kartu SD" atau "Drive USB". */
    fun kind(isPrimary: Boolean, description: String): VolumeKind {
        val words = description.lowercase()
        return when {
            isPrimary -> VolumeKind.INTERNAL
            "usb" in words || "otg" in words -> VolumeKind.USB
            Regex("\\bsd").containsMatchIn(words) -> VolumeKind.SD_CARD
            else -> VolumeKind.OTHER
        }
    }

    /** Nama tampilan; dua kartu dengan nama sama dibedakan dengan kodenya. */
    fun labels(volumes: List<Volume>): List<Volume> {
        val named = volumes.map {
            it.copy(
                label = when (it.kind) {
                    VolumeKind.INTERNAL -> "Memori internal"
                    VolumeKind.SD_CARD -> "Kartu SD"
                    VolumeKind.USB -> "USB"
                    VolumeKind.OTHER -> it.label.ifBlank { "Penyimpanan luar" }
                },
            )
        }
        return named.map { v -> if (named.count { it.label == v.label } > 1) v.copy(label = "${v.label} ${v.key}") else v }
    }

    fun readOnlyProblem(volume: Volume): String? =
        if (volume.readOnly) "${volume.label} hanya bisa dibaca, jadi file di dalamnya tidak bisa dihapus" else null
}

/** Penyimpanan yang terpasang menurut Android, termasuk kabar pasang dan lepas. */
class Volumes(private val context: Context, private val onChange: () -> Unit) {
    private val storage = context.getSystemService(StorageManager::class.java)
    private val stats = context.getSystemService(StorageStatsManager::class.java)
    private val sessions = HashMap<String, Int>()

    private val watcher = object : StorageManager.StorageVolumeCallback() {
        override fun onStateChanged(volume: StorageVolume) {
            if (volume.state !in MOUNTED) synchronized(sessions) { sessions.merge(key(volume), 1, Int::plus) }
            onChange()
        }
    }

    fun watch() = storage.registerStorageVolumeCallback(context.mainExecutor, watcher)

    fun stopWatching() = storage.unregisterStorageVolumeCallback(watcher)

    /**
     * Memori internal lebih dulu. Kartu yang diformat sebagai penyimpanan internal tidak muncul
     * terpisah di daftar Android, jadi tidak terhitung dua kali.
     */
    fun list(): List<Volume> = storage.storageVolumes
        .mapNotNull { volume ->
            val root = volume.directory?.path?.takeIf { volume.state in MOUNTED } ?: return@mapNotNull null
            val description = volume.getDescription(context).orEmpty()
            val key = key(volume)
            Volume(
                key = key,
                root = root,
                label = description,
                kind = VolumeRules.kind(volume.isPrimary && volume.isEmulated, description),
                readOnly = volume.state == Environment.MEDIA_MOUNTED_READ_ONLY,
                session = synchronized(sessions) { sessions[key] ?: 0 },
            )
        }
        .distinctBy { it.root }
        .sortedBy { it.kind != VolumeKind.INTERNAL }
        .let(VolumeRules::labels)

    fun of(path: String): Volume =
        VolumeRules.find(list(), path) ?: throw FlutterError("volume", "Penyimpanannya tidak terpasang")

    /** Pemeriksaan murah untuk dipanggil berulang selama membaca. */
    fun unchanged(volume: Volume) = synchronized(sessions) { (sessions[volume.key] ?: 0) == volume.session }

    /** Benar bila volume yang sama masih terpasang dan foldernya sungguh bisa dibaca. */
    fun present(volume: Volume): Boolean = unchanged(volume) &&
        list().any { it.root == volume.root && it.key == volume.key } &&
        File(volume.root).list() != null && unchanged(volume)

    fun require(volume: Volume) {
        if (!present(volume)) throw VolumeGone(volume)
    }

    fun info(volume: Volume): StorageVolumeInfo {
        val (total, free) = space(volume)
        return StorageVolumeInfo(volume.root, volume.label, volume.kind, volume.readOnly, total, free)
    }

    fun free(volume: Volume): Long = space(volume).second

    /** Kapasitas dan ruang kosong satu volume, tidak pernah dicampur dengan yang lain. */
    private fun space(volume: Volume): Pair<Long, Long> = try {
        if (volume.kind != VolumeKind.INTERNAL) {
            StatFs(volume.root).let { it.totalBytes to it.availableBytes }
        } else {
            val joined = joined(volume)
            val total = stats.getTotalBytes(StorageManager.UUID_DEFAULT) + joined.sumOf(stats::getTotalBytes)
            val free = StatFs(Environment.getDataDirectory().path).availableBytes + joined.sumOf(stats::getFreeBytes)
            total to free
        }
    } catch (_: IllegalArgumentException) {
        throw VolumeGone(volume) // StatFs menolak lokasi yang sudah tidak terpasang.
    }

    /** Kartu yang digabung Android menjadi bagian memori internal. */
    private fun joined(volume: Volume): Set<UUID> {
        val apps = context.packageManager.getInstalledApplications(0).mapNotNullTo(HashSet<UUID>()) { it.storageUuid }
        runCatching { storage.getUuidForPath(File(volume.root)) }.getOrNull()?.let(apps::add)
        return apps - StorageManager.UUID_DEFAULT
    }

    private fun key(volume: StorageVolume) = volume.uuid ?: if (volume.isPrimary) "utama" else "luar"

    private companion object {
        val MOUNTED = setOf(Environment.MEDIA_MOUNTED, Environment.MEDIA_MOUNTED_READ_ONLY)
    }
}
