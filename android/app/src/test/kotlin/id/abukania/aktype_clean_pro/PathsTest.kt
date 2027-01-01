package id.abukania.aktype_clean_pro

import java.io.IOException
import java.io.PipedInputStream
import java.io.PipedOutputStream
import java.security.KeyPairGenerator
import kotlin.concurrent.thread
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

private open class FakeWork(private val user: String = "2000") : NoGames() {
    override fun identify() = user
    override fun trimCaches() = "Kode keluar 1\nFailure"
    override fun listOrphans(knownPackages: List<String>) = knownPackages.map { "é/$it" }
    override fun deleteOrphan(path: String) = "tolak $path"
    override fun listCacheFolders(packages: List<String>) = List(5_000) { "$packages\t$it" }
    override fun allowAutoConnect() = ""
    override fun removeApp(user: Int, packageName: String) = "$user hapus $packageName"
    override fun restoreApp(user: Int, packageName: String) = "$user pulihkan $packageName"
    override fun closeApps(user: Int, packages: List<String>) = packages.map { "$user:$it" }
    override fun setGameMode(user: Int, packageName: String, scale: Int) = "$user $packageName $scale"
    override fun resetGameMode(user: Int, packageName: String, previousConfig: String?, previousMode: Int) =
        "$user $packageName $previousConfig $previousMode"
    override fun setBatterySaver(on: Boolean) = "$on"
    override fun frameTimes(packageName: String) = listOf(packageName, "1\t2\t3")
}

/** Sambungan sungguhan lewat pipa, seperti yang diberikan ADB atau su. */
private fun remote(work: ShellOperations, timeoutMs: Long = 5_000, noise: String = ""): RemoteOperations {
    val toServer = PipedInputStream(1 shl 16)
    val toApp = PipedInputStream(1 shl 20)
    val fromApp = PipedOutputStream(toServer)
    val fromServer = PipedOutputStream(toApp)
    thread(isDaemon = true) {
        try {
            fromServer.write(noise.toByteArray())
            ShellLink.serve(toServer, fromServer, work)
        } catch (_: Throwable) {
        } finally {
            fromServer.close()
        }
    }
    return RemoteOperations(toApp, fromApp, "ADB", timeoutMs) {
        fromApp.close()
        toApp.close()
    }
}

private class FakeDoor : AdbDoor {
    override var wifiConnected = true
    var wireless = true
    override val wirelessDebugging get() = wireless
    override var canToggle = false
    var port: Int? = 40001
    val opened = mutableListOf<Int>()
    val toggles = mutableListOf<Boolean>()
    var failure: IOException? = null

    override fun setWirelessDebugging(on: Boolean) {
        toggles += on
        wireless = on
    }

    override suspend fun findPort(timeoutMs: Long) = port
    override suspend fun open(port: Int): RemoteOperations {
        opened += port
        failure?.let { throw it }
        if (port != this.port) throw IOException("tertutup")
        return remote(FakeWork())
    }
}

private class FakeMemory(
    override var paired: Boolean = true,
    override var autoConnect: Boolean = false,
    override var lastPort: Int = 0,
    override var turnedOn: Boolean = false,
) : AdbMemory

private class FakeExecutor(override val isConfigured: Boolean, val result: () -> ShellOperations) : ShellExecutor {
    var connects = 0
    override suspend fun connect(mayEnable: Boolean): ShellOperations {
        connects++
        return result()
    }
}

class PathsTest {
    private val scope = CoroutineScope(Dispatchers.Default)

    private fun message(block: suspend () -> Unit): String? = try {
        runBlocking { block() }
        null
    } catch (e: IOException) {
        e.message
    }

    // Pemilihan jalur

