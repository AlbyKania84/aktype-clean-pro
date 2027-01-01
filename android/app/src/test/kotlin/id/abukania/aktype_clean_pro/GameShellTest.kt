package id.abukania.aktype_clean_pro

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Meniru GameManagerService Android 13 dari sumber AOSP: `mode` dan `set` menjawab
 * "not supported by" tanpa konfigurasi, dan `setGameMode` diam-diam tidak berbuat apa-apa
 * untuk aplikasi yang bukan game.
 */
internal class Android13 : GameSystem {
    val commands = mutableListOf<List<String>>()
    val configs = HashMap<String, String>()
    val modes = HashMap<String, Int>()
    val games = mutableSetOf("game.balap")
    val nativePerformance = mutableSetOf<String>()
    var blocksConfig = false
    var ignoresScale = false
    var broken = false
    val processes = mutableListOf<RunningProcess>()
    val survivors = mutableSetOf<String>()
    var saver = false
    val latency = HashMap<String, String>()

    override fun run(vararg command: String): Pair<Int?, String> {
        commands += command.toList()
        if (broken) return null to ""
        val c = command.toList()
        return when {
            c.take(3) == listOf("am", "kill", "--user") -> {
                processes.removeAll { p -> c[4] in p.packages && c[4] !in survivors && p.importance >= 300 }
                0 to ""
            }
            c.take(3) == listOf("cmd", "device_config", "get") -> 0 to (configs[c[4]] ?: "null")
            c.take(3) == listOf("cmd", "device_config", "put") -> write { configs[c[4]] = c[5]; settle(c[4]) }
            c.take(3) == listOf("cmd", "device_config", "delete") -> write { configs.remove(c[4]); settle(c[4]) }
            c.take(3) == listOf("cmd", "game", "mode") -> mode(c[5], c[6])
            c.take(3) == listOf("cmd", "game", "list") -> 0 to "${c[3]} interventions: \n[Name:${c[3]} Modes: {2=[Game Mode:2,Scaling:${scale(c[3])},Use Angle:false,Fps:,Loading Boost Duration:-1]}]"
            c.take(3) == listOf("cmd", "power", "set-mode") -> { saver = c[3] == "1"; 0 to "" }
            c == listOf("dumpsys", "SurfaceFlinger", "--list") -> 0 to latency.keys.joinToString("\n")
            c.take(3) == listOf("dumpsys", "SurfaceFlinger", "--latency") -> 0 to latency.getValue(c[3])
            else -> 255 to "Perintah tidak dikenal: $c"
        }
    }

    private fun write(block: () -> Unit): Pair<Int?, String> {
        if (blocksConfig) return 255 to "java.lang.SecurityException: Permission denial for flag"
        block()
        return 0 to ""
    }

    private fun scale(pkg: String) = if (ignoresScale || pkg in nativePerformance) "1.0" else
        configs[pkg]?.let { Regex("downscaleFactor=([0-9.]+)").find(it)?.groupValues?.get(1) } ?: "1.0"

    private fun supports(pkg: String) = pkg in nativePerformance || configs[pkg]?.contains("mode=2") == true

    private fun settle(pkg: String) {
        if (!supports(pkg) && modes[pkg] == 2) modes[pkg] = 1
    }

    private fun mode(wanted: String, pkg: String): Pair<Int?, String> {
        if (wanted == "performance" && !supports(pkg)) return 255 to "Game mode: performance not supported by $pkg"
        if (pkg in games) modes[pkg] = if (wanted == "performance") 2 else wanted.toInt()
        return 0 to ""
    }

    override fun gameMode(user: Int, packageName: String): Int? = if (broken) null else modes[packageName] ?: 0
    override fun processes() = processes.toList()
    override fun pause(ms: Long) = Unit
}

class GameShellTest {
    private val android = Android13()
    private val shell = GameShell(android)
    private val game = "game.balap"

    private fun state(pkg: String = game) = GameModeState.parse(shell.gameModeState(0, pkg))

    // Mode game

    @Test
    fun `mode performa dan ketajaman dipasang lalu dibaca ulang`() {
        assertEquals("", shell.setGameMode(0, game, 80))
        assertEquals("mode=2,downscaleFactor=0.8", android.configs[game])
        assertEquals(GameModeState(2, "mode=2,downscaleFactor=0.8", 0.8), state())
    }

    @Test
    fun `game yang mendukung sendiri tidak diberi konfigurasi`() {
        android.nativePerformance += game
        assertEquals("", shell.setGameMode(0, game, 100))
        assertTrue(android.configs.isEmpty())
        assertEquals(2, state().mode)
    }

    @Test
    fun `yang diam-diam tidak berlaku dilaporkan tidak didukung`() {
        // Bukan game menurut Android: perintahnya selesai tanpa kesalahan, modenya tidak berubah.
        assertTrue(shell.setGameMode(0, "aplikasi.biasa", 100).isNotEmpty())
        assertEquals(0, state("aplikasi.biasa").mode)
    }

