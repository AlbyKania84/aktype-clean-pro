package id.abukania.aktype_clean_pro

import java.io.IOException
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val GAME = "x.game"

class GameSessionTest {
    private val keys = MemoryKeys()
    private val store = GameStore(keys)
    private val seen = ArrayList<GameStatus>()
    private val phone = Phone()
    private val shell = Shell()
    private var reachable = true

    /** Jalurnya padam dan hanya menyala bila pengguna yang memulai. */
    private var cold = false
    private val access = ShellAccess(
        mapOf(
            ShellPath.SHIZUKU to object : ShellExecutor {
                override val isConfigured = true
                override suspend fun connect(mayEnable: Boolean): ShellOperations {
                    if (!reachable) throw IOException("Shizuku tidak berjalan")
                    if (cold && !mayEnable) throw IOException("Debugging nirkabel sedang mati")
                    cold = false
                    return shell
                }
            },
        ),
    ) { PathChoice.AUTO }
    private var dropped = false
    private var session = GameSession(phone, access, store) { seen += it }

    /** Waktu maju hanya lewat [pause], jadi sesi panjang selesai seketika. */
    private inner class Phone : GamePhone {
        override val user = 0
        var time = 0L
        var saver = false
        var charging = false
        var installed = true
        var guard: GameGuard? = GameGuard(ordinary = setOf("a.satu", "a.dua", GAME), protected = setOf("com.whatsapp"))
        var ram = ArrayDeque(listOf(1_900L, 2_600L))
        var front: (Long) -> Boolean = { it in 5_000..65_000 }
        var onTick: (Long) -> Unit = {}
        override fun wallMs() = 1_000_000 + time
        override fun elapsedMs() = time
        override fun freeRam() = if (ram.size > 1) ram.removeFirst() else ram.first()
        override fun batterySaver() = saver
        override fun battery() = GameBattery(80 - time / 30_000, 340 + time / 10_000, charging)
        override fun guard() = guard
        override fun isInstalled(packageName: String) = installed
        override fun watch() = Unit
        override fun isInFront(packageName: String) = packageName == GAME && front(time)
        override fun notifications(): Long? = 2
        override suspend fun pause(ms: Long) {
            time += ms
            onTick(time)
        }
    }

    private inner class Shell : NoGames() {
        val calls = ArrayList<String>()
        var mode = GameModeState(1, "mode=3,fps=60", null)
        var refuses = false
        var resetProblem = ""
        var onReset: () -> Unit = {}
        var frames: () -> List<String> = {
            // 50 frame tiap detik.
            val end = phone.time / 20
            listOf("lapisan") + (maxOf(1, end - 100)..end).map { "0\t${it * 20_000_000}\t0" }
        }
        override fun identify() = "2000"
        override fun trimCaches() = ""
        override fun listOrphans(knownPackages: List<String>) = emptyList<String>()
        override fun deleteOrphan(path: String) = ""
        override fun listCacheFolders(packages: List<String>) = emptyList<String>()
        override fun allowAutoConnect() = ""
        override fun removeApp(user: Int, packageName: String) = ""
        override fun restoreApp(user: Int, packageName: String) = ""
        var alive: () -> Boolean = { true }
        override fun runningApps() = listOf(process("a.satu"), process("a.dua"), process("com.whatsapp"), process(GAME))
            .filter { alive() || GAME !in it.packages }.map { it.line() }
        override fun closeApps(user: Int, packages: List<String>): List<String> {
            calls += "tutup ${packages.joinToString(",")}"
            return packages - "a.dua" // Hidup lagi seketika.
        }
        override fun gameModeState(user: Int, packageName: String) = mode.line()
        override fun setGameMode(user: Int, packageName: String, scale: Int): String {
            assertNotNull("Keadaan awal harus sudah tersimpan", store.snapshot())
            calls += "atur $scale"
            if (refuses) return "Tidak didukung game ini"
            mode = GameModeState(2, "mode=2", scale / 100.0)
            return ""
        }
        override fun resetGameMode(user: Int, packageName: String, previousConfig: String?, previousMode: Int): String {
            calls += "kembalikan $previousConfig $previousMode"
            onReset()
            if (resetProblem.isEmpty()) mode = GameModeState(previousMode, previousConfig, null)
            return resetProblem
        }
        override fun setBatterySaver(on: Boolean): String {
            if (!on) assertNotNull("Keadaan awal harus sudah tersimpan", store.snapshot())
            calls += "hemat $on"
            if (on && phone.charging) return "ditolak"
            phone.saver = on
            return ""
        }
        override fun frameTimes(packageName: String) = frames()
    }

    private fun play(
        withMode: Boolean = true, settings: GameSettings = store.settings(GAME), resume: Boolean = false,
    ) = runBlocking {
        phone.time = 0
        session.run(GAME, settings, withMode, resume)
    }

