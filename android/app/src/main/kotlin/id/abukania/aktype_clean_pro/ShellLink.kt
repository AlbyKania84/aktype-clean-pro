package id.abukania.aktype_clean_pro

import java.io.BufferedOutputStream
import java.io.Closeable
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.EOFException
import java.io.FileDescriptor
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.util.Timer
import kotlin.concurrent.schedule
import kotlin.system.exitProcess

/** Daftar tetap operasi yang bisa lewat sambungan ADB dan root. */
enum class ShellOp {
    IDENTIFY, TRIM_CACHES, LIST_ORPHANS, DELETE_ORPHAN, LIST_CACHE_FOLDERS, ALLOW_AUTO_CONNECT,
    REMOVE_APP, RESTORE_APP,
    CLOSE_APPS, SET_GAME_MODE, RESET_GAME_MODE, GAME_MODE_STATE, SET_BATTERY_SAVER, FRAME_TIMES, RUNNING_APPS,
    LEARNED_CAPACITY,
    NETWORK_RULES, SET_NETWORK, START_STATES, SET_START, SET_APP_ENABLED, STOP_APP, SYSTEM_LOAD,
    STANDBY, SET_STANDBY,
}

/**
 * Dijalankan `app_process` sebagai shell atau root. Kode pembersihnya sama dengan jalur
 * Shizuku, dan prosesnya berhenti begitu sambungan ke aplikasi tertutup.
 */
object ShellMain {
    @JvmStatic
    fun main(args: Array<String>) {
        val output = FileOutputStream(FileDescriptor.out)
        System.setOut(System.err) // Keluaran lain tidak boleh tercampur ke dalam balasan.
        try {
            ShellLink.serve(FileInputStream(FileDescriptor.`in`), output, ShellWork())
        } catch (_: IOException) {
            // Aplikasi menutup sambungan.
        }
        exitProcess(0)
    }

    fun command(apkPath: String) = launch(apkPath, "aktype_cleaner", "ShellMain")

    /** Satu-satunya bentuk perintah yang dikirim ke ADB atau su. [name] dan [main] selalu tetap. */
    fun launch(apkPath: String, name: String, main: String): String {
        require(safePath.matches(apkPath)) { "Lokasi aplikasi tidak wajar" }
        return "CLASSPATH='$apkPath' exec app_process /system/bin --nice-name=$name " +
            "id.abukania.aktype_clean_pro.$main 2>/dev/null"
    }

    private val safePath = Regex("/[A-Za-z0-9/_.=~+-]+\\.apk")
}

object ShellLink {
    private val greeting = "\nAKTYPE-SIAP\n".toByteArray()
    private const val MAX_TEXT = 16 * 1024 * 1024
    private const val MAX_NOISE = 64 * 1024

