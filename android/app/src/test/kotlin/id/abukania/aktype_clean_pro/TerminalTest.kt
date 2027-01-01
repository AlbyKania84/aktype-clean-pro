package id.abukania.aktype_clean_pro

import java.io.File
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.nio.channels.Channels
import java.nio.channels.Pipe
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Seperti pipa di HP: tidak peduli utas mana yang menulis. */
private class Link {
    private val pipe = Pipe.open()
    val input: InputStream = Channels.newInputStream(pipe.source())
    val output: OutputStream = Channels.newOutputStream(pipe.sink())
}

/** Perintah tiruan dengan pipa sungguhan; [pid] mati hanya lewat sinyal yang tidak diabaikannya. */
private class FakeCommand(val command: String, val folder: String, val variables: Map<String, String>?, script: String, val pid: Int) : Process() {
    val mark = Regex("@@aktype-[0-9a-f-]+@@").find(script)!!.value
    private val stdout = Link()
    private val stderr = Link()
    val out = stdout.output
    val err = stderr.output
    private val done = CountDownLatch(1)
    @Volatile private var code = 0

    fun finish(result: Int, trailer: String? = null) {
        if (done.count == 0L) return
        code = result
        runCatching {
            trailer?.let { err.write("$mark$it".toByteArray()) }
            out.close()
            err.close()
        }
        done.countDown()
    }

    override fun getOutputStream(): OutputStream = OutputStream.nullOutputStream()
    override fun getInputStream(): InputStream = stdout.input
    override fun getErrorStream(): InputStream = stderr.input
    override fun waitFor(): Int = done.await().let { code }
    override fun exitValue() = if (done.count == 0L) code else throw IllegalThreadStateException()
    override fun destroy() = finish(143)
}

private class FakeSystem(val act: FakeSystem.(FakeCommand) -> Unit) : TerminalSystem {
    override val user = 2000
    val started = mutableListOf<FakeCommand>()
    val signals = mutableListOf<Pair<Int, Int>>()
    val alive = java.util.concurrent.ConcurrentHashMap<Int, ProcessLine>()
    var ignored = emptySet<Int>()

    override fun start(script: String, command: String, folder: String, variables: Map<String, String>?): Process {
        val fake = FakeCommand(command, folder, variables, script, 100 + started.size * 100)
        started += fake
        alive[fake.pid] = ProcessLine(fake.pid, 1, fake.pid, 1)
        thread(isDaemon = true) {
            runCatching {
                fake.err.write("${fake.mark}${fake.pid}\n".toByteArray())
                fake.err.flush()
                act(fake)
            }
        }
        return fake
    }

    fun FakeCommand.exit(code: Int, trailer: String? = null) {
        alive.remove(pid)
        finish(code, trailer)
    }

    override fun processes() = alive.values.toList()
    override fun signal(pid: Int, signal: Int) {
        synchronized(signals) { signals += pid to signal }
        if (signal in ignored) return
        alive.remove(pid)
        started.find { it.pid == pid }?.finish(128 + signal)
    }
}

private class FakeStore : TerminalStore {
    override var history = emptyList<String>()
    override var noticeSeen = false
    override var protect = false
    override var textSize = 13
}

class TerminalTest {
    private val single = Executors.newSingleThreadExecutor { Thread(it).apply { isDaemon = true } }.asCoroutineDispatcher()
    private val scope = CoroutineScope(single)
    private val outputs = java.util.Collections.synchronizedList(mutableListOf<TerminalOutput>())
    private val holds = mutableListOf<Boolean>()
    private val store = FakeStore()
    private var refusal: String? = null
    private var opened = 0
    private val sessions = mutableListOf<TerminalSession>()

    private fun session(system: TerminalSystem): TerminalSession {
        val requests = Link()
        val replies = Link()
        thread(isDaemon = true) {
            runCatching { TerminalServer(requests.input, replies.output, system, 64 * 1024 * 1024).serve() }
            runCatching { replies.output.close() }
        }
        return TerminalSession(replies.input, requests.output, "ADB", 5_000) { replies.input.close() }.also { sessions += it }
    }

