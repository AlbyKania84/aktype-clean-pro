package id.abukania.aktype_clean_pro

import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext

class GameBattery(val percent: Long?, val tenthsCelsius: Long?, val charging: Boolean)

/** Hal-hal Android yang dibutuhkan satu sesi, dipisah supaya alurnya bisa diuji di PC. */
interface GamePhone {
    val user: Int
    fun wallMs(): Long
    fun elapsedMs(): Long
    fun freeRam(): Long
    fun batterySaver(): Boolean
    fun battery(): GameBattery

    /** Null bila aplikasi yang harus dijaga tidak terbaca lengkap; saat itu tidak ada yang ditutup. */
    fun guard(): GameGuard?
    fun isInstalled(packageName: String): Boolean

    /** Mulai mengikuti aplikasi di depan dan notifikasi. */
    fun watch()
    fun isInFront(packageName: String): Boolean

    /** Notifikasi yang muncul sejak [watch], atau null bila tidak terbaca. */
    fun notifications(): Long?
    suspend fun pause(ms: Long)
}

/**
 * Satu sesi main: menyiapkan HP, mengukur selama game di depan, lalu mengembalikan setelan.
 * Keadaan awal disimpan sebelum diubah, jadi tetap bisa kembali walau aplikasi ini mati.
 */
