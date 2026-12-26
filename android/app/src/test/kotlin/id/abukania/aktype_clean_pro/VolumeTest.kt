package id.abukania.aktype_clean_pro

import java.io.File
import kotlin.random.Random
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

class VolumeTest {
    @get:Rule val temp = TemporaryFolder()

    private val inside = Volume("utama", "/storage/emulated/0", "Memori internal", VolumeKind.INTERNAL)
    private val card = Volume("1234-ABCD", "/storage/1234-ABCD", "Kartu SD", VolumeKind.SD_CARD)
    private val both = listOf(inside, card)
    private val content = Random(3).nextBytes(100_000)

    private fun real(name: String, kind: VolumeKind) =
        Volume(name, temp.root.toPath().toRealPath().resolve(name).toFile().apply { mkdirs() }.path, name, kind)

    private fun put(volume: Volume, relative: String, bytes: ByteArray = content): CopyFile {
        val file = File(volume.root, relative).apply { parentFile!!.mkdirs(); writeBytes(bytes) }
        return CopyFile(volume, relative, file.length(), file.lastModified())
    }

    @Test fun `lokasi hanya diterima bila berada di volume yang terpasang`() {
        assertEquals(inside, VolumeRules.find(both, "/storage/emulated/0/DCIM/a.jpg"))
        assertEquals(card, VolumeRules.find(both, "/storage/1234-ABCD"))
        assertEquals(card, VolumeRules.find(both, "/storage/1234-ABCD/x/y"))
        for (path in listOf(
            "", "/", "/data/data/x", "/storage", "/storage/emulated/10/a", "/storage/emulated/01/a",
            "/storage/1234-ABCDE/a", "/storage/9999-0000/a", "/storage/1234-ABCD/../emulated/0/DCIM/a",
            "/storage/1234-ABCD//a", "/storage/1234-ABCD/./a", "storage/1234-ABCD/a",
        )) assertNull(path, VolumeRules.find(both, path))
        assertNull("kartu yang dilepas", VolumeRules.find(listOf(inside), "/storage/1234-ABCD/x"))
        assertEquals("x/y", card.relative("/storage/1234-ABCD/x/y"))
    }

    @Test fun `jenis dan nama volume`() {
        assertEquals(VolumeKind.INTERNAL, VolumeRules.kind(true, "Kartu SD"))
        for (name in listOf("SD card", "Kartu SD", "SanDisk SD card", "SDCARD")) {
            assertEquals(name, VolumeKind.SD_CARD, VolumeRules.kind(false, name))
        }
        for (name in listOf("USB drive", "Drive USB", "Kingston USB drive")) {
            assertEquals(name, VolumeKind.USB, VolumeRules.kind(false, name))
        }
        assertEquals(VolumeKind.OTHER, VolumeRules.kind(false, "Penyimpanan"))
        val twins = VolumeRules.labels(listOf(inside, card, card.copy(key = "AA-1", root = "/storage/AA-1")))
        assertEquals(listOf("Memori internal", "Kartu SD 1234-ABCD", "Kartu SD AA-1"), twins.map { it.label })
        assertEquals("Kartu SD", VolumeRules.labels(both)[1].label)
        assertNull(inside.name)
    }

    @Test fun `folder inti, Android, dan WhatsApp di kartu SD juga terlindungi`() {
        val sd = real("sd", VolumeKind.SD_CARD)
        for (path in listOf("DCIM/a.jpg", "Android/media/com.x/b.jpg", "WhatsApp/Media/c.jpg", "Proyek/d.bin")) put(sd, path)
        val data = put(sd, "Android/data/com.x/e.bin")
        val tree = StorageTree.read(sd.path, { false }) {}!!
        for (path in listOf("", "DCIM", "Android", "Android/media/com.x", "WhatsApp", "WhatsApp/Media")) {
            assertThrows(path, IllegalArgumentException::class.java) { tree.resolve(listOf(path), null) }
        }
        assertEquals(1, tree.resolve(listOf("Proyek"), null).size)
        assertNull(tree.find("Android/data"))
        assertEquals("Milik aplikasi lain", StorageRules.problem(sd.path, data.relative, data.bytes, data.modifiedMs))
    }

    @Test fun `duplikat lintas volume tetap menyisakan satu`() {
        val a = put(real("dalam", VolumeKind.INTERNAL), "DCIM/a.jpg")
        val b = put(real("sd", VolumeKind.SD_CARD), "DCIM/a.jpg")
        val group = runBlocking { DuplicateFinder({ false }) { _, _, _ -> }.find(listOf(a, b))!!.groups.single() }
        assertEquals(setOf(a, b), group.copies.toSet())
        assertThrows(IllegalArgumentException::class.java) {
            DuplicateRules.choose(listOf(group), setOf(a.absolute, b.absolute))
        }
        // Lokasi relatifnya sama, jadi hanya yang di kartu yang boleh terpilih.
        val choice = DuplicateRules.choose(listOf(group), setOf(b.absolute)).single()
        assertEquals(b, choice.victim)
        assertNull(FileRemover(DeletionGate({ "lengkap" }, { true })).duplicate(CopyChecker(), choice).problem)
        assertTrue(a.path.toFile().exists())
        assertFalse(b.path.toFile().exists())
    }

    @Test fun `salinan di kartu yang hilang tidak dianggap tersimpan`() {
        val a = put(real("dalam", VolumeKind.INTERNAL), "a.bin")
        val sd = real("sd", VolumeKind.SD_CARD)
        val b = put(sd, "a.bin")
        File(sd.root).deleteRecursively()
        val remover = FileRemover(DeletionGate({ "lengkap" }, { true }))
        assertNotNull(remover.duplicate(CopyChecker(), CopyChoice(a, listOf(b))).problem)
        assertNotNull(remover.duplicate(CopyChecker(), CopyChoice(b, listOf(a))).problem)
        assertTrue(a.path.toFile().exists())
    }

    @Test fun `kartu hanya-baca menolak penghapusan dengan alasannya`() {
        val a = put(real("dalam", VolumeKind.INTERNAL), "a.bin")
        val b = put(real("sd", VolumeKind.SD_CARD), "a.bin").let { it.copy(volume = it.volume.copy(readOnly = true)) }
        val remover = FileRemover(DeletionGate({ "lengkap" }, { true }))
        assertTrue(remover.duplicate(CopyChecker(), CopyChoice(b, listOf(a))).problem!!.contains("hanya bisa dibaca"))
        assertTrue(b.path.toFile().exists())
        assertNull("salinan hanya-baca boleh menjadi yang disimpan", remover.duplicate(CopyChecker(), CopyChoice(a, listOf(b))).problem)
    }

    @Test fun `kartu yang dilepas saat menghapus tercatat terputus beserta asalnya`() {
        val store = HistoryStore(File(temp.root, "riwayat")) { 9 }
        val note = store.begin(
            HistorySource.ANALYZER, CleanMode.FULL, null, false, emptyList(),
            listOf("a", "b").map { HistoryFile(it, 5, FileOutcome.PENDING, volume = "Kartu SD") },
        )
        note.record("a", FileOutcome.DELETED)
        note.interrupt()
        note.close()
        val entry = store.entry(9)!!
        assertTrue(entry.summary.interrupted)
        assertEquals(1, entry.summary.deletedCount)
        assertEquals(1, entry.summary.pendingCount)
        assertEquals(listOf("Kartu SD", "Kartu SD"), entry.files.map { it.volume })
    }
}
