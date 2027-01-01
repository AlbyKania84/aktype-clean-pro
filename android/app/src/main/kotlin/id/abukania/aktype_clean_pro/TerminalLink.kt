package id.abukania.aktype_clean_pro

import android.os.ParcelFileDescriptor
import android.os.Process as AndroidProcess
import androidx.annotation.Keep
import java.io.BufferedOutputStream
import java.io.Closeable
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.EOFException
import java.io.File
import java.io.FileDescriptor
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.nio.ByteBuffer
import java.nio.CharBuffer
import java.nio.charset.CodingErrorAction
import java.util.Timer
import java.util.UUID
import kotlin.concurrent.schedule
import kotlin.concurrent.thread
import kotlin.system.exitProcess

/*
 * Terminal ADB. Satu-satunya tempat teks bebas sampai ke shell, jadi prosesnya sendiri dan
 * tidak bercampur dengan ShellOperations. Protokolnya sama untuk ADB, root, dan Shizuku.
 */

/** Dijalankan `app_process` sebagai shell atau root, terpisah dari proses pembersih. */
object TerminalMain {
    @JvmStatic
    fun main(args: Array<String>) {
        val output = FileOutputStream(FileDescriptor.out)
        System.setOut(System.err)
        try {
            TerminalServer(FileInputStream(FileDescriptor.`in`), output, PhoneTerminal).serve()
        } catch (_: IOException) {
            // Aplikasi menutup sambungan.
        }
        exitProcess(0)
    }

    fun command(apkPath: String) = ShellMain.launch(apkPath, "aktype_terminal", "TerminalMain")
}

/** Pintu masuk untuk Shizuku. Ujung pipanya hanya dipegang aplikasi ini. */
@Keep
class TerminalService : ITerminalService.Stub() {
    override fun destroy() {
        exitProcess(0)
    }

    override fun open(input: ParcelFileDescriptor, output: ParcelFileDescriptor) {
        thread(isDaemon = true) {
            ParcelFileDescriptor.AutoCloseInputStream(input).use { requests ->
                ParcelFileDescriptor.AutoCloseOutputStream(output).use { replies ->
                    runCatching { TerminalServer(requests, replies, PhoneTerminal).serve() }
                }
            }
        }
    }
}

/** Yang dibutuhkan [TerminalServer] dari HP, dipisah supaya bisa diuji di PC. */
interface TerminalSystem {
    val user: Int
    fun start(script: String, command: String, folder: String, variables: Map<String, String>?): Process
    fun processes(): List<ProcessLine>
    fun signal(pid: Int, signal: Int)
}

object PhoneTerminal : TerminalSystem {
    /**
     * Sesi sendiri, supaya semua yang dijalankannya bisa ditemukan dan dihentikan. Toybox lama
     * selalu bercabang, jadi tanpa -w perintahnya tampak langsung selesai.
     */
    private val newSession by lazy {
        val setsid = listOf("/system/bin/setsid", "-w")
        val works = runCatching { ProcessBuilder(setsid + "/system/bin/true").start().waitFor() == 0 }
        if (works.getOrDefault(false)) setsid else emptyList()
    }
    override val user get() = AndroidProcess.myUid()

    override fun start(script: String, command: String, folder: String, variables: Map<String, String>?): Process {
        return ProcessBuilder(newSession + listOf("/system/bin/sh", "-c", script, "sh", command)).run {
            directory(File(folder).takeIf { it.isDirectory } ?: File("/"))
            redirectInput(File("/dev/null"))
            environment().run {
                variables?.let { clear(); putAll(it) }
                remove("CLASSPATH")
                put("TERM", "dumb")
            }
            start()
        }
    }

    override fun processes(): List<ProcessLine> = File("/proc").list().orEmpty()
        .filter { it.first().isDigit() }
        .mapNotNull { pid -> runCatching { File("/proc/$pid/stat").readText() }.getOrNull()?.let(ProcessLine::parse) }

    override fun signal(pid: Int, signal: Int) = AndroidProcess.sendSignal(pid, signal)
}

private object TerminalFrame {
    const val RUN = 1
    const val STOP = 2
    const val HELLO = 11
    const val OUT = 12
    const val ERR = 13
    const val END = 14
    const val FAILED = 15
    private const val MAX = 1024 * 1024

    fun DataOutputStream.frame(type: Int, bytes: ByteArray = ByteArray(0)) {
        writeByte(type)
        writeInt(bytes.size)
        write(bytes)
        flush()
    }

    fun DataInputStream.frameBody(): ByteArray {
        val size = readInt()
        if (size !in 0..MAX) throw IOException("Balasan rusak")
        return ByteArray(size).also(::readFully)
    }
}

/**
 * Menjalankan satu perintah pada satu waktu dengan shell baru, lalu menyimpan folder kerja dan
 * variabelnya untuk perintah berikutnya. Berhenti bersama semua perintahnya saat [input] tertutup.
 */
