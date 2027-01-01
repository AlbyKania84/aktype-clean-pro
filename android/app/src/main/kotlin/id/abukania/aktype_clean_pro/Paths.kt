package id.abukania.aktype_clean_pro

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.provider.Settings
import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/** Semua jalur pembersih, dipakai bersama oleh layar aplikasi dan layanan penyandingan. */
class Paths private constructor(context: Context) {
    private val store = context.getSharedPreferences("jalur", Context.MODE_PRIVATE)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val client = AdbClient(context)
    private val door = AndroidAdbDoor(context, client)

    val memory = object : AdbMemory {
        override var paired by BooleanSetting("adb_tersanding")
        override var autoConnect by BooleanSetting("adb_otomatis")
        override var turnedOn by BooleanSetting("adb_dinyalakan")
        override var lastPort: Int
            get() = store.getInt("adb_port", 0)
            set(value) = store.edit().putInt("adb_port", value).apply()
    }
    var choice: PathChoice
        get() = PathChoice.entries.firstOrNull { it.name == store.getString("pilihan", null) } ?: PathChoice.AUTO
        set(value) = store.edit().putString("pilihan", value.name).apply()

    val shizuku = ShizukuGateway(context)
    val adb = AdbExecutor(door, memory, scope)
    val root = RootExecutor(context, store)
    val access = ShellAccess(
        mapOf(ShellPath.SHIZUKU to shizuku, ShellPath.ADB to adb, ShellPath.ROOT to root),
    ) { choice }
    val adbDoor: AdbDoor get() = door

    /** Membuka proses terminal lewat jalur pertama yang berhasil, dengan aturan pilihan yang sama. */
    val terminalRoute = TerminalRoute(
        { ShellAccess.candidates(choice) { path ->
            when (path) {
                ShellPath.SHIZUKU -> shizuku.isConfigured
                ShellPath.ADB -> adb.isConfigured
                ShellPath.ROOT -> root.isConfigured
            }
        } },
        hold = { on -> if (on) adb.hold() else adb.unhold() },
    ) { path ->
        when (path) {
            ShellPath.SHIZUKU -> shizuku.openTerminal()
            ShellPath.ADB -> adb.port().let { port -> withContext(Dispatchers.IO) { client.openTerminal(port) } }
            ShellPath.ROOT -> withContext(Dispatchers.IO) { root.openTerminal() }
        }
    }

    init {
        // Aplikasi sempat dihentikan sebelum mengembalikan pengaturan.
        if (memory.turnedOn) release()
    }

    fun release() {
        scope.launch { adb.release() }
    }

    /** Null bila berhasil, selain itu alasan yang bisa ditampilkan. */
    suspend fun pair(port: Int, code: String, connectPort: Int = 0): String? {
        // Pustakanya tidak punya batas waktu sendiri.
        val attempt = scope.async(Dispatchers.IO) { runCatching { client.pair(port, code) } }
        val result = withTimeoutOrNull(PAIR_TIMEOUT_MS) { attempt.await() }
            ?: return "Penyandingan tidak merespons. Coba lagi."
        result.exceptionOrNull()?.let { return it.message ?: "Penyandingan gagal" }
        adb.release()
        memory.lastPort = connectPort
        memory.paired = true
        return null
    }

    suspend fun enableAutoConnect(): String? {
        if (!door.canToggle) {
            val problem = try {
                val operations = adb.connect(mayEnable = false)
                withContext(Dispatchers.IO) { operations.allowAutoConnect() }
            } catch (e: IOException) {
                return e.message
            }
            if (!door.canToggle) return "Android menolak: ${problem.ifEmpty { "izin tidak diberikan" }}"
        }
        memory.autoConnect = true
        return null
    }

    private inner class BooleanSetting(private val key: String) {
        operator fun getValue(owner: Any?, property: Any?) = store.getBoolean(key, false)
        operator fun setValue(owner: Any?, property: Any?, value: Boolean) =
            store.edit().putBoolean(key, value).apply()
    }

    companion object {
        private const val PAIR_TIMEOUT_MS = 20_000L

        @SuppressLint("StaticFieldLeak") // Hanya menyimpan konteks aplikasi.
        @Volatile private var shared: Paths? = null

        fun of(context: Context): Paths = shared ?: synchronized(this) {
            shared ?: Paths(context.applicationContext).also { shared = it }
        }
    }
}

