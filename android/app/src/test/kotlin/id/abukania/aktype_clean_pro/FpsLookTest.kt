package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FpsLookTest {
    private val keys = MemoryKeys()
    private val store = GameStore(keys)
    private val portrait = FpsArea(12, 100, 1068, 2300)
    private val landscape = FpsArea(100, 6, 2300, 1068)

    private fun place(look: FpsLook, area: FpsArea, wide: Boolean, width: Int = 200, height: Int = 60) =
        FpsPlace.of(look, wide).pixels(area, width, height)

    @Test
    fun `awalnya kecil, tembus pandang, dan di sudut`() {
        val look = store.fpsLook()
        assertEquals(FpsRules.start(), look)
        assertEquals(0L, look.size)
        assertTrue(look.opacity <= 60)
        assertFalse(look.locked || look.temperature)
        assertEquals(12 to 100, place(look, portrait, wide = false))
        assertEquals(100 to 6, place(look, landscape, wide = true))
    }

    @Test
    fun `tiap sudut menempel di tepi yang aman`() {
        fun at(spot: FpsSpot) = place(FpsRules.start().copy(portrait = spot), portrait, wide = false)
        assertEquals(12 to 100, at(FpsSpot.TOP_LEFT))
        assertEquals(440 to 100, at(FpsSpot.TOP_CENTER))
        assertEquals(868 to 100, at(FpsSpot.TOP_RIGHT))
        assertEquals(12 to 2240, at(FpsSpot.BOTTOM_LEFT))
        assertEquals(868 to 2240, at(FpsSpot.BOTTOM_RIGHT))
    }

    @Test
    fun `geseran diingat terpisah untuk tegak dan mendatar`() {
        val start = store.fpsLook()
        val one = FpsRules.dragged(start, wide = false, at = FpsPlace.from(500, 1200, portrait, 200, 60))
        val both = FpsRules.dragged(one, wide = true, at = FpsPlace.from(1500, 700, landscape, 200, 60))
        store.saveFpsLook(both)
        val look = GameStore(keys).fpsLook()
        assertEquals(500 to 1200, place(look, portrait, wide = false))
        assertEquals(1500 to 700, place(look, landscape, wide = true))
        assertEquals(FpsSpot.TOP_LEFT, one.landscape)
    }

    @Test
    fun `geseran tidak pernah keluar layar, juga di layar lain`() {
        val far = FpsPlace.from(-500, 99_999, portrait, 200, 60)
        assertEquals(12 to 2240, far.pixels(portrait, 200, 60))
        val corner = FpsPlace.from(868, 2240, portrait, 200, 60)
        assertEquals(500 - 260 to 700 - 80, corner.pixels(FpsArea(0, 0, 500, 700), 260, 80))
    }

    @Test
    fun `tulisan yang lebih lebar dari layar tetap mulai dari tepi`() {
        assertEquals(10 to 20, FpsPlace(1.0, 1.0).pixels(FpsArea(10, 20, 60, 40), 200, 60))
        assertEquals(FpsPlace(0.0, 0.0), FpsPlace.from(10, 20, FpsArea(10, 20, 60, 40), 200, 60))
    }

    @Test
    fun `simpanan yang rusak kembali ke nilai awal`() {
        keys.put("tampilan_fps", "bukan json")
        assertEquals(FpsRules.start(), store.fpsLook())
        keys.put("tampilan_fps", """{"ukuran":9,"tampak":100,"tegak":"DRAGGED","tegak_x":7}""")
        val look = store.fpsLook()
        assertEquals(2L, look.size)
        assertEquals(80L, look.opacity)
        assertEquals(FpsSpot.TOP_LEFT, look.portrait)
        assertNull(look.portraitX)
    }

    @Test
    fun `tampilan tidak pernah lebih pekat dari batas sentuhan Android`() {
        assertEquals(0.8f, FpsRules.alpha(100, 0.8f), 0.001f)
        assertEquals(0.5f, FpsRules.alpha(60, 0.5f), 0.001f)
        assertEquals(0.6f, FpsRules.alpha(60, 0.8f), 0.001f)
        // Sebagian HP bisa menjawab 0 atau 1.
        assertEquals(0.8f, FpsRules.alpha(80, 1f), 0.001f)
        assertEquals(0.2f, FpsRules.alpha(60, 0f), 0.001f)
    }

    @Test
    fun `suhu hanya ditulis bila dipilih dan terbaca`() {
        assertEquals("28 FPS", FpsRules.text(27.6, 341, temperature = false))
        assertEquals("28 FPS  34 °C", FpsRules.text(27.6, 341, temperature = true))
        assertEquals("28 FPS", FpsRules.text(27.6, null, temperature = true))
        assertEquals("– FPS", FpsRules.text(null, 341, temperature = false))
    }
}
