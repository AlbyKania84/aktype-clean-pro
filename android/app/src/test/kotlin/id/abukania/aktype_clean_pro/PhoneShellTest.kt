package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Meniru Android: aturan jaringan di peta BPF, app-op, dan proses. */
private class Phone(override val sdk: Int = 33) : PhoneSystem {
    val commands = mutableListOf<List<String>>()
    var chain = false
    val blocked = mutableSetOf<Int>()
    val metered = mutableSetOf<Int>()
    var deaf = false
    var binderWorks = true
    var meterWorks = true
    var bucket = 20
    var dumpWorks = true
    var hasCommand = false
    val ops = HashMap<Pair<Int, String>, Int>()
    var opsWork = true
    val alive = mutableListOf<RunningProcess>()
    var restarts = false
    var stops = true

    override fun run(vararg command: String): Pair<Int?, String> {
        val c = command.toList()
        commands += c
        return when {
            c.take(3) == listOf("dumpsys", "connectivity", "trafficcontroller") -> 0 to if (dumpWorks) dump() else "Permission Denial"
            c.take(3) == listOf("cmd", "connectivity", "set-package-networking-enabled") -> if (!hasCommand) 255 to "Unknown command" else {
                if (c[3] == "false") blocked += 10101 else blocked -= 10101
                0 to "ok"
            }
            c.take(3) == listOf("cmd", "connectivity", "set-chain3-enabled") -> { if (hasCommand) chain = c[3] == "true"; 0 to "" }
            c.take(3) == listOf("cmd", "appops", "set") -> {
                val code = c[6].toIntOrNull() ?: 70
                if (!deaf) ops[code to c[5]] = if (c[7] == "allow") 0 else 1
                0 to ""
            }
            c.take(2) == listOf("am", "get-standby-bucket") -> 0 to "$bucket\n"
            c.take(2) == listOf("am", "set-standby-bucket") -> { if (!deaf) bucket = c[5].toInt(); 0 to "" }
            c.take(2) == listOf("am", "force-stop") -> {
                if (stops) alive.removeAll { p -> c[4] in p.packages }
                if (restarts) alive += RunningProcess(10101, 999, 300, listOf(c[4]))
                0 to ""
            }
            else -> 0 to ""
        }
    }

    private fun dump() = buildString {
        appendLine("mUidOwnerMap status: OK")
        appendLine("current ownerMatch configuration: 2048${if (chain) " OEM_DENY_3_MATCH" else ""}")
        appendLine("mUidOwnerMap:")
        (blocked + metered).forEach {
            append("$it")
            if (it in metered) append(" PENALTY_BOX_MATCH")
            if (it in blocked) append(" OEM_DENY_3_MATCH")
            appendLine()
        }
        appendLine("mUidPermissionMap:")
        appendLine("10101 BPF_PERMISSION_INTERNET")
    }

    private fun binder(block: () -> Unit) {
        if (!binderWorks) throw NoSuchMethodException("setUidFirewallRule")
        if (!deaf) block()
    }

    override fun setBlockChain(on: Boolean) = binder { chain = on }
    override fun setBlocked(uid: Int, on: Boolean) = binder { if (on) blocked += uid else blocked -= uid }
    override fun setMeteredBlocked(uid: Int, on: Boolean) = binder {
        if (!meterWorks) throw NoSuchMethodException("updateMeteredNetworkDenyList")
        if (on) metered += uid else metered -= uid
    }
    override fun opMode(code: Int, uid: Int, packageName: String) = if (opsWork) ops[code to packageName] else null
    override fun processes() = alive.toList()
    override fun services(): List<String>? = null
    override fun loads() = emptyList<String>()
    override fun pause(ms: Long) = Unit
}

class PhoneShellTest {
    private val phone = Phone()
    private val shell = PhoneShell(phone)
    private val pkg = "com.contoh.game"

    @Test
    fun `diblokir, Wi-Fi saja, lalu bebas dibaca ulang dari Android`() {
        assertEquals("", shell.setNetwork(0, pkg, 10101, 2))
        assertTrue(phone.chain && 10101 in phone.blocked)
        assertEquals("", shell.setNetwork(0, pkg, 10101, 1))
        assertEquals(setOf(10101), phone.metered)
        assertTrue(phone.blocked.isEmpty())
        assertEquals(NetRules(true, emptySet(), setOf(10101)), NetRules.parse(shell.networkRules()))
        assertEquals("", shell.setNetwork(0, pkg, 10101, 0))
        assertTrue(phone.metered.isEmpty())
    }

    @Test
    fun `perintah yang tidak berpengaruh tidak dianggap berhasil`() {
        phone.deaf = true
        assertTrue(shell.setNetwork(0, pkg, 10101, 2).contains("tidak menerapkan"))
        assertNotEquals("", shell.setStart(0, pkg, 10101, maker = false, allowed = false))
    }

    @Test
    fun `cadangan lewat perintah bila fungsinya tidak ada`() {
        phone.binderWorks = false
        assertTrue(shell.setNetwork(0, pkg, 10101, 2).contains("setUidFirewallRule"))
        phone.hasCommand = true
        assertEquals("", shell.setNetwork(0, pkg, 10101, 2))
        assertTrue("Wi-Fi saja tidak punya cadangan", shell.setNetwork(0, pkg, 10101, 1).isNotEmpty())
    }

