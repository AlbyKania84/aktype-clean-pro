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

    override fun facts(packageName: String): AppFacts? {
        val installed = info(packageName, 0)
        val app = installed ?: info(packageName, PackageManager.MATCH_UNINSTALLED_PACKAGES) ?: return null
        return facts(app, installed != null, roles())
    }

    override fun label(packageName: String): String = AppReading.name(packageName) {
        info(packageName, PackageManager.MATCH_UNINSTALLED_PACKAGES)?.loadLabel(packages)
    }

    suspend fun remove(packages: List<String>, consented: List<String>) = changer.remove(packages, consented.toSet())

    suspend fun restore(packages: List<String>) = changer.restore(packages)

    suspend fun apps(): ManagedApps = withContext(Dispatchers.IO) {
        val roles = roles()
        // Tanpa MATCH_UNINSTALLED_PACKAGES, Android sendiri yang menentukan mana yang terpasang.
        // Tanda FLAG_INSTALLED tidak dipakai karena bisa keliru pada paket yang sudah dihapus.
        val present = packages.getInstalledApplications(0)
        val installed = present.mapTo(HashSet()) { it.packageName }
        val removed = packages.getInstalledApplications(PackageManager.MATCH_UNINSTALLED_PACKAGES)
            // Aplikasi pengguna yang sudah dicopot tidak bisa dipulihkan dari sini.
            .filter { it.packageName !in installed && it.isSystem }
        val found = present + removed
        val labels = found.associate { it.packageName to AppReading.label(packages, it) }
        val measured = hasUsageAccess()
        val slots = Semaphore(4)
        val apps = coroutineScope {
            found.map { app ->
                async {
                    slots.withPermit {
                        val here = app.packageName in installed
                        AppReading.orBroken(app, { read(it, here, measured, roles, labels, installed) }) {
                            broken(it, here, labels)
                        }
                    }
                }
            }.awaitAll()
        }
        ManagedApps(apps.sortedBy { it.label.lowercase() }, SafetyList.DATE, list.size.toLong())
    }

    private fun read(
        app: ApplicationInfo,
        here: Boolean,
        measured: Boolean,
        roles: Roles,
        labels: Map<String, String>,
        installed: Set<String>,
    ): ManagedApp {
        val listed = list[app.packageName]
        val facts = facts(app, here, roles)
        val size = if (measured && here) AppReading.size(stats, app) else null
        return ManagedApp(
            packageName = app.packageName,
            label = labels.getValue(app.packageName),
            installed = here,
            system = app.isSystem,
            updated = app.flags and ApplicationInfo.FLAG_UPDATED_SYSTEM_APP != 0,
            enabled = app.enabled,
            risk = list.risk(app.packageName),
            description = listed?.description.orEmpty(),
            neededBy = listed?.neededBy.orEmpty().filter { it in installed }.map { labels[it] ?: it },
            needsOwnConsent = AppRules.needsOwnConsent(facts, list),
            locked = AppRules.locked(facts, list) { it in installed },
            sizeBytes = size?.let { it.appBytes + it.dataBytes },
            dataBytes = size?.dataBytes,
            sizeUnread = measured && here && size == null,
        )
    }

    /** Aplikasi yang keterangannya gagal dibaca tetap tampil, tetapi terkunci. */
    private fun broken(app: ApplicationInfo, here: Boolean, labels: Map<String, String>) = ManagedApp(
        packageName = app.packageName,
        label = labels[app.packageName] ?: app.packageName,
        installed = here,
        system = app.isSystem,
        updated = false,
        enabled = true,
        risk = AppRisk.UNKNOWN,
        description = "",
        neededBy = emptyList(),
        needsOwnConsent = true,
        locked = "Keterangan aplikasi ini tidak terbaca",
        sizeUnread = here,
    )

    fun icon(packageName: String): ByteArray? {
        return runCatching {
            val app = info(packageName, PackageManager.MATCH_UNINSTALLED_PACKAGES) ?: return null
            val bitmap = Bitmap.createBitmap(ICON_PX, ICON_PX, Bitmap.Config.ARGB_8888)
            app.loadIcon(packages).apply {
                setBounds(0, 0, ICON_PX, ICON_PX)
                draw(Canvas(bitmap))
            }
            ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
        }.getOrNull()
    }

    private fun info(packageName: String, flags: Int): ApplicationInfo? = try {
        packages.getApplicationInfo(packageName, flags)
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    private fun facts(app: ApplicationInfo, installed: Boolean, roles: Roles) = AppFacts(
        app.packageName, installed, app.isSystem, app.uid, roles.reasons[app.packageName], roles.incomplete,
    )

    /** [incomplete] benar bila sebagian peran gagal dibaca, sehingga semua perlu persetujuan sendiri. */
    private class Roles(val reasons: Map<String, String>, val incomplete: Boolean)

    /** Aplikasi yang sedang dipakai Android, dengan alasannya. */
    private fun roles(): Roles {
        val reasons = HashMap<String, String>()
        var incomplete = false
        fun add(reason: String, find: () -> List<String?>) {
            try {
                find().filterNotNull().filter { it.isNotEmpty() }.forEach { reasons.putIfAbsent(it, reason) }
            } catch (_: Exception) {
                incomplete = true
            }
        }
        fun handler(intent: Intent) =
            listOf(packages.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo?.packageName)

        reasons[context.packageName] = "Aplikasi ini sendiri"
        add("Dipakai sebagai jalur aplikasi ini") {
            if (shizuku.isConfigured) listOf(ShizukuGateway.MANAGER_PACKAGE) else emptyList()
        }
        add("Peluncur (layar utama) yang sedang dipakai") {
            handler(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME))
        }
        add("Keyboard yang sedang dipakai") {
            val keyboard = Settings.Secure.getString(context.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)
            listOf(keyboard?.substringBefore('/'))
        }
        add("WebView yang sedang dipakai") { listOf(WebView.getCurrentWebViewPackage()?.packageName) }
        add("Aplikasi telepon bawaan") {
            listOf(context.getSystemService(TelecomManager::class.java)?.defaultDialerPackage)
        }
        add("Aplikasi SMS bawaan") { listOf(Telephony.Sms.getDefaultSmsPackage(context)) }
        add("Pemasang aplikasi") {
            handler(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(Uri.parse("content://paket/a.apk"), "application/vnd.android.package-archive"),
            )
        }
        add("Admin perangkat yang aktif") {
            context.getSystemService(DevicePolicyManager::class.java)?.activeAdmins.orEmpty().map { it?.packageName }
        }
        add("Modul inti Android") { packages.getInstalledModules(0).map { it?.packageName } }
        return Roles(reasons, incomplete)
    }

    private val ApplicationInfo.isSystem get() = flags and ApplicationInfo.FLAG_SYSTEM != 0

    private companion object {
        const val ICON_PX = 108
    }
}
