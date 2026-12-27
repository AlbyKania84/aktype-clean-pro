package id.abukania.aktype_clean_pro

import android.app.AppOpsManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.os.Build
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock
import android.provider.AlarmClock
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import javax.crypto.KeyGenerator
import javax.crypto.Mac
import javax.crypto.SecretKey
import kotlinx.coroutines.flow.MutableStateFlow

/** Kunci aplikasi untuk seluruh proses: pola, pilihan, dan aplikasi yang sedang terbuka. */
class Locks private constructor(private val context: Context) {
    private val packages = context.packageManager
    private val store = context.getSharedPreferences("kunci_aplikasi", Context.MODE_PRIVATE)
    private val memory = object : LockMemory {
        override fun get(key: String) = store.getString(key, null)

        // commit, bukan apply: hitungan salah harus sudah tertulis sebelum jawabannya tampil.
        override fun put(values: Map<String, String?>) {
            store.edit().apply { values.forEach { (key, value) -> putString(key, value) } }.commit()
        }
    }
    val vault = LockVault(memory, ::seal, SystemClock::elapsedRealtime, ::boots)
    val session = LockSession { delay.waitMs }

    /** Aplikasi yang layar kuncinya sedang tampil sebagai layar biasa, bukan lapisan. */
    @Volatile var shownFor: String? = null

    /** Naik setiap pilihan berubah, supaya layanannya membaca ulang. */
    val changes = MutableStateFlow(0)

    var enabled: Boolean
        get() = memory.get(ENABLED) == "1"
        set(value) = change(ENABLED, if (value) "1" else null)

    var useFingerprint: Boolean
        get() = memory.get(FINGERPRINT) != "0"
        set(value) = change(FINGERPRINT, if (value) null else "0")

    var delay: LockDelay
        get() = LockDelay.entries.firstOrNull { it.name == memory.get(DELAY) } ?: LockDelay.AT_ONCE
        set(value) = change(DELAY, value.name)

    var chosen: Set<String>
        get() = memory.get(APPS).orEmpty().split(',').filterTo(LinkedHashSet()) { it.isNotEmpty() }
        set(value) = change(APPS, value.joinToString(",").ifEmpty { null })

    private fun change(key: String, value: String?) {
        memory.put(mapOf(key to value))
        changes.value++
    }

    private val LockDelay.waitMs get() = when (this) {
        LockDelay.AT_ONCE -> 0L
        LockDelay.ONE_MINUTE -> 60_000L
        LockDelay.FIVE_MINUTES -> 300_000L
    }

