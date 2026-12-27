package id.abukania.aktype_clean_pro

import android.os.IBinder
import android.system.Os
import android.system.OsConstants
import java.io.File
import java.lang.reflect.InvocationTargetException

/** Hal-hal di proses shell yang dibutuhkan [PhoneShell], dipisah supaya aturannya bisa diuji. */
interface PhoneSystem {
    val sdk: Int

    /** Kode keluar (null bila waktu habis) dan keluaran perintah. */
    fun run(vararg command: String): Pair<Int?, String>
    fun setBlockChain(on: Boolean)
    fun setBlocked(uid: Int, on: Boolean)
    fun setMeteredBlocked(uid: Int, on: Boolean)

    /** Null bila tidak dikenal HP ini. */
    fun opMode(code: Int, uid: Int, packageName: String): Int?
    fun processes(): List<RunningProcess>

    /** Baris layanan dan beban untuk [LoadSample]. Layanan null bila tidak dibuka. */
    fun services(): List<String>?
    fun loads(): List<String>
    fun pause(ms: Long)
}

/** Aturan jaringan yang benar-benar berlaku, dibaca dari Android. */
data class NetRules(val chain: Boolean, val blocked: Set<Int>, val metered: Set<Int>) {
    fun mode(uid: Int) = when {
        chain && uid in blocked -> NetworkMode.BLOCKED
        uid in metered -> NetworkMode.WIFI_ONLY
        else -> NetworkMode.FREE
    }

    fun lines() = listOf(if (chain) "1" else "0") + (blocked + metered).map {
        "$it\t${if (it in blocked) 1 else 0}\t${if (it in metered) 1 else 0}"
    }

    companion object {
        private val row = Regex("""^\s*(\d+)\s+([A-Z0-9_ ]*_MATCH.*)$""")
        private val penalty = Regex("""PENALTY_BOX(_USER)?_MATCH""")
        private const val DENY = "OEM_DENY_3_MATCH"

        /** Null bila Android tidak membuka daftarnya. */
        fun read(dump: String): NetRules? {
            if ("UidOwnerMap" !in dump || "current ownerMatch configuration:" !in dump) return null
            val blocked = HashSet<Int>()
            val metered = HashSet<Int>()
            var chain = false
            for (line in dump.lineSequence()) {
                if ("ownerMatch configuration" in line) chain = chain || DENY in line
                val (uid, matches) = row.find(line)?.destructured ?: continue
                val id = uid.toIntOrNull() ?: continue
                if (DENY in matches) blocked += id
                if (penalty.containsMatchIn(matches)) metered += id
            }
            return NetRules(chain, blocked, metered)
        }

        fun parse(lines: List<String>): NetRules? {
            val chain = lines.firstOrNull() ?: return null
            val rows = lines.drop(1).map { it.split('\t') }
            return NetRules(
                chain == "1",
                rows.filter { it[1] == "1" }.mapTo(HashSet()) { it[0].toInt() },
                rows.filter { it[2] == "1" }.mapTo(HashSet()) { it[0].toInt() },
            )
        }
    }
}

/**
 * Pekerjaan Izin aplikasi dan Aplikasi berjalan di proses shell. Setiap perubahan dibaca ulang;
 * hasil kosong berarti terbukti berlaku, selain itu alasannya.
 */
class PhoneShell(private val system: PhoneSystem) {
    fun networkRules(): List<String> = rules()?.lines().orEmpty()

    private fun rules() = if (system.sdk < NETWORK_SDK) null else
        NetRules.read(system.run("dumpsys", "connectivity", "trafficcontroller").second)

