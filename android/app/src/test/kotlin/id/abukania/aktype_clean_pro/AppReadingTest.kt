package id.abukania.aktype_clean_pro

import java.io.IOException
import java.util.UUID
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AppReadingTest {
    private val internal = UUID(0, 1)
    private val card = UUID(0, 2)

    /** Seperti StorageManager.convert di Android 13, yang memanggil toString pada nilai null. */
    private fun android(volume: UUID?): String = java.lang.String.valueOf(volume!!.toString())

    @Test
    fun `lokasi kosong dari Android tidak menggagalkan pembacaan`() {
        assertEquals("$internal", AppReading.size(null, internal, ::android))
        assertEquals("$card", AppReading.size(card, internal, ::android))
    }

    @Test
    fun `kegagalan satu aplikasi menjadi tidak terbaca`() {
        for (failure in listOf(IOException(), SecurityException(), NullPointerException(), IllegalStateException())) {
            assertNull(AppReading.size<Long>(internal, internal) { throw failure })
        }
    }

    @Test
    fun `nama yang gagal atau kosong diganti nama paket`() {
        assertEquals("Galeri", AppReading.name("a.b") { "Galeri" })
        assertEquals("a.b", AppReading.name("a.b") { null })
        assertEquals("a.b", AppReading.name("a.b") { " " })
        assertEquals("a.b", AppReading.name("a.b") { throw SecurityException() })
    }

    @Test
    fun `satu aplikasi rusak tetap tampil bersama yang lain`() {
        val shown = listOf("a", "rusak", "c").map { app ->
            AppReading.orBroken(app, { if (it == "rusak") throw NullPointerException() else it }, { "$it terkunci" })
        }
        assertEquals(listOf("a", "rusak terkunci", "c"), shown)
    }

    @Test
    fun `peran yang tidak terbaca membuat aplikasi aman pun perlu persetujuan sendiri`() {
        val list = SafetyList.parse("""{"a.aman": {"removal": "Recommended", "description": "", "neededBy": []}}""")
        val app = AppFacts("a.aman", installed = true, system = true, uid = 10_100)
        assertEquals(false, AppRules.needsOwnConsent(app, list))
        assertEquals(true, AppRules.needsOwnConsent(app.copy(unsure = true), list))
    }

    @Test
    fun `ukuran aplikasi hanya dibaca lewat jalur yang tahan lokasi kosong`() {
        val callers = java.io.File("src/main/kotlin/id/abukania/aktype_clean_pro").listFiles()!!
            .filter { "queryStatsForPackage(" in it.readText() }.map { it.name }
        assertEquals(listOf("AppReading.kt"), callers)
    }
}
