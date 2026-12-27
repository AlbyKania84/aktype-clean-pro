package id.abukania.aktype_clean_pro

import org.json.JSONException
import org.json.JSONObject

/** Satu paket di daftar UAD-NG. Penjelasannya ditampilkan apa adanya. */
class ListedApp(val risk: AppRisk, val description: String, val neededBy: List<String>)

/**
 * Daftar Universal Android Debloater NG, berkas terpisah berlisensi GPL-3.0 di `res/raw`.
 * Diambil dari commit 3ad76093ac019a39a71a0bb36c34fcd348031762. Tidak pernah diunduh saat berjalan.
 */
class SafetyList private constructor(private val apps: Map<String, ListedApp>) {
    val size get() = apps.size

    operator fun get(packageName: String): ListedApp? = apps[packageName]

    /** Paket yang tidak ada di daftar tidak pernah disebut aman. */
    fun risk(packageName: String): AppRisk {
        val listed = apps[packageName]?.risk ?: return AppRisk.UNKNOWN
        return if (packageName in AppRules.raised && listed < AppRisk.RISKY) AppRisk.RISKY else listed
    }

    companion object {
        const val DATE = "2026-12-23"
        const val SHA256 = "bf4afd3107a6fe3c8dcce4835b563dcc9a7257b962cb0c9a8b75aad1749a3015"

        /** Daftar yang rusak menjadi kosong, sehingga semua paket Belum dikenal. */
        fun parse(text: String): SafetyList = try {
            val root = JSONObject(text)
            SafetyList(root.keys().asSequence().associateWith { read(root.getJSONObject(it)) })
        } catch (_: JSONException) {
            SafetyList(emptyMap())
        }

        private fun read(entry: JSONObject): ListedApp {
            val needed = entry.optJSONArray("neededBy")
            return ListedApp(
                risk = when (entry.optString("removal")) {
                    "Recommended" -> AppRisk.SAFE
                    "Advanced" -> AppRisk.CAREFUL
                    "Expert" -> AppRisk.RISKY
                    "Unsafe" -> AppRisk.DANGER
                    else -> AppRisk.UNKNOWN
                },
                description = entry.optString("description").trim(),
                neededBy = List(needed?.length() ?: 0) { needed!!.optString(it) },
            )
        }
    }
}

/** Keadaan satu paket di HP ini, dibaca ulang tepat sebelum menghapus. */
data class AppFacts(
    val packageName: String,
    val installed: Boolean,
    val system: Boolean,
    val uid: Int,
    /** Alasan paket ini sedang dipakai Android, misalnya sebagai keyboard bawaan. */
    val role: String? = null,
    /** Peran aplikasi di Android tidak terbaca lengkap, jadi [role] belum tentu benar. */
    val unsure: Boolean = false,
)

/** Penentu tunggal aplikasi yang tidak boleh dihapus. Tanpa ketergantungan Android. */
object AppRules {
    private const val BOOT = "HP bisa gagal menyala"
    private const val CORE = "Bagian inti Android"
    private const val STORES = "Menyimpan kontak, SMS, kalender, media, atau pengaturan. Datanya akan ikut hilang"

    private const val KNOX = "Bagian keamanan Samsung Knox. Isi Folder Aman bisa ikut hilang"
    private val knox = Regex("com\\.(samsung|sec)\\.([A-Za-z0-9_]+\\.)*knox(\\..+)?")

    /** Null bila tidak dikunci dari namanya saja. */
    fun always(packageName: String): String? = fixed[packageName] ?: KNOX.takeIf { knox.matches(packageName) }

