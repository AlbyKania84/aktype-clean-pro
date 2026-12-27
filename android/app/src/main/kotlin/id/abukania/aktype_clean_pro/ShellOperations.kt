package id.abukania.aktype_clean_pro

import java.io.File
import java.io.IOException
import java.nio.file.FileVisitResult
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.Path
import java.nio.file.SimpleFileVisitor
import java.nio.file.attribute.BasicFileAttributes
import java.util.concurrent.TimeUnit

/**
 * Satu-satunya pekerjaan yang bisa diminta dari proses shell, sama untuk Shizuku, ADB,
 * dan root. Tidak ada operasi yang menerima teks perintah.
 */
interface ShellOperations {
    /** Nomor pengguna proses: 2000 untuk shell, 0 untuk root. */
    fun identify(): String

    /** Kode keluar dan keluaran asli perintahnya. */
    fun trimCaches(): String

    /** Baris berbentuk "path<TAB>byte<TAB>waktuUbahMs<TAB>jumlahMedia". */
    fun listOrphans(knownPackages: List<String>): List<String>

    /** Kosong bila terhapus, selain itu alasan gagal. */
    fun deleteOrphan(path: String): String

    /** Hanya membaca. Baris berbentuk "paket<TAB>path<TAB>byte<TAB>jumlahFile". */
    fun listCacheFolders(packages: List<String>): List<String>

    /** Memberi aplikasi ini sendiri izin menyalakan debugging nirkabel. Kosong bila berhasil. */
    fun allowAutoConnect(): String

    /** Menghapus aplikasi untuk satu pengguna. Kosong bila perintahnya diterima, selain itu alasannya. */
    fun removeApp(user: Int, packageName: String): String

    /** Memasang kembali aplikasi bawaan yang masih ada di partisi sistem. */
    fun restoreApp(user: Int, packageName: String): String

    /** Menutup proses latar belakang. Mengembalikan paket yang prosesnya benar hilang. */
    fun closeApps(user: Int, packages: List<String>): List<String>

    /** Mode performa dengan ketajaman [scale] persen. Kosong bila terbukti berlaku. */
    fun setGameMode(user: Int, packageName: String, scale: Int): String

    /** Mengembalikan keadaan sebelum [setGameMode]. Kosong bila terbukti kembali. */
    fun resetGameMode(user: Int, packageName: String, previousConfig: String?, previousMode: Int): String

    /** Hanya membaca. Bentuknya [GameModeState]. */
    fun gameModeState(user: Int, packageName: String): String

    /** Kosong bila diterima; hasilnya dibaca ulang lewat PowerManager. */
    fun setBatterySaver(on: Boolean): String

    /** Hanya membaca. Nama lapisan, lalu baris waktu frame dari SurfaceFlinger. */
    fun frameTimes(packageName: String): List<String>

    /** Hanya membaca. Baris berbentuk [RunningProcess]. */
    fun runningApps(): List<String>

    /** Hanya membaca. Baris berbentuk "Last<TAB>mAh" dari catatan baterai Android. */
    fun learnedCapacity(): List<String>

    /** Aturan jaringan yang berlaku, berbentuk [NetRules]. Kosong bila tidak dibuka HP. */
    fun networkRules(): List<String>

    /** [mode] mengikuti urutan [NetworkMode]. Kosong bila terbukti berlaku. */
    fun setNetwork(user: Int, packageName: String, uid: Int, mode: Int): String

    /** Hanya membaca. Lihat [PhoneShell.startStates]. */
    fun startStates(user: Int, apps: List<String>): List<String>

    /** Autostart buatan Xiaomi bila [maker], selain itu pembatasan latar belakang Android. */
    fun setStart(user: Int, packageName: String, uid: Int, maker: Boolean, allowed: Boolean): String

    /** Kosong bila perintahnya diterima. */
    fun setAppEnabled(user: Int, packageName: String, uid: Int, enabled: Boolean): String

    /** Kosong bila terbukti berhenti, [PhoneShell.RESTARTED] bila menyala lagi. */
    fun stopApp(user: Int, packageName: String, uid: Int): String

    /** Kelompok prioritas, atau 0 bila tidak terbaca. */
    fun standby(user: Int, packageName: String): Int

    /** Kosong bila terbukti berlaku. */
    fun setStandby(user: Int, packageName: String, uid: Int, bucket: Int): String

