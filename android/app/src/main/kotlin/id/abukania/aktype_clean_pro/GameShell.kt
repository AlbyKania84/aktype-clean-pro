package id.abukania.aktype_clean_pro

import android.os.IBinder

/** Satu proses menurut Android. [importance] memakai nilai `RunningAppProcessInfo`. */
data class RunningProcess(val uid: Int, val pid: Int, val importance: Int, val packages: List<String>) {
    fun line() = "$uid\t$pid\t$importance\t${packages.joinToString(",")}"

    companion object {
        fun parse(line: String): RunningProcess? {
            val parts = line.split('\t')
            if (parts.size != 4) return null
            return RunningProcess(
                parts[0].toIntOrNull() ?: return null,
                parts[1].toIntOrNull() ?: return null,
                parts[2].toIntOrNull() ?: return null,
                parts[3].split(',').filter { it.isNotEmpty() },
            )
        }
    }
}

/** Hal-hal di proses shell yang dibutuhkan [GameShell], dipisah supaya aturannya bisa diuji. */
interface GameSystem {
    /** Kode keluar (null bila waktu habis) dan keluaran perintah. */
    fun run(vararg command: String): Pair<Int?, String>

    /** Mode game menurut Android, atau null bila tidak bisa dibaca. */
    fun gameMode(user: Int, packageName: String): Int?
    fun processes(): List<RunningProcess>
    fun pause(ms: Long)
}

/** Isi `game_overlay` untuk satu game: kelompok per mode dipisah titik dua. */
object GameConfig {
    const val PERFORMANCE = 2
    private val safe = Regex("[A-Za-z0-9=.,:_-]{1,500}")
    val scales = setOf(100, 90, 80, 70)

    fun isSafe(config: String) = safe.matches(config)

    fun factor(percent: Int) = if (percent == 100) "1.0" else "0.${percent / 10}"

    /** Menyisipkan mode performa tanpa membuang setelan lain dari pembuat HP. */
    fun with(previous: String?, percent: Int): String {
        val scale = "downscaleFactor=${factor(percent)}"
        val groups = previous.orEmpty().split(':').filter { it.isNotEmpty() }
        val changed = groups.map { group ->
            val pairs = group.split(',')
            if ("mode=$PERFORMANCE" !in pairs) return@map group
            (pairs.filterNot { it.startsWith("downscaleFactor=") } + scale).joinToString(",")
        }
        val present = changed != groups || groups.any { "mode=$PERFORMANCE" in it.split(',') }
        return (if (present) changed else changed + "mode=$PERFORMANCE,$scale").joinToString(":")
    }
}

/** Keadaan yang dibaca dari Android. [config] null berarti memang kosong bila [readable]. */
data class GameModeState(val mode: Int?, val config: String?, val scale: Double?, val readable: Boolean = true) {
    fun line() = listOf(mode ?: "", if (readable) "1" else "0", scale ?: "", config.orEmpty()).joinToString("\t")

    companion object {
        fun parse(line: String): GameModeState {
            val parts = line.split('\t')
            if (parts.size != 4) return GameModeState(null, null, null, readable = false)
            return GameModeState(
                parts[0].toIntOrNull(), parts[3].ifEmpty { null }, parts[2].toDoubleOrNull(), parts[1] == "1",
            )
        }
    }
}

/**
 * Pekerjaan Mode Gaming di proses shell. Kode keluar tidak dipercaya: tiap perubahan dibaca
 * ulang. Aplikasi hanya ditutup dengan `am kill`, yang tidak menghalangi notifikasi berikutnya.
 */
class GameShell(private val system: GameSystem) {
    fun runningApps(): List<String> = system.processes().map { it.line() }

