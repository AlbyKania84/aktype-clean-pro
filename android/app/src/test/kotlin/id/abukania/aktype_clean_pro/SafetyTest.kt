package id.abukania.aktype_clean_pro

import java.io.File
import java.io.IOException
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class SafetyTest {
    @get:Rule val temp = TemporaryFolder()

    private var stored: String? = null
    private val gate = DeletionGate({ stored }, { stored = it; true })
    private val remover = FileRemover(gate)

    private class Shell : ShellOperations {
        val deleted = mutableListOf<String>()
        override fun identify() = "2000"
        override fun trimCaches() = ""
        override fun listOrphans(knownPackages: List<String>) = emptyList<String>()
        override fun deleteOrphan(path: String) = "".also { deleted += path }
        override fun listCacheFolders(packages: List<String>) = emptyList<String>()
        override fun allowAutoConnect() = ""
        override fun removeApp(user: Int, packageName: String) = "".also { deleted += packageName }
        override fun restoreApp(user: Int, packageName: String) = ""
    }

    // Mode

    @Test
    fun `mode kosong, rusak, atau gagal dibaca dianggap Hanya cache`() {
        for (value in listOf(null, "", "LENGKAP", "lengkap ", "full", "1")) {
            stored = value
            assertEquals(CleanMode.CACHE_ONLY, gate.mode)
            assertNotNull(gate.refusal())
        }
        val broken = DeletionGate({ throw ClassCastException() }, { true })
        assertEquals(CleanMode.CACHE_ONLY, broken.mode)
    }

    @Test
    fun `mode Lengkap perlu persetujuan dan harus benar-benar tersimpan`() {
        assertNotNull(gate.change(CleanMode.FULL, understood = false))
        assertEquals(CleanMode.CACHE_ONLY, gate.mode)
        assertNull(gate.change(CleanMode.FULL, understood = true))
        assertEquals(CleanMode.FULL, gate.mode)
        assertNull(gate.change(CleanMode.CACHE_ONLY, understood = false))
        assertEquals(CleanMode.CACHE_ONLY, gate.mode)
        assertEquals("Mode tidak bisa disimpan", DeletionGate({ null }, { false }).change(CleanMode.FULL, true))
    }

    @Test
    fun `mode dan Riwayat tidak bisa diubah selama pembersihan`() = runBlocking {
        gate.session {
            gate.session { }
            assertEquals("Tunggu sampai pembersihan selesai", gate.change(CleanMode.FULL, true))
            assertNotNull(gate.whenIdle { null })
        }
        assertNull(gate.change(CleanMode.FULL, true))
        runCatching { gate.session { throw IOException() } }
        assertNull("dibuka lagi walau gagal", gate.change(CleanMode.CACHE_ONLY, false))
    }

    // Tiap jalur penghapusan

    @Test
    fun `Hanya cache menolak file sisa dan file pilihan penganalisis`() {
        val file = temp.newFile("a.apk").apply { writeText("isi") }
        assertNotNull(remover.file(file))
        assertEquals("isi", file.readText())
        stored = "lengkap"
        assertNull(remover.file(file))
        assertFalse(file.exists())
        assertEquals("Ditolak oleh sistem", remover.file(file))
    }

    @Test
    fun `Hanya cache menolak folder yatim sebelum sampai ke proses shell`() {
        val shell = Shell()
        assertNotNull(remover.orphan("/x", shell))
        assertTrue(shell.deleted.isEmpty())
        stored = "lengkap"
        assertNull(remover.orphan("/x", shell))
        assertEquals(listOf("/x"), shell.deleted)
    }

    @Test
    fun `Hanya cache tidak pernah membuka dialog sampah`() = runBlocking {
        var asked = 0
        assertFalse(remover.trash(listOf(1)) { asked++; true })
        assertEquals(0, asked)
        stored = "lengkap"
        assertTrue(remover.trash(List(1500) { it }) { asked++; true })
        assertEquals(2, asked)
        // Mode yang rusak di antara dua kelompok menghentikan kelompok berikutnya.
        asked = 0
        assertFalse(remover.trash(List(1500) { it }) { asked++; stored = null; true })
        assertEquals(1, asked)
    }

    @Test
    fun `Hanya cache menolak menghapus folder kosong`() {
        val folder = temp.newFolder("kosong")
        remover.emptyFolder(folder)
        assertTrue(folder.exists())
        stored = "lengkap"
        val filled = temp.newFolder("berisi").also { File(it, "a").writeText("a") }
        remover.emptyFolder(filled)
        assertTrue(File(filled, "a").exists())
        remover.emptyFolder(folder)
        assertFalse(folder.exists())
    }

    /** Penghapusan baru di tempat lain akan melewati gerbang; tes ini menahannya. */
    @Test
    fun `tidak ada penghapusan file di luar gerbang`() {
        val pattern = Regex("""\.delete\(|Files\.delete|deleteRecursively|createDeleteRequest|createTrashRequest|deleteOrphan\(path\)""")
        val sources = File("src/main/kotlin/id/abukania/aktype_clean_pro").listFiles()!!
        assertTrue(sources.size > 20)
        val found = sources.filter { file -> file.readLines().any { "= analyzer.delete(" !in it && pattern.containsMatchIn(it) } }.map { it.name }.toSet()
        assertEquals(
            // Proses shell hanya dipanggil lewat FileRemover; HistoryStore hanya catatannya sendiri.
            setOf(
                "DeletionGate.kt", "HistoryStore.kt", "TrashBin.kt", "CleanerEngine.kt",
                "ShellOperations.kt", "ShellCleaner.kt",
            ),
            found,
        )
        val engine = File("src/main/kotlin/id/abukania/aktype_clean_pro/CleanerEngine.kt").readText()
        assertFalse(Regex("""\.delete\(|it\.deleteOrphan""").containsMatchIn(engine))
        val trash = File("src/main/kotlin/id/abukania/aktype_clean_pro/TrashBin.kt").readText()
        assertTrue(trash.indexOf("remover().trash(") in 0 until trash.indexOf("createTrashRequest"))
    }

    // Riwayat

    private var clock = 1_000L
    private val folder by lazy { File(temp.root, "riwayat") }
    private fun store(entries: Int = 100, files: Int = 5_000) = HistoryStore(folder, entries, files) { clock }

    private fun HistoryStore.files(vararg names: String) = begin(
        HistorySource.ANALYZER, CleanMode.FULL, null, false, emptyList(),
        names.map { HistoryFile(it, 10, FileOutcome.PENDING) },
    )

    @Test
    fun `niat sudah di disk sebelum dihapus, dan proses terputus terlihat`() {
        val first = store()
        first.files("a", "b")
        assertFalse("masih berjalan", first.list().entries.single().interrupted)
        // Proses baru membuka folder yang sama.
        val summary = store().list().entries.single()
        assertTrue(summary.interrupted)
        assertNull(summary.finishedMs)
        assertEquals(2, summary.pendingCount)
        assertEquals(listOf("a", "b"), store().entry(summary.id)!!.files.map { it.path })
    }

    @Test
    fun `gagal di tengah proses yang sama juga tampil terputus`() {
        val store = store()
        store.files("a").close()
        assertTrue(store.list().entries.single().interrupted)
    }

    @Test
    fun `hasil file tersimpan apa adanya`() {
        val store = store()
        val note = store.files("a", "b", "c", "d é")
        note.record("a", FileOutcome.DELETED)
        note.record("b", FileOutcome.TRASHED, expiresMs = 99)
        note.record("c", FileOutcome.FAILED, "Ditolak oleh sistem")
        note.record("d é", FileOutcome.TRASHED)
        note.finish(listOf(SpaceChange(null, 5, 25), SpaceChange("Kartu SD", 7, 9)))
        note.close()
        val entry = store().entry(note.id)!!
        val s = entry.summary
        assertFalse(s.interrupted)
        assertEquals(listOf(1L, 10L, 2L, 20L, 1L, 0L), listOf(s.deletedCount, s.deletedBytes, s.trashedCount, s.trashedBytes, s.failedCount, s.pendingCount))
        assertEquals(listOf(null, 99L, null, null), entry.files.map { it.expiresMs })
        assertEquals("Ditolak oleh sistem", entry.files[2].reason)
        assertEquals(listOf(SpaceChange(null, 5, 25), SpaceChange("Kartu SD", 7, 9)), s.spaces)
        assertEquals(CleanMode.FULL, s.mode)
    }

    @Test
    fun `cache hanya dihitung dari aplikasi yang memang mengecil`() {
        val store = store()
        val apps = listOf(HistoryApp("a", "A", 100), HistoryApp("b", "B", 50), HistoryApp("c", "C", 7), HistoryApp("d", "D", 9))
        val note = store.begin(HistorySource.CLEAN, CleanMode.CACHE_ONLY, ShellPath.ADB, true, apps, emptyList())
        note.finish(emptyList(), mapOf("a" to 10L, "b" to 60L, "c" to 7L))
        note.close()
        val entry = store.entry(note.id)!!
        assertEquals(90, entry.summary.cacheFreedBytes)
        assertEquals(1, entry.summary.cacheApps)
        assertTrue(entry.summary.cacheMeasured)
        assertEquals(ShellPath.ADB, entry.summary.path)
        assertEquals(listOf(10L, 60L, 7L, null), entry.apps.map { it.afterBytes })
    }

    @Test
    fun `cache yang tidak terukur tidak dianggap terhapus`() {
        val store = store()
        val note = store.begin(
            HistorySource.CLEAN, CleanMode.CACHE_ONLY, null, true, listOf(HistoryApp("a", "A", 100)), emptyList(),
        )
        note.finish(emptyList(), null, "Sambungan gagal")
        val summary = store.list().entries.single()
        assertFalse(summary.cacheMeasured)
        assertEquals(0, summary.cacheFreedBytes)
        assertEquals("Sambungan gagal", summary.cacheError)
    }

    @Test
    fun `urut dari terbaru dan jumlahnya dibatasi`() {
        val store = store(entries = 3)
        repeat(5) {
            clock += 1
            store.files("$it").close()
        }
        store.files("sama waktu").close()
        val ids = store.list().entries.map { it.id }
        assertEquals(listOf(1006L, 1005L, 1004L), ids)
    }

    @Test
    fun `file di atas batas tetap dihitung di ringkasan`() {
        val note = store(files = 2).files("a", "b", "c")
        for (name in listOf("a", "b", "c")) note.record(name, FileOutcome.DELETED)
        note.finish(emptyList())
        val entry = store().entry(note.id)!!
        assertEquals(3, entry.summary.deletedCount)
        assertEquals(2, entry.files.size)
        assertEquals(1, entry.omittedFiles)
    }

    @Test
    fun `catatan rusak dihitung, bukan disembunyikan atau menutup yang lain`() {
        store().files("a").close()
        File(folder, "5.catatan").writeBytes(byteArrayOf(0, 0, 0, 1, 0))
        File(folder, "7.baru").writeText("setengah")
        val list = store().list()
        assertEquals(1, list.entries.size)
        assertEquals(1, list.unreadable)
        assertNull(store().entry(5))
    }

    @Test
    fun `riwayat yang tidak bisa ditulis melempar kesalahan sebelum menghapus`() {
        folder.writeText("bukan folder")
        assertThrows(IOException::class.java) { store().files("a") }
    }

    @Test
    fun `hapus riwayat hanya menghapus catatan yang sudah selesai`() {
        val outside = temp.newFile("foto.jpg")
        val store = store()
        store.files(outside.path).close()
        val running = store.files("b")
        assertTrue(store.clear())
        assertEquals(listOf(running.id), store.list().entries.map { it.id })
        assertTrue(outside.exists())
        running.discard()
        assertTrue(store.list().entries.isEmpty())
    }
}
