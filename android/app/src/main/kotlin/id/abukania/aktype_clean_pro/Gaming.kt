package id.abukania.aktype_clean_pro

import android.accessibilityservice.AccessibilityServiceInfo
import android.annotation.SuppressLint
import android.app.ActivityManager
import android.app.AppOpsManager
import android.app.WallpaperManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.VpnService
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** Mode Gaming untuk seluruh proses, dipakai bersama oleh layar aplikasi dan [GameService]. */
class Gaming private constructor(private val context: Context) {
    private val paths = Paths.of(context)
    private val packages = context.packageManager
    private val roles = PhoneRoles(context, paths.shizuku)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val listeners = LinkedHashSet<(GameStatus) -> Unit>()
    private val phone = AndroidGamePhone(context, roles)
    private val restoring = Mutex()
    private var job: Job? = null
    private var releaseAfter = false

    val store = GameStore(PreferenceKeys(context, "mode_gaming"))
    private val session = GameSession(phone, paths.access, store) { status ->
        if (status.phase == GamePhase.IDLE && status.report != null) unseen = status
        listeners.toList().forEach { it(status) }
    }
    private var unseen: GameStatus? = null

    /** Benar selama layar aplikasi ini terlihat. */
    var visible = false
        set(value) {
            field = value
            if (value) session.cameBack()
        }

    /** Hasil yang belum ditampilkan, sekali saja. */
    suspend fun finished(): GameStatus? {
        if (status.phase == GamePhase.PLAYING || status.phase == GamePhase.RESTORING) job?.join()
        return unseen.also { unseen = null }
    }

    fun resultView() = ResultView.of(visible, phone.atHome, Settings.canDrawOverlays(context))

    val status: GameStatus get() = session.status
    val active: Boolean get() = job?.isActive == true

    /** Pendengar baru langsung menerima keadaan sekarang. Hanya dari thread utama. */
    fun listen(listener: (GameStatus) -> Unit): AutoCloseable {
        listeners += listener
        listener(status)
        return AutoCloseable { listeners -= listener }
    }

    fun obstacle(): String? = when {
        active -> "Sesi lain masih berjalan"
        !phone.hasUsageAccess -> "Akses penggunaan belum diizinkan"
        !paths.access.isConfigured -> "Belum ada jalur pembersih yang aktif"
        else -> null
    }

    /** Null bila mulai. [activity] harus sedang tampil, supaya layanan boleh dijalankan. */
    fun start(activity: Context, packageName: String, withMode: Boolean, resume: Boolean): String? {
        obstacle()?.let { return it }
        if (!phone.isInstalled(packageName)) return "Game ini sudah tidak terpasang"
        val settings = store.settings(packageName)
        releaseAfter = false
        unseen = null
        job = scope.launch {
            restoring.withLock { session.run(packageName, settings, withMode, resume) }
            if (releaseAfter) paths.release()
        }
        activity.startForegroundService(Intent(activity, GameService::class.java))
        return null
    }

    fun end() = session.requestEnd()

    /** Benar bila sesi masih memakai jalurnya; jalur itu dilepas setelah sesi selesai. */
    fun releaseWhenDone(): Boolean {
        releaseAfter = active
        return active
    }

    fun recoverAtStart() {
        if (active || store.snapshot() == null) return
        scope.launch {
            paths.shizuku.awaitFirstBinder()
            recover(mayEnable = false)
        }
    }

    suspend fun recover(mayEnable: Boolean): String? = when {
        active -> "Sesi lain masih berjalan"
        else -> restoring.withLock { session.recover(mayEnable) }
    }

    suspend fun check(packageName: String): GameCheck = session.check(packageName)

    val inFront: Boolean get() = status.packageName?.let(phone::isInFront) == true

    fun battery() = phone.battery()

    fun label(packageName: String): String =
        info(packageName)?.let { AppReading.label(packages, it) } ?: packageName

    fun showsOverlay(packageName: String) = store.settings(packageName).overlay && Settings.canDrawOverlays(context)

    // Daftar untuk layar

    fun overview() = GameOverview(
        games = store.games.filter(phone::isInstalled).map { name ->
            val played = listOf(true, false).mapNotNull { store.report(name, it)?.startedMs }
            GameEntry(name, label(name), store.settings(name), played.maxOrNull())
        },
        usageAccess = phone.hasUsageAccess,
        shellReady = paths.access.isConfigured,
        overlayAllowed = Settings.canDrawOverlays(context),
        restoreProblem = session.restoreProblem,
    )

    fun choices(): List<GameApp> {
        val chosen = store.games.toSet()
        return launchable().map { it.shown(selected = it.packageName in chosen, fixed = false) }
            .sortedWith(compareByDescending(GameApp::isGame).thenBy { it.label.lowercase() })
    }

    /** Aplikasi bawaan HP tidak pernah ditutup, jadi hanya yang dijaga sejak awal yang ditampilkan. */
    fun keptApps(): List<GameApp> {
        val fixed = setOfNotNull(roles.dialer, roles.sms)
        val kept = store.kept
        val ordinary = launchable().filter { !it.isSystem }
        val others = (fixed + kept).mapNotNull(::info)
        return (others + ordinary).distinctBy { it.packageName }
            .map { it.shown(it.packageName in kept || it.packageName in fixed, it.packageName in fixed) }
            .sortedWith(compareByDescending(GameApp::fixed).thenBy { it.label.lowercase() })
    }

    private fun ApplicationInfo.shown(selected: Boolean, fixed: Boolean) = GameApp(
        packageName, AppReading.label(packages, this), category == ApplicationInfo.CATEGORY_GAME, selected, fixed,
    )

