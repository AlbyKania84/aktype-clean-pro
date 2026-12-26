package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SafeFileRulesTest {
    private val now = 1_800_000_000_000L
    private val old = now - 3 * SafeFileRules.MIN_AGE_MS
    private val root = SafeFileRules.STORAGE_ROOT

    private fun classify(path: String, modified: Long = old) =
        SafeFileRules.classify("$root/$path", modified, now)

    @Test fun apkHanyaDariDownload() {
        assertEquals(JunkKind.APK, classify("Download/app.apk"))
        assertEquals(JunkKind.APK, classify("Download/Browser/App.XAPK"))
        assertNull(classify("app.apk"))
        assertNull(classify("Kerja/app.apk"))
    }

    @Test fun logDanSementaraHarusBerumurSehari() {
        assertEquals(JunkKind.LOG_TEMP, classify("Game/debug.log"))
        assertEquals(JunkKind.LOG_TEMP, classify("sisa.tmp"))
        assertNull(classify("Game/debug.log", now - 1000))
        assertNull(classify("Game/debug.log", now + 1000))
        assertNull(classify("Game/debug.log", 0))
    }

    @Test fun fotoVideoDokumenTidakPernahSampah() {
        listOf(
            "Download/foto.jpg", "Download/video.mp4", "Download/skripsi.pdf", "Download/data.docx",
            "Download/arsip.zip", "Download/tanpaekstensi", "Download/.log/foto.png",
        ).forEach { assertNull(it, classify(it)) }
    }

    @Test fun folderDilindungi() {
        listOf(
            "DCIM/a.tmp", "Pictures/a.log", "Movies/a.tmp", "Music/a.tmp", "Documents/a.log",
            "Android/data/com.a.b/a.log", "WhatsApp/a.log", "Download/WhatsApp Images/a.apk",
            "Android/media/com.whatsapp/WhatsApp/a.tmp", "MIUI/backup/AllBackup/a.tmp",
            "documents/a.log",
        ).forEach { assertNull(it, classify(it)) }
    }

    @Test fun cacheYangTidakBisaDihapusTidakDitawarkanLagi() {
        assertEquals(0, StuckCache.reclaimable(current = 79, stuck = 79))
        assertEquals(0, StuckCache.reclaimable(current = 50, stuck = 79))
        assertEquals(21, StuckCache.reclaimable(current = 100, stuck = 79))
        assertEquals(100, StuckCache.reclaimable(current = 100, stuck = 0))
    }

    @Test fun pathAnehDitolak() {
        assertNull(classify("Download/../DCIM/a.tmp"))
        assertNull(classify("Download//a.apk"))
        assertNull(SafeFileRules.classify("/data/local/tmp/a.log", old, now))
        assertNull(SafeFileRules.classify("/storage/emulated/01/Download/a.apk", old, now))
        assertFalse(SafeFileRules.mayEnterDirectory(root))
    }

    @Test fun folderSisaHanyaMilikAplikasiYangSudahDihapus() {
        val known = setOf("com.masih.ada")
        assertTrue(SafeFileRules.isOrphan("$root/Android/data/com.sudah.hapus", known))
        assertTrue(SafeFileRules.isOrphan("$root/Android/obb/com.game.lama", known))
        listOf(
            "Android/data/com.masih.ada", "Android/data", "Android/data/", "Android/data/tanpatitik",
            "Android/data/com.a.b/files", "Android/data/..", "Android/data/com.a.b/../com.masih.ada",
            "Android/media/com.foto.app", "Android/data/com.whatsapp", "DCIM/com.a.b",
        ).forEach { assertFalse(it, SafeFileRules.isOrphan("$root/$it", known)) }
    }
}
