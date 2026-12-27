package id.abukania.aktype_clean_pro

import java.io.DataOutputStream
import java.io.File
import java.nio.file.Files
import java.util.concurrent.CountDownLatch
import kotlin.concurrent.thread
import kotlin.random.Random
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeNoException
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class DuplicateTest {
    @get:Rule val temp = TemporaryFolder()

    private val root by lazy { temp.root.toPath().toRealPath() }
    private var mode = "lengkap"
    private val remover = FileRemover(DeletionGate({ mode }, { true }))
    private val checker by lazy { CopyChecker() }

    private val volume by lazy { Volume("utama", root.toString(), "Memori internal", VolumeKind.INTERNAL) }

    private fun put(relative: String, content: ByteArray): CopyFile {
        val file = root.resolve(relative).toFile()
        file.parentFile!!.mkdirs()
        file.writeBytes(content)
        return CopyFile(volume, relative, file.length(), file.lastModified())
    }

    private fun exists(relative: String) = root.resolve(relative).toFile().exists()

    private fun find(vararg files: CopyFile) = runBlocking {
        DuplicateFinder({ false }) { _, _, _ -> }.find(files.toList())!!
    }

    private fun remove(victim: CopyFile, vararg keepers: CopyFile) =
        remover.duplicate(checker, CopyChoice(victim, keepers.toList()))

    private val big = Random(1).nextBytes(300_000)

    // Mencari

    @Test
    fun `hanya isi yang sama persis yang dikelompokkan`() {
        val a = put("DCIM/a.jpg", big)
        val b = put("Download/lain nama.bin", big)
        val sameSize = put("c.jpg", Random(2).nextBytes(big.size))
        val otherEnd = put("d.jpg", big.copyOf().also { it[it.size - 1]++ })
        // Lolos hash sebagian karena bedanya di luar bagian awal, tengah, dan akhir.
        val hidden = put("e.jpg", big.copyOf().also { it[60_000]++ })
        val sameName = put("x/a.jpg", ByteArray(10) { 1 })
        val found = find(a, b, sameSize, otherEnd, hidden, sameName)
        assertEquals(setOf(a, b), found.groups.single().copies.toSet())
        assertEquals(big.size.toLong(), found.groups.single().savable)
    }

    @Test
    fun `kelompok urut dari ruang yang paling bisa dihemat`() {
        val small = ByteArray(1000) { 3 }
        val files = List(4) { put("kecil/$it", small) } + List(2) { put("besar/$it", big) }
        val groups = find(*files.toTypedArray()).groups
        assertEquals(listOf(300_000L, 3_000L), groups.map { it.savable })
    }

    @Test
    fun `file yang berubah atau hilang saat dipindai dilewati`() {
        val a = put("a", big)
        val b = put("b", big)
        val gone = put("c", big).also { root.resolve("c").toFile().delete() }
        put("b", big + 1)
        val found = find(a, b, gone)
        assertTrue(found.groups.isEmpty())
        assertEquals(2, found.unreadable)
    }

    @Test
    fun `pemindaian yang dibatalkan tidak memberi hasil`() = runBlocking {
        val files = List(3) { put("$it", big) }
        assertNull(DuplicateFinder({ true }) { _, _, _ -> }.find(files))
    }

    @Test
    fun `file kosong, data aplikasi, dan tempat sampah tidak dihitung`() {
        assertTrue(DuplicateRules.counts("DCIM/a.jpg", 1))
        assertTrue(DuplicateRules.counts("Android/media/com.a/a.jpg", 1))
        for (path in listOf(
            "Android/data/com.a/x", "Android/obb/com.a/x", ".trash-storage/DCIM/a", "DCIM/.trashed-123-a.jpg",
            "DCIM/.pending-1-a.jpg", "MIUI/Gallery/cloud/.trashBin/a.jpg", ".RecycleBin/a",
        )) assertFalse(path, DuplicateRules.counts(path, 1))
        assertFalse(DuplicateRules.counts("DCIM/a.jpg", 0))
        assertEquals(CopyPlace.WHATSAPP, DuplicateRules.place("Android/media/com.whatsapp/WhatsApp/Media/a.jpg"))
        assertEquals(CopyPlace.APP_FOLDER, DuplicateRules.place("Android/media/org.lain/a.jpg"))
        assertEquals(CopyPlace.NORMAL, DuplicateRules.place("Download/whatsapp.jpg"))
    }

    // Jaminan satu salinan

    @Test
    fun `memilih semua salinan ditolak seluruhnya`() {
        val one = CopyGroup(1, listOf(CopyFile(volume, "a", 1, 1), CopyFile(volume, "b", 1, 1), CopyFile(volume, "c", 1, 1)))
        val two = CopyGroup(1, listOf(CopyFile(volume, "d", 1, 1), CopyFile(volume, "e", 1, 1)))
        val groups = listOf(one, two)
        fun names(vararg relative: String) = relative.map(volume::absolute).toSet()
        assertThrows(IllegalArgumentException::class.java) { DuplicateRules.choose(groups, names("a", "d", "e")) }
        assertThrows(IllegalArgumentException::class.java) { DuplicateRules.choose(groups, names("a", "bukan duplikat")) }
        val choices = DuplicateRules.choose(groups, names("a", "b", "d"))
        assertEquals(listOf("a", "b", "d"), choices.map { it.victim.relative })
        assertEquals(listOf("c"), choices[1].keepers.map { it.relative })
        assertEquals(listOf("e"), choices[2].keepers.map { it.relative })
    }

    @Test
    fun `semua salinan hanya untuk kelompok yang disetujui satu per satu`() {
        val groups = listOf("ab", "de").map { pair -> CopyGroup(1, pair.map { CopyFile(volume, "$it", 1, 1) }) }
        fun names(vararg relative: String) = relative.map(volume::absolute).toSet()
        val all = names("a", "b", "d", "e")
        assertThrows(IllegalArgumentException::class.java) { DuplicateRules.choose(groups, all, names("a")) }
        assertThrows(IllegalArgumentException::class.java) { DuplicateRules.choose(groups, names("a", "b"), names("d")) }
        val choices = DuplicateRules.choose(groups, names("a", "b", "d"), names("a"))
        assertEquals(listOf(true, true, false), choices.map { it.leavesNone })
        // Persetujuan tidak melonggarkan kelompok yang masih menyisakan salinan.
        assertFalse(DuplicateRules.choose(groups, names("a"), names("a")).single().leavesNone)
    }

    @Test
    fun `semua salinan yang disetujui dihapus, tetap dengan pemeriksaan file`() {
        val a = put("a", big)
        val b = put("b", big)
        fun last(victim: CopyFile) = remover.duplicate(checker, CopyChoice(victim, emptyList(), leavesNone = true))
        assertNull(last(a).problem)
        assertNull(last(a.copy(relative = "b", modifiedMs = b.modifiedMs)).problem)
        assertFalse(exists("a") || exists("b"))
        val c = put("c", big)
        root.resolve("c").toFile().setLastModified(c.modifiedMs + 5000)
        assertEquals("File berubah sejak dianalisis", last(c).problem)
        mode = "hanya_cache"
        assertTrue(last(put("d", big)).problem!!.contains("Hanya cache"))
        assertTrue(exists("c") && exists("d"))
    }

    @Test
    fun `salinan dihapus dan lokasi yang disimpan dilaporkan`() {
        val a = put("a", big)
        val b = put("b", big)
        val proof = remove(a, b)
        assertNull(proof.problem)
        assertEquals("b", proof.kept!!.relative)
        assertFalse(exists("a"))
        assertTrue(big.contentEquals(root.resolve("b").toFile().readBytes()))
    }

    @Test
    fun `salinan yang disimpan hilang, berubah, atau terpotong membuat penghapusan ditolak`() {
        val a = put("a", big)
        val b = put("b", big)
        root.resolve("b").toFile().delete()
        assertNotNull(remove(a, b).problem)
        put("b", big.copyOf().also { it[150_000]++ })
        assertTrue(remove(a, b).problem!!.contains("tidak sama"))
        put("b", big.copyOf(1000))
        assertNotNull(remove(a, b).problem)
        assertNotNull(remove(a).problem)
        assertTrue(exists("a"))
    }

    @Test
    fun `satu salinan simpanan yang masih utuh sudah cukup`() {
        val a = put("a", big)
        val missing = CopyFile(volume, "hilang", a.bytes, a.modifiedMs)
        val c = put("c", big)
        val proof = remove(a, missing, c)
        assertNull(proof.problem)
        assertEquals("c", proof.kept!!.relative)
    }

    @Test
    fun `file pilihan yang berubah sejak dipindai tidak dihapus`() {
        val a = put("a", big)
        val b = put("b", big)
        root.resolve("a").toFile().setLastModified(a.modifiedMs + 5000)
        assertEquals("File berubah sejak dianalisis", remove(a, b).problem)
        put("a", big + 1)
        assertNotNull(remove(a, b).problem)
        assertTrue(exists("a"))
    }

    @Test
    fun `dua nama untuk file yang sama bukan duplikat`() {
        val a = put("a", big)
        try {
            Files.createLink(root.resolve("b"), root.resolve("a"))
        } catch (e: Exception) {
            assumeNoException(e)
        }
        assertEquals("Keduanya menunjuk ke file yang sama", remove(a, a.copy(relative = "b")).problem)
        assertEquals("Keduanya menunjuk ke file yang sama", remove(a, a).problem)
        assertTrue(exists("a"))
    }

    @Test
    fun `dua permintaan bersamaan selalu menyisakan satu salinan`() {
        repeat(40) { round ->
            val a = put("$round/a", big)
            val b = put("$round/b", big)
            val start = CountDownLatch(1)
            val workers = listOf(a to b, b to a).map { (victim, keeper) ->
                thread { start.await(); remove(victim, keeper) }
            }
            start.countDown()
            workers.forEach { it.join() }
            assertEquals(1, listOf(a, b).count { exists(it.relative) })
        }
    }

    @Test
    fun `mode Hanya cache menolak menghapus duplikat`() {
        mode = "hanya_cache"
        val a = put("a", big)
        val b = put("b", big)
        assertTrue(remove(a, b).problem!!.contains("Hanya cache"))
        assertTrue(exists("a") && exists("b"))
    }

    // Riwayat dan tautan

    @Test
    fun `Riwayat menyimpan lokasi salinan dan tetap membaca catatan versi 1`() {
        val folder = File(temp.root, "riwayat")
        val store = HistoryStore(folder) { 50 }
        val note = store.begin(
            HistorySource.DUPLICATES, CleanMode.FULL, null, false, emptyList(),
            listOf(HistoryFile("a", 10, FileOutcome.PENDING, keptPath = "b"), HistoryFile("c", 1, FileOutcome.PENDING)),
        )
        note.record("a", FileOutcome.DELETED, kept = CopyFile(volume, "d", 1, 1))
        note.record("c", FileOutcome.FAILED, "x")
        note.finish(emptyList())
        assertEquals(listOf(volume.absolute("d"), null), store.entry(note.id)!!.files.map { it.keptPath })

        // Bentuk yang ditulis 1.5.0.
        DataOutputStream(File(folder, "7.catatan").outputStream()).use {
            it.writeInt(1)
            it.writeUTF("ANALYZER")
            it.writeUTF("FULL")
            it.writeLong(7)
            repeat(2) { _ -> it.writeBoolean(false) }
            repeat(8) { n -> it.writeLong(n.toLong()) }
            repeat(5) { _ -> it.writeBoolean(false) }
            it.writeInt(0)
            it.writeInt(1)
            it.writeUTF("lama")
            it.writeLong(3)
            it.writeUTF("DELETED")
            repeat(2) { _ -> it.writeBoolean(false) }
            it.writeInt(0)
        }
        val old = store.entry(7)!!
        assertEquals("lama", old.files.single().path)
        assertNull(old.files.single().keptPath)
        assertEquals(0, store.list().unreadable)
    }

    @Test
    fun `hanya empat alamat dukungan, sama dengan yang tampil di layar`() {
        val screen = File("../../lib/ui/support_screen.dart").readText()
        assertEquals(SupportLinks.allowed, Regex("""https://[a-z][^'"\s]+""").findAll(screen).map { it.value }.toSet())
    }
}