    /** Hanya membaca. Baris berbentuk [LoadSample]. */
    fun systemLoad(): List<String>
}

/** Dijalankan di proses shell atau root, bukan di proses aplikasi. */
class ShellWork : ShellOperations {
    override fun identify() = android.os.Process.myUid().toString()

    // Target yang mustahil tercapai membuat Android melewati semua tahap pembersihan cache.
    // Karena itu perintah biasanya melapor gagal walau cache sudah terhapus.
    override fun trimCaches(): String {
        val (code, output) = run("pm", "trim-caches", "999G")
        return if (code != null) "Kode keluar $code\n$output".trim() else "Waktu habis. $output".trim()
    }

    override fun allowAutoConnect(): String {
        val (code, output) = run(
            "pm", "grant", BuildConfig.APPLICATION_ID, "android.permission.WRITE_SECURE_SETTINGS",
        )
        return if (code == 0) "" else output.lineSequence().firstOrNull { it.isNotBlank() } ?: "Ditolak Android"
    }

    override fun removeApp(user: Int, packageName: String): String {
        appProblem(user, packageName)?.let { return it }
        AppRules.always(packageName)?.let { return it }
        return reply(run("pm", "uninstall", "--user", "$user", packageName)) { it.contains("Success") }
    }

    override fun restoreApp(user: Int, packageName: String): String {
        appProblem(user, packageName)?.let { return it }
        return reply(run("cmd", "package", "install-existing", "--user", "$user", packageName)) {
            it.contains("installed for user")
        }
    }

    private val gameSystem = AndroidGameSystem { run(*it) }
    private val games = GameShell(gameSystem)
    private val phone = PhoneShell(AndroidPhoneSystem(gameSystem))

    override fun networkRules() = phone.networkRules()
    override fun setNetwork(user: Int, packageName: String, uid: Int, mode: Int) =
        phone.setNetwork(user, packageName, uid, mode)
    override fun startStates(user: Int, apps: List<String>) = phone.startStates(user, apps)
    override fun setStart(user: Int, packageName: String, uid: Int, maker: Boolean, allowed: Boolean) =
        phone.setStart(user, packageName, uid, maker, allowed)
    override fun setAppEnabled(user: Int, packageName: String, uid: Int, enabled: Boolean) =
        phone.setAppEnabled(user, packageName, uid, enabled)
    override fun stopApp(user: Int, packageName: String, uid: Int) = phone.stopApp(user, packageName, uid)
    override fun systemLoad() = phone.load()
    override fun standby(user: Int, packageName: String) = phone.standby(user, packageName)
    override fun setStandby(user: Int, packageName: String, uid: Int, bucket: Int) =
        phone.setStandby(user, packageName, uid, bucket)

    override fun closeApps(user: Int, packages: List<String>) = games.closeApps(user, packages)
    override fun setGameMode(user: Int, packageName: String, scale: Int) = games.setGameMode(user, packageName, scale)
    override fun resetGameMode(user: Int, packageName: String, previousConfig: String?, previousMode: Int) =
        games.resetGameMode(user, packageName, previousConfig, previousMode)
    override fun gameModeState(user: Int, packageName: String) = games.gameModeState(user, packageName)
    override fun setBatterySaver(on: Boolean) = games.setBatterySaver(on)
    override fun frameTimes(packageName: String) = games.frameTimes(packageName)
    override fun runningApps() = games.runningApps()

    override fun learnedCapacity() = LearnedCapacity.parse(run("dumpsys", "batterystats").second.lineSequence())
        .map { (name, size) -> "$name\t$size" }

    private fun appProblem(user: Int, packageName: String): String? = when {
        user !in 0..999 -> "Pengguna tidak dikenal"
        !AppRules.isPackageName(packageName) -> "Nama paket tidak wajar"
        else -> null
    }

    private fun reply(result: Pair<Int?, String>, accepted: (String) -> Boolean): String {
        val (code, output) = result
        if (code == null) return "Android tidak menjawab"
        if (code == 0 && accepted(output)) return ""
        return AppRules.refusal(output)
    }

