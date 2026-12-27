package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class CacheFoldersTest {
    private fun app(name: String, bytes: Long, internal: Long, vararg folders: FolderSize) =
        AppCache(name, name, bytes, 0, internal, folders.toList())

    private fun junk(path: String, bytes: Long, kind: JunkKind) =
        JunkFile(path, path.substringAfterLast('/'), bytes, kind, 1)

    @Test fun folderKecilDigabungTanpaKehilanganUkuran() {
        val folders = (1L..10L).map { FolderSize("/c/$it", it * 10, it) }
        val limited = CacheFolders.limit(folders, "/c", max = 3)
        assertEquals(listOf("/c/10", "/c/9", "/c/8", "/c/*"), limited.map { it.path })
        assertEquals(folders.sumOf { it.bytes }, limited.sumOf { it.bytes })
        assertEquals(folders.sumOf { it.fileCount }, limited.sumOf { it.fileCount })
    }

    @Test fun barisDiuraikanPerAplikasi() {
        val parsed = CacheFolders.parse(listOf("a.b\t/x/satu\t10\t2", "a.b\t/x/dua\t5\t1", "c.d\t/y\t7\t3", "rusak"))
        assertEquals(setOf("a.b", "c.d"), parsed.keys)
        assertEquals(15, parsed.getValue("a.b").sumOf { it.bytes })
    }

    @Test fun folderHilangDanFolderBaruIkutDibandingkan() {
        val changes = CacheFolders.compare(
            before = listOf(FolderSize("/a", 100, 4), FolderSize("/b", 300, 9)),
            after = listOf(FolderSize("/b", 20, 1), FolderSize("/baru", 5, 1)),
        )
        assertEquals(listOf("/b", "/a", "/baru"), changes.map { it.path })
        assertEquals(FolderChange("/a", 100, 0, 4, 0), changes[1])
        assertEquals(FolderChange("/baru", 0, 5, 0, 1), changes[2])
    }

    @Test fun aplikasiMemuatInternalDanFolder() {
        val result = CacheFolders.compareApps(
            before = listOf(app("satu.x", 500, 200, FolderSize("/f", 300, 3)), app("kosong.x", 0, 0)),
            after = listOf(app("satu.x", 150, 150)),
        ).single()
        assertEquals(500L to 150L, result.beforeBytes to result.afterBytes)
        assertEquals(200L to 150L, result.internalBefore to result.internalAfter)
        assertEquals(FolderChange("/f", 300, 0, 3, 0), result.folders.single())
    }

    @Test fun fileSisaDikelompokkanPerKategoriDanFolder() {
        val a = junk("/d/a.apk", 10, JunkKind.APK)
        val b = junk("/d/sub/b.apk", 20, JunkKind.APK)
        val orphan = junk("/data/com.lama.x", 70, JunkKind.ORPHAN)
        val baru = junk("/d/baru.apk", 99, JunkKind.APK)
        val changes = CacheFolders.compareFiles(listOf(a, b, orphan), listOf(b, orphan, baru)).associateBy { it.kind }
        val apk = changes.getValue(JunkKind.APK)
        assertEquals(30L to 20L, apk.beforeBytes to apk.afterBytes)
        assertEquals(FolderChange("/d", 10, 0, 1, 0), apk.folders.single { it.path == "/d" })
        assertEquals("/data/com.lama.x", changes.getValue(JunkKind.ORPHAN).folders.single().path)
    }

    @Test fun folderCacheHanyaUntukNamaPaketYangWajar() {
        assertEquals("/storage/emulated/0/Android/data/com.a.b/cache", SafeFileRules.cacheFolder("com.a.b"))
        listOf("..", "com.a/../../DCIM", "tanpatitik", "").forEach { assertNull(SafeFileRules.cacheFolder(it)) }
    }

    @Test fun yangDitolakTidakTerhitungTerhapus() {
        val kosong = junk("/s/Lama", 0, JunkKind.EMPTY_FOLDER)
        val terisi = junk("/s/Rebutan", 0, JunkKind.EMPTY_FOLDER)
        val terpasang = junk("/s/Android/media/com.a.b", 70, JunkKind.ORPHAN_MEDIA)
        // Pemindaian ulang tidak menemukan ketiganya, tetapi hanya satu yang benar-benar dihapus.
        val changes = CacheFolders.compareFiles(
            listOf(kosong, terisi, terpasang), emptyList(), setOf(terisi.path, terpasang.path),
        ).associateBy { it.kind }
        val folders = changes.getValue(JunkKind.EMPTY_FOLDER).folders.single()
        assertEquals(2L to 1L, folders.beforeFiles to folders.afterFiles)
        assertEquals(70L, changes.getValue(JunkKind.ORPHAN_MEDIA).afterBytes)
    }
}
