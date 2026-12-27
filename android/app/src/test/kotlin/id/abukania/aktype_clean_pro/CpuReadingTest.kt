package id.abukania.aktype_clean_pro

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class CpuReadingTest {
    @get:Rule val temp = TemporaryFolder()

    private fun core(index: Int, max: String? = null, current: String? = null) {
        val folder = temp.root.resolve("cpu$index/cpufreq").apply { mkdirs() }
        max?.let { File(folder, "cpuinfo_max_freq").writeText(it) }
        current?.let { File(folder, "scaling_cur_freq").writeText(it) }
    }

    @Test
    fun `inti mati dan file tidak terbaca tidak merusak inti lain`() {
        core(0, "2000000\n", "1250000\n")
        core(1, "2000000\n") // Mati: tidak ada kecepatan sekarang.
        temp.root.resolve("cpu2/cpufreq/scaling_cur_freq").mkdirs() // Ada, tetapi tidak bisa dibaca sebagai file.
        core(3, "rusak", "")
        core(10, "2050000", "2050000")
        temp.root.resolve("cpufreq").mkdirs()
        temp.root.resolve("cpuidle").mkdirs()
        val files = CpuFiles(temp.root)
        assertEquals(listOf(0, 1, 2, 3, 10), files.indexes)
        assertEquals(listOf(2000000L, 2000000L, null, null, 2050000L), files.maxKhz())
        assertEquals(listOf(1250000L, null, null, null, 2050000L), files.currentKhz())
    }

    @Test
    fun `kecepatan yang mustahil dianggap tidak terbaca`() {
        core(0, "2", "1") // Angka contoh dari emulator.
        assertEquals(listOf<Long?>(null), CpuFiles(temp.root).maxKhz())
        assertEquals(listOf<Long?>(null), CpuFiles(temp.root).currentKhz())
    }

    @Test
    fun `folder CPU yang ditutup menghasilkan daftar kosong`() {
        assertEquals(emptyList<Long?>(), CpuFiles(File(temp.root, "tidak-ada")).currentKhz())
    }

    @Test
    fun `jenis inti dari cpuinfo, yang tidak dikenal memakai kodenya`() {
        val text = """
            processor	: 0
            BogoMIPS	: 26.00
            CPU implementer	: 0x41
            CPU part	: 0xd05

            processor	: 6
            CPU implementer	: 0x41
            CPU part	: 0xd0b

            processor	: 7
            CPU implementer	: 0x51
            CPU part	: 0xd0b

            Hardware	: MT6785V/CD
        """.trimIndent()
        assertEquals(mapOf(0 to "Cortex-A55", 6 to "Cortex-A76", 7 to "0xd0b"), CpuReading.coreTypes(text))
        assertEquals(emptyMap<Int, String>(), CpuReading.coreTypes("processor : 0\nmodel name : Intel\n"))
    }

    @Test
    fun `nama chip hanya bila kodenya membedakan`() {
        assertEquals(ChipName("Helio G95", 12), CpuReading.chip("MT6785V/CD"))
        assertNull(CpuReading.chip("MT6785"))
        assertNull(CpuReading.chip("MT6785V/CC"))
        assertNull(CpuReading.chip(""))
    }

    @Test
    fun `beban GPU hanya angka persen yang wajar`() {
        assertEquals(37L, CpuReading.percent("37 %\n"))
        assertEquals(12L, CpuReading.percent("12 0 88"))
        assertNull(CpuReading.percent("900"))
        assertNull(CpuReading.percent(""))
        assertNull(CpuReading.percent("ACTIVE=1"))
    }
}

class DeviceReadingTest {
    @Test
    fun `arus dinormalkan ke mA dan arahnya dari status pengisian`() {
        assertEquals(-412L, CurrentRule().milliAmps(-412_000, plugged = false, charging = false))
        assertEquals("pembuat ini memberi angka positif saat dipakai", -412L, CurrentRule().milliAmps(412_000, plugged = false, charging = false))
        assertEquals("satuannya sudah mA", -412L, CurrentRule().milliAmps(412, plugged = false, charging = false))
        assertEquals(3100L, CurrentRule().milliAmps(-3_100_000, plugged = true, charging = true))
        assertEquals(6600L, CurrentRule().milliAmps(6600, plugged = true, charging = true))
    }

    @Test
    fun `arus yang tidak didukung tidak ditebak`() {
        assertNull(CurrentRule().milliAmps(Int.MIN_VALUE, plugged = false, charging = false))
        assertNull(CurrentRule().milliAmps(0, plugged = false, charging = false))
        assertNull(CurrentRule().milliAmps(Int.MAX_VALUE, plugged = false, charging = false))
    }

    @Test
    fun `penghitung muatan dinormalkan ke mikroampere jam`() {
        assertEquals(2_500_000L, BatteryReading.counter(2_500_000))
        assertEquals(2_500_000L, BatteryReading.counter(2_500))
        assertNull(BatteryReading.counter(0))
        assertNull(BatteryReading.counter(Int.MIN_VALUE))
    }

    @Test
    fun `swap dari meminfo dalam byte`() {
        val text = "MemTotal:        5600000 kB\nSwapTotal:       3000000 kB\nSwapFree:        1800000 kB\n"
        assertEquals(3_072_000_000L to 1_843_200_000L, MemoryReading.swap(text))
        assertNull(MemoryReading.swap("MemTotal: 5600000 kB"))
    }

    @Test
    fun `versi antarmuka Xiaomi`() {
        assertEquals("MIUI 14", SystemReading.skin("V140", null))
        assertEquals("MIUI 12.5", SystemReading.skin("V125", null))
        assertEquals("MIUI 12", SystemReading.skin("V12", null))
        assertEquals("HyperOS 1.0", SystemReading.skin("V816", "OS1.0"))
        assertNull(SystemReading.skin("", ""))
        assertNull(SystemReading.skin("aneh", null))
    }

    @Test
    fun `diagonal hanya bila kerapatannya wajar`() {
        assertEquals(6.43, ScreenReading.inches(1080, 2400, 409.4f, 409.4f)!!, 0.01)
        assertNull(ScreenReading.inches(1080, 2400, 0f, 409f))
        assertNull(ScreenReading.inches(1080, 2400, 1f, 1f))
    }

    @Test
    fun `kapasitas baterai bawaan pabrik yang kosong tidak dipakai`() {
        assertEquals(5000L, BatteryReading.capacity(5000.0))
        assertNull(BatteryReading.capacity(0.0))
        assertNull(BatteryReading.capacity(null))
        assertNull("nilai contoh dari Android", BatteryReading.capacity(1000.0))
    }
}