    fun setNetwork(user: Int, packageName: String, uid: Int, mode: Int): String {
        problem(user, packageName, uid)?.let { return it }
        val wanted = NetworkMode.entries.getOrNull(mode) ?: return "Pilihan tidak dikenal"
        if (system.sdk < NETWORK_SDK) return "Butuh Android 13 atau lebih baru"
        val before = rules() ?: return "HP ini tidak membuka daftar aturan jaringannya, jadi tidak ada yang diubah"
        val failures = mutableListOf<String>()
        fun attempt(block: () -> Unit): Boolean = try {
            block()
            true
        } catch (e: Exception) {
            val cause = (e as? InvocationTargetException)?.targetException ?: e
            failures += "${cause.javaClass.simpleName}: ${cause.message.orEmpty()}".take(200)
            false
        }
        fun block(on: Boolean) {
            val done = attempt {
                if (on) system.setBlockChain(true)
                system.setBlocked(uid, on)
            }
            // Perintah ini baru ada di Android 15, jadi hanya cadangan.
            if (!done) {
                if (on) system.run("cmd", "connectivity", "set-chain3-enabled", "true")
                system.run("cmd", "connectivity", "set-package-networking-enabled", "${!on}", packageName)
            }
        }
        fun meter(on: Boolean) = attempt { system.setMeteredBlocked(uid, on) }

        // Aturan baru dipasang dan dibuktikan dulu. Bila gagal, aturan lamanya masih utuh.
        when (wanted) {
            NetworkMode.FREE -> Unit
            NetworkMode.BLOCKED -> block(true)
            NetworkMode.WIFI_ONLY -> if (uid !in before.metered) meter(true)
        }
        val halfway = rules()
        val applied = halfway != null && when (wanted) {
            NetworkMode.FREE -> true
            NetworkMode.BLOCKED -> halfway.chain && uid in halfway.blocked
            NetworkMode.WIFI_ONLY -> uid in halfway.metered
        }
        if (applied) {
            if (wanted != NetworkMode.BLOCKED && uid in before.blocked) block(false)
            if (wanted != NetworkMode.WIFI_ONLY && uid in before.metered) meter(false)
            if (rules()?.mode(uid) == wanted) return ""
        }
        val sentence = when {
            wanted == NetworkMode.FREE -> "HP ini belum melepas batasannya"
            wanted == NetworkMode.WIFI_ONLY -> "HP ini tidak menyediakan pembatasan Wi-Fi saja yang bisa dipakai"
            else -> "HP ini tidak menerapkan blokirnya"
        }
        return sentence + failures.distinct().joinToString("; ").ifEmpty { null }?.let { "\t$it" }.orEmpty()
    }

    /** [apps] berisi "paket<TAB>uid". Hasilnya "paket<TAB>autostart<TAB>latar"; kosong bila tidak terbaca. */
    fun startStates(user: Int, apps: List<String>): List<String> {
        if (user !in 0..999) return emptyList()
        val rows = apps.mapNotNull { row ->
            val uid = row.substringAfter('\t').toIntOrNull() ?: return@mapNotNull null
            val name = row.substringBefore('\t')
            if (AppRules.isPackageName(name)) name to uid else null
        }
        // Cadangan bila layanannya tidak bisa ditanya langsung: daftar yang dibatasi saja.
        val limited by lazy {
            val (code, output) = system.run("cmd", "appops", "query-op", "--user", "$user", BACKGROUND_NAME, "ignore")
            if (code == 0 && "Error" !in output) output.lines().map { it.trim() }.toSet() else null
        }
        return rows.map { (name, uid) ->
            val background = system.opMode(BACKGROUND, uid, name) ?: limited?.let { if (name in it) 1 else 0 }
            "$name\t${system.opMode(MAKER, uid, name) ?: ""}\t${background ?: ""}"
        }
    }

    fun setStart(user: Int, packageName: String, uid: Int, maker: Boolean, allowed: Boolean): String {
        problem(user, packageName, uid)?.let { return it }
        val (_, output) = system.run(
            "cmd", "appops", "set", "--user", "$user", packageName,
            if (maker) "$MAKER" else BACKGROUND_NAME, if (allowed) "allow" else "ignore",
        )
        val row = startStates(user, listOf("$packageName\t$uid")).single().split('\t')
        val now = row[if (maker) 1 else 2].toIntOrNull()
        if (now != null && isAllowed(now) == allowed) return ""
        val reply = output.lineSequence().firstOrNull { it.isNotBlank() }?.trim()?.take(200)
        return (if (now == null) "HP ini tidak membuka keadaannya" else "HP ini tidak menerapkan perubahannya") +
            reply?.let { "\t$it" }.orEmpty()
    }

    /** Kelompok prioritas menurut Android, atau 0 bila tidak terbaca. */
    fun standby(user: Int, packageName: String): Int {
        if (user !in 0..999 || !AppRules.isPackageName(packageName)) return 0
        val (code, output) = system.run("am", "get-standby-bucket", "--user", "$user", packageName)
        return if (code == 0) output.trim().toIntOrNull()?.coerceAtLeast(0) ?: 0 else 0
    }

    fun setStandby(user: Int, packageName: String, uid: Int, bucket: Int): String {
        problem(user, packageName, uid)?.let { return it }
        if (bucket !in 10..50) return "Prioritas tidak dikenal"
        val (_, output) = system.run("am", "set-standby-bucket", "--user", "$user", packageName, "$bucket")
        val now = standby(user, packageName)
        // Setelah dikembalikan, Android boleh memilih kelompok lain asal tidak dibatasi lagi.
        val done = if (bucket == StayStopped.RESTRICTED) now == bucket else now > 0 && now != StayStopped.RESTRICTED
        val reply = output.lineSequence().firstOrNull { it.isNotBlank() }?.trim()?.take(200)
        return if (done) "" else "HP ini tidak menerapkan prioritasnya" + reply?.let { "\t$it" }.orEmpty()
    }