private class AndroidAdbDoor(private val context: Context, private val client: AdbClient) : AdbDoor {
    private val network = context.getSystemService(ConnectivityManager::class.java)
    private val finder = AdbFinder(context)

    @Suppress("DEPRECATION") // Wi-Fi tetap berlaku walau internetnya lewat VPN atau data seluler.
    override val wifiConnected: Boolean
        get() = network.allNetworks.any {
            network.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        }

    override val wirelessDebugging: Boolean
        get() = try {
            Settings.Global.getInt(context.contentResolver, SETTING, 0) == 1
        } catch (_: SecurityException) {
            true // Tidak terbaca di HP ini; pencarian port yang menentukan.
        }

    override val canToggle: Boolean
        get() = context.checkSelfPermission(Manifest.permission.WRITE_SECURE_SETTINGS) ==
            PackageManager.PERMISSION_GRANTED

    override fun setWirelessDebugging(on: Boolean) {
        Settings.Global.putInt(context.contentResolver, SETTING, if (on) 1 else 0)
    }

    override suspend fun findPort(timeoutMs: Long): Int? = coroutineScope {
        val answer = CompletableDeferred<Int?>()
        val search = launch { answer.complete(finder.first(AdbFinder.CONNECT, timeoutMs)) }
        val refusal = launch {
            delay(1_000)
            while (wirelessDebugging) delay(500)
            answer.complete(null) // Pengguna menolak dialog jaringan.
        }
        answer.await().also {
            search.cancel()
            refusal.cancel()
        }
    }

    override suspend fun open(port: Int) = withContext(Dispatchers.IO) { client.open(port) }

    private companion object {
        const val SETTING = "adb_wifi_enabled"
    }
}

/** Root lewat su. Hanya dipakai setelah pengguna memilihnya dan menyetujui dialog root. */
class RootExecutor(
    private val context: Context,
    private val store: android.content.SharedPreferences,
) : ShellExecutor {
    private var session: RemoteOperations? = null

    val isDetected: Boolean
        get() = places.any { File(it, "su").exists() }

    override val isConfigured: Boolean
        get() = isDetected && store.getBoolean(KEY, false)

    suspend fun approve(): String? {
        if (!isDetected) return "Root tidak ditemukan di HP ini"
        return try {
            val operations = connect(true)
            val user = withContext(Dispatchers.IO) { operations.identify() }
            if (user != "0") return "su tidak memberi hak root"
            store.edit().putBoolean(KEY, true).apply()
            null
        } catch (e: IOException) {
            "Izin root ditolak atau tidak dijawab"
        }
    }

    fun forget() {
        store.edit().putBoolean(KEY, false).apply()
        session?.close()
        session = null
    }

    override suspend fun connect(mayEnable: Boolean): ShellOperations = withContext(Dispatchers.IO) {
        session?.takeIf { it.isAlive } ?: start().also { session = it }
    }

    /** Perintahnya diberi waktu berhenti sendiri setelah masukannya ditutup. */
    fun openTerminal(): TerminalSession {
        val process = ProcessBuilder("su", "-c", TerminalMain.command(context.applicationInfo.sourceDir)).start()
        return TerminalSession(process.inputStream, process.outputStream, "root", startTimeoutMs = 40_000) {
            if (!process.waitFor(6, TimeUnit.SECONDS)) process.destroyForcibly()
        }
    }

    private fun start(): RemoteOperations {
        val process = ProcessBuilder("su", "-c", ShellMain.command(context.applicationInfo.sourceDir)).start()
        // Pengguna perlu waktu untuk menjawab dialog root.
        return RemoteOperations(process.inputStream, process.outputStream, "root", startTimeoutMs = 40_000) {
            process.destroy()
            if (!process.waitFor(500, TimeUnit.MILLISECONDS)) process.destroyForcibly()
        }
    }

    private companion object {
        const val KEY = "root_disetujui"
        val places = listOf("/system/bin", "/system/xbin", "/sbin", "/su/bin", "/product/bin", "/vendor/bin", "/debug_ramdisk")
    }
}