class GameSession(
    private val phone: GamePhone,
    private val shell: ShellAccess,
    private val store: GameStore,
    private val onStatus: (GameStatus) -> Unit,
) {
    @Volatile var status = GameStatus(GamePhase.IDLE, withMode = true, routeFailed = false)
        private set
    @Volatile private var ending = false

    /** Alasan setelan sesi lama belum kembali, atau null. */
    @Volatile var restoreProblem: String? = null
        private set

    private fun show(next: GameStatus) {
        status = next
        onStatus(next)
    }

    fun requestEnd() {
        ending = true
    }

    /** Pengguna kembali ke aplikasi ini setelah main, jadi sesinya selesai. */
    fun cameBack() {
        if (status.phase == GamePhase.PLAYING) ending = true
    }

    /**
     * Selesai setelah sesinya berakhir dan setelan HP dikembalikan.
     * [resume] melanjutkan game yang masih hidup, jadi game itu tidak ditutup dulu.
     */
    suspend fun run(packageName: String, settings: GameSettings, withMode: Boolean, resume: Boolean = false) {
        ending = false
        gameRunning = null
        show(GameStatus(GamePhase.CONNECTING, packageName, withMode, routeFailed = false))
        var problem: String? = null
        var routeFailed = false
        var finished: GameReport? = null
        try {
            recover(mayEnable = true)?.let { throw IOException(it) }
            // Mengukur tanpa mode pun butuh jalur untuk FPS, dan hanya di sini jalurnya boleh dinyalakan.
            shell.prepare(mayEnable = true)?.let {
                routeFailed = true
                throw IOException(it)
            }
            if (withMode) {
                show(status.copy(phase = GamePhase.CLOSING))
                prepare(packageName, settings, resume)
            }
            show(status.copy(phase = GamePhase.READY))
            finished = play(packageName, withMode)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            problem = e.message ?: e.javaClass.simpleName
        } finally {
            withContext(NonCancellable) {
                show(status.copy(phase = GamePhase.RESTORING, fps = null))
                val left = restore(mayEnable = true)
                finished?.let(store::saveReport)
                show(
                    GameStatus(
                        GamePhase.IDLE, packageName, withMode, problem = problem ?: left, routeFailed = routeFailed,
                        report = finished?.packageName, gameRunning = gameRunning,
                    ),
                )
            }
        }
    }

    // Persiapan

    private suspend fun prepare(packageName: String, settings: GameSettings, resume: Boolean) {
        val ramBefore = phone.freeRam()
        show(status.copy(ramBefore = ramBefore))
        if (settings.closeApps) {
            val targets = shell.use { closable(it, packageName) }
            show(status.copy(closedApps = targets?.let { list -> shell.use { it.closeApps(phone.user, list) }.size.toLong() }))
        }
        show(status.copy(phase = GamePhase.SETTING))
        change(packageName, settings, resume)
        show(status.copy(phase = GamePhase.MEASURING))
        // Android butuh waktu sebentar untuk menghitung ulang memorinya.
        phone.pause(SETTLE_MS)
        show(status.copy(ramAfter = phone.freeRam()))
    }

    private fun closable(operations: ShellOperations, packageName: String): List<String>? {
        val guard = phone.guard() ?: return null
        val running = operations.runningApps().mapNotNull(RunningProcess::parse)
        return GameRules.closable(running, phone.user, guard.ordinary, guard.protected + store.kept + packageName)
    }

    private suspend fun change(packageName: String, settings: GameSettings, resume: Boolean) {
        val before = if (settings.performance) {
            GameModeState.parse(shell.use { it.gameModeState(phone.user, packageName) })
        } else {
            null
        }
        val changesMode = before != null && before.readable && before.mode != null
        val changesSaver = settings.saverOff && phone.batterySaver()
        if (changesMode || changesSaver) {
            val snapshot = GameSnapshot(packageName, changesMode, before?.config, before?.mode ?: 0, changesSaver)
            if (!store.saveSnapshot(snapshot)) throw IOException("Setelan awal tidak bisa disimpan, jadi tidak ada yang diubah")
        }
        if (changesSaver) {
            shell.use { it.setBatterySaver(false) }
            if (!saverBecomes(false)) throw IOException("Penghemat baterai tidak bisa dimatikan")
        }
        var result = if (settings.performance) GameModeResult.UNSUPPORTED else GameModeResult.OFF
        var scale: Long? = null
        if (changesMode) {
            shell.use {
                // Mode baru berlaku setelah game dibuka ulang.
                if (!resume) it.closeApps(phone.user, listOf(packageName))
                if (it.setGameMode(phone.user, packageName, settings.scale.toInt()).isEmpty()) {
                    result = GameModeResult.APPLIED
                    val after = GameModeState.parse(it.gameModeState(phone.user, packageName))
                    scale = after.scale?.let { value -> Math.round(value * 100) }
                }
            }
        }
        show(status.copy(mode = result, scale = scale))
    }

    private suspend fun saverBecomes(on: Boolean): Boolean {
        repeat(SAVER_TRIES) {
            if (phone.batterySaver() == on) return true
            phone.pause(SAVER_WAIT_MS)
        }
        return phone.batterySaver() == on
    }

    /** Keadaan sebelum mulai, tanpa mengubah apa pun. Yang tidak terbaca menjadi null. */
    suspend fun check(packageName: String): GameCheck {
        val found = try {
            shell.use(mayEnable = false) {
                closable(it, packageName)?.size?.toLong() to
                    GameModeState.parse(it.gameModeState(phone.user, packageName)).mode
            }
        } catch (_: IOException) {
            null
        }
        return GameCheck(found?.first, found?.second?.let { it == GameConfig.PERFORMANCE }, phone.freeRam())
    }

    // Pengukuran

    private suspend fun play(packageName: String, withMode: Boolean): GameReport? {
        val meter = FrameMeter()
        val buckets = ArrayList<FrameSample?>()
        val current = ArrayList<FrameSample>()
        val start = phone.battery()
        val startedMs = phone.wallMs()
        var end = start
        var charged = start.charging
        var played = 0L
        var away = 0L
        var saved = 0L
        var ticks = 0
        var missing = 0
        var last = phone.elapsedMs()
        phone.watch()

        fun report(): GameReport {
            // Potongan akhir yang pendek terlalu goyah untuk disebut FPS terendah.
            val rest = played - buckets.size * BUCKET_MS
            val filled = if (current.isEmpty() || (buckets.isNotEmpty() && rest < BUCKET_MS / 2)) buckets else buckets + current.sum()
            val points = FpsPoints.of(filled, BUCKET_MS)
            return GameReport(
                packageName = packageName, withMode = withMode, startedMs = startedMs, playedMs = played,
                interrupted = false,
                averageFps = filled.filterNotNull().sum()?.fps, lowestFps = points.fps.filterNotNull().minOrNull(),
                fps = points.fps, pointMs = points.pointMs,
                startTenthsCelsius = start.tenthsCelsius, endTenthsCelsius = end.tenthsCelsius,
                batteryUsed = if (charged || start.percent == null) null else end.percent?.let { start.percent - it },
                notifications = phone.notifications(),
                closedApps = status.closedApps, mode = status.mode, scale = status.scale,
                ramBefore = status.ramBefore, ramAfter = status.ramAfter,
            )
        }

        while (!ending && away < AWAY_LIMIT_MS) {
            phone.pause(TICK_MS)
            val now = phone.elapsedMs()
            val passed = now - last
            last = now
            ticks++
            if (!phone.isInFront(packageName)) {
                // Sekali saat game ditinggalkan, supaya angka di pojok layar ikut hilang.
                if (away == 0L) show(status.copy(fps = null))
                away += passed
                if (played > 0 && ticks % CHECK_EVERY == 0) {
                    // Sebagian game memulai ulang prosesnya sendiri, jadi dilihat dua kali.
                    when (running(packageName)) {
                        true -> missing = 0
                        false -> if (++missing == 2) break
                        null -> Unit
                    }
                }
                // Sambungan ADB ditutup sendiri bila lama tidak dipakai.
                if (ticks % KEEP_EVERY == 0) frames(packageName)
                continue
            }
            away = 0
            missing = 0
            // HP yang sempat tidur tidak menambah waktu main.
            played += minOf(passed, TICK_MS * 3)
            val sample = meter.add(FrameReading.shown(frames(packageName)))
            if (sample != null) current += sample
            while (played / BUCKET_MS > buckets.size) {
                buckets += current.sum()
                current.clear()
            }
            end = phone.battery()
            charged = charged || end.charging
            show(status.copy(phase = GamePhase.PLAYING, fps = sample?.fps))
            if (played - saved >= SAVE_EVERY_MS) {
                saved = played
                store.saveDraft(report())
            }
        }
        gameRunning = if (missing == 2) false else running(packageName)
        return if (played == 0L) null else report()
    }

    private var gameRunning: Boolean? = null

    /** Null bila daftar prosesnya tidak terbaca. */
    private suspend fun running(packageName: String): Boolean? = try {
        shell.use(mayEnable = false) { it.runningApps() }.mapNotNull(RunningProcess::parse).ifEmpty { null }
            ?.any { packageName in it.packages }
    } catch (_: IOException) {
        null
    }

    private var skipped = 0

    /** Kosong bila tidak terbaca. Jalur yang mati tidak dicoba tiap detik. */
    private suspend fun frames(packageName: String): List<String> {
        if (skipped > 0) {
            skipped--
            return emptyList()
        }
        return try {
            shell.use(mayEnable = false) { it.frameTimes(packageName) }
        } catch (_: IOException) {
            skipped = SKIP_AFTER_FAILURE
            emptyList()
        }
    }

    // Pengembalian

    /** Dipanggil saat aplikasi dibuka. Null bila tidak ada lagi yang perlu dikembalikan. */
    suspend fun recover(mayEnable: Boolean): String? {
        store.keepDraft()
        return restore(mayEnable)
    }

    private suspend fun restore(mayEnable: Boolean): String? {
        val before = store.snapshot()
        val problem = if (before == null) null else try {
            putBack(before, mayEnable)
        } catch (e: IOException) {
            e.message ?: "Sambungan gagal"
        }
        if (problem == null && before != null) store.saveSnapshot(null)
        restoreProblem = problem
        return problem
    }

    private suspend fun putBack(before: GameSnapshot, mayEnable: Boolean): String? {
        val modeProblem = if (!before.modeTouched) "" else shell.use(mayEnable) {
            it.resetGameMode(phone.user, before.packageName, before.config, before.mode)
        }
        if (before.saverWasOn && !phone.batterySaver()) {
            shell.use(mayEnable) { it.setBatterySaver(true) }
            // Android sendiri mematikan penghemat baterai selama HP diisi.
            if (!phone.battery().charging && !saverBecomes(true)) return "Penghemat baterai belum menyala lagi"
        }
        // Game yang sudah dicopot tidak punya mode untuk dikembalikan.
        return modeProblem.ifEmpty { null }?.takeIf { phone.isInstalled(before.packageName) }
    }

    private companion object {
        const val SETTLE_MS = 1_500L
        const val SAVER_TRIES = 8
        const val SAVER_WAIT_MS = 250L
        const val TICK_MS = 1_000L
        const val BUCKET_MS = 10_000L
        const val SAVE_EVERY_MS = 30_000L
        const val AWAY_LIMIT_MS = 5 * 60_000L
        const val KEEP_EVERY = 10
        const val CHECK_EVERY = 3
        const val SKIP_AFTER_FAILURE = 5
    }
}