    @Test
    fun `Wi-Fi saja yang gagal tidak melepas blokir yang sudah ada`() {
        assertEquals("", shell.setNetwork(0, pkg, 10101, 2))
        phone.meterWorks = false
        val reply = shell.setNetwork(0, pkg, 10101, 1)
        assertEquals("HP ini tidak menyediakan pembatasan Wi-Fi saja yang bisa dipakai", reply.substringBefore('\t'))
        assertTrue("NoSuchMethodException" in reply.substringAfter('\t'))
        assertEquals(NetworkMode.BLOCKED, NetRules.parse(shell.networkRules())!!.mode(10101))
    }

    interface OldModule { fun updateMeteredNetworkDenyList(uid: Int, add: Boolean) }
    interface NewModule { fun setUidFirewallRule(chain: Int, uid: Int, rule: Int) }

    @Test
    fun `fungsi Wi-Fi saja dipilih dari yang ada di HP`() {
        val calls = mutableListOf<List<Any>>()
        val old = object : OldModule { override fun updateMeteredNetworkDenyList(uid: Int, add: Boolean) { calls += listOf(uid, add) } }
        val new = object : NewModule { override fun setUidFirewallRule(chain: Int, uid: Int, rule: Int) { calls += listOf(chain, uid, rule) } }
        MeteredRoute.set(OldModule::class.java, old, 7, true)
        MeteredRoute.set(NewModule::class.java, new, 7, true)
        MeteredRoute.set(NewModule::class.java, new, 7, false)
        assertEquals(listOf(listOf(7, true), listOf(11, 7, 2), listOf(11, 7, 1)), calls)
        assertTrue(runCatching { MeteredRoute.set(Runnable::class.java, Runnable {}, 7, true) }.isFailure)
    }

    @Test
    fun `prioritas dibaca ulang`() {
        assertEquals(20, shell.standby(0, pkg))
        assertEquals("", shell.setStandby(0, pkg, 10101, 45))
        assertEquals(45, phone.bucket)
        assertEquals("", shell.setStandby(0, pkg, 10101, 20))
        phone.deaf = true
        assertTrue(shell.setStandby(0, pkg, 10101, 45).isNotEmpty())
        assertTrue(shell.setStandby(0, "com.android.systemui", 10101, 45).isNotEmpty())
    }

    @Test
    fun `yang dilindungi dan masukan aneh ditolak tanpa satu perintah pun`() {
        val bad = listOf(
            Triple(0, "com.android.systemui", 10101), Triple(0, BuildConfig.APPLICATION_ID, 10101),
            Triple(0, ShizukuGateway.MANAGER_PACKAGE, 10101), Triple(0, "$pkg; reboot", 10101),
            Triple(-1, pkg, 10101), Triple(0, pkg, 1000), Triple(10, pkg, 10101),
            Triple(0, "com.google.android.networkstack.tethering", 10101),
        )
        for ((user, name, uid) in bad) {
            assertNotEquals(name, "", shell.setNetwork(user, name, uid, 2))
            assertNotEquals(name, "", shell.setStart(user, name, uid, maker = true, allowed = false))
            assertNotEquals(name, "", shell.stopApp(user, name, uid))
            assertNotEquals(name, "", shell.setAppEnabled(user, name, uid, enabled = false))
        }
        assertNotEquals("", shell.setNetwork(0, pkg, 10101, 7))
        assertEquals(emptyList<List<String>>(), phone.commands)
        assertFalse(phone.chain)
    }

    @Test
    fun `Android lama dan daftar yang tertutup tidak diubah`() {
        assertTrue(PhoneShell(Phone(sdk = 32)).setNetwork(0, pkg, 10101, 2).contains("Android 13"))
        phone.dumpWorks = false
        assertTrue(shell.setNetwork(0, pkg, 10101, 2).contains("tidak membuka"))
        assertFalse(phone.chain)
        assertNull(NetRules.parse(shell.networkRules()))
    }

    @Test
    fun `nama aturan Android 15 juga dikenal`() {
        val text = "sUidOwnerMap:\n  10150 PENALTY_BOX_USER_MATCH OEM_DENY_3_MATCH\n  10160 HAPPY_BOX_MATCH\n  current ownerMatch configuration: 2048 OEM_DENY_3_MATCH"
        assertEquals(NetRules(true, setOf(10150), setOf(10150)), NetRules.read(text))
        assertNull(NetRules.read("Permission Denial"))
        assertNull(NetRules.read("Failed to read ownerMatch configuration: EPERM\nsUidOwnerMap:"))
    }