    private fun terminal(system: TerminalSystem, stubbornMs: Long = 6_000, opener: suspend (ShellPath) -> TerminalSession = {
        opened++
        session(system)
    }) = Terminal(
        TerminalRoute({ listOf(ShellPath.ADB) }, { holds += it }, opener), store, scope, Dispatchers.IO, 10, stubbornMs, { refusal },
    ) { outputs += it }

    private fun test(block: suspend () -> Unit) = runBlocking { withTimeout(20_000) { withContext(single) { block() } } }

    private suspend fun Terminal.finished(id: Long, text: String, confirmed: Boolean = false): TerminalEnd {
        val start = run(id, text, confirmed)
        assertNull(start.problem)
        return end(id)
    }

    private suspend fun end(id: Long): TerminalEnd {
        while (true) {
            outputs.toList().find { it.run == id && it.end != null }?.let { return it.end!! }
            delay(5)
        }
    }

    private fun text(id: Long, error: Boolean) =
        outputs.filter { it.run == id }.flatMap { it.pieces }.filter { it.error == error }.joinToString("") { it.text }

    @Test
    fun `hasil, kesalahan, kode keluar, folder, dan variabel sampai dengan benar`() = test {
        val system = FakeSystem { fake ->
            fake.out.write("é satu\n".toByteArray())
            fake.err.write("gagal\n".toByteArray())
            fake.exit(3, "/sdcard\nA=1\u0000PWD=/sdcard\u0000_=x\u0000")
        }
        val terminal = terminal(system)
        terminal.open()
        val end = terminal.finished(1, "adb shell ls")
        assertEquals("é satu\n", text(1, false))
        assertEquals("gagal\n", text(1, true))
        assertEquals(3L, end.exitCode)
        assertEquals("/sdcard", end.folder)
        assertFalse(end.stopped)
        terminal.finished(2, "pwd")
        assertEquals(listOf("ls", "pwd"), system.started.map { it.command })
        assertEquals(listOf("/", "/sdcard"), system.started.map { it.folder })
        assertEquals(mapOf("A" to "1"), system.started[1].variables)
        assertEquals("satu sambungan untuk semua perintah", 1, opened)
        assertEquals(listOf("ls", "pwd"), store.history)
    }

    @Test
    fun `Hentikan mengakhiri seluruh keluarga proses, juga yang mengabaikan Ctrl+C`() = test {
        val system = FakeSystem { fake ->
            alive[101] = ProcessLine(101, fake.pid, fake.pid, 2)
            alive[102] = ProcessLine(102, 1, fake.pid, 2)
            fake.out.write("jalan\n".toByteArray())
            fake.out.flush()
        }
        system.ignored = setOf(2)
        system.alive[7] = ProcessLine(7, 1, 7, 1)
        val terminal = terminal(system)
        terminal.open()
        assertNull(terminal.run(1, "logcat", false).problem)
        while (text(1, false).isEmpty()) delay(5)
        terminal.stop()
        val end = end(1)
        assertTrue(end.stopped)
        assertEquals("yang lain tidak disentuh", setOf(7), system.alive.keys.toSet())
        assertFalse(system.signals.any { it.first == 7 })
        assertEquals("keluaran sebelum dihentikan tetap ada", "jalan\n", text(1, false))
    }

    @Test
    fun `proses yang ditinggal di latar belakang ikut berhenti`() = test {
        val system = FakeSystem { fake ->
            alive[101] = ProcessLine(101, 1, fake.pid, 2)
            fake.exit(0)
        }
        val terminal = terminal(system)
        terminal.open()
        assertEquals(0L, terminal.finished(1, "sleep 100 &").exitCode)
        assertTrue(system.alive.isEmpty())
    }

    @Test
    fun `sambungan putus menghentikan perintah di HP dan dilaporkan`() = test {
        val system = FakeSystem { }
        val terminal = terminal(system)
        terminal.open()
        assertNull(terminal.run(1, "logcat", false).problem)
        while (system.started.isEmpty()) delay(5)
        withContext(Dispatchers.IO) { sessions[0].close() }
        val end = end(1)
        assertNull(end.exitCode)
        assertTrue("terputus" in end.problem!!)
        while (system.alive.isNotEmpty()) delay(5)
        // Perintah berikutnya menyambung lagi dan memberi tahu bahwa keadaannya baru.
        val again = terminal.run(2, "id", false)
        assertNull(again.problem)
        assertTrue(again.fresh)
        assertEquals(2, opened)
    }