    @Test
    fun `Android yang menolak konfigurasi tidak membuat gagal`() {
        android.blocksConfig = true
        assertTrue(shell.setGameMode(0, game, 80).isNotEmpty())
        android.nativePerformance += game
        assertEquals("tetap memakai dukungan dari game", "", shell.setGameMode(0, game, 80))
    }

    @Test
    fun `konfigurasi dari pembuat HP dipertahankan selain ketajamannya`() {
        assertEquals(
            "mode=2,useAngle=true,downscaleFactor=0.7:mode=3,downscaleFactor=0.5",
            GameConfig.with("mode=2,downscaleFactor=0.9,useAngle=true:mode=3,downscaleFactor=0.5", 70),
        )
        assertEquals("mode=3,fps=30:mode=2,downscaleFactor=1.0", GameConfig.with("mode=3,fps=30", 100))
        assertEquals("mode=2,downscaleFactor=0.9", GameConfig.with(null, 90))
    }

    @Test
    fun `setelan dikembalikan persis, termasuk yang tadinya kosong`() {
        android.modes[game] = 1
        val before = state()
        shell.setGameMode(0, game, 80)
        assertEquals("", shell.resetGameMode(0, game, before.config, before.mode!!))
        assertEquals(before, state())
        assertNull(android.configs[game])

        android.configs[game] = "mode=2,downscaleFactor=0.9:mode=3,fps=30"
        android.modes[game] = 3
        shell.setGameMode(0, game, 70)
        assertEquals("", shell.resetGameMode(0, game, "mode=2,downscaleFactor=0.9:mode=3,fps=30", 3))
        assertEquals("mode=2,downscaleFactor=0.9:mode=3,fps=30", android.configs[game])
        assertEquals(3, android.modes[game])
    }

    @Test
    fun `mengembalikan yang tidak berubah tidak menulis apa pun`() {
        android.blocksConfig = true
        android.modes[game] = 1
        assertEquals("", shell.resetGameMode(0, game, null, 1))
        assertFalse(android.commands.any { "put" in it || "delete" in it })
    }

    @Test
    fun `gagal mengembalikan dilaporkan`() {
        shell.setGameMode(0, game, 80)
        android.blocksConfig = true
        assertTrue(shell.resetGameMode(0, game, null, 1).isNotEmpty())
    }

    @Test
    fun `keadaan yang tidak terbaca berbeda dari yang kosong`() {
        android.broken = true
        val state = state()
        assertNull(state.mode)
        assertFalse(state.readable)
        android.broken = false
        assertTrue(state().readable)
    }

    @Test
    fun `masukan yang tidak wajar ditolak sebelum menjalankan perintah`() {
        for (name in listOf("", "a b", "game;reboot", "--user", "-a")) {
            assertTrue(shell.setGameMode(0, name, 80).isNotEmpty())
            assertTrue(shell.resetGameMode(0, name, null, 1).isNotEmpty())
            assertEquals(emptyList<String>(), shell.frameTimes(name))
        }
        assertTrue(shell.setGameMode(0, game, 10).isNotEmpty())
        assertTrue(shell.setGameMode(-1, game, 80).isNotEmpty())
        assertTrue(shell.resetGameMode(0, game, "mode=2;reboot", 1).isNotEmpty())
        assertTrue(shell.resetGameMode(0, game, null, 9).isNotEmpty())
        assertTrue(android.commands.isEmpty())
    }

    // Menutup aplikasi

    private fun runs(pkg: String, importance: Int = 400) {
        android.processes += RunningProcess(10_100, 1, importance, listOf(pkg))
    }

    @Test
    fun `yang dihitung tertutup hanya yang prosesnya benar hilang`() {
        runs("a.satu")
        runs("a.dua")
        runs("a.bandel")
        android.survivors += "a.bandel"
        val closed = shell.closeApps(0, listOf("a.satu", "a.dua", "a.bandel", "a.tidakberjalan"))
        assertEquals(listOf("a.satu", "a.dua"), closed)
        assertFalse("yang tidak berjalan tidak disentuh", android.commands.any { "a.tidakberjalan" in it })
    }

    @Test
    fun `aplikasi ini, bagian inti, dan nama aneh tidak pernah ditutup`() {
        val names = listOf(BuildConfig.APPLICATION_ID, "com.android.systemui", "com.google.android.gms", "a;b")
        names.forEach(::runs)
        assertEquals(emptyList<String>(), shell.closeApps(0, names))
        assertTrue(android.commands.isEmpty())
    }