    @Test
    fun `otomatis mengikuti urutan dan pilihan manual tidak diganti`() {
        val all: (ShellPath) -> Boolean = { true }
        assertEquals(listOf(ShellPath.SHIZUKU, ShellPath.ADB, ShellPath.ROOT), ShellAccess.candidates(PathChoice.AUTO, all))
        assertEquals(listOf(ShellPath.ADB, ShellPath.ROOT), ShellAccess.candidates(PathChoice.AUTO) { it != ShellPath.SHIZUKU })
        assertEquals(listOf(ShellPath.ADB), ShellAccess.candidates(PathChoice.ADB, all))
        assertEquals(emptyList<ShellPath>(), ShellAccess.candidates(PathChoice.ROOT) { it != ShellPath.ROOT })
    }

    @Test
    fun `gagal tersambung pindah ke jalur berikutnya`() = runBlocking {
        val broken = FakeExecutor(true) { throw IOException("mati") }
        val access = ShellAccess(
            mapOf(ShellPath.SHIZUKU to broken, ShellPath.ADB to FakeExecutor(true) { FakeWork() }),
        ) { PathChoice.AUTO }
        assertEquals("2000", access.use { it.identify() })
        assertEquals(ShellPath.ADB, access.active)
    }

    @Test
    fun `putus di tengah pekerjaan tidak diulang lewat jalur lain`() {
        val second = FakeExecutor(true) { FakeWork() }
        val access = ShellAccess(
            mapOf(ShellPath.SHIZUKU to FakeExecutor(true) { FakeWork() }, ShellPath.ADB to second),
        ) { PathChoice.AUTO }
        assertEquals("putus", message { access.use { throw IOException("putus") } })
        assertEquals(0, second.connects)
    }

    @Test
    fun `Shizuku yang mati di tengah perintah menjadi sambungan putus`() {
        val second = FakeExecutor(true) { FakeWork() }
        val access = ShellAccess(
            mapOf(ShellPath.SHIZUKU to FakeExecutor(true) { FakeWork() }, ShellPath.ADB to second),
        ) { PathChoice.AUTO }
        assertEquals("Sambungan Shizuku terputus", message { access.use { throw android.os.DeadObjectException() } })
        assertEquals(0, second.connects)
    }

    @Test
    fun `operasi game sampai utuh lewat sambungan`() {
        val shell = remote(FakeWork())
        assertEquals(listOf("0:a.b", "0:c.d"), shell.closeApps(0, listOf("a.b", "c.d")))
        assertEquals(emptyList<String>(), shell.closeApps(0, emptyList()))
        assertEquals("0 a.b 80", shell.setGameMode(0, "a.b", 80))
        assertEquals("0 a.b null 1", shell.resetGameMode(0, "a.b", null, 1))
        assertEquals("0 a.b mode=2 3", shell.resetGameMode(0, "a.b", "mode=2", 3))
        assertEquals("true", shell.setBatterySaver(true))
        assertEquals("false", shell.setBatterySaver(false))
        assertEquals(listOf("a.b", "1\t2\t3"), shell.frameTimes("a.b"))
        shell.close()
    }

    // Batas alamat

    @Test
    fun `hanya 127_0_0_1 yang boleh disambung`() {
        val pair = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
        val manager = LoopbackManager(pair.private, SelfSigned.parse(SelfSigned.certificate(pair, "Uji")))
        for (host in listOf("192.168.1.8", "10.0.2.2", "localhost", "0.0.0.0", "127.0.0.2", "::1", "example.com", "")) {
            assertThrows(IllegalArgumentException::class.java) { manager.connect(host, 5555) }
            assertThrows(IllegalArgumentException::class.java) { manager.pair(host, 5555, "123456") }
            assertThrows(IllegalArgumentException::class.java) { manager.setHostAddress(host) }
        }
        assertEquals("127.0.0.1", manager.hostAddress)
        assertThrows(IllegalArgumentException::class.java) { manager.connect("127.0.0.1", 0) }
    }

    @Test
    fun `sertifikat kunci ADB sah dan memuat kunci yang sama`() {
        val pair = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
        val certificate = SelfSigned.parse(SelfSigned.certificate(pair, "Aktype Clean Pro"))
        certificate.verify(pair.public)
        certificate.checkValidity()
        assertArrayEquals(pair.public.encoded, certificate.publicKey.encoded)
    }