    /** Perintahnya saja; keadaannya dibaca ulang oleh aplikasi. */
    fun setAppEnabled(user: Int, packageName: String, uid: Int, enabled: Boolean): String {
        // Menampilkan lagi selalu boleh, supaya tidak ada aplikasi yang tertahan tersembunyi.
        if (!enabled) problem(user, packageName, uid)?.let { return it }
        if (user !in 0..999 || !AppRules.isPackageName(packageName)) return "Nama paket tidak wajar"
        val (code, output) = system.run("pm", if (enabled) "enable" else "disable-user", "--user", "$user", packageName)
        return if (code == 0 && "Exception" !in output && "Error" !in output) "" else AppRules.refusal(output)
    }

    fun stopApp(user: Int, packageName: String, uid: Int): String {
        problem(user, packageName, uid)?.let { return it }
        val before = pids(packageName, uid)
        val (_, output) = system.run("am", "force-stop", "--user", "$user", packageName)
        repeat(STOP_TRIES) { attempt ->
            system.pause(STOP_WAIT_MS)
            val now = pids(packageName, uid)
            if ((now - before).isNotEmpty()) return RESTARTED
            if (attempt == STOP_TRIES - 1 && now.isNotEmpty()) {
                return "Android tidak menghentikannya" + output.ifBlank { null }?.let { "\t${it.trim().take(200)}" }.orEmpty()
            }
        }
        return ""
    }

    fun load(): List<String> =
        system.loads() + (system.services() ?: listOf("N")) + system.processes().map { "M\t${it.pid}\t${it.packages.joinToString(",")}" }

    /** Aplikasi lain bisa memuat kode paket ini di prosesnya sendiri, dan itu tidak ikut berhenti. */
    private fun pids(packageName: String, uid: Int) =
        system.processes().filter { it.uid == uid && packageName in it.packages }.mapTo(HashSet()) { it.pid }

    private fun problem(user: Int, packageName: String, uid: Int): String? = when {
        user !in 0..999 -> "Pengguna tidak dikenal"
        !AppRules.isPackageName(packageName) -> "Nama paket tidak wajar"
        uid / PER_USER != user -> "Identitas aplikasi tidak cocok"
        else -> AccessRules.always(packageName, uid)
    }

    companion object {
        const val RESTARTED = "menyala lagi"
        const val MAKER = 10008
        const val BACKGROUND = 70
        const val NETWORK_SDK = 33
        const val PER_USER = 100_000
        private const val BACKGROUND_NAME = "RUN_ANY_IN_BACKGROUND"
        private const val STOP_TRIES = 6
        private const val STOP_WAIT_MS = 400L

        /** 0 diizinkan, 3 bawaan. */
        fun isAllowed(mode: Int) = mode == 0 || mode == 3
    }
}

/**
 * Modul jaringan diperbarui terpisah dari Android, jadi yang dipilih adalah fungsi yang ada di HP,
 * bukan versi Android-nya. Modul baru mengganti daftar lama dengan rantai aturan sendiri.
 */
object MeteredRoute {
    private const val CHAIN = 11 // FIREWALL_CHAIN_METERED_DENY_USER
    private const val ALLOW = 1
    private const val DENY = 2

    fun set(type: Class<*>, target: Any, uid: Int, on: Boolean) {
        val int = Int::class.javaPrimitiveType
        val old = runCatching { type.getMethod("updateMeteredNetworkDenyList", int, Boolean::class.javaPrimitiveType) }.getOrNull()
        if (old != null) {
            old.invoke(target, uid, on)
        } else {
            type.getMethod("setUidFirewallRule", int, int, int).invoke(target, CHAIN, uid, if (on) DENY else ALLOW)
        }
    }
}

/** Angka dari `/proc`, yang terbuka untuk proses shell. */
object ProcReading {
    fun ticks(stat: String): Long? {
        val fields = stat.substringAfterLast(')', "").trim().split(' ')
        return (fields.getOrNull(11)?.toLongOrNull() ?: return null) + (fields.getOrNull(12)?.toLongOrNull() ?: return null)
    }

