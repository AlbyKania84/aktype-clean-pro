package id.abukania.aktype_clean_pro

import android.content.Context
import java.io.IOException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray

/** Jalur terminal: urutannya sama dengan pembersih, prosesnya tidak. */
class TerminalRoute(
    val candidates: () -> List<ShellPath>,
    /** Menahan debugging nirkabel selama terminal terbuka. */
    val hold: suspend (Boolean) -> Unit,
    private val opener: suspend (ShellPath) -> TerminalSession,
) {
    suspend fun open(): Pair<ShellPath, TerminalSession> {
        var failure: IOException? = null
        for (path in candidates()) {
            try {
                return path to opener(path)
            } catch (e: IOException) {
                if (failure == null) failure = e
            }
        }
        throw failure ?: IOException("Belum ada jalur yang aktif. Aktifkan ADB, Shizuku, atau root di halaman Izin.")
    }
}

/** Hanya di HP ini; tidak ikut cadangan. */
interface TerminalStore {
    var history: List<String>
    var noticeSeen: Boolean
    var protect: Boolean
    var textSize: Int
}

class TerminalPreferences(context: Context) : TerminalStore {
    private val store = context.getSharedPreferences("terminal", Context.MODE_PRIVATE)

    override var history: List<String>
        get() = runCatching { JSONArray(store.getString("riwayat", "[]")).run { List(length()) { getString(it) } } }
            .getOrDefault(emptyList())
        set(value) = store.edit().putString("riwayat", JSONArray(value).toString()).apply()
    override var noticeSeen: Boolean
        get() = store.getBoolean("penjelasan", false)
        set(value) = store.edit().putBoolean("penjelasan", value).apply()
    override var protect: Boolean
        get() = store.getBoolean("dikunci", false)
        set(value) = store.edit().putBoolean("dikunci", value).apply()

    /** Kecepatan animasi sebelum dimatikan, urutannya jendela, perpindahan, lalu animator. */
    var animation: List<String>
        get() = store.getString("animasi", null)?.split(' ')?.takeIf { it.size == 3 } ?: listOf("1", "1", "1")
        set(value) = store.edit().putString("animasi", value.joinToString(" ")).apply()
    override var textSize: Int
        get() = store.getInt("huruf", 13)
        set(value) = store.edit().putInt("huruf", value.coerceIn(10, 22)).apply()
}

/**
 * Terminal yang sedang terbuka di layar. Dipanggil dari satu utas ([scope]); hanya [run] yang
 * bisa memulai perintah, dan hanya selama [refusal] kosong.
 */
