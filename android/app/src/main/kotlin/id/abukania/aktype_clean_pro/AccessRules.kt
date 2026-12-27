package id.abukania.aktype_clean_pro

/** Pengaman Izin aplikasi dan Aplikasi berjalan. Tanpa ketergantungan Android. */
object AccessRules {
    private val network = setOf(
        "com.android.networkstack", "com.google.android.networkstack", "com.android.vpndialogs",
        "com.android.captiveportallogin", "com.google.android.captiveportallogin", "com.android.providers.downloads",
    )
    private const val FIRST_APP_UID = 10_000

    /** Null bila tidak dilindungi dari nama dan identitasnya saja. */
    fun always(packageName: String, uid: Int): String? = when {
        packageName == BuildConfig.APPLICATION_ID -> "Aplikasi ini sendiri"
        packageName == ShizukuGateway.MANAGER_PACKAGE -> "Dipakai sebagai jalur aplikasi ini"
        packageName in network || ".networkstack" in packageName -> "Komponen jaringan Android"
        uid % PhoneShell.PER_USER < FIRST_APP_UID -> "Berbagi identitas dengan sistem Android"
        else -> AppRules.always(packageName)
    }

    /** Aturan jaringan berlaku per identitas, jadi yang berbagi identitas ikut terkena. */
    fun networkProblem(packageName: String, uid: Int, sharing: List<String>): String? =
        always(packageName, uid) ?: (sharing - packageName).ifEmpty { null }
            ?.let { "Berbagi identitas dengan ${it.first()}, jadi aplikasi itu ikut terkena" }

    /** Pilihan tersimpan yang sekarang tidak berlaku. Aplikasi yang sudah dicopot dilewati. */
    fun lost(wanted: Map<String, NetworkMode>, uids: Map<String, Int>, rules: NetRules): Set<String> =
        wanted.filter { (name, mode) -> uids[name]?.let { rules.mode(it) != mode } ?: false }.keys

    private val messengers = setOf(
        "com.whatsapp", "com.whatsapp.w4b", "org.telegram.messenger", "org.thoughtcrime.securesms", "com.facebook.orca",
        "jp.naver.line.android", "com.discord", "com.google.android.apps.messaging", "com.google.android.gm",
        "com.instagram.android", "com.gojek.app", "com.grabtaxi.passenger",
    )

    fun warning(packageName: String, dialer: String?, sms: String?, clocks: Set<String>): String? = when (packageName) {
        dialer -> "Telepon masuk bisa terlewat"
        sms -> "SMS bisa terlambat masuk"
        in clocks -> "Alarm bisa tidak berbunyi"
        in messengers -> "Pesan bisa terlambat masuk"
        else -> null
    }
}

class ServiceRow(val packageName: String, val name: String, val foreground: Boolean, val sinceMs: Long)

/** Satu pembacaan beban. */
class LoadSample(
    val total: Long?,
    val processes: List<Process>,
    val services: List<ServiceRow>?,
    val packages: Map<Int, List<String>>,
) {
    class Process(val pid: Int, val uid: Int, val ticks: Long, val ownKb: Long, val name: String)

    companion object {
        fun parse(lines: List<String>): LoadSample {
            var total: Long? = null
            val processes = ArrayList<Process>()
            val services = ArrayList<ServiceRow>()
            val packages = HashMap<Int, List<String>>()
            var servicesRead = true
            for (line in lines) {
                val f = line.split('\t')
                when (f[0]) {
                    "C" -> total = f[1].toLongOrNull()
                    "P" -> processes += Process(f[1].toInt(), f[2].toInt(), f[3].toLong(), f[4].toLong(), f[5])
                    "S" -> services += ServiceRow(f[1], f[2], f[4] == "1", f[5].toLong())
                    "N" -> servicesRead = false
                    "M" -> packages[f[1].toInt()] = f[2].split(',').filter { it.isNotEmpty() }
                }
            }
            return LoadSample(total, processes, services.takeIf { servicesRead }, packages)
        }
    }
}

class GroupedLoad(val packageName: String, val ownKb: Long, val cpu: Double?, val services: List<ServiceRow>?, val processes: Int)

/** Menggabungkan proses per aplikasi. [packagesOf] membaca paket milik satu identitas. */
class LoadRules(private val packagesOf: (Int) -> List<String>) {
    fun group(now: LoadSample, before: LoadSample?): List<GroupedLoad> {
        val old = before?.processes.orEmpty().associateBy { it.pid }
        val passed = before?.total?.let { then -> now.total?.minus(then) }?.takeIf { it > 0 }
        val services = now.services?.groupBy { it.packageName }
        return now.processes.groupBy { owner(it, now) }.map { (name, group) ->
            val used = group.sumOf { p ->
                val then = old[p.pid]?.takeIf { it.name == p.name && it.uid == p.uid }
                // Proses baru belum punya selisih yang bisa dihitung.
                if (then == null) 0L else (p.ticks - then.ticks).coerceAtLeast(0)
            }
            GroupedLoad(
                name, group.sumOf { it.ownKb }, passed?.let { used * 100.0 / it },
                if (name == SYSTEM || services == null) null else services[name].orEmpty(), group.size,
            )
        }
    }

    private fun owner(process: LoadSample.Process, sample: LoadSample): String {
        val app = process.uid % PhoneShell.PER_USER
        if (app < 10_000) return SYSTEM
        val known = sample.packages[process.pid].orEmpty().ifEmpty { packagesOf(process.uid) }
        return process.name.substringBefore(':').takeIf { it in known } ?: known.firstOrNull() ?: SYSTEM
    }

    companion object {
        const val SYSTEM = "android"
    }
}