    override fun listOrphans(knownPackages: List<String>): List<String> {
        val known = knownPackages.toSet()
        if (known.isEmpty()) return emptyList()
        return listOf("data", "obb", "media")
            .flatMap { File("${SafeFileRules.STORAGE_ROOT}/Android/$it").listFiles().orEmpty().toList() }
            .filter { it.isDirectory && SafeFileRules.isOrphan(it.path, known) }
            .mapNotNull {
                val size = runCatching { measure(it.toPath()) }.getOrNull() ?: return@mapNotNull null
                "${it.path}\t${size.bytes}\t${it.lastModified()}\t${size.media}"
            }
    }

    override fun listCacheFolders(packages: List<String>): List<String> = packages.flatMap { name ->
        val root = SafeFileRules.cacheFolder(name)?.let(::File)
        val children = root?.listFiles().orEmpty()
        val folders = children
            .filter { it.isDirectory && !Files.isSymbolicLink(it.toPath()) }
            .map { folder -> measure(folder.toPath()).let { FolderSize(folder.path, it.bytes, it.files) } }
        val loose = children.filter { it.isFile }
        val rows = CacheFolders.limit(folders, root?.path.orEmpty()) +
            FolderSize(root?.path.orEmpty(), loose.sumOf { it.length() }, loose.size.toLong())
        rows.filter { it.fileCount > 0 }
            .map { "$name\t${it.path.replace('\t', ' ')}\t${it.bytes}\t${it.fileCount}" }
    }

    override fun deleteOrphan(path: String): String {
        val name = SafeFileRules.orphanPackage(path) ?: return "Folder ini tidak boleh dihapus"
        val root = File(path).toPath()
        if (!Files.isDirectory(root, LinkOption.NOFOLLOW_LINKS)) return "Folder sudah tidak ada"

        // -u ikut memuat aplikasi yang dihapus tetapi datanya sengaja disimpan. Penggunanya disebut,
        // karena sebagian HP menolak daftar semua pengguna bila ada folder aman atau aplikasi ganda.
        val (code, output) = run("pm", "list", "packages", "-u", "--user", "0")
        val installed = output.lineSequence()
            .filter { it.startsWith("package:") }
            .map { it.removePrefix("package:").trim() }
            .toSet()
        if (code != 0 || installed.isEmpty()) return "Daftar aplikasi tidak bisa diperiksa"
        if (name in installed) return "Aplikasinya masih terpasang"

        return try {
            Files.walkFileTree(root, object : SimpleFileVisitor<Path>() {
                override fun visitFile(file: Path, attrs: BasicFileAttributes): FileVisitResult {
                    Files.delete(file)
                    return FileVisitResult.CONTINUE
                }

                override fun postVisitDirectory(dir: Path, exc: IOException?): FileVisitResult {
                    if (exc != null) throw exc
                    Files.delete(dir)
                    return FileVisitResult.CONTINUE
                }
            })
            ""
        } catch (e: IOException) {
            "Sebagian isi tidak bisa dihapus"
        }
    }

    private class Measured(val bytes: Long, val files: Long, val media: Long)

    /** Jumlah byte, file, serta foto, video, dan audio di bawah [root]. */
    private fun measure(root: Path): Measured {
        var bytes = 0L
        var files = 0L
        var media = 0L
        Files.walkFileTree(root, object : SimpleFileVisitor<Path>() {
            override fun visitFile(file: Path, attrs: BasicFileAttributes): FileVisitResult {
                bytes += attrs.size()
                files++
                if (StorageRules.kind(file.fileName.toString()) in MEDIA) media++
                return FileVisitResult.CONTINUE
            }

            override fun visitFileFailed(file: Path, exc: IOException) = FileVisitResult.CONTINUE
            override fun postVisitDirectory(dir: Path, exc: IOException?) = FileVisitResult.CONTINUE
        })
        return Measured(bytes, files, media)
    }

    private val MEDIA = setOf(StorageCategory.PHOTOS, StorageCategory.VIDEOS, StorageCategory.AUDIO)

    /** Kode keluar (null bila waktu habis) dan keluaran perintah. */
    private fun run(vararg command: String): Pair<Int?, String> {
        val process = ProcessBuilder(*command).redirectErrorStream(true).start()
        process.outputStream.close()
        val output = StringBuilder()
        val reader = Thread { output.append(process.inputStream.bufferedReader().readText()) }
        reader.start()
        val finished = process.waitFor(3, TimeUnit.MINUTES)
        if (!finished) process.destroyForcibly()
        reader.join(5_000)
        return (if (finished) process.exitValue() else null) to output.toString().trim()
    }
}