    private fun report(withMode: Boolean = true) = store.report(GAME, withMode)!!

    @Test
    fun `sesi penuh berurutan, mengukur, lalu mengembalikan semuanya`() {
        phone.saver = true
        play()
        assertEquals(
            listOf("tutup a.satu,a.dua", "hemat false", "tutup $GAME", "atur 100", "kembalikan mode=3,fps=60 1", "hemat true"),
            shell.calls,
        )
        assertEquals(
            listOf(GamePhase.CONNECTING, GamePhase.CLOSING, GamePhase.SETTING, GamePhase.MEASURING, GamePhase.READY, GamePhase.PLAYING, GamePhase.RESTORING, GamePhase.IDLE),
            seen.map { it.phase }.distinct(),
        )
        assertTrue(phone.saver)
        assertNull(store.snapshot())
        val report = report()
        assertEquals(1L, report.closedApps) // a.dua tidak ikut dihitung karena masih hidup.
        assertEquals(1_900L to 2_600L, report.ramBefore to report.ramAfter)
        assertEquals(GameModeResult.APPLIED, report.mode)
        assertEquals(50.0, report.averageFps!!, 0.5)
        assertEquals(61_000.0, report.playedMs.toDouble(), 2_000.0)
        assertEquals(2L, report.notifications)
        assertFalse(report.interrupted)
        assertEquals(GAME, seen.last().report)
    }

    @Test
    fun `mengukur tanpa mode dari jalur padam tetap membaca FPS`() {
        cold = true
        play(withMode = false)
        assertEquals(50.0, report(false).averageFps!!, 0.5)
    }

    @Test
    fun `menyiapkan tanpa perubahan apa pun tetap menyambungkan jalur`() {
        cold = true
        play(settings = store.settings(GAME).copy(closeApps = false, performance = false, saverOff = false))
        assertEquals(50.0, report().averageFps!!, 0.5)
    }

    @Test
    fun `memeriksa keadaan tidak pernah menyalakan jalur`() {
        cold = true
        val check = runBlocking { session.check(GAME) }
        assertTrue(cold)
        assertNull(check.backgroundApps)
        assertNull(check.performance)
    }

    @Test
    fun `jalur yang gagal tersambung menghentikan persiapan dengan alasannya`() {
        reachable = false
        play()
        assertEquals("Shizuku tidak berjalan", seen.last().problem)
        assertTrue(seen.last().routeFailed)
        assertTrue(seen.none { it.phase == GamePhase.READY })
        assertEquals(emptyList<String>(), shell.calls)
        reachable = true
        play()
        assertFalse(seen.last().routeFailed)
    }

    @Test
    fun `setelan kembali walau jalur padam di akhir sesi`() {
        phone.onTick = { if (it > 40_000 && store.snapshot() != null && !dropped) { dropped = true; cold = true } }
        play()
        assertTrue(dropped)
        assertNull(store.snapshot())
        assertNull(seen.last().problem)
    }

    @Test
    fun `potongan akhir yang sangat pendek tidak menjadi FPS terendah`() {
        val normal = shell.frames
        phone.front = { it in 5_000..36_000 }
        // Game tersendat hanya di dua detik terakhir, saat pemainnya sudah menutupnya.
        shell.frames = { if (phone.time < 35_000) normal() else listOf("lapisan") + (0L..2L).map { "0\t${(phone.time - 1_000 + it * 500) * 1_000_000}\t0" } }
        play()
        assertTrue("${report().lowestFps}", report().lowestFps!! > 40)
    }

    @Test
    fun `waktu di luar game tidak dihitung dan lima menit mengakhiri sesi`() {
        phone.front = { it in 5_000..15_000 || it in 100_000..110_000 }
        play()
        assertEquals(21_000.0, report().playedMs.toDouble(), 3_000.0)
        assertEquals(410_000.0, phone.time.toDouble(), 5_000.0)
    }

    @Test
    fun `kembali ke aplikasi ini mengakhiri sesi dan game masih hidup`() {
        phone.front = { it in 5_000..30_000 }
        phone.onTick = { if (it == 40_500L || it == 41_000L) session.cameBack() }
        play()
        assertTrue("${phone.time}", phone.time < 45_000)
        assertNull(store.snapshot())
        assertEquals(GAME, seen.last().report)
        assertEquals(true, seen.last().gameRunning)
    }

    @Test
    fun `kembali sebelum game dibuka tidak mengakhiri sesi`() {
        phone.onTick = { if (it < 5_000) session.cameBack() }
        play()
        assertEquals(61_000.0, report().playedMs.toDouble(), 2_000.0)
    }

