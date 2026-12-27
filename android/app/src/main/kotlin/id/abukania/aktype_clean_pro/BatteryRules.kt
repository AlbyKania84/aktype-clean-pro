package id.abukania.aktype_clean_pro

import kotlin.math.abs

/**
 * Satuan dan tanda arus menurut HP ini. Pembuat HP berbeda soal keduanya, jadi dipelajari dari
 * angka yang sudah terlihat, bukan ditebak dari mereknya.
 */
data class CurrentRule(val micro: Boolean = false, val drainSign: Int = 0, val chargeSign: Int = 0) {
    /** Tanda hanya dipercaya bila saat dipakai dan saat diisi memang berlawanan. */
    private val signed get() = drainSign != 0 && chargeSign == -drainSign

    fun learn(raw: Int, plugged: Boolean, charging: Boolean): CurrentRule {
        if (!readable(raw)) return this
        val sign = if (raw < 0) -1 else 1
        return CurrentRule(
            micro = micro || abs(raw.toLong()) >= MICRO_FROM,
            drainSign = if (!plugged) sign else drainSign,
            // Pengisi daya lemah bisa kalah dari pemakaian, jadi tanda yang sudah terbukti tidak diganti.
            chargeSign = if (plugged && charging && !signed) sign else chargeSign,
        )
    }

    /** Positif berarti mengisi. Null bila HP menutupnya. */
    fun milliAmps(raw: Int, plugged: Boolean, charging: Boolean): Long? {
        if (!readable(raw)) return null
        val size = abs(raw.toLong()).let { if (micro || it >= MICRO_FROM) it / 1000 else it }
        val filling = if (plugged && signed) (if (raw < 0) -1 else 1) == chargeSign else plugged && charging
        return if (filling) size else -size
    }

    fun line() = "${if (micro) 1 else 0},$drainSign,$chargeSign"

    companion object {
        // Arus HP tidak pernah mencapai 10 A, jadi angka sebesar ini pasti µA.
        private const val MICRO_FROM = 10_000L

        private fun readable(raw: Int) = raw != 0 && raw != Int.MIN_VALUE && raw != Int.MAX_VALUE

        fun parse(line: String?): CurrentRule {
            val parts = line.orEmpty().split(',').map { it.toIntOrNull() ?: return CurrentRule() }
            return if (parts.size == 3) CurrentRule(parts[0] == 1, parts[1], parts[2]) else CurrentRule()
        }
    }
}

/** Satu pembacaan selama mengukur. */
class ChargeSample(
    val elapsedMs: Long,
    val wallMs: Long,
    val percent: Long,
    val plugged: Boolean,
    val full: Boolean,
    val counterMicroAh: Long?,
    val milliAmps: Long?,
)

/** Hasil satu pengukuran: [run] bila sah, selain itu [problem]. */
class ChargeEnd(val run: ChargeRun?, val problem: String?)

/**
 * Menghitung muatan yang masuk antara dua kenaikan persen. Persen hanya bilangan bulat, jadi
 * hitungan dimulai dan diakhiri tepat saat angkanya naik, bukan saat tombolnya ditekan.
 */
class ChargeMeter {
    private class Edge(val percent: Long, val counterMicroAh: Long?, val filled: Double, val wallMs: Long)

    private var first: ChargeSample? = null
    private var last: ChargeSample? = null
    private var start: Edge? = null
    private var end: Edge? = null
    private var top = 0L
    private var topMs = 0L
    private var filled = 0.0
    private var unbroken = true
    private val counters = HashSet<Long>()

