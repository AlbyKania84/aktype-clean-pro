package id.abukania.aktype_clean_pro

/** Pengurai `dumpsys SurfaceFlinger`: waktu tampil frame yang sungguh dikirim game. */
object FrameReading {
    private val end = Regex(" (?:parentId|relativeParentId|z)=.*$")
    private val containers = listOf("Background for", "Bounds for", "ActivityRecord", "Dim layer")

    /** Lapisan gambar milik [packageName]. Lapisan pembungkus tidak punya frame. */
    fun layers(list: String, packageName: String): List<String> {
        val owner = Regex("(?:^|[^A-Za-z0-9_.])${Regex.escape(packageName)}/")
        return list.lineSequence()
            .map { it.trim().removePrefix("RequestedLayerState{").replace(end, "") }
            .filter { name ->
                owner.containsMatchIn(name) && "animation-leash" !in name &&
                    "InputSink" !in name && containers.none(name::startsWith)
            }
            .distinct()
            // Gambar game hampir selalu di lapisan BLAST, jadi diperiksa lebih dulu.
            .sortedByDescending { "(BLAST)" in it }
            .take(MAX_LAYERS)
            .toList()
    }

    /** Kolom kedua: waktu frame tampil, dalam nanodetik. Yang belum tampil dibuang. */
    fun shown(rows: List<String>): List<Long> = rows.mapNotNull { row ->
        row.split('\t').takeIf { it.size == 3 }?.get(1)?.toLongOrNull()?.takeIf { it > 0 && it != Long.MAX_VALUE }
    }.distinct().sorted()

    private const val MAX_LAYERS = 6
}

/** [frames] selang antarframe selama [spanNs]. */
class FrameSample(val frames: Int, val spanNs: Long) {
    val fps get() = frames * 1e9 / spanNs
}

/** Menghitung frame baru di antara dua pembacaan. Jeda tanpa frame tidak pernah dihitung. */
class FrameMeter {
    private var last = Long.MIN_VALUE
    private var moving = false

    /** Null bila tidak ada cukup frame baru; itu berarti adegan diam, bukan 0 FPS. */
    fun add(shown: List<Long>): FrameSample? {
        val fresh = shown.filter { it > last }
        if (fresh.isEmpty()) {
            moving = false
            return null
        }
        // Tanpa frame lama di dalam daftar, sebagian frame mungkin sudah terlewat.
        val joined = moving && fresh.size < shown.size
        val from = if (joined) last else fresh.first()
        val frames = if (joined) fresh.size else fresh.size - 1
        last = fresh.last()
        moving = true
        return if (frames < 1) null else FrameSample(frames, last - from)
    }
}
