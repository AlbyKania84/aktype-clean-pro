package id.abukania.aktype_clean_pro

import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class EmptyFoldersTest {
    @get:Rule val temp = TemporaryFolder()

    private val now = System.currentTimeMillis()
    private val old = now - 3 * SafeFileRules.MIN_AGE_MS
    private lateinit var root: File
    private var stored: String? = "lengkap"
    private val remover = FileRemover(DeletionGate({ stored }, { true }))

    @Before fun siapkan() {
        root = temp.newFolder("sdcard").canonicalFile
    }

    private fun folder(path: String) = File(root, path).apply { mkdirs() }

    private fun file(path: String) = File(root, path).apply { parentFile!!.mkdirs(); writeText("isi") }

    /** Semua folder dianggap lama, kecuali [young]. */
    private fun age(vararg young: String) {
        root.walkBottomUp().filter { it.isDirectory }.forEach { it.setLastModified(old) }
        young.forEach { File(root, it).setLastModified(now - 1000) }
    }

    private fun find() = EmptyFolders.find(root.toPath(), now)
        .associate { it.path.toFile().relativeTo(root).invariantSeparatorsPath to it.folders }

    private fun delete(path: String): String? {
        val plan = EmptyFolders.plan(root.toPath(), File(root, path).toPath(), now)
        return plan.problem ?: remover.emptyTree(plan.folders)
    }

    @Test fun `folder kosong bersarang tampil sebagai induk teratasnya`() {
        folder("Lama/a/b/c"); folder("Lama/d"); folder("Sendiri")
        age()
        assertEquals(mapOf("Lama" to 5, "Sendiri" to 1), find())
    }

    @Test fun `induk yang berisi file tidak ikut, cabang kosongnya ikut`() {
        file("Game/save.dat"); folder("Game/cache/x")
        age()
        assertEquals(mapOf("Game/cache" to 2), find())
    }

    @Test fun `folder standar, Android, WhatsApp, cadangan, dan tersembunyi dikecualikan`() {
        listOf(
            "DCIM", "Pictures", "Download", "documents", "Music", "Android/data/com.a.b", "Android/media/com.a.b",
            "WhatsApp/Media", "Foto/WhatsApp Images", "MIUI/backup/AllBackup", "Cadangan HP/a", ".thumbnails/x",
            "DCIM/Camera",
        ).forEach(::folder)
        age()
        assertEquals(emptyMap<String, Int>(), find())
    }

    @Test fun `album kosong di dalam folder standar boleh ditawarkan`() {
        folder("Pictures/Album lama")
        age()
        assertEquals(mapOf("Pictures/Album lama" to 1), find())
    }

    @Test fun `file dan folder tersembunyi membuat folder tidak kosong`() {
        file("A/.nomedia"); file("B/x/.rahasia"); folder("C/.simpan"); folder("D/backup")
        age()
        assertEquals(emptyMap<String, Int>(), find())
    }

    @Test fun `folder yang diubah dalam sehari dilewati, juga induknya`() {
        folder("Baru"); folder("Induk/baru"); folder("Induk/lama")
        age("Baru", "Induk/baru")
        assertEquals(mapOf("Induk/lama" to 1), find())
    }

    @Test fun `folder yang tidak terbaca bukan folder kosong`() {
        folder("Tertutup/x"); folder("Terbuka")
        age()
        val found = EmptyFolders.find(root.toPath(), now) {
            if (it.fileName.toString() == "x") throw IOException("ditolak") else EmptyFolders.children(it)
        }
        assertEquals(listOf("Terbuka"), found.map { it.path.fileName.toString() })
    }

    @Test fun `tautan tidak diikuti dan membuat induknya tidak kosong`() {
        val target = file("Berisi/foto.jpg").parentFile!!
        folder("Penaut")
        link(File(root, "Penaut/tautan"), target)
        age()
        assertEquals(emptyMap<String, Int>(), find())
        assertNotNull(delete("Penaut/tautan"))
        assertNotNull(delete("Penaut"))
        assertTrue(File(target, "foto.jpg").exists())
    }

    @Test fun `induk yang diganti tautan ditolak`() {
        folder("Luar/kosong"); link(File(root, "Tautan"), File(root, "Luar"))
        age()
        assertNotNull(delete("Tautan/kosong"))
        assertTrue(File(root, "Luar/kosong").exists())
    }

    @Test fun `menghapus seluruh susunan kosong tanpa menyentuh tetangganya`() {
        folder("Lama/a/b"); val lain = file("Lain/catatan.txt")
        age()
        assertNull(delete("Lama"))
        assertFalse(File(root, "Lama").exists())
        assertEquals("isi", lain.readText())
    }

    @Test fun `file yang muncul sebelum diperiksa menolak penghapusan`() {
        folder("Lama/a/b")
        age()
        assertEquals(1, find().size)
        val baru = file("Lama/a/b/foto.jpg")
        age()
        assertNotNull(delete("Lama"))
        assertTrue(baru.exists())
    }

    @Test fun `file yang muncul sesudah diperiksa tidak ikut terhapus`() {
        folder("Lama/a"); folder("Lama/z")
        age()
        val plan = EmptyFolders.plan(root.toPath(), File(root, "Lama").toPath(), now)
        assertNull(plan.problem)
        val baru = file("Lama/z/foto.jpg")
        assertNotNull(remover.emptyTree(plan.folders))
        assertEquals("isi", baru.readText())
    }

    @Test fun `folder yang berganti menjadi file tidak ikut terhapus`() {
        folder("Lama")
        age()
        val plan = EmptyFolders.plan(root.toPath(), File(root, "Lama").toPath(), now)
        val pengganti = File(root, "Lama").apply { delete(); writeText("isi") }
        assertNotNull(remover.emptyTree(plan.folders))
        assertEquals("isi", pengganti.readText())
    }

    @Test fun `permintaan di luar aturan ditolak walau foldernya kosong`() {
        listOf("DCIM", "Android/data/com.a.b", "WhatsApp/x", "Backup/x", ".x", "Baru").forEach(::folder)
        age("Baru")
        listOf("DCIM", "Android/data/com.a.b", "WhatsApp/x", "Backup/x", ".x", "Baru", "", "Tidak ada", "../sdcard/Lama")
            .forEach { assertNotNull(it, delete(it)) }
        assertTrue(File(root, "DCIM").exists() && File(root, "Baru").exists())
    }

    @Test fun `mode Hanya cache menolak menghapus folder kosong`() {
        folder("Lama")
        age()
        stored = null
        assertNotNull(delete("Lama"))
        assertTrue(File(root, "Lama").exists())
    }

    /** Windows menolak tautan simbolik tanpa izin khusus, jadi di sana dipakai junction. */
    private fun link(link: File, target: File) {
        try {
            Files.createSymbolicLink(link.toPath(), target.toPath())
        } catch (_: IOException) {
            val made = ProcessBuilder("cmd", "/c", "mklink", "/J", link.path, target.path).start()
            assumeTrue(made.waitFor(10, TimeUnit.SECONDS) && made.exitValue() == 0)
        }
    }
}