    // Daftar perintah

    @Test
    fun `perintah ADB dan root tetap, lokasi aneh ditolak`() {
        val path = "/data/app/~~Ab-1_x==/id.abukania.aktype_clean_pro-Zz==/base.apk"
        assertEquals(
            "CLASSPATH='$path' exec app_process /system/bin --nice-name=aktype_cleaner " +
                "id.abukania.aktype_clean_pro.ShellMain 2>/dev/null",
            ShellMain.command(path),
        )
        for (bad in listOf("/a'; rm -rf /;'.apk", "/a b.apk", "base.apk", "/a\$(id).apk", "/a.apk\nid")) {
            assertThrows(IllegalArgumentException::class.java) { ShellMain.command(bad) }
        }
    }

    @Test
    fun `daftar operasi tetap`() {
        assertEquals(
            listOf("IDENTIFY", "TRIM_CACHES", "LIST_ORPHANS", "DELETE_ORPHAN", "LIST_CACHE_FOLDERS", "ALLOW_AUTO_CONNECT", "REMOVE_APP", "RESTORE_APP",
                "CLOSE_APPS", "SET_GAME_MODE", "RESET_GAME_MODE", "GAME_MODE_STATE", "SET_BATTERY_SAVER", "FRAME_TIMES", "RUNNING_APPS", "LEARNED_CAPACITY",
                "NETWORK_RULES", "SET_NETWORK", "START_STATES", "SET_START", "SET_APP_ENABLED", "STOP_APP", "SYSTEM_LOAD",
                "STANDBY", "SET_STANDBY"),
            ShellOp.entries.map { it.name },
        )
        val output = java.io.ByteArrayOutputStream()
        val unknown = byteArrayOf(99, 0, 0, 0, 0)
        assertThrows(IOException::class.java) { ShellLink.serve(unknown.inputStream(), output, FakeWork()) }
    }

    // Kode penyandingan

    @Test
    fun `kode dan port diperiksa sebelum menyambung`() {
        assertNull(PairingInput.problem(37000, "012345"))
        for (code in listOf("", "12345", "1234567", "12345a", "１２３４５６")) {
            assertEquals("Kode harus 6 angka", PairingInput.problem(37000, code))
        }
        assertTrue(PairingInput.problem(0, "123456")!!.startsWith("Port"))
        assertTrue(PairingInput.problem(70000, "123456")!!.startsWith("Port"))
    }

    // Bahasa sambungan

    @Test
    fun `semua operasi sampai utuh lewat sambungan`() {
        val link = remote(FakeWork(), noise = "WARNING: linker\nAKTYPE")
        assertEquals("2000", link.identify())
        assertEquals("Kode keluar 1\nFailure", link.trimCaches())
        assertEquals(listOf("é/a", "é/b"), link.listOrphans(listOf("a", "b")))
        assertEquals("tolak /x", link.deleteOrphan("/x"))
        assertEquals("10 hapus a.b", link.removeApp(10, "a.b"))
        assertEquals("0 pulihkan a.b", link.restoreApp(0, "a.b"))
        assertEquals(5_000, link.listCacheFolders(listOf("p")).size)
        assertEquals("", link.allowAutoConnect())
        link.close()
    }

    @Test
    fun `sambungan putus di tengah jalan menjadi kesalahan, bukan hasil kosong`() {
        val link = remote(object : FakeWork() {
            override fun trimCaches(): String = throw OutOfMemoryError()
        })
        assertEquals("Sambungan ADB terputus", message { link.trimCaches() })
        assertFalse(link.isAlive)
        assertEquals("Sambungan ADB sudah tertutup", message { link.identify() })
    }

    @Test
    fun `proses yang tidak menjawab dihentikan batas waktu`() {
        val silent = PipedInputStream()
        val writer = PipedOutputStream(silent)
        val problem = message {
            RemoteOperations(silent, PipedOutputStream(PipedInputStream()), "ADB", 200) { writer.close() }
        }
        assertEquals("ADB tidak merespons", problem)
    }

