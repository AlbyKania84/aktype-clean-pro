package id.abukania.aktype_clean_pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TerminalRulesTest {
    private fun ready(text: String) = (TerminalRules.prepare(text) as TerminalInput.Ready).command
    private fun explained(text: String) = (TerminalRules.prepare(text) as TerminalInput.Explained).reason

    @Test
    fun `awalan adb shell dibuang, perintah PC lain dijelaskan`() {
        assertEquals("pm list packages -3", ready("  adb shell pm list packages -3\n"))
        assertEquals("cd /sdcard; ls", ready("adb shell \"cd /sdcard; ls\""))
        assertEquals("echo \"a\" \"b\"", ready("adb shell echo \"a\" \"b\""))
        assertEquals("adbd --help", ready("adbd --help"))
        for (text in listOf("adb", "adb devices", "adb install a.apk", "adb shell", "adb push a b")) {
            assertTrue(text, "perintah untuk PC" in explained(text))
        }
    }

    @Test
    fun `program layar penuh dijelaskan, bukan dibiarkan menggantung`() {
        for (text in listOf("vi /sdcard/a", "/system/bin/vim a", "top", "top -n 1", "less a", "su", "sh")) explained(text)
        for (text in listOf("top -b -n 1", "su -c id", "sh -c id", "cat a | top -b")) ready(text)
        explained("")
        explained("a".repeat(TerminalRules.MAX_COMMAND + 1))
    }

    @Test
    fun `perintah baca tidak ditanya`() {
        for (text in listOf(
            "pm list packages -3", "dumpsys battery", "df -h", "getprop ro.product.model", "ps -A", "wm size", "wm density",
            "ls -la /sdcard", "logcat -d | grep -i error 2>/dev/null", "cat /proc/meminfo", "settings get global adb_enabled",
            "dumpsys meminfo 2>&1", "cmd package list packages", "am start -n a/b", "A=1 id", "ls >/dev/null",
        )) assertEquals(text, emptyList<String>(), TerminalRules.risks(text))
    }

    @Test
    fun `perintah berisiko ditanya, juga yang terbungkus`() {
        for (text in listOf(
            "rm -rf /sdcard/a", "/system/bin/rm a", "r\\m a", "'rm' a", "ls; rm a", "ls && rm a", "ls || rm a", "ls & rm a",
            "ls\nrm a", "sh -c \"rm a\"", "sh -c 'cd /; rm a'", "su -c 'rm a'", "ls | xargs rm", "find . -exec rm {} +",
            "find /sdcard -name x -delete", "echo \$(rm a)", "echo `rm a`", "(rm a)", "{ rm a; }", "toybox rm a", "nohup rm a",
            "A=1 rm a", "if true; then rm a; fi", "eval 'rm a'",
            "pm uninstall --user 0 a.b", "pm clear a.b", "pm disable-user a.b", "cmd package uninstall a", "pm --user 0 clear a",
            "settings put global a 1", "settings delete global a", "settings reset global trusted_defaults",
            "dd if=/dev/zero of=/dev/block/sda", "mkfs.ext4 /dev/x", "reboot", "reboot bootloader", "setprop a b",
            "am force-stop com.android.systemui", "cmd activity force-stop a", "chmod -R 777 /data", "chmod -vR 777 a",
            "cat a > /dev/block/by-name/boot", "echo a > /sdcard/foto.jpg", "echo a>b", "mv a b", "sed -i s/a/b/ c",
            "echo cm0gYQ== | base64 -d | sh", "sh /sdcard/a.sh", ". /sdcard/a.sh", "a=rm; \$a b", "wm size 100x100",
            "kill -9 1", "svc wifi disable", "locksettings clear", "sm format disk:1", "content delete --uri a",
        )) assertTrue(text, TerminalRules.risks(text).isNotEmpty())
    }

    private fun effects(text: String, wireless: Boolean = false) = TerminalRules.effects(
        text, wireless, label = { if (it == "com.musik") "Musik" else it },
        danger = { if (it == "com.android.systemui") "Bagian inti Android" else null },
    )

    @Test
    fun `konfirmasi menyebut akibat dan nama aplikasinya`() {
        val expected = mapOf(
            "pm uninstall --user 0 com.musik" to "Menghapus Musik beserta datanya",
            "cmd package uninstall -k --user 0 com.musik" to "Menghapus Musik beserta datanya",
            "pm clear com.musik" to "Musik kembali seperti baru. Akun, pengaturan, dan isinya hilang",
            "pm disable-user --user 0 com.musik" to "Musik mati dan hilang dari menu sampai diaktifkan lagi. Datanya tetap ada",
            "am force-stop com.musik" to "Menutup Musik sampai dibuka lagi. Notifikasinya ikut berhenti",
            "svc bluetooth disable" to "Bluetooth mati, dan perangkat yang tersambung terputus",
            "svc data disable" to "Data seluler mati sampai dinyalakan lagi",
            "reboot" to "HP dimulai ulang atau mati. Pekerjaan yang belum disimpan hilang",
        )
        for ((command, text) in expected) {
            assertEquals(command, listOf(text), effects(command).risks)
            assertNull(effects(command).danger)
        }
        assertEquals(2, effects("pm clear com.musik; am force-stop com.b").risks.size)
        assertTrue(effects("sh -c 'pm uninstall com.musik'").risks.single().startsWith("Menghapus Musik"))
    }

    @Test
    fun `aplikasi inti yang diketik sendiri disebut bahayanya`() {
        for (command in listOf(
            "pm uninstall --user 0 com.android.systemui", "pm disable-user --user 0 com.android.systemui/.A", "pm clear com.android.systemui",
            "ls && su -c \"pm uninstall com.android.systemui\"",
        )) {
            val danger = effects(command).danger!!
            assertTrue(danger, "Bagian inti Android" in danger && "tidak menyala lagi" in danger)
        }
        assertNull("hanya menutup", effects("am force-stop com.android.systemui").danger)
        assertNull("hanya membaca", effects("pm path com.android.systemui").danger)
    }

    @Test
    fun `mematikan Wi-Fi diperingatkan di jalur nirkabel`() {
        for (command in listOf(
            "svc wifi disable", "cmd wifi set-wifi-enabled disabled", "cmd connectivity airplane-mode enable",
            "settings put global adb_wifi_enabled 0", "settings put global wifi_on 0", "settings put global airplane_mode_on 1", "stop adbd",
        )) {
            assertTrue(command, effects(command, wireless = true).risks.any { "sambungannya langsung terputus" in it })
            assertTrue(command, effects(command).risks.isNotEmpty())
            assertTrue(command, effects(command).risks.none { "sambungannya langsung terputus" in it })
        }
        assertTrue(effects("settings get global wifi_on", true).risks.isEmpty())
    }

    @Test
    fun `perintah kebalikan yang aman tidak ditanya`() {
        for (command in listOf(
            "cmd package install-existing a.b", "pm enable a.b", "svc bluetooth enable", "svc data enable",
            "cmd uimode night yes", "cmd uimode night no", "df -h /data", "logcat",
        )) assertEquals(command, emptyList<String>(), TerminalRules.risks(command))
    }

    @Test
    fun `kecepatan animasi lama diingat sebelum dimatikan`() {
        val off = "settings put global window_animation_scale 0; settings put global transition_animation_scale 0"
        assertEquals(listOf("0.5", "1.0", "1"), TerminalRules.animationToRemember(off, listOf("0.5", "1.0", null)))
        assertNull("sudah mati", TerminalRules.animationToRemember(off, listOf("0", "0.0", "0")))
        assertNull(TerminalRules.animationToRemember("settings get global window_animation_scale", listOf("1", "1", "1")))
        assertEquals("nilai aneh tidak disisipkan ke perintah", listOf("1", "1", "1"), TerminalRules.animationToRemember(off, listOf("1; rm", "", "x")))
    }

    @Test
    fun `riwayat dibatasi seratus dan tidak berulang`() {
        var history = emptyList<String>()
        repeat(150) { history = TerminalRules.remember(history, "echo $it") }
        assertEquals(100, history.size)
        assertEquals("echo 149", history.last())
        history = TerminalRules.remember(history, "echo 60")
        assertEquals(100, history.size)
        assertEquals(1, history.count { it == "echo 60" })
        assertEquals("echo 60", history.last())
        assertEquals(history, TerminalRules.remember(history, "x".repeat(2_001)))
    }

    @Test
    fun `catatan pembungkus dipisah di potongan mana pun`() {
        val mark = "##ab12##".toByteArray()
        val all = "##ab12##4321\n##ab gagal # é\n##ab12##/sdcard/a b\nA=1\u0000B=x=y\nz\u0000".toByteArray()
        for (size in 1..all.size) {
            val splitter = TrailerSplitter(mark)
            val shown = all.toList().chunked(size).fold(ByteArray(0)) { sum, part -> sum + splitter.feed(part.toByteArray()) } + splitter.rest()
            assertEquals("##ab gagal # é\n", String(shown))
            assertEquals(4321, splitter.pid)
            assertEquals("/sdcard/a b" to mapOf("A" to "1", "B" to "x=y\nz"), splitter.state)
        }
        val cut = TrailerSplitter(mark)
        assertEquals("", String(cut.feed("##ab12##7\n##ab".toByteArray())))
        assertEquals("##ab", String(cut.rest()))
        assertNull(cut.state)
    }

    @Test
    fun `keluarga proses mencakup cucu dan yang masih satu sesi`() {
        fun line(pid: Int, parent: Int, session: Int) = ProcessLine(pid, parent, session, 5)
        val all = listOf(line(1, 0, 1), line(10, 9, 10), line(11, 10, 10), line(12, 1, 10), line(13, 11, 13), line(14, 13, 13), line(20, 1, 20))
        assertEquals(setOf(10, 11, 12, 13, 14), ProcessLine.family(10, all).map { it.pid }.toSet())
        val stat = "77 (a) b (c) S 5 77 70 0 -1 1 2 3 4 5 6 7 8 9 20 0 1 0 9988 1 2"
        assertEquals(ProcessLine(77, 5, 70, 9988), ProcessLine.parse(stat))
        assertNull(ProcessLine.parse(stat.replace(") S", ") Z")))
    }
}
