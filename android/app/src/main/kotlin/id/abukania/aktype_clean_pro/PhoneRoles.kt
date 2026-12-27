package id.abukania.aktype_clean_pro

import android.app.admin.DevicePolicyManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import android.provider.Telephony
import android.telecom.TelecomManager
import android.webkit.WebView

/** [incomplete] benar bila sebagian peran gagal dibaca, sehingga daftarnya belum tentu lengkap. */
class Roles(val reasons: Map<String, String>, val incomplete: Boolean)

/** Mengumpulkan alasan per paket. Alasan pertama yang menang. */
class RoleReader {
    private val reasons = HashMap<String, String>()
    private var incomplete = false

    fun add(reason: String, find: () -> List<String?>) {
        try {
            find().filterNotNull().filter { it.isNotEmpty() }.forEach { reasons.putIfAbsent(it, reason) }
        } catch (_: Exception) {
            incomplete = true
        }
    }

    fun result() = Roles(reasons, incomplete)
}

/** Aplikasi yang sedang dipakai Android. Dipakai Manajer aplikasi dan Mode Gaming. */
class PhoneRoles(private val context: Context, private val shizuku: ShizukuGateway) {
    private val packages = context.packageManager

    fun read(): Roles = RoleReader().also(::addTo).result()

    fun addTo(roles: RoleReader) {
        roles.add("Aplikasi ini sendiri") { listOf(context.packageName) }
        roles.add("Dipakai sebagai jalur aplikasi ini") {
            if (shizuku.isConfigured) listOf(ShizukuGateway.MANAGER_PACKAGE) else emptyList()
        }
        roles.add("Peluncur (layar utama) yang sedang dipakai") {
            handler(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME))
        }
        roles.add("Keyboard yang sedang dipakai") {
            val keyboard = Settings.Secure.getString(context.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)
            listOf(keyboard?.substringBefore('/'))
        }
        roles.add("WebView yang sedang dipakai") { listOf(WebView.getCurrentWebViewPackage()?.packageName) }
        roles.add("Aplikasi telepon bawaan") { listOf(dialer) }
        roles.add("Aplikasi SMS bawaan") { listOf(sms) }
        roles.add("Pemasang aplikasi") {
            handler(
                Intent(Intent.ACTION_VIEW)
                    .setDataAndType(Uri.parse("content://paket/a.apk"), "application/vnd.android.package-archive"),
            )
        }
        roles.add("Admin perangkat yang aktif") {
            context.getSystemService(DevicePolicyManager::class.java)?.activeAdmins.orEmpty().map { it?.packageName }
        }
        roles.add("Modul inti Android") { packages.getInstalledModules(0).map { it?.packageName } }
    }

    val dialer: String? get() = context.getSystemService(TelecomManager::class.java)?.defaultDialerPackage
    val sms: String? get() = Telephony.Sms.getDefaultSmsPackage(context)

    private fun handler(intent: Intent) =
        listOf(packages.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo?.packageName)
}
