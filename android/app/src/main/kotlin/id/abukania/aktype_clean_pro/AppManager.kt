package id.abukania.aktype_clean_pro

import android.app.usage.StorageStatsManager
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Process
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
    private val inUse = PhoneRoles(context, paths.shizuku)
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
        return facts(app, installed != null, inUse.read())
    }

    override fun label(packageName: String): String = AppReading.name(packageName) {
        info(packageName, PackageManager.MATCH_UNINSTALLED_PACKAGES)?.loadLabel(packages)
    }

    /** Alasan sebuah aplikasi tidak boleh dimatikan. Peran bawaannya dibaca sekali untuk semua. */
    fun guard(): (ApplicationInfo) -> String? {
        val roles = inUse.read()
        val installed = packages.getInstalledApplications(0).mapTo(HashSet()) { it.packageName }
        return { app ->
            AccessRules.always(app.packageName, app.uid)
                ?: AppRules.locked(facts(app, true, roles), list) { it in installed }
                ?: "Peran aplikasi di HP ini tidak terbaca lengkap".takeIf { app.isSystem && roles.incomplete }
        }
    }

    /** Alasan paket ini tidak boleh diutak-atik dari Terminal. Null bila tidak dikunci atau tidak ada. */
    fun danger(packageName: String): String? {
        AppRules.always(packageName)?.let { return it }
        return AppRules.locked(facts(packageName) ?: return null, list) { info(it, 0) != null }
    }

    suspend fun remove(packages: List<String>, consented: List<String>) = changer.remove(packages, consented.toSet())

    suspend fun restore(packages: List<String>) = changer.restore(packages)

    suspend fun apps(): ManagedApps = withContext(Dispatchers.IO) {
        val roles = inUse.read()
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

    private companion object {
        const val ICON_PX = 108
    }
}