    @Test
    fun `game yang ditutup mengakhiri sesi tanpa menunggu lima menit`() {
        phone.front = { it in 5_000..30_000 }
        shell.alive = { phone.time < 33_000 }
        play()
        assertTrue("${phone.time}", phone.time < 45_000)
        assertEquals(false, seen.last().gameRunning)
        assertNull(store.snapshot())
    }

    @Test
    fun `game yang memulai ulang prosesnya tidak dianggap selesai`() {
        phone.front = { it in 5_000..30_000 || it in 40_000..60_000 }
        shell.alive = { phone.time !in 33_000..35_000 }
        play()
        assertTrue(report().playedMs > 40_000)
    }

    @Test
    fun `game yang belum dibuka tidak dianggap sudah ditutup`() {
        phone.front = { it in 40_000..60_000 }
        shell.alive = { phone.time > 40_000 }
        play()
        assertEquals(21_000.0, report().playedMs.toDouble(), 3_000.0)
    }

    @Test
    fun `jalur mati tidak berarti game ditutup`() {
        phone.front = { it in 5_000..30_000 || it in 60_000..90_000 }
        phone.onTick = { reachable = it !in 28_000..70_000 }
        play()
        assertTrue(report().playedMs > 40_000)
        assertNull(store.snapshot())
    }

    @Test
    fun `lanjut main tidak menutup game yang sedang berjalan`() {
        play(resume = true)
        assertFalse(shell.calls.any { it == "tutup $GAME" })
        assertTrue(shell.calls.any { it.startsWith("atur") })
        assertNull(store.snapshot())
    }

    @Test
    fun `hasil dibuka langsung hanya di Beranda dan bila diizinkan`() {
        assertEquals(ResultView.IN_APP, ResultView.of(visible = true, atHome = false, mayOpen = false))
        assertEquals(ResultView.OPEN, ResultView.of(visible = false, atHome = true, mayOpen = true))
        assertEquals(ResultView.NOTIFY, ResultView.of(visible = false, atHome = true, mayOpen = false))
        assertEquals(ResultView.NOTIFY, ResultView.of(visible = false, atHome = false, mayOpen = true))
    }

    @Test
    fun `dibuka tapi tidak pernah dimainkan tidak membuat laporan`() {
        phone.front = { false }
        play()
        assertNull(store.report(GAME, true))
        assertTrue(shell.calls.any { it.startsWith("kembalikan") })
    }

    @Test
    fun `mengakhiri dari notifikasi mengembalikan setelan`() {
        phone.front = { it > 5_000 }
        phone.onTick = { if (it > 30_000) session.requestEnd() }
        play()
        assertTrue(phone.time < 40_000)
        assertNull(store.snapshot())
        assertFalse(report().interrupted)
    }

    @Test
    fun `mode yang tidak berlaku dilaporkan tidak didukung`() {
        shell.refuses = true
        play()
        assertEquals(GameModeResult.UNSUPPORTED, report().mode)
        assertNull(report().scale)
        assertNull(store.snapshot())
    }

    @Test
    fun `ketajaman hanya disebut bila terbaca ulang`() {
        play(settings = store.settings(GAME).copy(scale = 80, scaleChosen = true))
        assertEquals(80L, report().scale)
    }

    @Test
    fun `aplikasi mati di tengah sesi dikembalikan saat dibuka lagi`() {
        phone.front = { it > 5_000 }
        phone.saver = true
        // Proses yang dimatikan Android tidak sempat menjalankan apa pun.
        val copy = MemoryKeys()
        phone.onTick = { if (it > 60_000) { if (copy.values.isEmpty()) copy.values += keys.values; session.requestEnd() } }
        play()
        shell.calls.clear()
        shell.mode = GameModeState(2, "mode=2", 1.0)
        phone.saver = false
        val again = GameStore(copy)
        assertNotNull(again.snapshot())
        val restarted = GameSession(phone, access, again) {}
        assertNull(runBlocking { restarted.recover(mayEnable = false) })
        assertEquals(listOf("kembalikan mode=3,fps=60 1", "hemat true"), shell.calls)
        assertNull(again.snapshot())
        val report = again.report(GAME, true)!!
        assertTrue(report.interrupted)
        assertTrue(report.playedMs > 20_000)
    }

    @Test
    fun `kesalahan di tengah persiapan tetap mengembalikan setelan`() {
        phone.ram = ArrayDeque(listOf(1L))
        phone.onTick = { throw IOException("rusak") }
        play()
        assertTrue(shell.calls.any { it.startsWith("kembalikan") })
        assertNull(store.snapshot())
        assertEquals("rusak", seen.last().problem)
        assertNull(store.report(GAME, true))
    }

