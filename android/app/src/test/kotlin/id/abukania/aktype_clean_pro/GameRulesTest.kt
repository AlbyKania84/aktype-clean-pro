package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

internal class MemoryKeys : KeyStore {
    val values = HashMap<String, String>()
    var broken = false
    override fun get(key: String) = values[key]
    override fun put(key: String, value: String?): Boolean {
        if (broken) return false
        if (value == null) values.remove(key) else values[key] = value
        return true
    }
}

internal fun process(name: String, importance: Int = 400, uid: Int = 10_100) =
    RunningProcess(uid, 1, importance, listOf(name))

class GameRulesTest {
    private val apps = setOf("a.latar", "a.musik", "a.jaga", "a.game", "a.keyboard", "a.dua")

    private fun closable(vararg running: RunningProcess, protected: Set<String> = emptySet()) =
        GameRules.closable(running.toList(), user = 0, ordinary = apps, protected = protected)

    @Test
    fun `hanya aplikasi biasa yang diam di latar belakang yang ditutup`() {
        assertEquals(listOf("a.latar"), closable(process("a.latar"), process("a.sistem")))
    }

    @Test
    fun `aplikasi yang dijaga tidak pernah ditutup`() {
        assertEquals(
            listOf("a.latar"),
            closable(process("a.latar"), process("a.jaga"), process("a.keyboard"), protected = setOf("a.jaga", "a.keyboard")),
        )
    }

    @Test
    fun `aplikasi dengan layanan depan, musik, atau terlihat tidak ditutup`() {
        for (importance in listOf(100, 125, 200, 230)) {
            assertEquals(emptyList<String>(), closable(process("a.musik", importance)))
        }
        // Satu proses yang sedang dipakai cukup untuk menjaga seluruh aplikasinya.
        assertEquals(emptyList<String>(), closable(process("a.musik", 400), process("a.musik", 125)))
    }

    @Test
    fun `aplikasi pengguna lain tidak disentuh`() {
        assertEquals(emptyList<String>(), closable(process("a.latar", uid = 9_510_100)))
    }

    @Test
    fun `proses bersama milik aplikasi yang dijaga tidak ditutup`() {
        val shared = RunningProcess(10_100, 1, 400, listOf("a.latar", "a.jaga"))
        assertEquals(emptyList<String>(), closable(shared, protected = setOf("a.jaga")))
    }

    // Kategori

    @Test
    fun `paket yang dikenal mendapat kategorinya dan nama mirip tidak ditebak`() {
        assertEquals(GameCategory.MOBA, GameRules.category("com.mobile.legends"))
        assertEquals(GameCategory.SHOOTER, GameRules.category("com.tencent.ig"))
        assertEquals(GameCategory.RACING, GameRules.category("com.carxtech.sr"))
        assertEquals(GameCategory.SPORT, GameRules.category("jp.konami.pesam"))
        assertEquals(GameCategory.NONE, GameRules.category("com.mobile.legends.racing"))
    }

    @Test
    fun `ketajaman awal per kategori`() {
        assertEquals(
            mapOf(
                GameCategory.MOBA to 100L, GameCategory.SHOOTER to 80L, GameCategory.RACING to 90L,
                GameCategory.SPORT to 90L, GameCategory.NONE to 100L,
            ),
            GameCategory.entries.associateWith { GameRules.startingScale(it) },
        )
    }

    @Test
    fun `setelan awal sama untuk semua game selain ketajaman`() {
        val store = GameStore(MemoryKeys())
        for (name in listOf("com.tencent.ig", "tidak.dikenal")) {
            val settings = store.settings(name)
            assertTrue(settings.closeApps && settings.performance && settings.saverOff)
            assertFalse(settings.overlay || settings.scaleChosen || settings.categoryChosen)
        }
    }

    // Penyimpanan