    private fun launchable(): List<ApplicationInfo> = packages
        .queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
        .map { it.activityInfo.applicationInfo }
        .distinctBy { it.packageName }
        .filter { it.packageName != context.packageName }

    private fun info(packageName: String) = runCatching { packages.getApplicationInfo(packageName, 0) }.getOrNull()

    companion object {
        @SuppressLint("StaticFieldLeak") // Hanya menyimpan konteks aplikasi.
        @Volatile private var shared: Gaming? = null

        fun of(context: Context): Gaming = shared ?: synchronized(this) {
            shared ?: Gaming(context.applicationContext).also { shared = it }
        }
    }
}

internal val ApplicationInfo.isSystem get() = flags and ApplicationInfo.FLAG_SYSTEM != 0

internal class PreferenceKeys(context: Context, name: String) : KeyStore {
    private val store = context.getSharedPreferences(name, Context.MODE_PRIVATE)
    override fun get(key: String): String? = store.getString(key, null)

    @SuppressLint("ApplySharedPref") // Harus sudah di disk sebelum HP diubah.
    override fun put(key: String, value: String?) = store.edit().putString(key, value).commit()
}

private class AndroidGamePhone(private val context: Context, private val roles: PhoneRoles) : GamePhone {
    private val packages = context.packageManager
    private val activity = context.getSystemService(ActivityManager::class.java)
    private val power = context.getSystemService(PowerManager::class.java)
    private val usage = context.getSystemService(UsageStatsManager::class.java)
    private val battery = BatteryInfo(context)
    private var front = FrontApps()
    private var newest = 0L
    private var arrived = 0L

    override val user = Process.myUid() / 100_000

    @Suppress("DEPRECATION") // Penggantinya baru ada di Android yang lebih baru.
    val hasUsageAccess: Boolean
        get() = context.getSystemService(AppOpsManager::class.java)
            .unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName) ==
            AppOpsManager.MODE_ALLOWED

    override fun wallMs() = System.currentTimeMillis()
    override fun elapsedMs() = SystemClock.elapsedRealtime()
    override fun freeRam() = ActivityManager.MemoryInfo().also(activity::getMemoryInfo).availMem
    override fun batterySaver() = power.isPowerSaveMode
    override suspend fun pause(ms: Long) = delay(ms)
    override fun isInstalled(packageName: String) = runCatching { packages.getApplicationInfo(packageName, 0) }.isSuccess

    override fun battery(): GameBattery = battery.now().let { GameBattery(it.percent, it.tenthsCelsius, it.plugged) }

    override fun guard(): GameGuard? {
        val reader = RoleReader().also(roles::addTo)
        reader.add("Shizuku") {
            // Pembuat Shizuku lain memakai izin yang sama.
            listOf(ShizukuGateway.MANAGER_PACKAGE) +
                runCatching { packages.getPermissionInfo(SHIZUKU_PERMISSION, 0).packageName }.getOrNull()
        }
        reader.add("Layanan aksesibilitas") {
            context.getSystemService(AccessibilityManager::class.java)
                .getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
                .map { it.resolveInfo?.serviceInfo?.packageName }
        }
        reader.add("Membaca notifikasi") {
            Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners").orEmpty()
                .split(':').map { it.substringBefore('/') }
        }
        reader.add("VPN yang aktif") { if (vpnActive()) vpnApps() else emptyList() }
        reader.add("Wallpaper hidup") { listOf(WallpaperManager.getInstance(context).wallpaperInfo?.packageName) }
        val found = reader.result()
        if (found.incomplete) return null
        val ordinary = packages.getInstalledApplications(0).map { it.packageName to it.isSystem }
            .filter { (name, system) ->
                GameRules.isOrdinary(name, system, packages.checkSignatures("android", name) == PackageManager.SIGNATURE_MATCH)
            }
            .mapTo(HashSet()) { (name, _) -> name }
        return GameGuard(ordinary, found.reasons.keys)
    }

    @Suppress("DEPRECATION") // VPN bisa berjalan tanpa menjadi jaringan utama.
    private fun vpnActive(): Boolean {
        val network = context.getSystemService(ConnectivityManager::class.java)
        return network.allNetworks.any {
            network.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true
        }
    }

    /** Android tidak menyebut pemilik VPN, jadi semua aplikasi VPN dijaga. */
    private fun vpnApps() = packages
        .queryIntentServices(Intent(VpnService.SERVICE_INTERFACE), PackageManager.MATCH_ALL)
        .map { it.serviceInfo?.packageName }

    override fun watch() {
        front = FrontApps()
        newest = System.currentTimeMillis()
        arrived = 0
    }

    private fun follow() {
        val events = usage.queryEvents(newest + 1, System.currentTimeMillis() + 1) ?: return
        val event = UsageEvents.Event()
        while (events.getNextEvent(event)) {
            newest = maxOf(newest, event.timeStamp)
            val name = event.packageName ?: continue
            if (event.eventType == NOTIFICATION && GameRules.isMessage(name, context.packageName)) arrived++
            front.add(event.eventType, name, event.className)
        }
    }

    override fun isInFront(packageName: String): Boolean {
        follow()
        return packageName in front
    }

    override fun notifications(): Long? = arrived

    val atHome: Boolean
        get() = packages.resolveActivity(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), PackageManager.MATCH_DEFAULT_ONLY,
        )?.activityInfo?.packageName?.let(::isInFront) == true

    private companion object {
        const val SHIZUKU_PERMISSION = "moe.shizuku.manager.permission.API_V23"

        /** `UsageEvents.Event.NOTIFICATION_INTERRUPTION`. */
        const val NOTIFICATION = 12
    }
}
