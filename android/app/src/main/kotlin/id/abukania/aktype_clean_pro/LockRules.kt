package id.abukania.aktype_clean_pro

import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.PBEKeySpec

/** Aturan Kunci aplikasi. Tanpa ketergantungan Android. */
object LockRules {
    private const val DOTS = 4
    private const val FREE_TRIES = 5
    private const val FIRST_WAIT_MS = 30_000L
    const val MAX_WAIT_MS = 15 * 60_000L

    /** Titik di antara dua titik yang segaris ikut terpilih, seperti pola layar kunci Android. */
    fun add(pattern: List<Int>, next: Int): List<Int> {
        if (next in pattern) return pattern
        val from = pattern.lastOrNull() ?: return listOf(next)
        val rows = from / 3 + next / 3
        val columns = from % 3 + next % 3
        val middle = if (rows % 2 == 0 && columns % 2 == 0) rows / 2 * 3 + columns / 2 else null
        return if (middle != null && middle !in pattern) pattern + middle + next else pattern + next
    }

    fun valid(pattern: List<Int>) =
        pattern.size >= DOTS && pattern.all { it in 0..8 } && pattern.toSet().size == pattern.size

    fun derive(pattern: List<Int>, salt: ByteArray, rounds: Int): ByteArray =
        SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
            .generateSecret(PBEKeySpec(pattern.joinToString("-").toCharArray(), salt, rounds, 256)).encoded

    fun waitMs(wrongs: Int): Long =
        if (wrongs < FREE_TRIES) 0 else (FIRST_WAIT_MS shl (wrongs - FREE_TRIES).coerceAtMost(10)).coerceAtMost(MAX_WAIT_MS)

    private val never = setOf(
        "com.android.incallui", "com.samsung.android.incallui", "com.google.android.dialer", "com.android.dialer",
        "com.android.contacts", "com.android.emergency", "com.google.android.apps.safetyhub",
        "com.android.deskclock", "com.google.android.deskclock", "com.sec.android.app.clockpackage",
        "com.samsung.android.lool", "com.android.vending",
    )

    /** Alasan sebuah aplikasi tidak boleh dikunci, supaya HP selalu bisa dipakai menelepon dan dipulihkan. */
    fun exempt(packageName: String, uid: Int, roles: Map<String, String>): String? =
        AccessRules.always(packageName, uid) ?: roles[packageName]
            ?: "Dibutuhkan untuk telepon, alarm, atau pemulihan".takeIf { packageName in never }
}

/** Penyimpanan kecil yang langsung tertulis, supaya hitungan salah tidak hilang bila HP dimatikan. */
interface LockMemory {
    fun get(key: String): String?
    fun put(values: Map<String, String?>)
}

/** BROKEN berarti polanya tidak bisa diperiksa, bukan salah. */
enum class LockCheck { OPEN, WRONG, WAIT, BROKEN }

