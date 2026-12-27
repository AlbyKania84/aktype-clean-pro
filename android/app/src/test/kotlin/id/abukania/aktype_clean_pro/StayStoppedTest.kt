package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StayStoppedTest {
    private val pkg = "com.contoh.rcs"

    private inner class Shell : NoGames() {
        val log = mutableListOf<String>()
        var starts = "0\t3"
        var bucket = 20
        var refuse = false
        var returns = false

        override fun startStates(user: Int, apps: List<String>) = listOf("$pkg\t$starts")
        override fun standby(user: Int, packageName: String) = bucket
        override fun setStart(user: Int, packageName: String, uid: Int, maker: Boolean, allowed: Boolean): String {
            log += "${if (maker) "autostart" else "latar"} $allowed"
            return if (refuse) "ditolak" else ""
        }
        override fun setStandby(user: Int, packageName: String, uid: Int, bucket: Int): String {
            log += "prioritas $bucket"
            return if (refuse) "ditolak" else ""
        }
        override fun stopApp(user: Int, packageName: String, uid: Int) = "".also { log += "henti" }
        override fun identify() = "2000"
        override fun trimCaches() = ""
        override fun listOrphans(knownPackages: List<String>) = emptyList<String>()
        override fun deleteOrphan(path: String) = ""
        override fun listCacheFolders(packages: List<String>) = emptyList<String>()
        override fun allowAutoConnect() = ""
        override fun removeApp(user: Int, packageName: String) = ""
        override fun restoreApp(user: Int, packageName: String) = ""
        override fun runningApps() =
            if (returns) listOf(RunningProcess(10101, 9, 300, listOf(pkg)).line()) else
                listOf(RunningProcess(10200, 8, 300, listOf("lain", pkg)).line())
    }

    private val shell = Shell()
    private var paused = 0L
    private val stay = StayStopped(shell, 0) { paused += it }

    @Test
    fun `ketiga pencegah dipasang lalu dikembalikan seperti semula`() {
        val prior = stay.prior(pkg, 10101, hasMaker = true)
        assertEquals(PriorStart(true, true, 20), PriorStart.parse(prior.line()))
        assertEquals(emptyList<String>(), stay.prevent(pkg, 10101, prior))
        assertEquals(listOf("autostart false", "latar false", "prioritas 45"), shell.log)
        shell.log.clear()
        assertEquals(emptyList<String>(), stay.undo(pkg, 10101, prior))
        assertEquals(listOf("autostart true", "latar true", "prioritas 20"), shell.log)
    }

    @Test
    fun `yang sudah dibatasi atau tidak terbaca tidak dibuka saat dikembalikan`() {
        shell.starts = "\t1"
        shell.bucket = 45
        val prior = stay.prior(pkg, 10101, hasMaker = true)
        assertEquals(PriorStart(null, false, 45), prior)
        assertEquals(prior, PriorStart.parse(prior.line()))
        assertEquals(emptyList<String>(), stay.prevent(pkg, 10101, prior))
        assertEquals(emptyList<String>(), stay.undo(pkg, 10101, prior))
        assertEquals(emptyList<String>(), shell.log)
        shell.starts = "\t"
        shell.bucket = 0
        assertEquals(2, stay.prevent(pkg, 10101, stay.prior(pkg, 10101, true)).size)
        assertNull(PriorStart.parse("rusak"))
    }

    @Test
    fun `penolakan dilaporkan dan aplikasi yang kembali ketahuan`() {
        shell.refuse = true
        assertEquals(3, stay.prevent(pkg, 10101, stay.prior(pkg, 10101, true)).size)
        assertEquals("proses milik aplikasi lain tidak dihitung", "", stay.stop(pkg, 10101))
        assertTrue(paused >= 3_000)
        shell.returns = true
        assertEquals(PhoneShell.RESTARTED, stay.stop(pkg, 10101))
        assertEquals("hanya sekali tiap ketukan", 2, shell.log.count { it == "henti" })
    }
}
