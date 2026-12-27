package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LockTest {
    private class Memory : LockMemory {
        val data = HashMap<String, String>()
        override fun get(key: String) = data[key]
        override fun put(values: Map<String, String?>) = values.forEach { (k, v) -> if (v == null) data.remove(k) else data[k] = v }
    }

    private val memory = Memory()
    private var now = 1_000L
    private var boot = 1
    private var sealWorks = true
    private fun vault() = LockVault(memory, { if (sealWorks) it.reversedArray() else error("kunci hilang") }, { now }, { boot }, rounds = 10)
    private val pattern = listOf(0, 1, 2, 5)
    private val wrong = listOf(0, 3, 6, 7)

    // Pola

    @Test
    fun `titik yang dilewati ikut terpilih dan pola pendek ditolak`() {
        assertEquals(listOf(0, 1, 2), LockRules.add(listOf(0), 2))
        assertEquals(listOf(0, 4, 8), LockRules.add(listOf(0), 8))
        assertEquals(listOf(0, 5), LockRules.add(listOf(0), 5))
        assertEquals(listOf(1, 0, 2), LockRules.add(listOf(1, 0), 2))
        assertEquals(listOf(0, 1), LockRules.add(listOf(0, 1), 1))
        assertFalse(LockRules.valid(listOf(0, 1, 2)))
        assertFalse(LockRules.valid(listOf(0, 1, 2, 2)))
        assertFalse(LockRules.valid(listOf(0, 1, 2, 9)))
        assertTrue(LockRules.valid(pattern))
    }

    @Test
    fun `pola tidak tersimpan apa adanya dan garamnya selalu baru`() {
        val vault = vault()
        vault.set(pattern)
        val first = memory.data.toMap()
        assertFalse(first.values.any { "0125" in it || "0-1-2-5" in it || "0, 1, 2, 5" in it })
        assertNotEquals(
            LockRules.derive(pattern, ByteArray(16), 10).toList(), LockRules.derive(pattern, ByteArray(16) { 1 }, 10).toList(),
        )
        vault.set(pattern)
        assertNotEquals(first, memory.data)
        assertEquals(LockCheck.OPEN, vault().check(pattern))
        assertEquals(LockCheck.WRONG, vault.check(wrong))
        assertTrue(LockVault.ROUNDS >= 100_000)
    }

    @Test
    fun `jeda setelah lima kali salah bertahan setelah HP menyala ulang`() {
        val vault = vault().also { it.set(pattern) }
        repeat(4) { assertEquals(LockCheck.WRONG, vault.check(wrong)) }
        assertEquals(0, vault.waitMs())
        assertEquals(LockCheck.WAIT, vault.check(wrong))
        assertEquals(30_000, vault.waitMs())
        assertEquals("pola benar pun menunggu", LockCheck.WAIT, vault.check(pattern))
        now += 20_000
        assertEquals(10_000, vault.waitMs())
        boot = 2
        now = 5_000
        assertEquals("dihitung ulang dari nyala", 25_000, vault().waitMs())
        now = 30_000
        assertEquals(LockCheck.WAIT, vault().check(wrong))
        assertEquals("makin lama", 60_000, vault().waitMs())
        now += 60_000
        assertEquals(LockCheck.OPEN, vault().check(pattern))
        assertEquals(LockCheck.WRONG, vault().check(wrong))
        assertEquals(LockRules.MAX_WAIT_MS, LockRules.waitMs(500))
    }

    @Test
    fun `kunci sistem yang hilang tidak dihitung sebagai pola salah`() {
        val vault = vault().also { it.set(pattern) }
        sealWorks = false
        repeat(8) { assertEquals(LockCheck.BROKEN, vault.check(pattern)) }
        sealWorks = true
        assertEquals(LockCheck.OPEN, vault.check(pattern))
        vault.clear()
        assertFalse(vault.hasPattern)
        assertEquals(LockCheck.BROKEN, vault.check(pattern))
    }

    // Aplikasi yang terlihat

    private val tracker = FrontTracker("ini.sendiri", setOf("Kunci"))
    private fun up(name: String, screen: String = "Utama") = FrontEvent(true, name, screen)
    private fun down(name: String, screen: String = "Utama") = FrontEvent(false, name, screen)
    private fun see(vararg events: FrontEvent) = tracker.update(events.toList(), "peluncur")

    @Test
    fun `layar kunci dan dialog izin tidak dianggap meninggalkan aplikasi`() {
        assertEquals(setOf("bank"), see(up("bank")))
        assertEquals(setOf("bank"), see(down("bank"), up("ini.sendiri", "Kunci")))
        assertEquals(setOf("bank"), see(down("ini.sendiri", "Kunci"), up("bank")))
        assertEquals(setOf("bank"), see(down("bank"), up("com.google.android.permissioncontroller")))
        assertEquals(setOf("ini.sendiri"), see(up("ini.sendiri", "Beranda")))
    }

    @Test
    fun `layar terbagi melihat keduanya, dan peluncur membersihkan yang macet`() {
        assertEquals(setOf("bank", "peta"), see(up("bank"), up("peta")))
        // bank mati tanpa sempat dijeda.
        assertEquals(setOf("peluncur"), see(up("peluncur")))
        assertEquals(setOf("bank"), see(down("peluncur"), up("bank", "A"), down("bank", "A"), up("bank", "B")))
    }

    // Membuka dan mengunci lagi

    private fun session(delay: Long) = LockSession { delay }
    private val locked = setOf("bank", "galeri")

    @Test
    fun `langsung terkunci begitu ditinggal`() {
        val s = session(0)
        assertEquals("bank", s.target(setOf("bank"), locked, 0))
        s.open("bank")
        assertNull(s.target(setOf("bank"), locked, 10))
        assertNull(s.target(setOf("peluncur"), locked, 20))
        assertEquals("bank", s.target(setOf("bank"), locked, 21))
    }

    @Test
    fun `satu menit dihitung sejak ditinggal atau layar mati`() {
        val s = session(60_000)
        s.open("bank")
        assertNull(s.target(setOf("bank"), locked, 500_000))
        s.target(setOf("peluncur"), locked, 500_000)
        assertNull(s.target(setOf("bank"), locked, 559_999))
        s.screenOff(600_000)
        assertNull(s.target(setOf("bank"), locked, 610_000))
        s.screenOff(620_000)
        assertEquals("bank", s.target(setOf("bank"), locked, 680_000))
    }

    @Test
    fun `layar mati langsung mengunci, dan layar terbagi meminta keduanya`() {
        val s = session(0)
        s.open("bank")
        assertEquals("galeri", s.target(linkedSetOf("bank", "galeri"), locked, 1))
        s.open("galeri")
        assertNull(s.target(setOf("bank", "galeri"), locked, 2))
        s.screenOff(3)
        assertEquals("bank", s.target(linkedSetOf("bank", "galeri"), locked, 4))
        assertNull("yang tidak dikunci", s.target(setOf("peta"), locked, 5))
    }

    // Yang tidak pernah dikunci

    @Test
    fun `telepon, alarm, setelan, peluncur, dan aplikasi ini tidak pernah dikunci`() {
        val roles = mapOf("peluncur" to "Peluncur", "papanketik" to "Papan ketik", "dialer" to "Telepon", "jam" to "Jam")
        for (name in listOf(
            BuildConfig.APPLICATION_ID, "com.android.settings", "com.android.systemui", "com.android.incallui",
            "com.android.server.telecom", "com.miui.securitycenter", ShizukuGateway.MANAGER_PACKAGE, "peluncur",
            "papanketik", "dialer", "jam", "com.android.phone",
        )) assertTrue(name, LockRules.exempt(name, 10_200, roles) != null)
        assertTrue(LockRules.exempt("com.contoh", 1000, roles) != null)
        assertNull(LockRules.exempt("com.miui.gallery", 10_100, roles))
        assertNull(LockRules.exempt("com.whatsapp", 10_101, roles))
    }
}