    fun serve(input: InputStream, output: OutputStream, work: ShellOperations) {
        val requests = DataInputStream(input)
        val replies = DataOutputStream(BufferedOutputStream(output))
        greet(replies)
        while (true) {
            val code = requests.read()
            if (code < 0) return
            val op = ShellOp.entries.getOrNull(code) ?: throw IOException("Operasi tidak dikenal")
            val arguments = requests.readTexts()
            try {
                val result = when (op) {
                    ShellOp.IDENTIFY -> listOf(work.identify())
                    ShellOp.TRIM_CACHES -> listOf(work.trimCaches())
                    ShellOp.LIST_ORPHANS -> work.listOrphans(arguments)
                    ShellOp.DELETE_ORPHAN -> listOf(work.deleteOrphan(arguments.single()))
                    ShellOp.LIST_CACHE_FOLDERS -> work.listCacheFolders(arguments)
                    ShellOp.ALLOW_AUTO_CONNECT -> listOf(work.allowAutoConnect())
                    ShellOp.REMOVE_APP -> listOf(work.removeApp(arguments[0].toInt(), arguments[1]))
                    ShellOp.RESTORE_APP -> listOf(work.restoreApp(arguments[0].toInt(), arguments[1]))
                    ShellOp.CLOSE_APPS -> work.closeApps(arguments[0].toInt(), arguments.drop(1))
                    ShellOp.SET_GAME_MODE ->
                        listOf(work.setGameMode(arguments[0].toInt(), arguments[1], arguments[2].toInt()))
                    ShellOp.RESET_GAME_MODE -> listOf(
                        // Setelan lama yang kosong dikirim sebagai teks kosong.
                        work.resetGameMode(
                            arguments[0].toInt(), arguments[1], arguments[2].ifEmpty { null }, arguments[3].toInt(),
                        ),
                    )
                    ShellOp.GAME_MODE_STATE -> listOf(work.gameModeState(arguments[0].toInt(), arguments[1]))
                    ShellOp.SET_BATTERY_SAVER -> listOf(work.setBatterySaver(arguments.single() == "1"))
                    ShellOp.FRAME_TIMES -> work.frameTimes(arguments.single())
                    ShellOp.RUNNING_APPS -> work.runningApps()
                    ShellOp.LEARNED_CAPACITY -> work.learnedCapacity()
                    ShellOp.NETWORK_RULES -> work.networkRules()
                    ShellOp.SET_NETWORK -> listOf(
                        work.setNetwork(arguments[0].toInt(), arguments[1], arguments[2].toInt(), arguments[3].toInt()),
                    )
                    ShellOp.START_STATES -> work.startStates(arguments[0].toInt(), arguments.drop(1))
                    ShellOp.SET_START -> listOf(
                        work.setStart(
                            arguments[0].toInt(), arguments[1], arguments[2].toInt(), arguments[3] == "1", arguments[4] == "1",
                        ),
                    )
                    ShellOp.SET_APP_ENABLED -> listOf(
                        work.setAppEnabled(arguments[0].toInt(), arguments[1], arguments[2].toInt(), arguments[3] == "1"),
                    )
                    ShellOp.STOP_APP -> listOf(work.stopApp(arguments[0].toInt(), arguments[1], arguments[2].toInt()))
                    ShellOp.SYSTEM_LOAD -> work.systemLoad()
                    ShellOp.STANDBY -> listOf("${work.standby(arguments[0].toInt(), arguments[1])}")
                    ShellOp.SET_STANDBY -> listOf(
                        work.setStandby(arguments[0].toInt(), arguments[1], arguments[2].toInt(), arguments[3].toInt()),
                    )
                }
                replies.writeByte(0)
                replies.writeTexts(result)
            } catch (e: RuntimeException) {
                replies.writeByte(1)
                replies.writeTexts(listOf(e.message ?: e.javaClass.simpleName))
            }
            replies.flush()
        }
    }

    fun greet(output: OutputStream) {
        output.write(greeting)
        output.flush()
    }

    fun awaitGreeting(input: InputStream) {
        var matched = 0
        repeat(MAX_NOISE) {
            val byte = input.read()
            if (byte < 0) throw IOException("Proses pembersih tidak bisa dijalankan")
            matched = when (byte.toByte()) {
                greeting[matched] -> matched + 1
                greeting[0] -> 1
                else -> 0
            }
            if (matched == greeting.size) return
        }
        throw IOException("Balasan proses pembersih tidak dikenal")
    }

    fun DataOutputStream.writeTexts(texts: List<String>) {
        writeInt(texts.size)
        texts.forEach { text ->
            val bytes = text.toByteArray()
            writeInt(bytes.size)
            write(bytes)
        }
    }

    fun DataInputStream.readTexts(): List<String> {
        val count = readInt()
        if (count !in 0..200_000) throw IOException("Balasan rusak")
        return List(count) {
            val size = readInt()
            if (size !in 0..MAX_TEXT) throw IOException("Balasan rusak")
            String(ByteArray(size).also(::readFully))
        }
    }
}