class TerminalServer(
    input: InputStream,
    output: OutputStream,
    private val system: TerminalSystem,
    private val bytesPerSecond: Int = 1024 * 1024,
) {
    private val requests = DataInputStream(input)
    private val replies = DataOutputStream(BufferedOutputStream(output))
    private var folder = "/"
    private var variables: Map<String, String>? = null
    @Volatile private var running: Running? = null

    fun serve() {
        ShellLink.greet(replies)
        send(TerminalFrame.HELLO, "${system.user}")
        try {
            while (true) {
                val type = requests.read()
                if (type < 0) return
                val body = with(TerminalFrame) { requests.frameBody() }
                when (type) {
                    TerminalFrame.RUN -> if (running == null) Running(String(body)).also { running = it }.begin()
                    TerminalFrame.STOP -> running?.stop()
                    else -> throw IOException("Operasi tidak dikenal")
                }
            }
        } catch (_: EOFException) {
            return
        } finally {
            running?.run {
                stop()
                worker?.join(5_000)
            }
        }
    }

    private fun send(type: Int, text: String) = send(type, text.toByteArray())

    private fun send(type: Int, bytes: ByteArray) = synchronized(replies) {
        with(TerminalFrame) { replies.frame(type, bytes) }
    }

    private inner class Running(private val command: String) {
        private val mark = "@@aktype-${UUID.randomUUID()}@@"
        private val splitter = TrailerSplitter(mark.toByteArray())
        @Volatile private var process: Process? = null
        @Volatile private var pid: Int? = null
        @Volatile private var stopping = false
        @Volatile private var abandoned = false
        @Volatile private var lastSeen = System.nanoTime()
        private var nextSend = 0L
        var worker: Thread? = null

        fun begin() {
            worker = thread(isDaemon = true, block = ::work)
        }

        fun stop() {
            if (stopping) return
            stopping = true
            thread(isDaemon = true) { if (process != null) endFamily() }
        }

        private fun work() {
            val started = try {
                system.start(script(mark), command, folder, variables)
            } catch (e: Exception) {
                running = null
                return quietly { send(TerminalFrame.FAILED, e.message ?: "Shell tidak bisa dijalankan") }
            }
            process = started
            val output = pump(started.inputStream) { send(TerminalFrame.OUT, it) }
            val errors = pump(started.errorStream) { bytes ->
                val shown = splitter.feed(bytes)
                pid = splitter.pid
                if (shown.isNotEmpty()) send(TerminalFrame.ERR, shown)
            }
            if (stopping) endFamily()
            val code = started.waitFor()
            // Nomor prosesnya baris pertama, jadi sudah ada di pipa.
            val until = System.nanoTime() + 1_000_000_000
            while (pid == null && errors.isAlive && System.nanoTime() < until) Thread.sleep(5)
            endFamily() // Yang ditinggal di latar belakang dengan & ikut berhenti.
            for (reader in listOf(output, errors)) {
                while (reader.isAlive && !abandoned) {
                    reader.join(50)
                    // Ada proses di luar jangkauan yang masih memegang pipanya.
                    if (reader.isAlive && System.nanoTime() - lastSeen > 2_000_000_000) abandoned = true
                }
            }
            if (!abandoned) {
                splitter.rest().takeIf { it.isNotEmpty() }?.let { quietly { send(TerminalFrame.ERR, it) } }
                splitter.state?.let { (where, found) ->
                    folder = where
                    if (found.isNotEmpty()) variables = found - ownVariables
                }
            }
            running = null
            quietly { send(TerminalFrame.END, "$code\t${if (stopping) 1 else 0}\t$folder") }
        }

        private fun pump(stream: InputStream, use: (ByteArray) -> Unit) = thread(isDaemon = true) {
            val buffer = ByteArray(16 * 1024)
            try {
                while (true) {
                    val count = stream.read(buffer)
                    if (count < 0) break
                    if (abandoned) continue
                    lastSeen = Long.MAX_VALUE
                    pace(count)
                    use(buffer.copyOf(count))
                    lastSeen = System.nanoTime()
                }
            } catch (_: IOException) {
                // Sambungan ke aplikasi putus; perintahnya tidak boleh tertinggal.
                abandoned = true
                stop()
            }
        }

        /** Perintah seperti `yes` ditahan di sini, bukan menumpuk di memori aplikasi. */
        private fun pace(count: Int) {
            val wait = synchronized(this) {
                val now = System.nanoTime()
                nextSend = maxOf(now, nextSend) + count * 1_000_000_000L / bytesPerSecond
                nextSend - now
            }
            if (wait > 50_000_000) Thread.sleep(wait / 1_000_000)
        }

        private fun family(): List<ProcessLine> =
            pid?.let { ProcessLine.family(it, system.processes()).toList() }.orEmpty()

        /** Ctrl+C dulu, lalu makin tegas bila masih ada yang hidup. */
        private fun endFamily() {
            if (pid == null && process?.isAlive == true) Thread.sleep(200)
            if (pid == null) process?.destroy()
            for ((signal, waitMs) in listOf(2 to 400L, 15 to 400L, 9 to 800L)) {
                val until = System.nanoTime() + waitMs * 1_000_000
                family().ifEmpty { return }.forEach { system.signal(it.pid, signal) }
                while (System.nanoTime() < until) {
                    Thread.sleep(20)
                    if (family().isEmpty()) return
                }
            }
            process?.destroyForcibly()
        }
    }

    private inline fun quietly(block: () -> Unit) = try {
        block()
    } catch (_: IOException) {
    }

    companion object {
        private val ownVariables = setOf("_", "PWD", "OLDPWD", "SHLVL")

        /** Perintahnya dikirim sebagai argumen, jadi tidak pernah disisipkan ke teks skrip ini. */
        fun script(mark: String) = "exec 9>&2; printf '%s%s\\n' '$mark' \"$$\" >&9; " +
            "trap 'set -- $?; set +a; { printf \"%s\" \"$mark\"; pwd; cat /proc/self/environ; } >&9 2>/dev/null; exit $1' EXIT; " +
            "set -a; eval \"shift\n$1\""
    }
}

