package id.abukania.aktype_clean_pro

import java.io.IOException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/** Hal-hal Android yang dibutuhkan jalur ADB, dipisah supaya alurnya bisa diuji di PC. */
interface AdbDoor {
    val wifiConnected: Boolean
    val wirelessDebugging: Boolean

    /** Benar bila Android mengizinkan aplikasi ini mengubah [setWirelessDebugging]. */
    val canToggle: Boolean
    fun setWirelessDebugging(on: Boolean)

    /** Port sambungan milik HP ini, atau null bila tidak ditemukan atau debugging ditolak. */
    suspend fun findPort(timeoutMs: Long): Int?

    /** Hanya ke 127.0.0.1. */
    suspend fun open(port: Int): RemoteOperations
}

interface AdbMemory {
    var paired: Boolean
    var autoConnect: Boolean
    var lastPort: Int

    /** Benar selama debugging nirkabel menyala karena aplikasi ini. */
    var turnedOn: Boolean
}

class AdbNotPairedException : IOException("Izin ADB sudah tidak berlaku. Sandingkan lagi.")

class AdbExecutor(
    private val door: AdbDoor,
    private val memory: AdbMemory,
    private val scope: CoroutineScope,
    private val idleMs: Long = 20_000,
) : ShellExecutor {
    private val mutex = Mutex()
    private var session: RemoteOperations? = null
    private var idle: Job? = null

    /** Selama terminal terbuka, debugging nirkabel tidak dimatikan. */
    @Volatile private var holds = 0

    override val isConfigured get() = memory.paired

    override suspend fun connect(mayEnable: Boolean): ShellOperations = mutex.withLock {
        idle?.cancel()
        session?.takeIf { it.isAlive }?.let { return it }
        session = null
        if (!door.wifiConnected) throw IOException("Wi-Fi mati. Jalur ADB membutuhkan Wi-Fi yang tersambung.")
        if (!door.wirelessDebugging) {
            if (!memory.autoConnect || !door.canToggle) {
                throw IOException(
                    "Debugging nirkabel mati. Nyalakan di Opsi pengembang, atau aktifkan Sambung otomatis di halaman Izin.",
                )
            }
            if (!mayEnable) throw IOException("Debugging nirkabel sedang mati")
            memory.turnedOn = true
            door.setWirelessDebugging(true)
        }
        try {
            return openAny().also { session = it }
        } catch (e: IOException) {
            restore()
            throw e
        }
    }

    private suspend fun openAny(): RemoteOperations {
        val remembered = memory.lastPort
        if (remembered > 0 && !memory.turnedOn) {
            // Port tetap sama selama debugging nirkabel tidak dimatikan.
            try {
                return door.open(remembered)
            } catch (e: AdbNotPairedException) {
                throw e
            } catch (_: IOException) {
                memory.lastPort = 0
            }
        }
        // Setelah dinyalakan, Android bisa menampilkan dialog izin jaringan yang perlu dijawab.
        val port = door.findPort(if (memory.turnedOn) 30_000 else 10_000) ?: throw IOException(
            if (memory.turnedOn) "Debugging nirkabel belum diizinkan di Wi-Fi ini. Coba lagi, lalu centang Selalu izinkan."
            else "Debugging nirkabel tidak ditemukan. Matikan lalu nyalakan lagi.",
        )
        return door.open(port).also { memory.lastPort = port }
    }

    suspend fun hold() = mutex.withLock {
        holds++
        idle?.cancel()
    }

    suspend fun unhold() {
        mutex.withLock { if (holds > 0) holds-- }
        afterUse()
    }

    /** Port yang sudah terbukti bisa disambung, untuk membuka sambungan kedua. */
    suspend fun port(): Int {
        connect(mayEnable = true)
        afterUse()
        return memory.lastPort
    }

    override fun afterUse() {
        idle?.cancel()
        if (!memory.turnedOn || holds > 0) return
        idle = scope.launch {
            delay(idleMs)
            release()
        }
    }

    /** Menutup sambungan dan mengembalikan debugging nirkabel ke keadaan semula. */
    suspend fun release() = mutex.withLock {
        session?.close()
        session = null
        restore()
    }

    private fun restore() {
        if (!memory.turnedOn || holds > 0) return
        if (door.canToggle) door.setWirelessDebugging(false)
        memory.turnedOn = false
        memory.lastPort = 0
    }
}