    @Test
    fun `ganti kategori mengisi ulang ketajaman hanya bila belum diatur sendiri`() {
        val store = GameStore(MemoryKeys())
        val first = store.settings("x.y")
        val racing = store.save("x.y", first.copy(category = GameCategory.RACING, categoryChosen = true))
        assertEquals(90L, racing.scale)
        val manual = store.save("x.y", racing.copy(scale = 70, scaleChosen = true))
        assertEquals(70L, store.save("x.y", manual.copy(category = GameCategory.SHOOTER)).scale)
    }

    @Test
    fun `pilihan pengguna tetap ada setelah aplikasi dibuka lagi`() {
        val keys = MemoryKeys()
        val store = GameStore(keys)
        store.setGame("com.mobile.legends", true)
        store.setGame("x.y", true)
        store.save("com.mobile.legends", store.settings("com.mobile.legends").copy(category = GameCategory.NONE, categoryChosen = true))
        val again = GameStore(keys)
        assertEquals(listOf("com.mobile.legends", "x.y"), again.games)
        assertEquals(GameCategory.NONE, again.settings("com.mobile.legends").category)
        again.setGame("x.y", false)
        assertEquals(listOf("com.mobile.legends"), again.games)
    }

    @Test
    fun `ketajaman di luar daftar diabaikan`() {
        val store = GameStore(MemoryKeys())
        assertEquals(100L, store.save("x.y", store.settings("x.y").copy(scale = 10, scaleChosen = true)).scale)
    }

    @Test
    fun `daftar yang dijaga berisi bawaan dan pilihan pengguna`() {
        val store = GameStore(MemoryKeys())
        assertTrue("com.whatsapp" in store.kept && "org.telegram.messenger" in store.kept)
        store.setKept("com.whatsapp", false)
        store.setKept("a.b", true)
        assertFalse("com.whatsapp" in store.kept)
        assertTrue("a.b" in store.kept)
        store.setKept("com.whatsapp", true)
        assertTrue("com.whatsapp" in store.kept)
    }

    @Test
    fun `keadaan sebelumnya tersimpan utuh dan yang rusak tidak dianggap kosong`() {
        val keys = MemoryKeys()
        val store = GameStore(keys)
        val snapshot = GameSnapshot("x.y", modeTouched = true, config = null, mode = 1, saverWasOn = true)
        assertTrue(store.saveSnapshot(snapshot))
        assertEquals(snapshot, GameStore(keys).snapshot())
        store.saveSnapshot(null)
        assertNull(store.snapshot())
    }

    // Aplikasi di depan

    @Test
    fun `aplikasi pembuat HP dianggap bawaan walau dipasang belakangan`() {
        fun ordinary(name: String, system: Boolean = false, platform: Boolean = false) = GameRules.isOrdinary(name, system, platform)
        assertTrue(ordinary("com.tokopedia.tkpd"))
        assertFalse(ordinary("a.bawaan", system = true))
        assertFalse(ordinary("a.satutandatangan", platform = true))
        // Good Lock dan modulnya dipasang dari toko, tetapi mengatur antarmuka HP.
        assertFalse(ordinary("com.samsung.android.goodlock"))
        assertFalse(ordinary("com.sec.android.app.clockpackage"))
        assertTrue(ordinary("com.samsungfake.app"))
    }

    @Test
    fun `notifikasi sistem dan milik aplikasi ini tidak dihitung`() {
        assertTrue(GameRules.isMessage("com.whatsapp", own = "id.saya"))
        assertFalse(GameRules.isMessage("id.saya", own = "id.saya"))
        assertFalse(GameRules.isMessage("android", own = "id.saya"))
    }

    @Test
    fun `aplikasi di depan mengikuti activity yang aktif`() {
        val front = FrontApps()
        front.add(FrontApps.RESUMED, "a.game", "Satu")
        front.add(FrontApps.PAUSED, "a.game", "Satu")
        front.add(FrontApps.RESUMED, "a.game", "Dua")
        front.add(FrontApps.STOPPED, "a.game", "Satu")
        assertTrue("a.game" in front)
        front.add(FrontApps.PAUSED, "a.game", "Dua")
        assertFalse("a.game" in front)
    }
}
