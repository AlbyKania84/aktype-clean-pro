package id.abukania.aktype_clean_pro

import java.io.File
import java.io.IOException
import java.security.MessageDigest
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.sync.Mutex
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class AppsTest {
    @Test
    fun `bagian inti Samsung dikunci walau daftar menyebutnya aman`() {
        val list = SafetyList.parse("""{"com.samsung.knox.securefolder":{"removal":"Recommended","description":""}}""")
        fun locked(name: String) = AppRules.locked(AppFacts(name, installed = true, system = true, uid = 10_200), list) { false }
        for (name in listOf(
            "com.samsung.knox.securefolder", "com.samsung.android.knox.containercore", "com.sec.enterprise.knox.attestation",
            "com.sec.android.app.launcher", "com.samsung.android.providers.contacts", "com.samsung.android.app.telephonyui",
        )) {
            org.junit.Assert.assertNotNull(name, locked(name))
            org.junit.Assert.assertNotNull(name, AppRules.always(name))
        }
        org.junit.Assert.assertNull(locked("com.samsung.android.calendar"))
        org.junit.Assert.assertNull(AppRules.always("com.knoxville.news"))
    }

    @get:Rule val temp = TemporaryFolder()

    private val source = File("src/main/res/raw/uad_lists.json")
    private val real by lazy { SafetyList.parse(source.readText()) }
    private val small = SafetyList.parse(
        """{
          "a.aman": {"removal": "Recommended", "description": "ok", "neededBy": []},
          "a.hati": {"removal": "Advanced", "description": "", "neededBy": ["a.risiko", "a.aman"]},
          "a.risiko": {"removal": "Expert", "description": "", "neededBy": []},
          "a.bahaya": {"removal": "Unsafe", "description": "", "neededBy": []},
          "a.aneh": {"removal": "Entah"}
        }""",
    )

    private inner class Device : AppDevice {
        override val user = 0
        val apps = LinkedHashMap<String, AppFacts>()
        var unreadable: String? = null
        override fun facts(packageName: String) =
            if (packageName == unreadable) throw SecurityException() else apps[packageName]
        override fun label(packageName: String) = "Nama $packageName"
        fun add(name: String, installed: Boolean = true, system: Boolean = true, uid: Int = 10_100, role: String? = null) {
            apps[name] = AppFacts(name, installed, system, uid, role)
        }
    }

    private inner class Shell(val honest: Boolean = true, val failAt: String? = null, val late: Boolean = false) : NoGames() {
        val calls = mutableListOf<String>()
        override fun identify() = "2000"
        override fun trimCaches() = ""
        override fun listOrphans(knownPackages: List<String>) = emptyList<String>()
        override fun deleteOrphan(path: String) = ""
        override fun listCacheFolders(packages: List<String>) = emptyList<String>()
        override fun allowAutoConnect() = ""
        override fun removeApp(user: Int, packageName: String) = set("-", packageName, false)
        override fun restoreApp(user: Int, packageName: String) = set("+", packageName, true)
        private fun set(sign: String, name: String, installed: Boolean): String {
            calls += sign + name
            if (name == failAt) {
                if (late) device.apps.computeIfPresent(name) { _, app -> app.copy(installed = installed) }
                throw IOException("putus")
            }
            if (honest) device.apps.computeIfPresent(name) { _, app -> app.copy(installed = installed) }
            return ""
        }
    }

    private val device = Device()
    private var stored: String? = "lengkap"
    private val gate = DeletionGate({ stored }, { stored = it; true })
    private val history by lazy { HistoryStore(File(temp.root, "riwayat")) }

    private fun changer(shell: ShellOperations, list: SafetyList = small): AppChanger {
        val executor = object : ShellExecutor {
            override val isConfigured = true
            override suspend fun connect(mayEnable: Boolean) = shell
        }
        return AppChanger(
            device, { list }, ShellAccess(mapOf(ShellPath.ADB to executor)) { PathChoice.AUTO },
            gate, FileRemover(gate), history, Mutex(),
        )
    }

    private fun reasonFor(name: String, list: SafetyList = small) =
        AppRules.locked(device.apps.getValue(name), list) { device.apps[it]?.installed == true }

    // Daftar

    @Test
    fun `daftar yang dibundel utuh sesuai commit yang dicatat`() {
        val hash = MessageDigest.getInstance("SHA-256").digest(source.readBytes()).joinToString("") { "%02x".format(it) }
        assertEquals(SafetyList.SHA256, hash)
        assertEquals(5417, real.size)
        assertEquals(AppRisk.SAFE, real.risk("com.miui.wmsvc"))
        assertEquals(AppRisk.UNKNOWN, real.risk("id.tidak.ada"))
    }

    @Test
    fun `daftar rusak membuat semua paket Belum dikenal, bukan aman`() {
        for (text in listOf("", "{", "[]", "{\"a.aman\": 3}", source.readText().dropLast(200))) {
            val broken = SafetyList.parse(text)
            assertEquals(0, broken.size)
            assertEquals(AppRisk.UNKNOWN, broken.risk("a.aman"))
        }
        assertEquals("tingkat yang tidak dikenal", AppRisk.UNKNOWN, small.risk("a.aneh"))
    }

    // Kunci

    @Test
    fun `paket yang bisa membuat HP gagal menyala selalu terkunci`() {
        val broken = SafetyList.parse("")
        for (name in listOf(
            "com.xiaomi.finddevice", "com.miui.securitycenter", "com.miui.securityadd", "com.miui.securitycore",
            "com.android.updater", "com.miui.powerkeeper", "com.lbe.security.miui", "com.miui.packageinstaller",
            "com.android.systemui", "com.android.settings", "com.android.providers.contacts", "android",
        )) {
            device.add(name)
            assertNotNull(name, reasonFor(name, real))
            assertNotNull("$name tanpa daftar", reasonFor(name, broken))
        }
    }

    @Test
    fun `semua peringatan bootloop di daftar sudah ditinjau`() {
        val warning = Regex("boot ?-?loop|stuck at boot|brick your|won't boot", RegexOption.IGNORE_CASE)
        val listed = org.json.JSONObject(source.readText())
        val open = listed.keys().asSequence().filter { name ->
            val risk = real.risk(name)
            risk != AppRisk.DANGER && name !in AppRules.fixed &&
                warning.containsMatchIn(listed.getJSONObject(name).getString("description"))
        }.toSortedSet()
        // Penjelasannya menyangkal bootloop, atau hanya bertanya (com.huawei.*, sudah Berisiko).
        assertEquals(
            sortedSetOf(
                "com.android.mms.service", "com.google.android.gsf", "com.google.android.networkstack.tethering",
                "com.google.android.pixelnfc", "com.huawei.aod", "com.huawei.frameworkhwext.honor", "com.nbbird.hardwareinfo",
                "com.huawei.androidx", "com.miui.miwallpaper", "com.miui.wmsvc", "com.motorola.coresettingsext",
                "com.sec.android.app.samsungapps",
            ),
            open,
        )
    }

    @Test
    fun `peran, UID sistem, dan paket yang dibutuhkan mengunci aplikasi`() {
        device.add("a.aman")
        assertNull(reasonFor("a.aman"))
        device.add("a.bahaya")
        assertNotNull(reasonFor("a.bahaya"))
        device.add("a.aman", uid = 1000)
        assertNotNull(reasonFor("a.aman"))
        device.add("a.aman", uid = 1_001_000) // Pengguna 10, UID sistem.
        assertNotNull(reasonFor("a.aman"))
        device.add("a.aman", role = "Keyboard yang sedang dipakai")
        assertEquals("Keyboard yang sedang dipakai", reasonFor("a.aman"))

        device.add("a.hati")
        assertNull("yang membutuhkan tidak terpasang", reasonFor("a.hati"))
        device.add("a.risiko")
        assertEquals("Dibutuhkan oleh a.risiko", reasonFor("a.hati"))
    }

    @Test
    fun `nama paket divalidasi`() {
        for (name in listOf("", "a b", "a;reboot", "-k", "a..b", "a.b\n", "\$(x)", "a/b", "x".repeat(300))) {
            assertFalse(name, AppRules.isPackageName(name))
        }
        for (name in listOf("android", "com.a_b.C1", "android.autoinstalls.config.Xiaomi.whyred")) {
            assertTrue(name, AppRules.isPackageName(name))
        }
    }

    @Test
    fun `proses shell sendiri menolak paket inti dan nama tidak wajar`() {
        val work = ShellWork()
        for (name in listOf("com.android.systemui", "com.miui.securitycenter", "a;reboot", "--user")) {
            assertTrue(name, work.removeApp(0, name).isNotEmpty())
        }
        assertTrue(work.removeApp(-1, "a.aman").isNotEmpty())
        assertTrue(work.restoreApp(0, "a b").isNotEmpty())
    }

    // Menghapus dan memulihkan

    @Test
    fun `Hanya cache menolak menghapus tetapi boleh memulihkan`() {
        stored = null
        device.add("a.aman")
        device.add("a.hati", installed = false)
        val shell = Shell()
        assertThrows(FlutterError::class.java) { runBlocking { changer(shell).remove(listOf("a.aman"), emptySet()) } }
        assertTrue(shell.calls.isEmpty())
        assertTrue(history.list().entries.isEmpty())
        assertTrue(runBlocking { changer(shell).restore(listOf("a.hati")) }.items.single().done)
        assertEquals(listOf("+a.hati"), shell.calls)
    }

    @Test
    fun `yang terkunci dan yang belum disetujui tidak pernah sampai ke shell`() = runBlocking {
        for (name in listOf("a.aman", "a.bahaya", "a.risiko", "a.tak.dikenal")) device.add(name)
        device.add("a.pengguna", system = false)
        val shell = Shell()
        val names = listOf("a.bahaya", "a.risiko", "a.tak.dikenal", "a.aman", "a.pengguna", "a.hilang")
        val report = changer(shell).remove(names, emptySet())
        assertEquals(listOf("-a.aman", "-a.pengguna"), shell.calls)
        assertEquals(listOf(false, false, false, true, true, false), report.items.map { it.done })
        assertEquals("Belum disetujui satu per satu", report.items[1].reason)

        // Persetujuan tidak membuka paket yang terkunci.
        val again = changer(shell).remove(listOf("a.bahaya", "a.risiko"), setOf("a.bahaya", "a.risiko"))
        assertEquals(listOf(false, true), again.items.map { it.done })
    }

    @Test
    fun `hasil diperiksa dari keadaan Android, bukan balasan perintah`() = runBlocking {
        device.add("a.aman")
        val report = changer(Shell(honest = false)).remove(listOf("a.aman"), emptySet())
        assertEquals("Masih terpasang setelah dihapus", report.items.single().reason)
        assertEquals(1L, history.list().entries.single().failedCount)
    }

    @Test
    fun `jalur putus di tengah menghentikan sisanya dan tercatat Terputus`() = runBlocking {
        for (name in listOf("a.satu", "a.dua", "a.tiga")) device.add(name, system = false)
        val shell = Shell(failAt = "a.dua")
        val report = changer(shell).remove(listOf("a.satu", "a.dua", "a.tiga"), emptySet())
        assertEquals("putus", report.stopped)
        assertEquals(listOf("a.satu"), report.items.map { it.packageName })
        assertEquals(listOf("-a.satu", "-a.dua"), shell.calls)
        val entry = history.list().entries.single()
        assertTrue(entry.interrupted)
        assertEquals(listOf(1L, 2L), listOf(entry.deletedCount, entry.pendingCount))

        // Bila perintah terakhir ternyata sempat berjalan, hasilnya diakui.
        val late = changer(Shell(failAt = "a.dua", late = true)).remove(listOf("a.dua", "a.tiga"), emptySet())
        assertEquals(listOf("a.dua"), late.items.map { it.packageName })
    }

    @Test
    fun `memulihkan hanya aplikasi bawaan yang sudah dihapus`() = runBlocking {
        device.add("a.aman", installed = false)
        device.add("a.hati")
        device.add("a.pengguna", installed = false, system = false)
        val shell = Shell()
        val report = changer(shell).restore(listOf("a.aman", "a.hati", "a.pengguna", "a.hilang"))
        assertEquals(listOf(true, false, false, false), report.items.map { it.done })
        assertEquals(listOf("+a.aman"), shell.calls)
        val entry = history.entry(history.list().entries.single().id)!!
        assertEquals(HistorySource.APPS_RESTORED, entry.summary.source)
        assertEquals(1L, entry.summary.deletedCount)
        assertEquals(FileOutcome.RESTORED, entry.files.first().outcome)
        assertEquals("Nama a.aman", entry.apps.first().label)
    }

    @Test
    fun `peran yang berubah di tengah tetap diperiksa`() = runBlocking {
        device.add("a.satu", system = false)
        device.add("a.dua", system = false)
        val shell = object : ShellOperations by Shell() {
            override fun removeApp(user: Int, packageName: String): String {
                device.add(packageName, installed = false, system = false)
                device.add("a.dua", system = false, role = "Aplikasi SMS bawaan")
                return ""
            }
        }
        val report = changer(shell).remove(listOf("a.satu", "a.dua"), emptySet())
        assertEquals("Aplikasi SMS bawaan", report.items.last().reason)
    }

    @Test
    fun `penolakan Android dijelaskan tanpa membuang teks aslinya`() {
        val android17 = "Failure [only root can delete system app for a particular user]"
        assertTrue(AppRules.refusal("\n$android17\n").startsWith("Android di HP ini hanya mengizinkan root"))
        assertTrue(AppRules.refusal(android17).endsWith(android17))
        assertEquals("Failure [DELETE_FAILED_USER_RESTRICTED]", AppRules.refusal("Failure [DELETE_FAILED_USER_RESTRICTED]"))
        assertEquals("Ditolak Android", AppRules.refusal(" \n"))
    }

    @Test
    fun `keadaan yang tidak terbaca tidak dihapus dan yang lain tetap berjalan`() = runBlocking {
        device.add("a.satu", system = false)
        device.add("a.dua", system = false)
        device.unreadable = "a.satu"
        val report = changer(Shell()).remove(listOf("a.satu", "a.dua"), emptySet())
        assertFalse(report.items.first().done)
        assertTrue(report.items.first().reason!!.contains("tidak terbaca"))
        assertEquals(2, report.items.size)
        assertNull(report.stopped)
    }

    @Test
    fun `aplikasi hanya dihapus lewat gerbang`() {
        val callers = File("src/main/kotlin/id/abukania/aktype_clean_pro").listFiles()!!
            .filter { Regex("""\.removeApp\(""").containsMatchIn(it.readText()) }.map { it.name }.toSet()
        assertEquals(setOf("DeletionGate.kt", "ShellCleaner.kt", "ShellLink.kt"), callers)
    }
}