    @Test
    fun `gagal mengembalikan disimpan dan menahan sesi baru`() {
        shell.resetProblem = "Mode game belum kembali seperti semula"
        play()
        assertNotNull(store.snapshot())
        assertEquals("Mode game belum kembali seperti semula", session.restoreProblem)
        shell.calls.clear()
        play()
        assertTrue(shell.calls.none { it.startsWith("atur") || it.startsWith("tutup") })
        shell.resetProblem = ""
        assertNull(runBlocking { session.recover(mayEnable = true) })
        assertNull(store.snapshot())
        assertNull(session.restoreProblem)
    }

    @Test
    fun `jalur mati saat pengembalian dicoba lagi nanti`() {
        phone.onTick = { if (it > 30_000) reachable = false }
        play()
        assertNotNull(store.snapshot())
        assertEquals("Shizuku tidak berjalan", session.restoreProblem)
        reachable = true
        assertNull(runBlocking { session.recover(mayEnable = false) })
    }

    @Test
    fun `Shizuku mati di tengah main tetap menyimpan laporan dan menahan setelan untuk dikembalikan`() {
        val healthy = shell.frames
        shell.frames = {
            if (phone.time > 30_000) throw android.os.DeadObjectException()
            healthy()
        }
        shell.onReset = { throw android.os.DeadObjectException() }
        play()
        assertEquals(61_000.0, report().playedMs.toDouble(), 2_000.0)
        assertNotNull(report().averageFps)
        assertNotNull(store.snapshot())
        assertEquals("Sambungan Shizuku terputus", session.restoreProblem)

        shell.onReset = {}
        assertNull(runBlocking { session.recover(mayEnable = true) })
        assertNull(store.snapshot())
    }

    @Test
    fun `tanpa keadaan awal yang tersimpan tidak ada yang diubah`() {
        phone.saver = true
        keys.broken = true
        play()
        assertTrue(shell.calls.none { it.startsWith("atur") || it.startsWith("hemat") })
        assertNotNull(seen.last().problem)
    }

    @Test
    fun `setelan yang tidak terbaca tidak diubah`() {
        shell.mode = GameModeState(null, null, null, readable = false)
        play()
        assertTrue(shell.calls.none { it.startsWith("atur") || it.startsWith("kembalikan") })
        assertEquals(GameModeResult.UNSUPPORTED, report().mode)
    }

    @Test
    fun `mengukur tanpa mode tidak mengubah apa pun di HP`() {
        phone.saver = true
        play(withMode = false)
        assertEquals(emptyList<String>(), shell.calls)
        assertNull(report(false).mode)
        assertNull(report(false).closedApps)
        assertNotNull(report(false).averageFps)
        assertNull(store.report(GAME, true))
    }

    @Test
    fun `saklar yang mati dihormati`() {
        phone.saver = true
        play(settings = store.settings(GAME).copy(closeApps = false, performance = false, saverOff = false))
        assertEquals(emptyList<String>(), shell.calls)
        assertEquals(GameModeResult.OFF, report().mode)
    }

    @Test
    fun `daftar penjaga yang tidak terbaca berarti tidak ada yang ditutup`() {
        phone.guard = null
        play(settings = store.settings(GAME).copy(performance = false))
        assertTrue(shell.calls.none { it.startsWith("tutup") })
        assertNull(report().closedApps)
    }

    @Test
    fun `adegan diam dan FPS yang tidak terbaca tidak menjadi nol`() {
        shell.frames = { listOf("lapisan", "0\t5000\t0") }
        play()
        assertNull(report().averageFps)
        assertTrue(report().fps.all { it == null })
        shell.frames = { emptyList() }
        play()
        assertNull(report().averageFps)
    }

    @Test
    fun `baterai terpakai dikosongkan bila sempat diisi`() {
        play()
        assertNotNull(report().batteryUsed)
        phone.onTick = { phone.charging = true }
        play()
        assertNull(report().batteryUsed)
    }

    @Test
    fun `penghemat yang tidak bisa menyala saat diisi tidak menahan sesi`() {
        phone.saver = true
        phone.onTick = { phone.charging = true }
        play()
        assertNull(store.snapshot())
    }

    @Test
    fun `game yang dicopot di tengah sesi tidak menahan selamanya`() {
        shell.resetProblem = "Mode game belum kembali seperti semula"
        phone.onTick = { phone.installed = false }
        play()
        assertNull(store.snapshot())
    }

    @Test
    fun `titik grafik digabung paling banyak enam puluh`() {
        val points = FpsPoints.of(List(100) { if (it < 2) null else FrameSample(500, 10_000_000_000) }, 10_000)
        assertTrue(points.fps.size <= 60)
        assertEquals(20_000L, points.pointMs)
        assertNull(points.fps.first())
        assertEquals(50.0, points.fps.last()!!, 0.01)
    }
}