    /** Ditinjau satu per satu; sebagian hanya berlabel Expert di daftar UAD-NG. */
    val fixed: Map<String, String> = mapOf(
        BOOT to listOf(
            // Xiaomi, Redmi, POCO
            "com.xiaomi.finddevice", "com.miui.securitycenter", "com.miui.securityadd", "com.miui.securitycore",
            "com.android.updater", "com.miui.powerkeeper", "com.lbe.security.miui", "com.miui.rom", "com.miui.system",
            "com.miui.packageinstaller", "com.miui.global.packageinstaller", "com.android.htmlviewer",
            // Merek lain
            "com.samsung.accessibility", "com.samsung.android.honeyboard", "com.coloros.weather2", "com.oplus.sau",
            "com.oplus.deepthinker", "com.oneplus.camera.service", "com.huawei.lbs", "com.hihonor.lbs",
            "com.sonyericsson.home", "com.clock.pt1.keeptesting", "com.sec.android.app.launcher",
            // Semua merek
            "com.android.timezone.updater", "com.android.location.fused", "com.google.android.gms",
        ),
        CORE to listOf(
            "android", "com.android.systemui", "com.android.settings", "com.android.shell", "com.android.phone",
            "com.android.server.telecom", "com.android.packageinstaller", "com.google.android.packageinstaller",
            "com.android.permissioncontroller", "com.google.android.permissioncontroller",
            "com.android.networkstack", "com.google.android.networkstack", "com.android.keychain",
            "com.android.externalstorage", "com.android.documentsui", "com.google.android.documentsui",
            // Samsung
            "com.samsung.android.app.telephonyui", "com.samsung.android.packageinstaller",
            "com.samsung.android.permissioncontroller", "com.samsung.android.biometrics.service",
            "com.samsung.android.biometrics.app.setting",
        ),
        STORES to listOf(
            "com.android.providers.settings", "com.android.providers.contacts", "com.android.providers.telephony",
            "com.android.providers.calendar", "com.android.providers.downloads", "com.android.providers.media",
            "com.android.providers.media.module", "com.google.android.providers.media.module",
            "com.samsung.android.providers.contacts", "com.samsung.android.providers.media",
            "com.samsung.android.providers.trash",
        ),
    ).flatMap { (reason, names) -> names.map { it to reason } }.toMap()

    /** Dinaikkan menjadi Berisiko: akunnya bisa mengunci HP, pemasangan aplikasi bisa rusak, atau amannya diragukan. */
    val raised = setOf("com.xiaomi.account", "com.miui.guardprovider", "com.huawei.aod")

    private val name = Regex("[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z0-9_]+)*")

    /** Balasan Android untuk pengguna: dijelaskan bila dikenal, dan teks aslinya tetap disertakan. */
    fun refusal(output: String): String {
        val line = output.lineSequence().firstOrNull { it.isNotBlank() }?.trim()?.take(300)
            ?: return "Ditolak Android"
        return if (line.contains("only root can delete system app")) {
            "Android di HP ini hanya mengizinkan root menghapus aplikasi bawaan. Balasan Android: $line"
        } else {
            line
        }
    }

    fun isPackageName(text: String) = text.length <= 255 && name.matches(text)

    /**
     * Null bila boleh dihapus, selain itu alasannya. [installed] membaca keadaan paket lain,
     * untuk memeriksa yang bergantung pada paket ini.
     */
    fun locked(app: AppFacts, list: SafetyList, installed: (String) -> Boolean): String? = when {
        !isPackageName(app.packageName) -> "Nama paket tidak wajar"
        always(app.packageName) != null -> always(app.packageName)
        list.risk(app.packageName) == AppRisk.DANGER -> "Ditandai bahaya di daftar keamanan"
        app.uid % PER_USER < FIRST_APP_UID -> "Berbagi identitas dengan sistem Android"
        app.role != null -> app.role
        else -> criticalDependents(app.packageName, list).firstOrNull(installed)
            ?.let { "Dibutuhkan oleh $it" }
    }

    private fun criticalDependents(packageName: String, list: SafetyList) =
        list[packageName]?.neededBy.orEmpty().filter {
            always(it) != null || list.risk(it) == AppRisk.DANGER || list.risk(it) == AppRisk.RISKY
        }

    /** Harus disetujui satu per satu, bukan lewat daftar bersama. */
    fun needsOwnConsent(risk: AppRisk, system: Boolean) =
        risk == AppRisk.RISKY || risk == AppRisk.DANGER || (risk == AppRisk.UNKNOWN && system)

    fun needsOwnConsent(app: AppFacts, list: SafetyList) =
        app.unsure || needsOwnConsent(list.risk(app.packageName), app.system)

    private const val PER_USER = 100_000
    private const val FIRST_APP_UID = 10_000
}