/** Sisi aplikasi dari [ShellLink]. Mati permanen setelah kesalahan pertama. */
class RemoteOperations(
    input: InputStream,
    output: OutputStream,
    private val name: String,
    startTimeoutMs: Long = 15_000,
    private val closer: Closeable,
) : ShellOperations, Closeable {
    private val replies = DataInputStream(input)
    private val requests = DataOutputStream(BufferedOutputStream(output))

    @Volatile var isAlive = true
        private set

    init {
        guarded(startTimeoutMs) { ShellLink.awaitGreeting(replies) }
    }

    override fun identify() = call(ShellOp.IDENTIFY, timeoutMs = 10_000).single()
    override fun trimCaches() = call(ShellOp.TRIM_CACHES, timeoutMs = 200_000).single()
    override fun listOrphans(knownPackages: List<String>) = call(ShellOp.LIST_ORPHANS, knownPackages)
    override fun deleteOrphan(path: String) = call(ShellOp.DELETE_ORPHAN, listOf(path)).single()
    override fun listCacheFolders(packages: List<String>) = call(ShellOp.LIST_CACHE_FOLDERS, packages)
    override fun allowAutoConnect() = call(ShellOp.ALLOW_AUTO_CONNECT, timeoutMs = 20_000).single()
    override fun removeApp(user: Int, packageName: String) =
        call(ShellOp.REMOVE_APP, listOf("$user", packageName), timeoutMs = 200_000).single()
    override fun restoreApp(user: Int, packageName: String) =
        call(ShellOp.RESTORE_APP, listOf("$user", packageName), timeoutMs = 200_000).single()
    override fun closeApps(user: Int, packages: List<String>) = call(ShellOp.CLOSE_APPS, listOf("$user") + packages)
    override fun setGameMode(user: Int, packageName: String, scale: Int) =
        call(ShellOp.SET_GAME_MODE, listOf("$user", packageName, "$scale"), timeoutMs = 30_000).single()
    override fun resetGameMode(user: Int, packageName: String, previousConfig: String?, previousMode: Int) = call(
        ShellOp.RESET_GAME_MODE, listOf("$user", packageName, previousConfig.orEmpty(), "$previousMode"), timeoutMs = 30_000,
    ).single()
    override fun gameModeState(user: Int, packageName: String) =
        call(ShellOp.GAME_MODE_STATE, listOf("$user", packageName), timeoutMs = 20_000).single()
    override fun setBatterySaver(on: Boolean) =
        call(ShellOp.SET_BATTERY_SAVER, listOf(if (on) "1" else "0"), timeoutMs = 20_000).single()
    override fun frameTimes(packageName: String) =
        call(ShellOp.FRAME_TIMES, listOf(packageName), timeoutMs = 20_000)
    override fun runningApps() = call(ShellOp.RUNNING_APPS, timeoutMs = 20_000)
    override fun learnedCapacity() = call(ShellOp.LEARNED_CAPACITY, timeoutMs = 60_000)
    override fun networkRules() = call(ShellOp.NETWORK_RULES, timeoutMs = 20_000)
    override fun setNetwork(user: Int, packageName: String, uid: Int, mode: Int) =
        call(ShellOp.SET_NETWORK, listOf("$user", packageName, "$uid", "$mode"), timeoutMs = 30_000).single()
    override fun startStates(user: Int, apps: List<String>) =
        call(ShellOp.START_STATES, listOf("$user") + apps, timeoutMs = 60_000)
    override fun setStart(user: Int, packageName: String, uid: Int, maker: Boolean, allowed: Boolean) =
        call(ShellOp.SET_START, listOf("$user", packageName, "$uid", flag(maker), flag(allowed)), timeoutMs = 30_000).single()
    override fun setAppEnabled(user: Int, packageName: String, uid: Int, enabled: Boolean) =
        call(ShellOp.SET_APP_ENABLED, listOf("$user", packageName, "$uid", flag(enabled)), timeoutMs = 60_000).single()
    override fun stopApp(user: Int, packageName: String, uid: Int) =
        call(ShellOp.STOP_APP, listOf("$user", packageName, "$uid"), timeoutMs = 30_000).single()
    override fun systemLoad() = call(ShellOp.SYSTEM_LOAD, timeoutMs = 20_000)

    override fun standby(user: Int, packageName: String) =
        call(ShellOp.STANDBY, listOf("$user", packageName), timeoutMs = 20_000).single().toInt()
    override fun setStandby(user: Int, packageName: String, uid: Int, bucket: Int) =
        call(ShellOp.SET_STANDBY, listOf("$user", packageName, "$uid", "$bucket"), timeoutMs = 20_000).single()

    private fun flag(on: Boolean) = if (on) "1" else "0"

    @Synchronized
    private fun call(op: ShellOp, arguments: List<String> = emptyList(), timeoutMs: Long = 120_000): List<String> {
        if (!isAlive) throw IOException("Sambungan $name sudah tertutup")
        val (status, texts) = guarded(timeoutMs) {
            with(ShellLink) {
                requests.writeByte(op.ordinal)
                requests.writeTexts(arguments)
                requests.flush()
                replies.readByte() to replies.readTexts()
            }
        }
        if (status.toInt() != 0) throw IOException(texts.firstOrNull() ?: "Gagal di proses pembersih")
        return texts
    }

    /** Pembacaan ADB tidak bisa disela, jadi batas waktu bekerja dengan menutup sambungan. */
    private fun <T> guarded(timeoutMs: Long, block: () -> T): T {
        var expired = false
        val timer = Timer(true)
        timer.schedule(timeoutMs) {
            expired = true
            close()
        }
        try {
            return block()
        } catch (e: Exception) {
            close()
            throw when {
                expired -> IOException("$name tidak merespons", e)
                e is EOFException || e is IOException -> IOException("Sambungan $name terputus", e)
                else -> e
            }
        } finally {
            timer.cancel()
        }
    }

    override fun close() {
        isAlive = false
        runCatching { closer.close() }
    }
}
