package id.abukania.aktype_clean_pro

import android.app.admin.DevicePolicyManager
import android.app.usage.StorageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Process
import android.provider.Settings
import android.provider.Telephony
import android.telecom.TelecomManager
import android.webkit.WebView
import java.io.ByteArrayOutputStream
import java.io.IOException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext

/** Daftar aplikasi untuk layar Manajer aplikasi. */
class AppManager(
    private val context: Context,
    paths: Paths,
    safety: Safety,
    private val hasUsageAccess: () -> Boolean,
    onProgress: (AnalyzeProgress) -> Unit,
) : AppDevice {
    private val packages = context.packageManager
    private val stats = context.getSystemService(StorageStatsManager::class.java)
    private val shizuku = paths.shizuku
    private val list by lazy {
        val text = runCatching {
            context.resources.openRawResource(R.raw.uad_lists).bufferedReader().use { it.readText() }
        }
        SafetyList.parse(text.getOrDefault(""))
    }
    private val changer = AppChanger(
        this, { list }, paths.access, safety.gate, safety.remover, safety.history, safety.turn,
    ) { done, total -> onProgress(AnalyzeProgress(AnalyzePhase.MANAGE, done.toLong(), total.toLong())) }

    override val user = Process.myUid() / 100_000

    override fun facts(packageName: String): AppFacts? = info(packageName)?.let { facts(it, roles()) }

    override fun label(packageName: String): String =
        info(packageName)?.loadLabel(packages)?.toString() ?: packageName

    suspend fun remove(packages: List<String>, consented: List<String>) = changer.remove(packages, consented.toSet())

    suspend fun restore(packages: List<String>) = changer.restore(packages)

    suspend fun apps(): ManagedApps = withContext(Dispatchers.IO) {
        val roles = roles()
        val found = packages.getInstalledApplications(PackageManager.MATCH_UNINSTALLED_PACKAGES)
            // Aplikasi pengguna yang sudah dicopot tidak bisa dipulihkan dari sini.
            .filter { it.isInstalled || it.isSystem }
        val labels = found.associate { it.packageName to it.loadLabel(packages).toString() }
        val installed = found.filter { it.isInstalled }.mapTo(HashSet()) { it.packageName }
        val measured = hasUsageAccess()
        val slots = Semaphore(4)
        val apps = coroutineScope {
            found.map { app ->
                async {
                    slots.withPermit {
                        val listed = list[app.packageName]
                        val risk = list.risk(app.packageName)
                        val size = if (measured && app.isInstalled) size(app) else null
                        ManagedApp(
                            packageName = app.packageName,
                            label = labels.getValue(app.packageName),
                            installed = app.isInstalled,
                            system = app.isSystem,
                            updated = app.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP != 0,
                            enabled = app.enabled,
                            risk = risk,
                            description = listed?.description.orEmpty(),
                            neededBy = listed?.neededBy.orEmpty().filter { it in installed }.map { labels[it] ?: it },
                            needsOwnConsent = AppRules.needsOwnConsent(risk, app.isSystem),
                            locked = AppRules.locked(facts(app, roles), list) { it in installed },
                            sizeBytes = size?.first,
                            dataBytes = size?.second,
                        )
                    }
                }
            }.awaitAll()
        }
        ManagedApps(apps.sortedBy { it.label.lowercase() }, SafetyList.DATE, list.size.toLong())
    }

    fun icon(packageName: String): ByteArray? {
        val app = info(packageName) ?: return null
        return runCatching {
            val bitmap = Bitmap.createBitmap(ICON_PX, ICON_PX, Bitmap.Config.ARGB_8888)
            app.loadIcon(packages).apply {
                setBounds(0, 0, ICON_PX, ICON_PX)
                draw(Canvas(bitmap))
            }
            ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
        }.getOrNull()
    }

    /** Ukuran seluruhnya, dan bagian data beserta cache. */
    private fun size(app: ApplicationInfo): Pair<Long, Long>? = try {
        val usage = stats.queryStatsForPackage(app.storageUuid, app.packageName, Process.myUserHandle())
        usage.appBytes + usage.dataBytes to usage.dataBytes
    } catch (_: PackageManager.NameNotFoundException) {
        null
    } catch (_: IOException) {
        null
    }

    private fun info(packageName: String): ApplicationInfo? = try {
        packages.getApplicationInfo(packageName, PackageManager.MATCH_UNINSTALLED_PACKAGES)
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    private fun facts(app: ApplicationInfo, roles: Map<String, String>) =
        AppFacts(app.packageName, app.isInstalled, app.isSystem, app.uid, roles[app.packageName])

    /** Aplikasi yang sedang dipakai Android, dengan alasannya. */
    private fun roles(): Map<String, String> = buildMap {
        fun add(packageName: String?, reason: String) {
            if (!packageName.isNullOrEmpty()) putIfAbsent(packageName, reason)
        }
        fun handler(intent: Intent) =
            packages.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo?.packageName

        add(context.packageName, "Aplikasi ini sendiri")
        if (shizuku.isConfigured) add(ShizukuGateway.MANAGER_PACKAGE, "Dipakai sebagai jalur aplikasi ini")
        add(handler(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)), "Peluncur (layar utama) yang sedang dipakai")
        val keyboard = Settings.Secure.getString(context.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)
        add(keyboard?.substringBefore('/'), "Keyboard yang sedang dipakai")
        add(runCatching { WebView.getCurrentWebViewPackage() }.getOrNull()?.packageName, "WebView yang sedang dipakai")
        add(
            runCatching { context.getSystemService(TelecomManager::class.java)?.defaultDialerPackage }.getOrNull(),
            "Aplikasi telepon bawaan",
        )
        add(runCatching { Telephony.Sms.getDefaultSmsPackage(context) }.getOrNull(), "Aplikasi SMS bawaan")
        add(
            handler(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(Uri.parse("content://paket/a.apk"), "application/vnd.android.package-archive"),
            ),
            "Pemasang aplikasi",
        )
        context.getSystemService(DevicePolicyManager::class.java)?.activeAdmins.orEmpty()
            .forEach { add(it.packageName, "Admin perangkat yang aktif") }
        runCatching { packages.getInstalledModules(0) }.getOrDefault(emptyList())
            .forEach { add(it.packageName, "Modul inti Android") }
    }

    private val ApplicationInfo.isInstalled get() = flags and ApplicationInfo.FLAG_INSTALLED != 0
    private val ApplicationInfo.isSystem get() = flags and ApplicationInfo.FLAG_SYSTEM != 0

    private companion object {
        const val ICON_PX = 108
    }
}
