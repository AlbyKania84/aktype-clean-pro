package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class BatteryRulesTest {
    // Arus

    @Test
    fun `satuan dan tanda dipelajari dari angka yang terlihat`() {
        // µA, negatif saat diisi.
        var rule = CurrentRule().learn(412_000, plugged = false, charging = false)
        assertEquals(-412L, rule.milliAmps(412_000, plugged = false, charging = false))
        rule = rule.learn(-1_500_000, plugged = true, charging = true)
        assertEquals(1_500L, rule.milliAmps(-1_500_000, plugged = true, charging = true))
        // Pengisi daya lemah: status tetap mengisi, tetapi baterainya berkurang.
        assertEquals(-200L, rule.learn(200_000, true, true).milliAmps(200_000, plugged = true, charging = true))
        // Arus kecil di HP yang memakai µA tidak menjadi ribuan mA.
        assertEquals(5L, rule.milliAmps(-5_000, plugged = true, charging = true))
        assertEquals(rule, CurrentRule.parse(rule.line()))
        assertEquals(CurrentRule(), CurrentRule.parse("rusak"))
    }

    @Test
    fun `HP yang tidak memberi tanda memakai status pengisian`() {
        val rule = CurrentRule().learn(400, plugged = false, charging = false).learn(900, plugged = true, charging = true)
        assertEquals(-400L, rule.milliAmps(400, plugged = false, charging = false))
        assertEquals(900L, rule.milliAmps(900, plugged = true, charging = true))
        assertNull(rule.milliAmps(0, plugged = true, charging = true))
        assertNull(rule.milliAmps(Int.MIN_VALUE, plugged = true, charging = true))
    }

    // Pengukuran. Baterai 4.000 mAh: 40 mAh tiap persen, diisi 2.400 mA, jadi satu persen tiap menit.

    private fun sample(
        seconds: Int, percent: Long = 20L + seconds / 60, plugged: Boolean = true, full: Boolean = false,
        counter: Long? = 800_000L + seconds * 2_400_000L / 3_600, milliAmps: Long? = 2_400,
        elapsed: Long = seconds * 1_000L, wall: Long = 9_000_000 + seconds * 1_000L,
    ) = ChargeSample(elapsed, wall, percent, plugged, full, counter, milliAmps)

    private fun measure(until: Int, step: Int = 5, make: (Int) -> ChargeSample = { sample(it) }): ChargeEnd {
        val meter = ChargeMeter()
        for (second in 0..until step step) meter.add(make(second))?.let { return it }
        return meter.finish()
    }

    @Test
    fun `penghitung asli dipakai antara dua kenaikan persen`() {
        val run = measure(50 * 60 + 30).run!!
        assertEquals(ChargeMethod.COUNTER, run.method)
        assertEquals(21L to 70L, run.fromPercent to run.toPercent)
        assertEquals(4_000.0, ChargeStats.capacity(run).toDouble(), 10.0)
    }

    @Test
    fun `penghitung yang berasal dari persen ditolak dan arus yang dijumlahkan`() {
        // Selalu menghasilkan 5.000 mAh, berapa pun kapasitas sebenarnya.
        val run = measure(50 * 60) { sample(it, counter = (20L + it / 60) * 50_000) }.run!!
        assertEquals(ChargeMethod.CURRENT, run.method)
        assertEquals(4_000.0, ChargeStats.capacity(run).toDouble(), 10.0)
    }

    @Test
    fun `tanpa penghitung dan tanpa arus tidak ada hasil`() {
        val end = measure(50 * 60) { sample(it, counter = null, milliAmps = null) }
        assertNull(end.run)
        assertTrue(end.problem!!.contains("tidak membuka"))
    }

    @Test
    fun `kurang dari empat puluh persen tidak dihitung`() {
        val end = measure(40 * 60)
        assertNull(end.run)
        assertEquals("Baterai baru naik 39%, butuh paling sedikit 40% tanpa dicabut.", end.problem)
        assertNotNull(measure(41 * 60).run)
    }

    @Test
    fun `dicabut di tengah jalan mengakhiri pengukuran`() {
        val early = measure(90 * 60) { sample(it, plugged = it < 20 * 60) }
        assertNull(early.run)
        val late = measure(90 * 60) { sample(it, plugged = it < 45 * 60) }
        assertEquals(64L, late.run!!.toPercent)
    }

    @Test
    fun `dimulai ulang atau jam berubah membatalkan`() {
        assertEquals("HP dimulai ulang saat mengukur.", measure(50 * 60) {
            sample(it, elapsed = if (it < 1_800) it * 1_000L else (it - 1_800) * 1_000L)
        }.problem)
        assertEquals("Jam HP berubah saat mengukur.", measure(50 * 60) {
            sample(it, wall = 9_000_000 + it * 1_000L + if (it < 1_800) 0 else 3_600_000)
        }.problem)
    }

    @Test
    fun `jeda baca lebih dari semenit membatalkan jumlah arus tetapi bukan penghitung`() {
        fun gap(counter: (Int) -> Long?): ChargeEnd {
            val meter = ChargeMeter()
            for (second in 0..50 * 60 step 5) {
                if (second in 1_201..1_269) continue
                meter.add(sample(second, counter = counter(second)))?.let { return it }
            }
            return meter.finish()
        }
        assertNull(gap { null }.run)
        assertEquals(ChargeMethod.COUNTER, gap { 800_000L + it * 2_400_000L / 3_600 }.run!!.method)
    }

    @Test
    fun `berhenti sendiri saat penuh atau saat HP membatasi pengisian`() {
        val full = measure(200 * 60) { sample(it, percent = minOf(100L, 20L + it / 60)) }
        assertEquals(100L, full.run!!.toPercent)
        val meter = ChargeMeter()
        var stopped = 0
        for (second in 0..200 * 60 step 5) {
            if (meter.add(sample(second, percent = minOf(80L, 20L + second / 60))) != null) { stopped = second; break }
        }
        assertEquals(105.0, stopped / 60.0, 1.0)
        assertEquals(80L, meter.finish().run!!.toPercent)
    }

    // Penyimpanan

    @Test
    fun `sesi, kapasitas, dan pengukuran yang terputus tersimpan`() {
        val keys = MemoryKeys()
        val store = ChargeStore(keys)
        repeat(3) { store.finish(ChargeEnd(run(4_000, it.toLong()), null)) }
        val health = ChargeStore(keys).health(running = null, factory = 5_000)
        assertEquals(listOf(4_000L, 5_000L, 3L, 0L), listOf(health.capacityMah, health.designMah, health.valid, health.discarded))
        assertEquals(listOf(2L, 1L, 0L), health.runs.map { it.endedMs })
        store.design = 4_500
        assertEquals(4_500L to true, store.health(null, 5_000).let { it.designMah to it.designChosen })
        store.design = 12
        assertNull(store.design)

        store.begin()
        assertNull(store.health(ChargeRunning(20, 21), null).problem)
        // Layanannya mati tanpa sempat menyelesaikan apa pun.
        assertTrue(ChargeStore(keys).health(null, null).problem!!.contains("terputus"))
        store.clear()
        assertEquals(0L, store.health(null, null).valid)
        assertNull(store.health(null, null).problem)
        keys.put("sesi", "rusak")
        assertTrue(store.runs.isEmpty())
    }

    // Ringkasan

    private fun run(capacity: Long, at: Long) = ChargeRun(at, 20, 70, capacity / 2, ChargeMethod.COUNTER)

    @Test
    fun `di bawah tiga sesi tidak ada kapasitas`() {
        assertNull(ChargeStats(listOf(run(4_000, 1), run(4_100, 2)), 5_000).capacityMah)
        assertEquals(4_100L, ChargeStats(listOf(run(4_000, 1), run(4_100, 2), run(4_200, 3)), 5_000).capacityMah)
    }

    @Test
    fun `nilai yang tidak masuk akal dibuang dan dihitung, sisanya memakai nilai tengah`() {
        val stats = ChargeStats(listOf(run(4_000, 1), run(9_000, 2), run(4_100, 3), run(1_000, 4), run(6_000, 5)), 5_000)
        assertEquals(2L, stats.discarded)
        assertEquals(4_100L, stats.capacityMah)
        // Di atas kapasitas awal tidak dipotong.
        assertEquals(5_400L, ChargeStats(List(3) { run(5_400, it.toLong()) }, 5_000).capacityMah)
    }

    @Test
    fun `hanya sepuluh sesi terakhir yang dipakai`() {
        val old = List(10) { run(3_000, it.toLong()) }
        val new = List(10) { run(4_000, 100L + it) }
        assertEquals(4_000L, ChargeStats(old + new, null).capacityMah)
    }

    @Test
    fun `kapasitas catatan Android dibaca walau barisnya tidak lengkap`() {
        val full = "  Estimated battery capacity: 5000 mAh\n  Last learned battery capacity: 4321 mAh\n  Min learned battery capacity: 4200 mAh\n  Max learned battery capacity: 4400 mAh"
        assertEquals(mapOf("Last" to 4321L, "Min" to 4200L, "Max" to 4400L), LearnedCapacity.parse(full.lineSequence()))
        assertEquals(mapOf("Last" to 4321L), LearnedCapacity.parse(sequenceOf("  Last learned battery capacity: 4321 mAh")))
        assertTrue(LearnedCapacity.parse(sequenceOf("  Estimated battery capacity: 5000 mAh", "  Last learned battery capacity: 0 mAh")).isEmpty())
    }
}