    @Test
    fun `autostart dibaca, diubah, dan yang tidak ada tetap kosong`() {
        phone.ops[70 to pkg] = 0
        assertEquals(listOf("$pkg\t\t0"), shell.startStates(0, listOf("$pkg\t10101")))
        phone.ops[10008 to pkg] = 1
        assertEquals(listOf("$pkg\t1\t0"), shell.startStates(0, listOf("$pkg\t10101")))
        assertEquals("", shell.setStart(0, pkg, 10101, maker = true, allowed = true))
        assertEquals(listOf("cmd", "appops", "set", "--user", "0", pkg, "10008", "allow"), phone.commands.last())
        assertEquals("", shell.setStart(0, pkg, 10101, maker = false, allowed = false))
        assertEquals("RUN_ANY_IN_BACKGROUND", phone.commands.last()[6])
    }

    @Test
    fun `aplikasi yang menyala lagi dilaporkan, bukan disebut berhenti`() {
        phone.alive += RunningProcess(10101, 5, 300, listOf(pkg))
        assertEquals("", shell.stopApp(0, pkg, 10101))
        phone.alive += RunningProcess(10101, 6, 300, listOf(pkg))
        phone.restarts = true
        assertEquals(PhoneShell.RESTARTED, shell.stopApp(0, pkg, 10101))
        phone.restarts = false
        phone.stops = false
        assertTrue(shell.stopApp(0, pkg, 10101).contains("tidak menghentikannya"))
        phone.alive.clear()
        phone.alive += RunningProcess(10500, 7, 300, listOf("lain", pkg))
        assertEquals("proses aplikasi lain", "", shell.stopApp(0, pkg, 10101))
    }

    // Beban

    @Test
    fun `berkas proc dibaca walau namanya berisi kurung dan spasi`() {
        val stat = "77 (nama ) aneh) S 1 77 0 0 -1 4194560 1 0 0 0 250 50 0 0 20 0 9 0 100 1 1"
        assertEquals(300L, ProcReading.ticks(stat))
        assertEquals(4 * (900L - 400), ProcReading.ownKb("5000 900 400 1 0 1 0", 4096))
        assertEquals(36L, ProcReading.total("cpu  1 2 3 4 5 6 7 8 9 10\ncpu0 1"))
        assertNull(ProcReading.ticks("rusak"))
        assertNull(ProcReading.ownKb("", 4096))
    }

    private fun load(total: Long, vararg rows: String) = LoadSample.parse(listOf("C\t$total") + rows)
    private val apps = LoadRules { uid -> if (uid == 10101) listOf(pkg) else emptyList() }

    @Test
    fun `beban dikelompokkan per aplikasi dan CPU dihitung dari selisih`() {
        val rows = arrayOf(
            "M\t5\t$pkg", "M\t8\t$pkg", "S\t$pkg\t$pkg.Musik\t5\t1\t4000",
            "P\t1\t0\t10\t100\tinit", "P\t9\t1000\t10\t300\tsystem_server",
        )
        val first = load(1000, "P\t5\t10101\t100\t2000\t$pkg", "P\t8\t99001\t0\t500\t$pkg:kotak", *rows)
        val before = apps.group(first, null).associateBy { it.packageName }
        assertNull(before.getValue(pkg).cpu)
        assertEquals(2500L, before.getValue(pkg).ownKb)
        assertEquals(1, before.getValue(pkg).services!!.size)
        assertNull("sistem tidak dihitung", before.getValue(LoadRules.SYSTEM).services)
        assertNull("tidak terbaca bukan berarti nol", apps.group(load(1, "N", *rows), null).first().services)
        assertEquals(400L, before.getValue(LoadRules.SYSTEM).ownKb)
        val next = load(1200, "P\t5\t10101\t120\t2000\t$pkg", "P\t8\t99001\t10\t500\t$pkg:kotak", *rows)
        assertEquals(15.0, apps.group(next, first).first { it.packageName == pkg }.cpu!!, 0.001)
        // Nomor proses yang dipakai ulang oleh aplikasi lain tidak dihitung sebagai lonjakan.
        val reused = load(1400, "P\t5\t10101\t900\t2000\tlain", *rows)
        assertEquals(0.0, apps.group(reused, next).first { it.packageName == pkg }.cpu!!, 0.001)
    }

    // Aturan di sisi aplikasi

    @Test
    fun `aturan jaringan yang hilang setelah HP menyala ulang ketahuan`() {
        val wanted = mapOf("a" to NetworkMode.BLOCKED, "b" to NetworkMode.WIFI_ONLY, "c" to NetworkMode.BLOCKED)
        val uids = mapOf("a" to 10001, "b" to 10002)
        assertEquals(setOf("a", "b"), AccessRules.lost(wanted, uids, NetRules(true, emptySet(), emptySet())))
        assertEquals(emptySet<String>(), AccessRules.lost(wanted, uids, NetRules(true, setOf(10001), setOf(10002))))
        assertEquals("rantainya mati", setOf("a"), AccessRules.lost(wanted, uids, NetRules(false, setOf(10001), setOf(10002))))
    }

    @Test
    fun `identitas bersama tidak dibatasi diam-diam`() {
        assertNull(AccessRules.networkProblem(pkg, 10101, listOf(pkg)))
        assertTrue(AccessRules.networkProblem(pkg, 10101, listOf(pkg, "com.contoh.lain"))!!.contains("com.contoh.lain"))
        assertTrue(AccessRules.networkProblem(pkg, 1000, listOf(pkg)) != null)
    }
}
