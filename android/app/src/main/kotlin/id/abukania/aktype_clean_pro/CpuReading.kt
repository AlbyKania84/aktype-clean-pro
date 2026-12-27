package id.abukania.aktype_clean_pro

import java.io.File
import java.io.IOException
import kotlin.math.abs
import kotlin.math.hypot

// Pengurai murni untuk Info HP. Yang tidak terbaca menjadi null, tidak pernah ditebak.

/** Folder `/sys/devices/system/cpu`. Inti yang mati atau tertutup tidak merusak inti lain. */
class CpuFiles(private val root: File = File("/sys/devices/system/cpu")) {
    val indexes: List<Int> = root.list().orEmpty()
        .mapNotNull { name -> folder.matchEntire(name)?.groupValues?.get(1)?.toIntOrNull() }
        .sorted()

    fun maxKhz(): List<Long?> = read("cpuinfo_max_freq")

    fun currentKhz(): List<Long?> = read("scaling_cur_freq")

    private fun read(name: String) = indexes.map { index ->
        textOf(File(root, "cpu$index/cpufreq/$name"))?.trim()?.toLongOrNull()?.takeIf { it >= MIN_KHZ }
    }

    private companion object {
        val folder = Regex("cpu(\\d+)")

        /** CPU HP tidak pernah berjalan di bawah 10 MHz. */
        const val MIN_KHZ = 10_000L
    }
}

/** Isi berkas sistem, atau null bila HP menutupnya. */
fun textOf(file: File): String? = try {
    file.readText()
} catch (_: IOException) {
    null
} catch (_: SecurityException) {
    null
}

data class ChipName(val name: String, val processNm: Long)

object CpuReading {
    /** Kode Arm Ltd. dari dokumen Technical Reference Manual tiap inti. */
    private val armParts = mapOf(
        "0xd03" to "Cortex-A53", "0xd04" to "Cortex-A35", "0xd05" to "Cortex-A55", "0xd07" to "Cortex-A57",
        "0xd08" to "Cortex-A72", "0xd09" to "Cortex-A73", "0xd0a" to "Cortex-A75", "0xd0b" to "Cortex-A76",
        "0xd0d" to "Cortex-A77", "0xd41" to "Cortex-A78", "0xd44" to "Cortex-X1", "0xd46" to "Cortex-A510",
        "0xd47" to "Cortex-A710", "0xd48" to "Cortex-X2",
    )
    private const val ARM = "0x41"

    /** Hanya kode yang membedakan satu chip; MT6785 saja dipakai beberapa chip. */
    private val chips = mapOf("MT6785V/CD" to ChipName("Helio G95", 12))

    fun chip(model: String): ChipName? = chips[model.trim().uppercase()]

    /** Jenis per nomor inti. Kode yang tidak dikenal ditampilkan apa adanya. */
    fun coreTypes(cpuinfo: String): Map<Int, String> {
        val types = HashMap<Int, String>()
        var index: Int? = null
        var maker = ""
        for (line in cpuinfo.lineSequence()) {
            val key = line.substringBefore(':').trim()
            val value = line.substringAfter(':', "").trim()
            when (key) {
                "processor" -> {
                    index = value.toIntOrNull()
                    maker = ""
                }
                "CPU implementer" -> maker = value.lowercase()
                "CPU part" -> index?.let {
                    val code = value.lowercase()
                    types[it] = armParts[code]?.takeIf { maker == ARM } ?: code
                }
            }
        }
        return types
    }

    /** Angka pertama sebagai persen, misalnya "37 %" atau "12 0 88". */
    fun percent(text: String): Long? =
        text.trim().split(Regex("[\\s%]+")).firstOrNull()?.toLongOrNull()?.takeIf { it in 0..100 }
}

object BatteryReading {
    // Arus HP tidak pernah mencapai 10 A, dan arus saat layar menyala selalu di atas 10 mA,
    // jadi besarnya angka cukup untuk membedakan mA dan µA.
    private const val MICRO_FROM = 10_000L

    /** Pembuat HP berbeda soal satuan dan tanda; arahnya diambil dari status pengisian. */
    fun milliAmps(raw: Int, charging: Boolean): Long? {
        if (raw == 0 || raw == Int.MIN_VALUE || raw == Int.MAX_VALUE) return null
        val size = abs(raw.toLong())
        val milli = if (size >= MICRO_FROM) size / 1000 else size
        return if (charging) milli else -milli
    }

    /** Android memakai 1000 sebagai contoh bila pembuat HP tidak mengisinya. */
    fun capacity(milliAmpHours: Double?): Long? = milliAmpHours?.toLong()?.takeIf { it > 1000 }
}

object MemoryReading {
    /** Ukuran dan sisa swap dalam byte. */
    fun swap(meminfo: String): Pair<Long, Long>? {
        fun bytes(key: String) = meminfo.lineSequence().firstOrNull { it.startsWith("$key:") }
            ?.substringAfter(':')?.trim()?.substringBefore(' ')?.toLongOrNull()?.times(1024)
        return (bytes("SwapTotal") ?: return null) to (bytes("SwapFree") ?: return null)
    }
}

object SystemReading {
    private val miui = Regex("V(\\d{2})(\\d?)")
    private val hyper = Regex("OS(\\d+(?:\\.\\d+)?).*")

    /** Nama antarmuka Xiaomi dari `ro.miui.ui.version.name` dan `ro.mi.os.version.name`. */
    fun skin(miuiName: String?, osName: String?): String? {
        hyper.matchEntire(osName.orEmpty())?.let { return "HyperOS ${it.groupValues[1]}" }
        val (main, minor) = miui.matchEntire(miuiName.orEmpty())?.destructured ?: return null
        return "MIUI $main" + if (minor.isEmpty() || minor == "0") "" else ".$minor"
    }
}

object ScreenReading {
    fun inches(width: Int, height: Int, xdpi: Float, ydpi: Float): Double? {
        if (xdpi !in 80f..1200f || ydpi !in 80f..1200f) return null
        return hypot(width / xdpi.toDouble(), height / ydpi.toDouble())
    }
}