interface TerminalListener {
    fun output(text: String, error: Boolean)

    /** [code] null bila shell tidak bisa dijalankan, dan alasannya di [problem]. */
    fun ended(code: Int?, stopped: Boolean, folder: String?, problem: String?)
    fun lost()
}

/** Sisi aplikasi dari [TerminalServer]. Semua pemanggilannya di luar utas utama. */
class TerminalSession(
    input: InputStream,
    private val output: OutputStream,
    private val name: String,
    startTimeoutMs: Long = 15_000,
    private val closer: Closeable,
) : Closeable {
    private val replies = DataInputStream(input)
    private val requests = DataOutputStream(BufferedOutputStream(output))
    @Volatile var isAlive = true
        private set
    val user: Int

    init {
        var expired = false
        val timer = Timer(true)
        timer.schedule(startTimeoutMs) {
            expired = true
            close()
        }
        user = try {
            ShellLink.awaitGreeting(replies)
            if (replies.read() != TerminalFrame.HELLO) throw IOException("Balasan terminal tidak dikenal")
            String(with(TerminalFrame) { replies.frameBody() }).toInt()
        } catch (e: Exception) {
            close()
            throw IOException(if (expired) "$name tidak merespons" else "Terminal tidak bisa dijalankan lewat $name", e)
        } finally {
            timer.cancel()
        }
    }

    fun listen(listener: TerminalListener) = thread(isDaemon = true) {
        val out = Utf8Pieces()
        val err = Utf8Pieces()
        try {
            while (true) {
                val type = replies.read()
                if (type < 0) break
                val body = with(TerminalFrame) { replies.frameBody() }
                when (type) {
                    TerminalFrame.OUT -> out.feed(body).ifEmpty { null }?.let { listener.output(it, false) }
                    TerminalFrame.ERR -> err.feed(body).ifEmpty { null }?.let { listener.output(it, true) }
                    TerminalFrame.FAILED -> listener.ended(null, false, null, String(body))
                    TerminalFrame.END -> {
                        out.end().ifEmpty { null }?.let { listener.output(it, false) }
                        err.end().ifEmpty { null }?.let { listener.output(it, true) }
                        val (code, stopped, folder) = String(body).split('\t', limit = 3)
                        listener.ended(code.toInt(), stopped == "1", folder, null)
                    }
                }
            }
        } catch (_: Exception) {
            // Sambungannya putus; dilaporkan di bawah.
        }
        close()
        listener.lost()
    }

    fun run(command: String) = request(TerminalFrame.RUN, command.toByteArray())
    fun stop() = request(TerminalFrame.STOP)

    private fun request(type: Int, body: ByteArray = ByteArray(0)) = synchronized(requests) {
        if (!isAlive) throw IOException("Sambungan $name sudah tertutup")
        with(TerminalFrame) { requests.frame(type, body) }
    }

    /** Menutup masukannya dulu, supaya proses di seberang sempat menghentikan perintahnya. */
    override fun close() {
        synchronized(replies) {
            if (!isAlive) return
            isAlive = false
        }
        runCatching { output.close() }
        runCatching { closer.close() }
    }
}

/** Huruf yang terpotong di antara dua kiriman disambung, bukan menjadi tanda tanya. */
class Utf8Pieces {
    private val decoder = Charsets.UTF_8.newDecoder()
        .onMalformedInput(CodingErrorAction.REPLACE).onUnmappableCharacter(CodingErrorAction.REPLACE)
    private var held = ByteArray(0)

    fun feed(bytes: ByteArray): String = decode(held + bytes, false)
    fun end(): String = decode(held, true).also { decoder.reset() }

    private fun decode(bytes: ByteArray, last: Boolean): String {
        val source = ByteBuffer.wrap(bytes)
        val target = CharBuffer.allocate(bytes.size + 4)
        decoder.decode(source, target, last)
        if (last) decoder.flush(target)
        held = if (last) ByteArray(0) else ByteArray(source.remaining()).also(source::get)
        target.flip()
        return target.toString()
    }
}
