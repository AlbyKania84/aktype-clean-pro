package id.abukania.aktype_clean_pro

import java.io.File
import java.nio.file.FileSystemException
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeNoException
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class StorageTreeTest {
    @get:Rule val folder = TemporaryFolder()
    private val root get() = folder.root

    private fun write(path: String, bytes: Int) =
        File(root, path).apply { parentFile!!.mkdirs(); writeBytes(ByteArray(bytes)) }

    private fun read() = StorageTree.read(root.toPath(), { false }) {}!!

    @Before fun fill() {
        write("DCIM/Camera/a.jpg", 100)
        write("DCIM/Camera/b.mp4", 900)
        write("Download/c.jpg", 40)
        write("Download/d.zip", 60)
        write("Proyek/dalam/e.pdf", 30)
        write("Proyek/f.dat", 7)
        write("Android/data/com.x/files/g.bin", 5000)
        write("Android/media/com.x/h.opus", 11)
    }

    @Test fun `setiap file dihitung tepat sekali`() {
        val tree = read()
        assertEquals(100 + 900 + 40 + 60 + 30 + 7 + 11, tree.root.bytes().toInt())
        assertEquals(tree.root.bytes(), StorageCategory.entries.sumOf { tree.root.bytes(it) })
        assertEquals(100, tree.root.bytes(StorageCategory.PHOTOS))
        assertEquals(100, tree.root.bytes(StorageCategory.DOWNLOADS))
        assertEquals(11, tree.root.bytes(StorageCategory.AUDIO))
        assertNull("data aplikasi sudah dihitung Android", tree.find("Android/data"))
    }

    @Test fun `folder terbesar dan file terbesar`() {
        val tree = read()
        assertEquals(listOf("b.mp4", "a.jpg", "d.zip"), tree.largest(3).map { it.name })
        assertEquals(37, tree.find("Proyek")!!.bytes())
        assertEquals(2, tree.find("Proyek")!!.files())
        assertEquals("Proyek/dalam/e.pdf", tree.find("Proyek/dalam/e.pdf")!!.relative)
    }

    @Test fun `folder dan isinya yang sama-sama dipilih tidak terhitung dua kali`() {
        val tree = read()
        assertEquals(2, tree.resolve(listOf("Proyek", "Proyek/dalam", "Proyek/f.dat"), null).size)
        assertEquals(
            "saringan kategori membatasi isi folder",
            listOf("e.pdf"),
            tree.resolve(listOf("Proyek"), StorageCategory.DOCUMENTS).map { it.name },
        )
    }

    @Test fun `folder inti tidak bisa dipilih sekaligus`() {
        for (path in listOf(
            "", "Android", "Android/media", "Android/media/com.x", "DCIM", "Pictures", "Documents", "download",
            "WhatsApp", "WhatsApp/Media", "Lama/WhatsApp Images", "Proyek/../DCIM",
            ".trash-storage", ".trash-storage/DCIM",
        )) {
            assertFalse(path, StorageRules.mayDeleteFolder(path))
        }
        for (path in listOf("Proyek", "DCIM/Lama", "Download/Browser")) {
            assertTrue(path, StorageRules.mayDeleteFolder(path))
        }
        assertThrows(IllegalArgumentException::class.java) { read().resolve(listOf("DCIM"), null) }
    }

    @Test fun `file yang berubah atau hilang tidak dihapus`() {
        val tree = read()
        fun problem(path: String) =
            tree.find(path)!!.let { StorageRules.problem(root.toPath(), path, it.bytes(), it.modifiedMs) }
        assertNull(problem("Proyek/f.dat"))
        write("Proyek/f.dat", 8)
        assertEquals("File berubah sejak dianalisis", problem("Proyek/f.dat"))
        File(root, "Proyek/dalam/e.pdf").delete()
        assertEquals("File sudah tidak ada", problem("Proyek/dalam/e.pdf"))
        assertNotNull(StorageRules.problem(root.toPath(), "Proyek/../DCIM/Camera/a.jpg", 100, 0))
        assertNotNull(StorageRules.problem(root.toPath(), "Android/data/com.x/files/g.bin", 5000, 0))
    }

    @Test fun `tautan simbolik tidak diikuti dan tidak dihitung`() {
        val before = read().root.bytes()
        try {
            Files.createSymbolicLink(File(root, "Tautan").toPath(), File(root, "DCIM").toPath())
        } catch (e: FileSystemException) {
            assumeNoException(e) // Windows tanpa mode pengembang; diuji juga di emulator.
        }
        val tree = read()
        assertEquals(before, tree.root.bytes())
        assertNull(tree.find("Tautan"))
        val photo = tree.find("DCIM/Camera/a.jpg")!!
        assertEquals(
            "Lokasinya berpindah",
            StorageRules.problem(root.toPath(), "Tautan/Camera/a.jpg", photo.bytes(), photo.modifiedMs),
        )
    }

    @Test fun `pembatalan menghentikan pembacaan`() {
        var seen = 0
        assertNull(StorageTree.read(root.toPath(), { seen >= 2 }) { seen = it })
        assertEquals(2, seen)
    }
}