    /** Null selama masih mengukur. */
    fun add(now: ChargeSample): ChargeEnd? {
        val before = last
        val origin = first ?: now.also { first = it }
        if (before != null && now.elapsedMs < before.elapsedMs) return ChargeEnd(null, "HP dimulai ulang saat mengukur.")
        if (abs((now.wallMs - origin.wallMs) - (now.elapsedMs - origin.elapsedMs)) > CLOCK_MS) {
            return ChargeEnd(null, "Jam HP berubah saat mengukur.")
        }
        if (!now.plugged) return finish()
        last = now
        now.counterMicroAh?.let { counters += it }
        if (now.milliAmps == null) unbroken = false
        if (before == null) {
            top = now.percent
            topMs = now.elapsedMs
        } else {
            val passed = now.elapsedMs - before.elapsedMs
            if (passed > GAP_MS) unbroken = false
            if (unbroken) filled += (before.milliAmps!! + now.milliAmps!!) / 2.0 * passed / HOUR_MS
            if (now.percent > top) {
                top = now.percent
                topMs = now.elapsedMs
                val edge = Edge(now.percent, now.counterMicroAh, filled, now.wallMs)
                if (start == null) start = edge else end = edge
            }
        }
        // Batas pengisian buatan pabrik, misalnya berhenti di 80%, tidak pernah melapor penuh.
        val stalled = now.elapsedMs - topMs > STALL_MS
        return if (now.full || now.percent >= 100 || stalled) finish() else null
    }

    fun finish(): ChargeEnd {
        val from = start
        val to = end
        val gained = if (from == null || to == null) 0 else to.percent - from.percent
        if (from == null || to == null || gained < NEEDED) {
            return ChargeEnd(null, "Baterai baru naik $gained%, butuh paling sedikit $NEEDED% tanpa dicabut.")
        }
        val counted = if (from.counterMicroAh == null || to.counterMicroAh == null) 0 else
            (to.counterMicroAh - from.counterMicroAh) / 1000
        // Penghitung yang diturunkan dari persen hanya berubah bersama persennya.
        val real = counters.size > REAL_RATIO * (gained + 1)
        val (amount, method) = when {
            real && counted > 0 -> counted to ChargeMethod.COUNTER
            unbroken && to.filled > from.filled -> (to.filled - from.filled).toLong() to ChargeMethod.CURRENT
            else -> return ChargeEnd(null, "HP ini tidak membuka data arus yang cukup, atau pembacaannya sempat terhenti.")
        }
        return ChargeEnd(ChargeRun(to.wallMs, from.percent, to.percent, amount, method), null)
    }

    private companion object {
        const val NEEDED = 40L
        const val GAP_MS = 60_000L
        const val CLOCK_MS = 60_000L
        const val STALL_MS = 45 * 60_000L
        const val HOUR_MS = 3_600_000.0
        const val REAL_RATIO = 1.5
    }
}

/** Ringkasan dari semua sesi yang tersimpan. */
class ChargeStats(runs: List<ChargeRun>, designMah: Long?) {
    private val wise = runs.sortedByDescending { it.endedMs }
        .filter { designMah == null || capacity(it) in designMah * 30 / 100..designMah * 130 / 100 }
    val discarded = (runs.size - wise.size).toLong()
    val valid = wise.size.toLong()
    val used = wise.take(10)

    /** Null selama sesinya kurang dari tiga. */
    val capacityMah: Long? = if (used.size < 3) null else used.map(::capacity).sorted().let { sizes ->
        (sizes[(sizes.size - 1) / 2] + sizes[sizes.size / 2]) / 2
    }

    companion object {
        fun capacity(run: ChargeRun) = run.milliAmpHours * 100 / (run.toPercent - run.fromPercent)
    }
}

/** Baris `dumpsys batterystats`, bila Android mencatatnya. */
object LearnedCapacity {
    private val line = Regex("(Last|Min|Max) learned battery capacity: ([0-9.]+) mAh")

    /** Terakhir, terkecil, dan terbesar dalam mAh; kosong bila tidak ada yang tercatat. */
    fun parse(output: Sequence<String>): Map<String, Long> = output.mapNotNull(line::find)
        .associate { it.groupValues[1] to (it.groupValues[2].toDoubleOrNull()?.toLong() ?: 0) }
        .filterValues { it > 0 }
}