    /** Mengembalikan paket yang semua prosesnya benar-benar hilang. */
    fun closeApps(user: Int, packages: List<String>): List<String> {
        val allowed = packages.distinct().filter {
            problem(user, it) == null && it != BuildConfig.APPLICATION_ID && AppRules.always(it) == null
        }
        if (allowed.isEmpty()) return emptyList()
        val before = running()
        val targets = allowed.filter { it in before }
        targets.forEach { system.run("am", "kill", "--user", "$user", it) }
        var left = targets.toSet()
        repeat(CLOSE_TRIES) {
            if (left.isEmpty()) return targets
            system.pause(CLOSE_WAIT_MS)
            left = left intersect running()
        }
        return targets.filterNot { it in left }
    }

    private fun running() = system.processes().flatMapTo(HashSet()) { it.packages }

    fun gameModeState(user: Int, packageName: String): String {
        if (problem(user, packageName) != null) return GameModeState(null, null, null, readable = false).line()
        return state(user, packageName).line()
    }

    private fun state(user: Int, packageName: String): GameModeState {
        val (code, output) = system.run("cmd", "device_config", "get", OVERLAY, packageName)
        val config = output.trim().takeIf { it != "null" && it.isNotEmpty() }
        // Isi yang tidak dikenal tidak bisa dikembalikan nanti, jadi dianggap tidak terbaca.
        val readable = code == 0 && (config == null || GameConfig.isSafe(config))
        return GameModeState(system.gameMode(user, packageName), config.takeIf { readable }, scale(packageName), readable)
    }

    /** Android 13 memakai `list`, versi sesudahnya `list-configs`. */
    private fun scale(packageName: String): Double? = listOf("list", "list-configs").firstNotNullOfOrNull {
        val (_, output) = system.run("cmd", "game", it, packageName)
        performanceScale.find(output)?.groupValues?.get(1)?.toDoubleOrNull()?.takeIf { scale -> scale > 0 }
    }

    /** Kosong bila mode performa terbukti berlaku. Ketajamannya dibaca lewat [gameModeState]. */
    fun setGameMode(user: Int, packageName: String, scale: Int): String {
        problem(user, packageName)?.let { return it }
        if (scale !in GameConfig.scales) return "Ketajaman tidak dikenal"
        val before = state(user, packageName)
        if (!before.readable || before.mode == null) return UNSUPPORTED
        if (scale == 100 && before.config == null && perform(user, packageName)) return ""
        val config = GameConfig.with(before.config, scale)
        if (config != before.config) system.run("cmd", "device_config", "put", OVERLAY, packageName, config)
        // Android menerapkan konfigurasi baru sesaat sesudah ditulis.
        repeat(SET_TRIES) { attempt ->
            if (attempt > 0) system.pause(SET_WAIT_MS)
            if (perform(user, packageName)) return ""
        }
        return UNSUPPORTED
    }

    private fun perform(user: Int, packageName: String): Boolean {
        system.run("cmd", "game", "mode", "--user", "$user", "performance", packageName)
        return system.gameMode(user, packageName) == GameConfig.PERFORMANCE
    }

    /** Kosong bila keadaan sebelumnya terbukti kembali. */
    fun resetGameMode(user: Int, packageName: String, previousConfig: String?, previousMode: Int): String {
        problem(user, packageName)?.let { return it }
        if (previousConfig != null && !GameConfig.isSafe(previousConfig)) return "Setelan lama tidak wajar"
        if (previousMode !in 0..4) return "Mode lama tidak dikenal"
        if (state(user, packageName).config != previousConfig) {
            if (previousConfig == null) {
                system.run("cmd", "device_config", "delete", OVERLAY, packageName)
            } else {
                system.run("cmd", "device_config", "put", OVERLAY, packageName, previousConfig)
            }
            system.pause(SET_WAIT_MS)
        }
        repeat(SET_TRIES) { attempt ->
            if (attempt > 0) system.pause(SET_WAIT_MS)
            val now = state(user, packageName)
            if (now.readable && now.config == previousConfig && same(now.mode, previousMode)) return ""
            if (!same(now.mode, previousMode)) {
                val wanted = if (previousMode == 2) "performance" else "${previousMode.coerceAtLeast(1)}"
                system.run("cmd", "game", "mode", "--user", "$user", wanted, packageName)
            }
        }
        return "Mode game belum kembali seperti semula"
    }

