package id.abukania.aktype_clean_pro

import android.app.usage.StorageStats
import android.app.usage.StorageStatsManager
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Process
import android.os.storage.StorageManager
import java.util.UUID

/** Membaca keterangan aplikasi tanpa membiarkan satu aplikasi menggagalkan yang lain. */
object AppReading {
    /**
     * Android 13 bisa memberi lokasi null, yang membuat pembacaan ukuran gagal. [fallback]
     * dipakai sebagai gantinya. Hasil null berarti ukurannya tidak terbaca.
     */
    fun <T> size(volume: UUID?, fallback: UUID, query: (UUID) -> T): T? = try {
        query(volume ?: fallback)
    } catch (_: Exception) {
        null
    }

    /** Hanya untuk aplikasi yang terpasang bagi pengguna ini. */
    fun size(stats: StorageStatsManager, app: ApplicationInfo): StorageStats? {
        val volume: UUID? = app.storageUuid
        return size(volume, StorageManager.UUID_DEFAULT) {
            stats.queryStatsForPackage(it, app.packageName, Process.myUserHandle())
        }
    }

    fun label(packages: PackageManager, app: ApplicationInfo): String =
        name(app.packageName) { app.loadLabel(packages) }

    fun name(packageName: String, load: () -> CharSequence?): String =
        runCatching { load()?.toString() }.getOrNull()?.ifBlank { null } ?: packageName

    /** [broken] menggantikan yang gagal dibaca, supaya tetap terlihat di daftar. */
    fun <A, B> orBroken(app: A, read: (A) -> B, broken: (A) -> B): B = try {
        read(app)
    } catch (_: Exception) {
        broken(app)
    }
}
