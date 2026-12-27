package id.abukania.aktype_clean_pro

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** Penyimpanan teks kecil. [put] benar hanya bila sudah sampai ke disk. */
interface KeyStore {
    operator fun get(key: String): String?
    fun put(key: String, value: String?): Boolean
}

/** Keadaan HP sebelum diubah. [mode] hanya berarti bila [modeTouched]. */
data class GameSnapshot(
    val packageName: String,
    val modeTouched: Boolean,
    val config: String?,
    val mode: Int,
    val saverWasOn: Boolean,
)

class GameStore(private val keys: KeyStore) {
    // Game

    val games: List<String> get() = list("game")

    fun setGame(packageName: String, chosen: Boolean) =
        put("game", games - packageName + listOfNotNull(packageName.takeIf { chosen }))

    /** Yang belum dipilih pengguna diisi dari kategorinya. */
    fun settings(packageName: String): GameSettings {
        val saved = read("setelan:$packageName") ?: JSONObject()
        val chosen = GameCategory.entries.firstOrNull { it.name == saved.optString("kategori") }
        val category = chosen ?: GameRules.category(packageName)
        val scale = saved.optInt("ketajaman").takeIf { it in GameConfig.scales }?.toLong()
        return GameSettings(
            category = category,
            categoryChosen = chosen != null,
            scale = scale ?: GameRules.startingScale(category),
            scaleChosen = scale != null,
            closeApps = saved.optBoolean("tutup", true),
            performance = saved.optBoolean("performa", true),
            saverOff = saved.optBoolean("penghemat", true),
            overlay = saved.optBoolean("tampilan", false),
        )
    }

    fun save(packageName: String, settings: GameSettings): GameSettings {
        val saved = JSONObject()
            .put("tutup", settings.closeApps)
            .put("performa", settings.performance)
            .put("penghemat", settings.saverOff)
            .put("tampilan", settings.overlay)
        if (settings.categoryChosen) saved.put("kategori", settings.category.name)
        if (settings.scaleChosen) saved.put("ketajaman", settings.scale)
        keys.put("setelan:$packageName", saved.toString())
        return settings(packageName)
    }

    // Tampilan FPS

    fun fpsLook(): FpsLook = read("tampilan_fps")?.let(FpsRules::decode) ?: FpsRules.start()

    fun saveFpsLook(look: FpsLook): FpsLook {
        keys.put("tampilan_fps", FpsRules.encode(FpsRules.tidy(look)))
        return fpsLook()
    }

    fun dragFps(wide: Boolean, at: FpsPlace) {
        saveFpsLook(FpsRules.dragged(fpsLook(), wide, at))
    }

    // Tidak pernah ditutup

    val kept: Set<String> get() = GameRules.keptFromStart.toSet() - list("dilepas").toSet() + list("dijaga")

    fun setKept(packageName: String, kept: Boolean) {
        put("dijaga", list("dijaga") - packageName + listOfNotNull(packageName.takeIf { kept }))
        put("dilepas", list("dilepas") - packageName + listOfNotNull(packageName.takeIf { !kept }))
    }

    // Keadaan sebelum diubah

    fun snapshot(): GameSnapshot? {
        val saved = read("sebelumnya") ?: return null
        return GameSnapshot(
            packageName = saved.optString("paket"),
            modeTouched = saved.optBoolean("mode_diubah"),
            config = saved.text("setelan"),
            mode = saved.optInt("mode"),
            saverWasOn = saved.optBoolean("penghemat"),
        )
    }

    fun saveSnapshot(snapshot: GameSnapshot?): Boolean = keys.put(
        "sebelumnya",
        snapshot?.let {
            JSONObject().put("paket", it.packageName).put("mode_diubah", it.modeTouched).put("setelan", it.config)
                .put("mode", it.mode).put("penghemat", it.saverWasOn).toString()
        },
    )

    // Laporan: satu terakhir dengan mode dan satu tanpa, per game

    fun report(packageName: String, withMode: Boolean): GameReport? =
        read(reportKey(packageName, withMode))?.let(::decode)

    fun saveReport(report: GameReport) {
        keys.put(reportKey(report.packageName, report.withMode), encode(report))
        keys.put("laporan_sementara", null)
    }

    fun saveDraft(report: GameReport) {
        keys.put("laporan_sementara", encode(report.copy(interrupted = true)))
    }

    /** Sesi yang terputus tetap punya laporan sampai saat terakhir tersimpan. */
    fun keepDraft() {
        read("laporan_sementara")?.let(::decode)?.let(::saveReport)
    }

    private fun reportKey(packageName: String, withMode: Boolean) =
        "laporan:$packageName:${if (withMode) "dengan" else "tanpa"}"

    private fun encode(report: GameReport): String = with(report) {
        JSONObject().put("paket", packageName).put("dengan", withMode).put("mulai", startedMs).put("lama", playedMs)
            .put("terputus", interrupted).put("rata", averageFps).put("rendah", lowestFps)
            .put("fps", JSONArray(fps.map { it ?: JSONObject.NULL })).put("titik", pointMs)
            .put("suhu_awal", startTenthsCelsius).put("suhu_akhir", endTenthsCelsius).put("baterai", batteryUsed)
            .put("notifikasi", notifications).put("ditutup", closedApps).put("mode", mode?.name).put("ketajaman", scale)
            .put("ram_awal", ramBefore).put("ram_akhir", ramAfter).toString()
    }

    private fun decode(saved: JSONObject): GameReport {
        val points = saved.optJSONArray("fps") ?: JSONArray()
        return GameReport(
            packageName = saved.optString("paket"),
            withMode = saved.optBoolean("dengan"),
            startedMs = saved.optLong("mulai"),
            playedMs = saved.optLong("lama"),
            interrupted = saved.optBoolean("terputus"),
            averageFps = saved.decimal("rata"),
            lowestFps = saved.decimal("rendah"),
            fps = List(points.length()) { points.optDouble(it).takeUnless(Double::isNaN) },
            pointMs = saved.optLong("titik"),
            startTenthsCelsius = saved.number("suhu_awal"),
            endTenthsCelsius = saved.number("suhu_akhir"),
            batteryUsed = saved.number("baterai"),
            notifications = saved.number("notifikasi"),
            closedApps = saved.number("ditutup"),
            mode = GameModeResult.entries.firstOrNull { it.name == saved.optString("mode") },
            scale = saved.number("ketajaman"),
            ramBefore = saved.number("ram_awal"),
            ramAfter = saved.number("ram_akhir"),
        )
    }

    private fun JSONObject.text(key: String) = if (isNull(key)) null else optString(key)
    private fun JSONObject.number(key: String) = if (isNull(key)) null else optLong(key)
    private fun JSONObject.decimal(key: String) = optDouble(key).takeUnless(Double::isNaN)

    private fun list(key: String): List<String> = try {
        val saved = JSONArray(keys[key] ?: "[]")
        List(saved.length()) { saved.optString(it) }
    } catch (_: JSONException) {
        emptyList()
    }

    private fun put(key: String, values: List<String>) {
        keys.put(key, JSONArray(values).toString())
    }

    private fun read(key: String): JSONObject? = try {
        keys[key]?.let(::JSONObject)
    } catch (_: JSONException) {
        null
    }
}