    /** 0 dan 1 sama-sama berarti tanpa mode; Android sendiri yang memilih di antaranya. */
    private fun same(now: Int?, previous: Int) = now == previous || (now in 0..1 && previous in 0..1)

    fun setBatterySaver(on: Boolean): String {
        val (code, output) = system.run("cmd", "power", "set-mode", if (on) "1" else "0")
        return if (code == 0) "" else AppRules.refusal(output)
    }

    private var layer: String? = null
    private var newest = 0L
    private var idle = 0

    /** Nama lapisan, lalu baris `--latency` aslinya. Kosong bila lapisannya tidak ditemukan. */
    fun frameTimes(packageName: String): List<String> {
        if (!AppRules.isPackageName(packageName)) return emptyList()
        val known = layer?.takeIf { packageName in it }
        if (known != null) {
            val rows = latency(known)
            val last = FrameReading.shown(rows).lastOrNull() ?: 0
            if (last > newest) {
                newest = last
                idle = 0
                return listOf(known) + rows
            }
            // Adegan diam atau lapisannya berganti; daftarnya tidak perlu dibaca tiap detik.
            if (last > 0 && idle++ % RELIST_EVERY != 0) return listOf(known) + rows
        }
        val (_, list) = system.run("dumpsys", "SurfaceFlinger", "--list")
        val best = FrameReading.layers(list, packageName)
            .map { it to latency(it) }
            .maxByOrNull { (_, rows) -> FrameReading.shown(rows).lastOrNull() ?: 0 }
            ?: return emptyList()
        layer = best.first
        newest = FrameReading.shown(best.second).lastOrNull() ?: 0
        return listOf(best.first) + best.second
    }

    private fun latency(layer: String) =
        system.run("dumpsys", "SurfaceFlinger", "--latency", layer).second.lines().filter { it.isNotBlank() }

    private fun problem(user: Int, packageName: String): String? = when {
        user !in 0..999 -> "Pengguna tidak dikenal"
        !AppRules.isPackageName(packageName) -> "Nama paket tidak wajar"
        else -> null
    }

    private companion object {
        const val OVERLAY = "game_overlay"
        const val UNSUPPORTED = "Tidak didukung game ini"
        const val SET_TRIES = 8
        const val SET_WAIT_MS = 250L
        const val CLOSE_TRIES = 8
        const val CLOSE_WAIT_MS = 300L
        const val RELIST_EVERY = 5
        val performanceScale = Regex("Game Mode:2,Scaling:(-?[0-9.]+)")
    }
}

/** Yang tidak punya perintah shell dibaca lewat layanan Android langsung dari proses shell. */
class AndroidGameSystem(private val execute: (Array<out String>) -> Pair<Int?, String>) : GameSystem {
    override fun run(vararg command: String) = execute(command)

    override fun pause(ms: Long) = Thread.sleep(ms)

    override fun gameMode(user: Int, packageName: String): Int? = runCatching {
        val binder = Class.forName("android.os.ServiceManager")
            .getMethod("getService", String::class.java).invoke(null, "game") as IBinder
        val service = Class.forName("android.app.IGameManagerService\$Stub")
            .getMethod("asInterface", IBinder::class.java).invoke(null, binder)
        Class.forName("android.app.IGameManagerService")
            .getMethod("getGameMode", String::class.java, Int::class.javaPrimitiveType)
            .invoke(service, packageName, user) as Int
    }.getOrNull()

    override fun processes(): List<RunningProcess> {
        val service = Class.forName("android.app.ActivityManager").getMethod("getService").invoke(null)
        val found = Class.forName("android.app.IActivityManager").getMethod("getRunningAppProcesses").invoke(service)
        return (found as List<*>).filterIsInstance<android.app.ActivityManager.RunningAppProcessInfo>().map {
            RunningProcess(it.uid, it.pid, it.importance, it.pkgList.orEmpty().toList())
        }
    }
}