class Terminal(
    private val route: TerminalRoute,
    private val store: TerminalStore,
    private val scope: CoroutineScope,
    private val io: CoroutineDispatcher = Dispatchers.IO,
    private val flushMs: Long = 80,
    private val stubbornMs: Long = 6_000,
    private val refusal: () -> String?,
    private val emit: (TerminalOutput) -> Unit,
) {
    private class Active(val id: Long) {
        val pieces = mutableListOf<Pair<StringBuilder, Boolean>>()
        var stopped = false
        var sent = false
        var started = 0L

        fun add(text: String, error: Boolean) = synchronized(pieces) {
            val last = pieces.lastOrNull()
            if (last?.second == error) last.first.append(text) else pieces += StringBuilder(text) to error
        }

        fun take(): List<TerminalPiece> = synchronized(pieces) {
            pieces.map { TerminalPiece(it.first.toString(), it.second) }.also { pieces.clear() }
        }
    }

    private val turn = Mutex()
    private var wanted = false
    private var held = false
    private var connectedBefore = false
    private var active: Active? = null
    private var session: TerminalSession? = null
    private var connected: ShellPath? = null

    val path: ShellPath? get() = connected?.takeIf { session?.isAlive == true } ?: route.candidates().firstOrNull()
    val root: Boolean get() = session?.takeIf { it.isAlive }?.let { it.user == 0 } ?: (path == ShellPath.ROOT)

    suspend fun open() {
        wanted = true
        turn.withLock { settle() }
    }

    /** Menghentikan perintah yang berjalan dan mengembalikan debugging nirkabel. */
    fun close(): Job {
        wanted = false
        active?.stopped = true
        return scope.launch(start = CoroutineStart.UNDISPATCHED) { turn.withLock { settle() } }
    }

    private suspend fun settle() {
        if (wanted == held) return
        held = wanted
        if (held) return route.hold(true)
        connectedBefore = false
        session?.let { withContext(io) { it.close() } }
        route.hold(false)
    }

    suspend fun run(id: Long, text: String, confirmed: Boolean): TerminalStart {
        fun no(reason: String?) = TerminalStart(reason ?: "Perintahnya tidak bisa dijalankan", path, root, false)
        refusal()?.let { return no(it) }
        if (!wanted) return no("Terminal sudah ditutup")
        if (active != null) return no("Tunggu perintah sebelumnya selesai")
        val command = when (val input = TerminalRules.prepare(text)) {
            is TerminalInput.Explained -> return no(input.reason)
            is TerminalInput.Ready -> input.command
        }
        if (!confirmed && TerminalRules.risks(command).isNotEmpty()) return no("Perintah ini perlu disetujui dulu")
        val mine = Active(id).also { active = it }
        var fresh = false
        try {
            val live = session?.takeIf { it.isAlive } ?: route.open().let { (path, opened) ->
                if (!wanted) {
                    withContext(io) { opened.close() }
                    throw IOException("Terminal sudah ditutup")
                }
                fresh = connectedBefore
                connectedBefore = true
                session = opened
                connected = path
                opened.also { it.listen(Listener(it)) }
            }
            if (mine.stopped || !wanted) throw IOException("Dihentikan sebelum dijalankan")
            refusal()?.let { throw IOException(it) }
            store.history = TerminalRules.remember(store.history, command)
            mine.sent = true
            mine.started = System.nanoTime()
            withContext(io) { live.run(command) }
        } catch (e: IOException) {
            // Bila sudah tidak tercatat, putusnya sudah dilaporkan sebagai akhir perintah.
            if (active !== mine) return TerminalStart(null, path, root, fresh)
            active = null
            return no(e.message)
        }
        scope.launch {
            while (active === mine) {
                delay(flushMs)
                if (active === mine) mine.take().ifEmpty { null }?.let { emit(TerminalOutput(id, it)) }
            }
        }
        return TerminalStart(null, path, root, fresh)
    }

    fun stop() {
        val mine = active ?: return
        mine.stopped = true
        val live = session ?: return
        if (!mine.sent) return
        scope.launch {
            withContext(io) { runCatching { live.stop() } }
            delay(stubbornMs)
            // Menutup sambungan membuat seluruh proses terminal berhenti.
            if (active === mine) withContext(io) { live.close() }
        }
    }

    private fun finish(code: Int?, stopped: Boolean, folder: String?, problem: String?) {
        val mine = active?.takeIf { it.sent } ?: return
        active = null
        val duration = (System.nanoTime() - mine.started) / 1_000_000
        emit(TerminalOutput(mine.id, mine.take(), TerminalEnd(code?.toLong(), stopped, duration, folder, problem)))
    }

    private inner class Listener(private val from: TerminalSession) : TerminalListener {
        override fun output(text: String, error: Boolean) {
            active?.takeIf { it.sent && session === from }?.add(text, error)
        }

        override fun ended(code: Int?, stopped: Boolean, folder: String?, problem: String?) {
            scope.launch { if (session === from) finish(code, stopped, folder, problem) }
        }

        override fun lost() {
            scope.launch {
                if (session !== from) return@launch
                val stopped = active?.stopped == true
                finish(
                    null, stopped, null,
                    if (stopped) "Sambungannya ikut ditutup" else "Sambungan terputus di tengah perintah. Hasilnya bisa tidak lengkap.",
                )
                session = null
            }
        }
    }
}
