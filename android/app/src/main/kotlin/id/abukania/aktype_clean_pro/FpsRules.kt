package id.abukania.aktype_clean_pro

import org.json.JSONObject

/** Bagian layar yang bebas dari bilah sistem, lubang kamera, dan tepi, dalam piksel. */
data class FpsArea(val left: Int, val top: Int, val right: Int, val bottom: Int)

/** Letak sebagai bagian dari ruang yang tersisa, jadi tetap di dalam layar pada ukuran apa pun. */
data class FpsPlace(val x: Double, val y: Double) {
    fun pixels(area: FpsArea, width: Int, height: Int): Pair<Int, Int> {
        fun at(start: Int, end: Int, size: Int, part: Double) =
            start + Math.round((end - start - size).coerceAtLeast(0) * part).toInt()
        return at(area.left, area.right, width, x) to at(area.top, area.bottom, height, y)
    }

    companion object {
        fun from(left: Int, top: Int, area: FpsArea, width: Int, height: Int): FpsPlace {
            fun part(value: Int, start: Int, end: Int, size: Int): Double {
                val free = end - start - size
                return if (free <= 0) 0.0 else ((value - start).toDouble() / free).coerceIn(0.0, 1.0)
            }
            return FpsPlace(part(left, area.left, area.right, width), part(top, area.top, area.bottom, height))
        }

        fun of(look: FpsLook, wide: Boolean): FpsPlace = when (if (wide) look.landscape else look.portrait) {
            FpsSpot.TOP_LEFT -> FpsPlace(0.0, 0.0)
            FpsSpot.TOP_CENTER -> FpsPlace(0.5, 0.0)
            FpsSpot.TOP_RIGHT -> FpsPlace(1.0, 0.0)
            FpsSpot.BOTTOM_LEFT -> FpsPlace(0.0, 1.0)
            FpsSpot.BOTTOM_RIGHT -> FpsPlace(1.0, 1.0)
            FpsSpot.DRAGGED ->
                if (wide) FpsPlace(look.landscapeX ?: 0.0, look.landscapeY ?: 0.0)
                else FpsPlace(look.portraitX ?: 0.0, look.portraitY ?: 0.0)
        }
    }
}

object FpsRules {
    private const val FAINTEST = 30L

    /** Android 12 ke atas memblokir sentuhan ke game di bawah tampilan yang lebih pekat dari 0,8. */
    private const val STRONGEST = 80L

    fun start() = FpsLook(
        size = 0, opacity = 60, temperature = false, locked = false,
        portrait = FpsSpot.TOP_LEFT, landscape = FpsSpot.TOP_LEFT,
    )

    fun dragged(look: FpsLook, wide: Boolean, at: FpsPlace): FpsLook =
        if (wide) look.copy(landscape = FpsSpot.DRAGGED, landscapeX = at.x, landscapeY = at.y)
        else look.copy(portrait = FpsSpot.DRAGGED, portraitX = at.x, portraitY = at.y)

    /** [limit] adalah batas milik HP ini. */
    fun alpha(opacity: Long, limit: Float): Float =
        (opacity / 100f).coerceIn(0.2f, minOf(STRONGEST / 100f, limit).coerceAtLeast(0.2f))

    fun text(fps: Double?, tenthsCelsius: Long?, temperature: Boolean): String {
        val shown = if (fps == null) "– FPS" else "${Math.round(fps)} FPS"
        return if (!temperature || tenthsCelsius == null) shown else "$shown  ${Math.round(tenthsCelsius / 10.0)} °C"
    }

    fun tidy(look: FpsLook): FpsLook {
        fun part(value: Double?) = value?.takeIf { it in 0.0..1.0 }
        val tall = part(look.portraitX) != null && part(look.portraitY) != null
        val wide = part(look.landscapeX) != null && part(look.landscapeY) != null
        fun spot(chosen: FpsSpot, placed: Boolean) =
            if (chosen == FpsSpot.DRAGGED && !placed) FpsSpot.TOP_LEFT else chosen
        return look.copy(
            size = look.size.coerceIn(0, 2),
            opacity = look.opacity.coerceIn(FAINTEST, STRONGEST),
            portrait = spot(look.portrait, tall),
            landscape = spot(look.landscape, wide),
            portraitX = look.portraitX.takeIf { tall },
            portraitY = look.portraitY.takeIf { tall },
            landscapeX = look.landscapeX.takeIf { wide },
            landscapeY = look.landscapeY.takeIf { wide },
        )
    }

    fun encode(look: FpsLook): String = JSONObject()
        .put("ukuran", look.size).put("tampak", look.opacity).put("suhu", look.temperature).put("kunci", look.locked)
        .put("tegak", look.portrait.name).put("tegak_x", look.portraitX).put("tegak_y", look.portraitY)
        .put("mendatar", look.landscape.name).put("mendatar_x", look.landscapeX).put("mendatar_y", look.landscapeY)
        .toString()

    fun decode(saved: JSONObject): FpsLook {
        val start = start()
        fun spot(key: String) = FpsSpot.entries.firstOrNull { it.name == saved.optString(key) } ?: FpsSpot.TOP_LEFT
        fun part(key: String) = saved.optDouble(key).takeUnless(Double::isNaN)
        return tidy(
            FpsLook(
                size = saved.optLong("ukuran", start.size),
                opacity = saved.optLong("tampak", start.opacity),
                temperature = saved.optBoolean("suhu", start.temperature),
                locked = saved.optBoolean("kunci", start.locked),
                portrait = spot("tegak"), landscape = spot("mendatar"),
                portraitX = part("tegak_x"), portraitY = part("tegak_y"),
                landscapeX = part("mendatar_x"), landscapeY = part("mendatar_y"),
            ),
        )
    }
}
