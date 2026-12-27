package id.abukania.aktype_clean_pro

import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Process
import android.provider.AlarmClock
import android.provider.Settings
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

/** Izin aplikasi dan Aplikasi berjalan. [guard] membaca alasan aplikasi yang tidak boleh dimatikan. */
class AppControl(
    private val context: Context,
    private val paths: Paths,
    private val guard: () -> (ApplicationInfo) -> String?,
) {
    private val packages = context.packageManager
    private val store = context.getSharedPreferences("izin_aplikasi", Context.MODE_PRIVATE)
    private val roles = PhoneRoles(context, paths.shizuku)
    private val user = Process.myUid() / PhoneShell.PER_USER
    private val turn = Mutex()

    /** Hanya HP Xiaomi, Redmi, dan POCO yang memakai nomor ini. */
    private val hasMakerSwitch = Build.MANUFACTURER.equals("xiaomi", ignoreCase = true)

    @Volatile private var makerWorks = false

    // Pilihan pengguna

    private var wanted: Map<String, NetworkMode>
        get() = store.getStringSet(NETWORK, null).orEmpty().mapNotNull { row ->
            val mode = NetworkMode.entries.firstOrNull { it.name == row.substringAfter('=') } ?: return@mapNotNull null
            row.substringBefore('=') to mode
        }.toMap()
        set(value) = store.edit().putStringSet(NETWORK, value.mapTo(HashSet()) { "${it.key}=${it.value.name}" }).apply()

    private var hidden: Set<String>
        get() = store.getStringSet(HIDDEN, null).orEmpty().toSet()
        set(value) = store.edit().putStringSet(HIDDEN, value).apply()

    private fun info(packageName: String): ApplicationInfo? = try {
        packages.getApplicationInfo(packageName, 0)
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    private fun label(app: ApplicationInfo) = AppReading.label(packages, app)
    private fun sharing(app: ApplicationInfo) = packages.getPackagesForUid(app.uid).orEmpty().toList()

    private class Read(val rules: NetRules?, val starts: Map<String, List<Int?>>)

    suspend fun overview(startedByUser: Boolean): AccessOverview = withContext(Dispatchers.IO) {
        val apps = packages.getInstalledApplications(0)
        var problem: String? = null
        var reapplied = 0
        val read = try {
            paths.access.use(mayEnable = startedByUser) { shell ->
                val starts = shell.startStates(user, apps.map { "${it.packageName}\t${it.uid}" }).associate { row ->
                    val f = row.split('\t')
                    f[0] to listOf(f[1].toIntOrNull(), f[2].toIntOrNull())
                }
                // Jalurnya sudah tersambung, jadi pilihan yang hilang langsung dipasang lagi.
                val rules = NetRules.parse(shell.networkRules())
                val lost = rules?.let { AccessRules.lost(wanted, uids(apps), it) }.orEmpty()
                reapplied = lost.count { shell.setNetwork(user, it, uids(apps).getValue(it), wanted.getValue(it).ordinal).isEmpty() }
                val now = if (reapplied > 0) NetRules.parse(shell.networkRules()) else rules
                if (now != null && AccessRules.lost(wanted, uids(apps), now).isEmpty()) markBoot()
                Read(now, starts)
            }
        } catch (e: IOException) {
            problem = e.message
            null
        }
        makerWorks = hasMakerSwitch && read?.starts.orEmpty().values.any { it[0] != null }
        hidden = hidden.filterTo(HashSet()) { info(it)?.enabled == false }
        val here = hidden
        val lock = guard()
        val choices = wanted
        val clocks = packages.queryIntentActivities(Intent(AlarmClock.ACTION_SHOW_ALARMS), 0)
            .mapTo(HashSet()) { it.activityInfo.packageName }
        val dialer = runCatching { roles.dialer }.getOrNull()
        val sms = runCatching { roles.sms }.getOrNull()
        val launchable = packages.queryIntentActivities(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), PackageManager.MATCH_DISABLED_COMPONENTS,
        ).mapTo(HashSet()) { it.activityInfo.packageName }
        val rows = apps.map { app ->
            val name = app.packageName
            AppAccess(
                packageName = name,
                label = label(app),
                system = app.isSystem,
                launchable = name in launchable,
                enabled = app.enabled,
                hiddenHere = name in here,
                startAllowed = read?.starts?.get(name)?.get(if (makerWorks) 0 else 1)?.let(PhoneShell::isAllowed),
                startLocked = AccessRules.always(name, app.uid),
                warning = AccessRules.warning(name, dialer, sms, clocks),
                network = read?.rules?.mode(app.uid),
                wantedNetwork = choices[name],
                networkLocked = AccessRules.networkProblem(name, app.uid, sharing(app)),
                hideLocked = lock(app),
            )
        }
        AccessOverview(
            apps = rows.sortedBy { it.label.lowercase() },
            startKind = if (makerWorks) StartKind.MAKER else StartKind.BACKGROUND,
            asleep = read == null,
            lostNetwork = when {
                read?.rules != null -> AccessRules.lost(choices, uids(apps), read.rules).size.toLong()
                // Tanpa jalur pun ketahuan bahwa HP sudah dinyalakan ulang.
                store.getInt(BOOT, 0) != boots() -> choices.keys.count { it in uids(apps) }.toLong()
                else -> 0
            },
            reapplied = reapplied.toLong(),
            networkProblem = when {
                Build.VERSION.SDK_INT < PhoneShell.NETWORK_SDK -> "Pembatasan jaringan butuh Android 13 atau lebih baru"
                read != null && read.rules == null -> "HP ini tidak membuka daftar aturan jaringannya"
                else -> null
            },
            problem = problem,
        )
    }

    private fun uids(apps: List<ApplicationInfo>) = apps.associate { it.packageName to it.uid }
    private fun markBoot() = store.edit().putInt(BOOT, boots()).apply()
    private fun boots() = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, 0)

    private suspend fun change(packageName: String, act: suspend (ApplicationInfo) -> String?): String? = turn.withLock {
        withContext(Dispatchers.IO) { info(packageName)?.let { act(it) } ?: if (info(packageName) == null) GONE else null }
    }

    suspend fun setStart(packageName: String, allowed: Boolean): String? = change(packageName) { app ->
        paths.access.use { it.setStart(user, packageName, app.uid, makerWorks, allowed) }.ifEmpty { null }
    }

    suspend fun setNetwork(packageName: String, mode: NetworkMode): String? = change(packageName) { app ->
        AccessRules.networkProblem(packageName, app.uid, sharing(app))?.let { return@change it }
        val problem = paths.access.use { it.setNetwork(user, packageName, app.uid, mode.ordinal) }.ifEmpty { null }
        if (problem == null) {
            wanted = if (mode == NetworkMode.FREE) wanted - packageName else wanted + (packageName to mode)
            // Pilihan lain yang masih hilang tetap harus dilaporkan.
            if (wanted.size <= 1) markBoot()
        }
        problem
    }

    suspend fun reapply(): String? = turn.withLock {
        withContext(Dispatchers.IO) {
            paths.access.use { shell ->
                val problems = wanted.mapNotNull { (name, mode) ->
                    val app = info(name) ?: return@mapNotNull null
                    shell.setNetwork(user, name, app.uid, mode.ordinal).ifEmpty { null }?.let { "${label(app)}: $it" }
                }
                if (problems.isEmpty()) markBoot()
                problems.joinToString("\n").ifEmpty { null }
            }
        }
    }

    suspend fun setHidden(packageName: String, hide: Boolean): String? = change(packageName) { app ->
        // Perannya bisa berubah sejak daftarnya dibaca.
        if (hide) guard()(app)?.let { return@change it }
        // Yang sudah nonaktif dari tempat lain tidak diakui sebagai milik aplikasi ini.
        if (app.enabled != hide) return@change null
        // Dicatat lebih dulu, supaya tetap bisa ditampilkan lagi bila aplikasi ini terhenti di tengah.
        if (hide) hidden = hidden + packageName
        val reply = try {
            paths.access.use { it.setAppEnabled(user, packageName, app.uid, !hide) }
        } finally {
            if (info(packageName)?.enabled != false) hidden = hidden - packageName
        }
        if (settled(packageName, enabled = !hide)) {
            hidden = if (hide) hidden + packageName else hidden - packageName
            null
        } else {
            reply.ifEmpty { if (hide) "Android tidak menonaktifkannya" else "Android belum mengaktifkannya lagi" }
        }
    }

    private suspend fun settled(packageName: String, enabled: Boolean): Boolean {
        repeat(10) {
            if (info(packageName)?.enabled == enabled) return true
            delay(100)
        }
        return false
    }

    suspend fun showAll(): String? = hidden.mapNotNull { name ->
        setHidden(name, false)?.takeIf { it != GONE }?.let { "${info(name)?.let(::label) ?: name}: $it" }
    }.joinToString("\n").ifEmpty { null }

    suspend fun openHidden(activity: Context, packageName: String): String? {
        setHidden(packageName, false)?.let { return it }
        repeat(10) {
            val open = packages.getLaunchIntentForPackage(packageName)
            if (open != null && start(activity, open)) return null
            delay(200)
        }
        return "Sudah ditampilkan lagi, tetapi aplikasinya tidak bisa dibuka dari sini"
    }

    private fun start(activity: Context, intent: Intent): Boolean = try {
        activity.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }

    fun openStartPage(activity: Context): Boolean = startPages.any { (owner, page) ->
        start(activity, Intent().setComponent(ComponentName(owner, page)))
    }

    // Aplikasi berjalan

    private var last: LoadSample? = null
    private val loads = LoadRules { uid -> packages.getPackagesForUid(uid).orEmpty().toList() }
    private var locks: Pair<Long, (ApplicationInfo) -> String?>? = null

    suspend fun loads(startedByUser: Boolean): LoadOverview = turn.withLock {
        withContext(Dispatchers.IO) {
            val stopped = prevented.mapNotNull { (name, _) -> info(name)?.let { PreventedApp(name, label(it)) } }
            val memory = ActivityManager.MemoryInfo()
                .also(context.getSystemService(ActivityManager::class.java)::getMemoryInfo)
            val sample = try {
                LoadSample.parse(paths.access.use(mayEnable = startedByUser) { it.systemLoad() })
            } catch (e: IOException) {
                last = null
                return@withContext LoadOverview(memory.totalMem, memory.availMem, emptyList(), true, stopped, e.message)
            }
            val before = last
            last = sample
            // Perannya jarang berubah dan mahal dibaca tiap tiga detik.
            val now = System.nanoTime() / 1_000_000
            val lock = locks?.takeIf { now - it.first < 60_000 } ?: (now to guard()).also { locks = it }
            val apps = loads.group(sample, before).map { group ->
                val app = info(group.packageName)
                val inner = group.packageName == LoadRules.SYSTEM
                AppLoad(
                    packageName = group.packageName,
                    label = if (inner) "Sistem Android" else app?.let(::label) ?: group.packageName,
                    system = app?.isSystem ?: true,
                    ownBytes = group.ownKb * 1024,
                    processes = group.processes.toLong(),
                    services = group.services?.map { ServiceLoad(it.name, it.foreground, it.sinceMs) },
                    cpuPercent = group.cpu,
                    stopLocked = if (inner || app == null) "Bagian inti Android" else lock.second(app),
                )
            }
            LoadOverview(memory.totalMem, memory.availMem, apps, false, stopped, null)
        }
    }

    /** Keadaan sebelum dicegah, dicatat sebelum ada yang diubah supaya selalu bisa dikembalikan. */
    private var prevented: Map<String, PriorStart>
        get() = store.getStringSet(PREVENTED, null).orEmpty().mapNotNull { row ->
            PriorStart.parse(row.substringAfter('='))?.let { row.substringBefore('=') to it }
        }.toMap().toSortedMap()
        set(value) = store.edit().putStringSet(PREVENTED, value.mapTo(HashSet()) { "${it.key}=${it.value.line()}" }).apply()

    /** Dengan [forGood], pemicu menyalanya dimatikan dulu. */
    suspend fun stop(packageName: String, forGood: Boolean): StopReport = turn.withLock {
        withContext(Dispatchers.IO) {
            val app = info(packageName) ?: return@withContext StopReport(StopOutcome.FAILED, emptyList(), GONE)
            guard()(app)?.let { return@withContext StopReport(StopOutcome.FAILED, emptyList(), it) }
            paths.access.use { shell ->
                val stay = StayStopped(shell, user, Thread::sleep)
                val unapplied = if (!forGood) emptyList() else {
                    val prior = prevented[packageName]
                        ?: stay.prior(packageName, app.uid, hasMakerSwitch).also { prevented = prevented + (packageName to it) }
                    stay.prevent(packageName, app.uid, prior)
                }
                when (val reply = stay.stop(packageName, app.uid)) {
                    "" -> StopReport(StopOutcome.STOPPED, unapplied, null)
                    PhoneShell.RESTARTED -> StopReport(StopOutcome.RESTARTED, unapplied, null)
                    else -> StopReport(StopOutcome.FAILED, unapplied, reply)
                }
            }
        }
    }

    suspend fun allowRestart(packageName: String): String? = change(packageName) { app ->
        val prior = prevented[packageName] ?: return@change null
        val left = paths.access.use { StayStopped(it, user, Thread::sleep).undo(packageName, app.uid, prior) }
        if (left.isEmpty()) prevented = prevented - packageName
        left.joinToString("\n").ifEmpty { null }
    }

    private companion object {
        const val NETWORK = "jaringan"
        const val HIDDEN = "tersembunyi"
        const val PREVENTED = "dicegah"
        const val BOOT = "nyala_ke"
        const val GONE = "Aplikasinya sudah tidak terpasang"

        /** Halaman autostart atau baterai buatan pembuat HP. */
        val startPages = listOf(
            "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity",
            "com.samsung.android.lool" to "com.samsung.android.sm.battery.ui.BatteryActivity",
            "com.samsung.android.lool" to "com.samsung.android.sm.ui.battery.BatteryActivity",
            "com.coloros.safecenter" to "com.coloros.safecenter.startupapp.StartupAppListActivity",
            "com.oplus.safecenter" to "com.oplus.safecenter.startupapp.view.StartupAppListActivity",
            "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
            "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
        )
    }
}