    @Test
    fun `penghentian paksa hanya ada di satu tempat`() {
        val pattern = Regex("force-?stop|kill-all|killAll|forceStopPackage", RegexOption.IGNORE_CASE)
        val sources = File("src/main").walk().filter { it.extension in setOf("kt", "aidl", "xml") && it.name != "uad_lists.json" }
        val found = sources.filter { pattern.containsMatchIn(it.readText()) }.map { it.name }.toList()
        // TerminalRules hanya mengenali tulisannya supaya ditanya dulu, tidak menjalankan apa pun.
        assertEquals(setOf("PhoneShell.kt", "TerminalRules.kt"), found.toSet())
        val rules = File("src/main/kotlin/id/abukania/aktype_clean_pro/TerminalRules.kt").readText()
        assertFalse(Regex("ProcessBuilder|exec\\(|PhoneShell").containsMatchIn(rules))
        val phone = File("src/main/kotlin/id/abukania/aktype_clean_pro/PhoneShell.kt").readText()
        assertEquals("hanya untuk Hentikan aplikasi", 1, pattern.findAll(phone).count())
        val callers = sources.filter { ".stopApp(user" in it.readText() }.map { it.name }.toSet()
        assertEquals(setOf("StayStopped.kt", "ShellCleaner.kt", "ShellOperations.kt"), callers)
    }

    // Penghemat baterai dan FPS

    @Test
    fun `penghemat baterai hanya dua pilihan`() {
        assertEquals("", shell.setBatterySaver(true))
        assertTrue(android.saver)
        shell.setBatterySaver(false)
        assertFalse(android.saver)
        assertEquals(listOf("cmd", "power", "set-mode", "0"), android.commands.last())
    }

    private fun frames(vararg shown: Long) =
        "16666666\n" + shown.joinToString("\n") { "${it - 5}\t$it\t${it - 2}" }

    @Test
    fun `lapisan game yang bergerak dipilih, milik aplikasi lain diabaikan`() {
        android.latency["12ab SurfaceView[game.balap/game.balap.Main](BLAST)#123"] = frames(100, 200, 300)
        android.latency["game.balap/game.balap.Main#90"] = frames(10)
        android.latency["Background for 12ab SurfaceView[game.balap/game.balap.Main]#124"] = frames(900)
        android.latency["SurfaceView[game.balap.lain/x](BLAST)#5"] = frames(999)
        val rows = shell.frameTimes(game)
        assertEquals("12ab SurfaceView[game.balap/game.balap.Main](BLAST)#123", rows.first())
        assertEquals(listOf(100L, 200L, 300L), FrameReading.shown(rows.drop(1)))
    }

    @Test
    fun `nama lapisan di Android baru dibaca dari dalam keterangannya`() {
        assertEquals(
            listOf("c3 SurfaceView[game.balap/game.balap.Main](BLAST)#123", "VRI-game.balap/game.balap.Main#118"),
            FrameReading.layers(
                """
                RequestedLayerState{c3 SurfaceView[game.balap/game.balap.Main](BLAST)#123 parentId=122}
                RequestedLayerState{Bounds for - game.balap/game.balap.Main#121 parentId=118}
                RequestedLayerState{ActivityRecord{35 u0 game.balap/.Main t9}#110 parentId=109}
                RequestedLayerState{VRI-game.balap/game.balap.Main#118 parentId=117 z=1}
                RequestedLayerState{StatusBar#69 parentId=60}
                """.trimIndent(),
                game,
            ),
        )
    }

    @Test
    fun `frame kosong, berulang, dan yang belum tampil dibuang`() {
        assertEquals(emptyList<Long>(), FrameReading.shown(listOf("16666666")))
        assertEquals(emptyList<Long>(), FrameReading.shown(emptyList()))
        val rows = listOf("16666666", "0\t0\t0", "1\t100\t2", "1\t100\t2", "5\t9223372036854775807\t6", "rusak", "7\t200\t8")
        assertEquals(listOf(100L, 200L), FrameReading.shown(rows))
    }
}

class FrameMeterTest {
    private val ms = 1_000_000L
    private fun at(from: Int, count: Int, step: Double) = List(count) { ((from + it * step) * ms).toLong() }

    @Test
    fun `kecepatan yang diketahui terbaca tepat walau sampelnya tumpang tindih`() {
        val meter = FrameMeter()
        val all = at(1000, 300, 1000.0 / 30)
        val results = (1..9).mapNotNull { second ->
            // Android menyimpan 128 frame terakhir, jadi isinya selalu tumpang tindih.
            meter.add(all.filter { it <= (1000 + second * 1000) * ms }.takeLast(128))
        }
        assertEquals(9, results.size)
        results.forEach { assertEquals(30.0, it.fps, 0.2) }
    }

    @Test
    fun `adegan diam tidak dihitung sebagai lambat`() {
        val meter = FrameMeter()
        val first = at(1000, 60, 16.0)
        assertEquals(62.5, meter.add(first)!!.fps, 0.1)
        assertNull("tidak ada frame baru", meter.add(first))
        assertNull(meter.add(first))
        // Bergerak lagi setelah diam 5 detik: jedanya tidak masuk hitungan.
        assertEquals(62.5, meter.add(first + at(7000, 60, 16.0))!!.fps, 0.1)
    }

    @Test
    fun `satu frame saja belum cukup untuk menghitung`() {
        assertNull(FrameMeter().add(listOf(5L)))
        assertNull(FrameMeter().add(emptyList()))
    }
}