    @Test
    fun `menutup layar menghentikan perintah dan melepas debugging nirkabel`() = test {
        val system = FakeSystem { }
        val terminal = terminal(system)
        terminal.open()
        terminal.open()
        assertEquals(listOf(true), holds)
        terminal.run(1, "logcat", false)
        while (system.started.isEmpty()) delay(5)
        terminal.close().join()
        assertEquals(listOf(true, false), holds)
        while (system.alive.isNotEmpty()) delay(5)
        assertNotNull(terminal.run(2, "id", false).problem)
        assertEquals(1, opened)
    }

    @Test
    fun `perintah ditolak bila layarnya tidak tampil, belum disetujui, atau masih ada yang berjalan`() = test {
        val system = FakeSystem { }
        val terminal = terminal(system)
        assertNotNull("belum dibuka", terminal.run(1, "id", true).problem)
        terminal.open()
        refusal = "tertutup"
        assertEquals("tertutup", terminal.run(1, "id", true).problem)
        refusal = null
        assertNotNull(terminal.run(1, "ls; rm a", false).problem)
        assertNotNull(terminal.run(1, "adb install a", true).problem)
        assertEquals(0, opened)
        assertTrue(store.history.isEmpty())
        assertNull(terminal.run(1, "rm a", true).problem)
        assertNotNull(terminal.run(2, "id", false).problem)
    }

    @Test
    fun `ditutup saat masih menyambung tidak menjalankan apa pun`() = test {
        val system = FakeSystem { }
        val ready = CompletableDeferred<Unit>()
        val terminal = terminal(system) {
            ready.await()
            session(system)
        }
        terminal.open()
        val start = scope.async { terminal.run(1, "id", false) }
        delay(20)
        val closed = terminal.close()
        ready.complete(Unit)
        assertNotNull(start.await().problem)
        closed.join()
        assertFalse(sessions.single().isAlive)
        assertTrue(system.started.isEmpty())
        assertEquals(listOf(true, false), holds)
    }

    @Test
    fun `jalur gagal memberi alasan dan boleh dicoba lagi`() = test {
        val terminal = terminal(FakeSystem { it.exit(0) }) { throw IOException("Wi-Fi mati") }
        terminal.open()
        assertEquals("Wi-Fi mati", terminal.run(1, "id", false).problem)
        assertEquals("Wi-Fi mati", terminal.run(2, "id", false).problem)
        assertTrue("belum pernah dijalankan", store.history.isEmpty())
    }

    @Test
    fun `keluaran deras tidak hilang`() = test {
        val line = "0123456789abcdef\n".repeat(1_000)
        val terminal = terminal(FakeSystem { fake ->
            repeat(60) { fake.out.write(line.toByteArray()) }
            fake.exit(0)
        })
        terminal.open()
        terminal.finished(1, "yes")
        assertEquals(60 * line.length, text(1, false).length)
    }

    @Test
    fun `terminal tidak punya pintu dari luar`() {
        val source = File("src/main/kotlin/id/abukania/aktype_clean_pro")
        val users = source.listFiles()!!.filter { "terminalRoute" in it.readText() }.map { it.name }.toSet()
        assertEquals(setOf("Paths.kt", "MainActivity.kt"), users)
        val activity = File(source, "MainActivity.kt").readText()
        for (door in listOf("onNewIntent", "getStringExtra", "intent.data")) assertFalse(door, door in activity)
        val manifest = File("src/main/AndroidManifest.xml").readText()
        assertFalse("Terminal" in manifest)
        assertEquals("layar utama dan Shizuku", 2, Regex("android:exported=\"true\"").findAll(manifest).count())
        for (file in listOf("Terminal.kt", "TerminalLink.kt", "TerminalRules.kt")) {
            assertFalse(file, Regex("\\bLog\\.|println").containsMatchIn(File(source, file).readText()))
        }
        assertFalse("ShellOperations tetap tanpa teks bebas", "erminal" in File(source, "ShellOperations.kt").readText())
    }

    @Test
    fun `perintah tidak disisipkan ke skrip`() {
        val script = TerminalServer.script("@@aktype-1@@")
        assertTrue("\$1" in script)
        assertEquals(1, Regex("\n").findAll(script).count())
    }
}
