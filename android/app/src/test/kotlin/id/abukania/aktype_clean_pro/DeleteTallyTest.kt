package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DeleteTallyTest {
    private var clock = 0L
    private val sent = mutableListOf<DeleteProgress>()
    private val tally = DeleteTally(7, setOf("a", "b"), { clock }, sent::add)

    @Test
    fun `yang gagal tidak dihitung terhapus dan membawa alasannya`() {
        tally.gone("a", 100)
        tally.failed("b", "Ditolak oleh sistem")
        tally.flush()
        val last = sent.last()
        assertEquals(7L, last.planId)
        assertEquals(1L, last.doneCount)
        assertEquals(100L, last.doneBytes)
        assertEquals(1L, last.failedCount)
        assertEquals(listOf("a", "b"), last.results.map { it.path })
        assertNull(last.results[0].reason)
        assertEquals("Ditolak oleh sistem", last.results[1].reason)
    }

    @Test
    fun `ribuan file kecil tidak mengirim ribuan kabar`() {
        repeat(5000) {
            if (it % 100 == 0) clock++
            tally.gone("kecil$it", 1)
        }
        tally.flush()
        assertEquals(2, sent.size)
        assertEquals(5000L, sent.last().doneCount)
        assertEquals(5000L, sent.last().doneBytes)
        assertEquals(emptyList<FileResult>(), sent.last().results)
    }

    @Test
    fun `terbesar tampil lebih dulu dengan sampah di depan`() {
        val sizes = listOf(5L, 90L, 40L, 70L)
        val order = DeleteTally.order(sizes, size = { it }, trashed = { it == 40L || it == 5L })
        assertEquals(listOf(40L, 5L, 90L, 70L), order)
        val many = (1L..50L).toList()
        assertEquals((39L..50L).reversed().toList(), DeleteTally.shown(many.reversed(), size = { it }))
    }
}