    private fun boots() = Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, 0)

    /** Kuncinya tidak pernah keluar dari Keystore, jadi salinan hash tidak bisa ditebak di tempat lain. */
    private fun seal(bytes: ByteArray): ByteArray {
        val keys = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val key = keys.getKey(KEY, null) as SecretKey? ?: run {
            check(!vault.hasPattern) { "Kunci Keystore hilang" }
            newKey()
        }
        return Mac.getInstance("HmacSHA256").run {
            init(key)
            doFinal(bytes)
        }
    }

    private fun newKey(): SecretKey = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_HMAC_SHA256, "AndroidKeyStore").run {
        init(KeyGenParameterSpec.Builder(KEY, KeyProperties.PURPOSE_SIGN).build())
        generateKey()
    }

    /** Mengganti pola, termasuk bila kunci Keystore yang lama hilang. */
    fun setPattern(pattern: List<Int>) {
        val keys = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        if (!keys.containsAlias(KEY)) newKey()
        vault.set(pattern)
        changes.value++
    }

    // Izin mengubah pengaturan kunci

    @Volatile private var allowed = false
    @Volatile private var awaySince: Long? = null

    fun allowChanges() {
        allowed = true
        awaySince = null
    }

    /** Benar selama belum ada pola, atau setelah kuncinya dibuka di layar ini. */
    val mayChange: Boolean
        get() = !vault.hasPattern ||
            (allowed && (awaySince?.let { SystemClock.elapsedRealtime() - it < AWAY_MS } ?: true))

    fun appHidden() {
        if (awaySince == null) awaySince = SystemClock.elapsedRealtime()
    }

    fun appShown() {
        if (!mayChange) allowed = false
        awaySince = null
    }

    // Keadaan HP

    val phoneSecure: Boolean get() = context.getSystemService(KeyguardManager::class.java).isDeviceSecure

    val fingerprintReady: Boolean
        get() = context.getSystemService(BiometricManager::class.java)
            .canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_WEAK) == BiometricManager.BIOMETRIC_SUCCESS

    val overlayAllowed: Boolean get() = Settings.canDrawOverlays(context)

    val usageAllowed: Boolean
        get() = context.getSystemService(AppOpsManager::class.java).unsafeCheckOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName,
        ) == AppOpsManager.MODE_ALLOWED

    val notifications: Boolean
        get() = context.getSystemService(NotificationManager::class.java).areNotificationsEnabled()

    val batteryFree: Boolean
        get() = context.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(context.packageName)

    /** Izin khusus Xiaomi untuk aplikasi ini sendiri, atau null bila tidak terbaca. */
    fun makerAllows(code: Int): Boolean? = if (!isXiaomi) null else runCatching {
        val int = Int::class.javaPrimitiveType
        AppOpsManager::class.java.getMethod("checkOpNoThrow", int, int, String::class.java)
            .invoke(context.getSystemService(AppOpsManager::class.java), code, Process.myUid(), context.packageName) as Int
    }.getOrNull()?.let { it == AppOpsManager.MODE_ALLOWED }

    val isXiaomi get() = Build.MANUFACTURER.equals("xiaomi", ignoreCase = true)

    /** Alasan kuncinya belum bisa menyala, atau null. */
    fun missing(): String? = when {
        !vault.hasPattern -> "Buat pola dulu"
        !phoneSecure -> "Pasang kunci layar HP dulu, supaya pola yang lupa bisa diganti"
        !usageAllowed -> "Izin akses penggunaan belum aktif"
        !overlayAllowed -> "Izin tampil di atas aplikasi lain belum aktif"
        else -> null
    }

    // Aplikasi

    private val home: String?
        get() = packages.resolveActivity(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), PackageManager.MATCH_DEFAULT_ONLY,
        )?.activityInfo?.packageName

    fun roles(): Map<String, String> = buildMap {
        packages.queryIntentActivities(Intent(AlarmClock.ACTION_SHOW_ALARMS), 0)
            .forEach { put(it.activityInfo.packageName, "Menampilkan alarm") }
        packages.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0)
            .forEach { put(it.activityInfo.packageName, "Peluncur (layar utama)") }
        Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_INPUT_METHODS).orEmpty()
            .split(':').forEach { put(it.substringBefore('/'), "Papan ketik") }
        context.getSystemService(android.telecom.TelecomManager::class.java)?.defaultDialerPackage
            ?.let { put(it, "Aplikasi telepon") }
    }

    fun exempt(packageName: String, roles: Map<String, String> = roles()): String? {
        val uid = try {
            packages.getPackageUid(packageName, 0)
        } catch (_: PackageManager.NameNotFoundException) {
            return "Aplikasinya sudah tidak terpasang"
        }
        return LockRules.exempt(packageName, uid, roles)
    }

    /** Pilihan yang benar-benar boleh dikunci saat ini. */
    fun guarded(): Set<String> {
        if (!enabled || !vault.hasPattern) return emptySet()
        val roles = roles()
        return chosen.filterTo(HashSet()) { exempt(it, roles) == null }
    }

    /** Membaca aplikasi yang terlihat. Hanya dipakai dari satu tempat pada satu waktu. */
    inner class Watcher {
        private val tracker = FrontTracker(context.packageName, setOf(LockOverActivity::class.java.name, LockActivity::class.java.name))
        private val usage = context.getSystemService(UsageStatsManager::class.java)
        private val homeApp = home
        private val seen = HashMap<String, Long>()
        private var from = System.currentTimeMillis() - FIRST_LOOK_MS

        fun front(): Set<String> {
            val now = System.currentTimeMillis()
            // Sebagian kejadian tercatat terlambat, jadi beberapa detik terakhir dibaca ulang.
            val events = usage.queryEvents(minOf(from, now) - OVERLAP_MS, now + 1000) ?: return tracker.update(emptyList(), homeApp)
            from = now
            val fresh = ArrayList<FrontEvent>()
            while (events.hasNextEvent()) {
                val event = UsageEvents.Event().also(events::getNextEvent)
                val shown = when (event.eventType) {
                    UsageEvents.Event.ACTIVITY_RESUMED -> true
                    UsageEvents.Event.ACTIVITY_PAUSED -> false
                    else -> continue
                }
                val name = event.packageName ?: continue
                val key = "${event.timeStamp}/$shown/$name/${event.className}"
                if (seen.put(key, event.timeStamp) == null) fresh += FrontEvent(shown, name, event.className.orEmpty())
            }
            seen.values.removeAll { it < now - 2 * OVERLAP_MS }
            return tracker.update(fresh, homeApp)
        }
    }

    companion object {
        private const val KEY = "kunci_pola"
        private const val ENABLED = "menyala"
        private const val FINGERPRINT = "pakai_sidik_jari"
        private const val DELAY = "jeda"
        private const val APPS = "aplikasi"
        private const val AWAY_MS = 60_000L
        private const val OVERLAP_MS = 3_000L
        private const val FIRST_LOOK_MS = 10 * 60_000L

        @Volatile private var only: Locks? = null
        fun of(context: Context): Locks = only ?: synchronized(this) {
            only ?: Locks(context.applicationContext).also { only = it }
        }
    }
}