/** Menyimpan pola sebagai hash lambat bergaram yang disegel kunci Keystore lewat [seal]. */
class LockVault(
    private val memory: LockMemory,
    private val seal: (ByteArray) -> ByteArray,
    private val elapsed: () -> Long,
    private val boot: () -> Int,
    private val rounds: Int = ROUNDS,
) {
    val hasPattern: Boolean get() = memory.get(HASH) != null

    @Synchronized
    fun set(pattern: List<Int>) {
        require(LockRules.valid(pattern)) { "Pola terlalu pendek" }
        val salt = ByteArray(16).also(SecureRandom()::nextBytes)
        val hash = seal(LockRules.derive(pattern, salt, rounds))
        memory.put(mapOf(HASH to text(hash), SALT to text(salt), TURNS to "$rounds", WRONGS to null, SINCE to null, BOOT to null))
    }

    @Synchronized
    fun clear() = memory.put(listOf(HASH, SALT, TURNS, WRONGS, SINCE, BOOT).associateWith { null })

    @Synchronized
    fun forgive() = memory.put(listOf(WRONGS, SINCE, BOOT).associateWith { null })

    /** Sisa jeda. Setelah HP menyala ulang jedanya dihitung lagi sejak menyala. */
    @Synchronized
    fun waitMs(): Long {
        val wait = LockRules.waitMs(memory.get(WRONGS)?.toIntOrNull() ?: 0)
        if (wait == 0L) return 0
        val since = if (memory.get(BOOT) == "${boot()}") memory.get(SINCE)?.toLongOrNull() ?: 0 else 0
        return (since + wait - elapsed()).coerceIn(0, wait)
    }

    @Synchronized
    fun check(pattern: List<Int>): LockCheck {
        if (waitMs() > 0) return LockCheck.WAIT
        val wanted = memory.get(HASH)?.let(::bytes) ?: return LockCheck.BROKEN
        val salt = memory.get(SALT)?.let(::bytes) ?: return LockCheck.BROKEN
        val turns = memory.get(TURNS)?.toIntOrNull() ?: return LockCheck.BROKEN
        val found = try {
            seal(LockRules.derive(pattern, salt, turns))
        } catch (_: Exception) {
            return LockCheck.BROKEN
        }
        if (MessageDigest.isEqual(wanted, found)) {
            forgive()
            return LockCheck.OPEN
        }
        val wrongs = (memory.get(WRONGS)?.toIntOrNull() ?: 0) + 1
        memory.put(mapOf(WRONGS to "$wrongs", SINCE to "${elapsed()}", BOOT to "${boot()}"))
        return if (LockRules.waitMs(wrongs) > 0) LockCheck.WAIT else LockCheck.WRONG
    }

    private fun text(bytes: ByteArray) = Base64.getEncoder().encodeToString(bytes)
    private fun bytes(text: String) = Base64.getDecoder().decode(text)

    companion object {
        const val ROUNDS = 150_000
        private const val HASH = "sidik"
        private const val SALT = "garam"
        private const val TURNS = "putaran"
        private const val WRONGS = "salah"
        private const val SINCE = "salah_sejak"
        private const val BOOT = "salah_nyala_ke"
    }
}

/** Satu layar yang tampil ([shown]) atau dijeda. */
class FrontEvent(val shown: Boolean, val packageName: String, val screen: String)

/** Aplikasi yang sedang terlihat, termasuk keduanya di layar terbagi. */
class FrontTracker(private val own: String, private val lockScreens: Set<String>) {
    private val resumed = LinkedHashMap<String, String>()
    private var front: Set<String> = emptySet()

    fun update(events: List<FrontEvent>, home: String?): Set<String> {
        for (event in events) {
            val key = "${event.packageName}/${event.screen}"
            // Peluncur tidak pernah berbagi layar, jadi yang tersisa pasti sudah tidak tampil.
            if (event.shown && event.packageName == home) resumed.clear()
            if (event.shown) resumed[key] = event.packageName else resumed.remove(key)
            val real = resumed.filterNot { (screen, name) -> passing(name, screen) }.values
            if (real.isNotEmpty()) front = LinkedHashSet(real)
        }
        return front
    }

    /** Menumpang sebentar di atas aplikasi, jadi bukan tanda aplikasinya ditinggal. */
    private fun passing(name: String, key: String) =
        name in overlays || (name == own && key.substringAfter('/') in lockScreens)

    private companion object {
        val overlays = setOf(
            "android", "com.android.systemui", "com.android.intentresolver",
            "com.android.permissioncontroller", "com.google.android.permissioncontroller",
        )
    }
}

/** Aplikasi yang sudah dibuka kuncinya. [delay] jeda sebelum terkunci lagi. */
class LockSession(private val delay: () -> Long) {
    /** Nilainya waktu ditinggal, atau null selama masih terlihat. */
    private val opened = HashMap<String, Long?>()

    @Synchronized
    fun open(packageName: String) {
        opened[packageName] = null
    }

    /** Aplikasi terlihat yang masih harus ditutup, atau null. */
    @Synchronized
    fun target(front: Set<String>, locked: Set<String>, now: Long): String? {
        for (name in opened.keys.toList()) {
            val left = opened[name]
            when {
                left != null && now - left >= delay() -> opened.remove(name)
                name in front -> opened[name] = null
                left == null -> leave(name, now)
            }
        }
        return front.firstOrNull { it in locked && it !in opened }
    }

    @Synchronized
    fun screenOff(now: Long) = opened.keys.toList().forEach { if (opened[it] == null) leave(it, now) }

    private fun leave(name: String, now: Long) {
        if (delay() == 0L) opened.remove(name) else opened[name] = now
    }

    @Synchronized
    fun closeAll() = opened.clear()
}
