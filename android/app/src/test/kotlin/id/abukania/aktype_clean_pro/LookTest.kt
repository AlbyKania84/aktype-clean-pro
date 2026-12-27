package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Test

class LookTest {
    private fun look(theme: AppTheme, amoled: Boolean = false) = Look(theme, amoled, HoldEffect.COLLAPSE)

    @Test
    fun `tema pilihan tidak terpengaruh HP, ikuti HP terpengaruh`() {
        for (night in listOf(true, false)) {
            assertEquals(Shade.DARK, LookRules.shade(look(AppTheme.DARK, amoled = true), night))
            assertEquals(Shade.AMOLED, LookRules.shade(look(AppTheme.AMOLED), night))
            assertEquals(Shade.LIGHT, LookRules.shade(look(AppTheme.LIGHT, amoled = true), night))
        }
        assertEquals(Shade.LIGHT, LookRules.shade(look(AppTheme.PHONE, amoled = true), night = false))
        assertEquals(Shade.DARK, LookRules.shade(look(AppTheme.PHONE), night = true))
        assertEquals(Shade.AMOLED, LookRules.shade(look(AppTheme.PHONE, amoled = true), night = true))
    }

    @Test
    fun `belum pernah memilih atau nama asing memakai bawaan`() {
        assertEquals(look(AppTheme.DARK), LookRules.read(null, false, null))
        assertEquals(look(AppTheme.DARK), LookRules.read("SEPIA", false, "PELANGI"))
        // Pilihan Sederhana dari versi uji 1.15.0 kembali ke bawaan.
        assertEquals(look(AppTheme.DARK), LookRules.read("DARK", false, "PLAIN"))
        assertEquals(HoldEffect.WARP, LookRules.read(null, false, "WARP").effect)
        assertEquals(Look(AppTheme.PHONE, true, HoldEffect.WAVES), LookRules.read("PHONE", true, "WAVES"))
    }
}