    /** Memori yang terisi dikurangi bagian yang dipakai bersama proses lain. */
    fun ownKb(statm: String, page: Long): Long? {
        val fields = statm.trim().split(' ')
        val resident = fields.getOrNull(1)?.toLongOrNull() ?: return null
        val shared = fields.getOrNull(2)?.toLongOrNull() ?: return null
        return (resident - shared).coerceAtLeast(0) * page / 1024
    }

    fun total(stat: String): Long? = stat.lineSequence().firstOrNull { it.startsWith("cpu ") }
        ?.trim()?.split(Regex(" +"))?.drop(1)?.take(8)?.mapNotNull { it.toLongOrNull() }?.sum()
}

/** Yang tidak punya perintah shell dipanggil lewat layanan Android langsung dari proses shell. */
class AndroidPhoneSystem(
    private val games: AndroidGameSystem,
) : PhoneSystem {
    override val sdk get() = android.os.Build.VERSION.SDK_INT
    override fun run(vararg command: String) = games.run(*command)
    override fun processes() = games.processes()
    override fun pause(ms: Long) = games.pause(ms)

    private fun service(name: String, type: String): Pair<Class<*>, Any> {
        val binder = Class.forName("android.os.ServiceManager")
            .getMethod("getService", String::class.java).invoke(null, name) as IBinder
        return Class.forName(type) to
            Class.forName("$type\$Stub").getMethod("asInterface", IBinder::class.java).invoke(null, binder)!!
    }

    /** Nama antarmukanya diambil dari kelas resminya, karena modul jaringan bisa mengubahnya. */
    private val network by lazy {
        val type = runCatching { android.net.ConnectivityManager::class.java.getDeclaredField("mService").type.name }
        service("connectivity", type.getOrDefault("android.net.IConnectivityManager"))
    }
    private val ops by lazy { runCatching { service("appops", "com.android.internal.app.IAppOpsService") }.getOrNull() }
    private val int = Int::class.javaPrimitiveType
    private val bool = Boolean::class.javaPrimitiveType

    override fun setBlockChain(on: Boolean) {
        network.first.getMethod("setFirewallChainEnabled", int, bool).invoke(network.second, CHAIN, on)
    }

    override fun setBlocked(uid: Int, on: Boolean) {
        network.first.getMethod("setUidFirewallRule", int, int, int)
            .invoke(network.second, CHAIN, uid, if (on) RULE_DENY else RULE_DEFAULT)
    }

    override fun setMeteredBlocked(uid: Int, on: Boolean) {
        MeteredRoute.set(network.first, network.second, uid, on)
    }

    override fun opMode(code: Int, uid: Int, packageName: String): Int? = runCatching {
        val (type, target) = ops ?: return null
        type.getMethod("checkOperation", int, int, String::class.java).invoke(target, code, uid, packageName) as Int
    }.getOrNull()

    override fun services(): List<String>? = runCatching {
        val manager = Class.forName("android.app.ActivityManager").getMethod("getService").invoke(null)
        val found = Class.forName("android.app.IActivityManager").getMethod("getServices", int, int).invoke(manager, 1000, 0)
        val now = android.os.SystemClock.elapsedRealtime()
        (found as List<*>).filterIsInstance<android.app.ActivityManager.RunningServiceInfo>().filter { it.pid > 0 }.map {
            "S\t${it.service.packageName}\t${it.service.className}\t${it.pid}\t${if (it.foreground) 1 else 0}\t${now - it.activeSince}"
        }
    }.getOrNull()

    override fun loads(): List<String> {
        val page = Os.sysconf(OsConstants._SC_PAGESIZE)
        val rows = File("/proc").list().orEmpty().filter { it.first().isDigit() }.mapNotNull { pid ->
            // Proses bisa berakhir di tengah pembacaan.
            runCatching {
                val own = ProcReading.ownKb(File("/proc/$pid/statm").readText(), page) ?: return@mapNotNull null
                val ticks = ProcReading.ticks(File("/proc/$pid/stat").readText()) ?: return@mapNotNull null
                val name = File("/proc/$pid/cmdline").readText().substringBefore('\u0000').replace('\t', ' ')
                "P\t$pid\t${Os.stat("/proc/$pid").st_uid}\t$ticks\t$own\t$name"
            }.getOrNull()
        }
        val total = runCatching { ProcReading.total(File("/proc/stat").readText()) }.getOrNull()
        return listOf("C\t${total ?: ""}") + rows
    }

    private companion object {
        const val CHAIN = 9 // FIREWALL_CHAIN_OEM_DENY_3
        const val RULE_DEFAULT = 0
        const val RULE_DENY = 2
    }
}
