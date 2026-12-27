package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SafeFileRulesTest {
    private val now = 1_800_000_000_000L
    private val old = now - 3 * SafeFileRules.MIN_AGE_MS
    private val root = SafeFileRules.STORAGE_ROOT

    private fun classify(path: String, modified: Long = old) =
        SafeFileRules.classify("$root/$path", modified, now)

    @Test fun pemasangHanyaDariDownloadMemoriInternal() {
        assertEquals(JunkKind.APK, classify("Download/app.apk"))
        assertEquals(JunkKind.APK, classify("Download/Browser/App.XAPK"))
        listOf("app.apk", "Kerja/app.apks", "Telegram/x/a.apkm", "Kerja/Download/a.apk", "Downloads/a.apk")
            .forEach { assertNull(it, classify(it)) }
    }

    @Test fun kartuSdTidakPernahDianggapSisa() {
        listOf("a.apk", "Download/a.apk", "Kerja/a.xapk", "Game/debug.log", "a.tmp").forEach {
            assertNull(it, SafeFileRules.classify("/storage/1234-ABCD/$it", old, now))
        }
        assertFalse(SafeFileRules.mayEnterDirectory("/storage/1234-ABCD/Download"))
        assertFalse(SafeFileRules.isOrphan("/storage/1234-ABCD/Android/media/com.sudah.hapus", setOf("a.b")))
    }

    @Test fun pemasangDiFolderCadanganAtauDilindungiBukanSisa() {
        listOf(
            "Backup/app.apk", "Download/AppBackup/a.apk", "Cadangan Aplikasi/a.apk", "MIUI/backup/a.apk",
            "WhatsApp/a.apk", "Documents/a.apk", "Android/data/com.a.b/a.apk", "Android/media/com.a.b/a.apk",
            "DCIM/a.apk", "Download/.pending-123-a.apk", "Download/.trashed-123-a.apk",
        ).forEach { assertNull(it, classify(it)) }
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
            "Android/media/com.masih.ada", "Android/media/com.whatsapp", "Android/media/com.whatsapp.w4b",
            "Android/media/com.a.b/isi", "Android/data/com.whatsapp", "DCIM/com.a.b",
        ).forEach { assertFalse(it, SafeFileRules.isOrphan("$root/$it", known)) }
        assertTrue(SafeFileRules.isOrphan("$root/Android/media/com.foto.app", known))
    }

    @Test fun sisaDiAndroidMediaDipisahkan() {
        val media = SafeFileRules.orphan("$root/Android/media/com.foto.app\t90\t5\t3")!!
        assertEquals(JunkKind.ORPHAN_MEDIA, media.kind)
        assertEquals(3L, media.innerCount)
        assertEquals("com.foto.app", media.name)
        assertEquals(JunkKind.ORPHAN, SafeFileRules.orphan("$root/Android/obb/com.foto.app\t90\t5\t0")!!.kind)
    }

    @Test fun barisRusakTidakMenggagalkanDaftar() {
        listOf("", "x", "$root/Android/data/com.a.b\t1\t2", "$root/Android/data/com.a.b\tx\t2\t0", "$root/DCIM\t1\t2\t0")
            .forEach { assertNull(it, SafeFileRules.orphan(it)) }
    }

    @Test fun sisaMediaYangBerubahSejakDipindaiDitolak() {
        fun media(bytes: Long, count: Long) =
            SafeFileRules.orphan("$root/Android/media/com.foto.app\t$bytes\t5\t$count")!!
        assertNull(SafeFileRules.changed(media(90, 3), media(90, 3)))
        assertNotNull(SafeFileRules.changed(media(90, 3), media(95, 3)))
        assertNotNull(SafeFileRules.changed(media(90, 3), media(90, 4)))
        // Tidak ada lagi di daftar: foldernya hilang atau aplikasinya sudah dipasang lagi.
        assertNotNull(SafeFileRules.changed(media(90, 3), null))
    }

    @Test fun statusPemasang() {
        fun status(file: Long?, installed: Long?) = SafeFileRules.installerNote(file, installed)
        assertEquals("Sudah terpasang", status(7, 7))
        assertEquals("Versi lebih lama dari yang terpasang", status(6, 7))
        assertEquals("Lebih baru dari yang terpasang", status(8, 7))
        assertEquals("Belum terpasang", status(8, null))
        assertEquals("Tidak terbaca", status(null, null))
        assertEquals("Tidak terbaca", status(null, 7))
    }
}