    // ADB bawaan

    @Test
    fun `Wi-Fi mati ditolak sebelum mencoba apa pun`() {
        val door = FakeDoor().apply { wifiConnected = false; wireless = false; canToggle = true }
        val adb = AdbExecutor(door, FakeMemory(autoConnect = true), scope)
        assertTrue(message { adb.connect(true) }!!.startsWith("Wi-Fi mati"))
        assertTrue(door.toggles.isEmpty() && door.opened.isEmpty())
    }

    @Test
    fun `tanpa Sambung otomatis pengaturan tidak pernah diubah`() {
        val door = FakeDoor().apply { wireless = false; canToggle = true }
        val adb = AdbExecutor(door, FakeMemory(autoConnect = false), scope)
        val problem = message { adb.connect(true) }!!
        assertTrue(problem.startsWith("Debugging nirkabel mati") && "Sambung otomatis" in problem)
        assertTrue(door.toggles.isEmpty())
    }

    @Test
    fun `Sambung otomatis menyalakan hanya bila diminta lalu mematikan lagi`() = runBlocking {
        val door = FakeDoor().apply { wireless = false; canToggle = true }
        val memory = FakeMemory(autoConnect = true)
        val adb = AdbExecutor(door, memory, scope, idleMs = 50)
        assertEquals("Debugging nirkabel sedang mati", message { adb.connect(false) })
        assertTrue(door.toggles.isEmpty())
        assertEquals("2000", adb.connect(true).identify())
        assertTrue(memory.turnedOn)
        adb.afterUse()
        delay(400)
        assertEquals(listOf(true, false), door.toggles)
        assertFalse(memory.turnedOn)
    }

    @Test
    fun `gagal tersambung juga mengembalikan pengaturan`() {
        val door = FakeDoor().apply { wireless = false; canToggle = true; port = null }
        val adb = AdbExecutor(door, FakeMemory(autoConnect = true), scope)
        assertTrue(message { adb.connect(true) }!!.startsWith("Debugging nirkabel belum diizinkan"))
        assertEquals(listOf(true, false), door.toggles)
    }

    @Test
    fun `yang sudah menyala tidak dimatikan`() = runBlocking {
        val door = FakeDoor().apply { canToggle = true }
        val adb = AdbExecutor(door, FakeMemory(autoConnect = true), scope, idleMs = 10)
        adb.connect(true)
        adb.afterUse()
        adb.release()
        assertTrue(door.toggles.isEmpty())
    }

    @Test
    fun `port lama dicoba dulu, lalu dicari lagi`() = runBlocking {
        val door = FakeDoor()
        val memory = FakeMemory(lastPort = 39000)
        AdbExecutor(door, memory, scope).connect(false)
        assertEquals(listOf(39000, 40001), door.opened)
        assertEquals(40001, memory.lastPort)
    }

    @Test
    fun `izin yang dicabut dilaporkan apa adanya`() {
        val door = FakeDoor().apply { failure = AdbNotPairedException() }
        val adb = AdbExecutor(door, FakeMemory(lastPort = 40001), scope)
        assertTrue(message { adb.connect(false) }!!.contains("Sandingkan lagi"))
        assertEquals(1, door.opened.size)
    }

    @Test
    fun `debugging nirkabel tidak dimatikan selama terminal terbuka`() = runBlocking {
        val door = FakeDoor().apply {
            wireless = false
            canToggle = true
        }
        val memory = FakeMemory(autoConnect = true)
        val executor = AdbExecutor(door, memory, scope, idleMs = 20)
        executor.hold()
        assertEquals(40001, executor.port())
        executor.connect(true)
        executor.afterUse()
        delay(100)
        executor.release()
        assertEquals(listOf(true), door.toggles)
        executor.unhold()
        delay(200)
        assertEquals("kembali seperti semula", listOf(true, false), door.toggles)
        assertFalse(memory.turnedOn)
    }
}
