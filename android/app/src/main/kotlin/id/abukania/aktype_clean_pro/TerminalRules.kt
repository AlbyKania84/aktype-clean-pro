package id.abukania.aktype_clean_pro

/** Hasil memeriksa teks yang diketik, sebelum apa pun dijalankan. */
sealed interface TerminalInput {
    data class Ready(val command: String) : TerminalInput

    /** Tidak dijalankan. Alasannya untuk ditampilkan. */
    data class Explained(val reason: String) : TerminalInput
}

/**
 * Aturan Terminal ADB tanpa ketergantungan Android. Pemeriksaan risikonya sengaja mudah
 * curiga, tetapi tetap hanya pengingat: perintah yang disamarkan bisa lolos.
 */
object TerminalRules {
    const val MAX_COMMAND = 32_000
    const val MAX_HISTORY = 100
    private const val MAX_REMEMBERED = 2_000

    fun prepare(text: String): TerminalInput {
        var command = text.replace("\r\n", "\n").replace('\r', '\n').trim()
        if (command == "adb" || adb.containsMatchIn(command)) {
            val shell = adbShell.find(command)?.groupValues?.get(1)?.trim()
            if (shell.isNullOrEmpty()) return TerminalInput.Explained(ADB_ONLY)
            command = unquoted(shell)
        }
        return when {
            command.isEmpty() -> TerminalInput.Explained("Ketik perintahnya dulu")
            command.length > MAX_COMMAND -> TerminalInput.Explained("Perintahnya terlalu panjang")
            '\u0000' in command -> TerminalInput.Explained("Perintahnya berisi karakter yang tidak bisa dijalankan")
            else -> fullScreen(command)?.let(TerminalInput::Explained) ?: TerminalInput.Ready(command)
        }
    }

    /** Di PC, `adb shell "a; b"` mengirim isi kutipnya saja. */
    private fun unquoted(text: String): String {
        val quote = text.first()
        if (quote != '"' && quote != '\'' || text.length < 2 || text.last() != quote) return text
        val inside = text.substring(1, text.length - 1)
        return if (quote in inside) text else inside
    }

    private fun fullScreen(command: String): String? {
        val words = pieces(command).firstOrNull() ?: return null
        val name = words.first().substringAfterLast('/')
        return when {
            name in editors -> "$name memakai layar penuh dan tidak didukung di sini. Untuk membaca file, pakai cat."
            name == "top" && words.none { it.startsWith("-") && 'b' in it } ->
                "top memakai layar penuh. Pakai top -b, lalu tekan Hentikan, atau top -b -n 1 untuk sekali saja."
            words.size == 1 && name in setOf("su", "sh") ->
                "$name tanpa perintah menunggu ketikan, dan itu tidak didukung di sini. Tulis $name -c diikuti perintahnya."
            else -> null
        }
    }

    /** Alasan perintah ini perlu ditanya dulu. Kosong bila tidak dikenali berisiko. */
    fun risks(command: String): List<String> = effects(command, false, { it }, { null }).risks

    /** [danger] terisi bila perintahnya mengenai aplikasi yang dikunci Manajer aplikasi. */
    class Effects(val risks: List<String>, val danger: String?)

    /**
     * Akibat perintah dalam kalimat untuk konfirmasi. [danger] alasan sebuah paket tidak boleh
     * disentuh, [wireless] benar bila terminalnya sendiri tersambung lewat Wi-Fi.
     */
    fun effects(command: String, wireless: Boolean, label: (String) -> String, danger: (String) -> String?): Effects {
        val found = linkedSetOf<String>()
        var warning: String? = null
        // Kutip dan garis miring terbalik dibuang, jadi isi sh -c dan r\m ikut terbaca.
        val plain = command.replace("\\\n", " ").replace(Regex("[\"'\\\\]"), "")
        for (words in pieces(plain)) {
            for ((harm, target) in harms(words)) {
                found += harm.sentence(label(target))
                if (harm == Harm.STOP) continue
                danger(target)?.let { warning = "${label(target)}: $it. HP bisa tidak menyala lagi setelah perintah ini." }
            }
            if (cutsWireless(words)) found += if (wireless) CUT else SETTING
            val names = words.map { it.substringAfterLast('/') }
            names.forEachIndexed { at, name ->
                single[name]?.let(found::add)
                switchedOff(name, names.getOrNull(at + 1), names.getOrNull(at + 2))?.let(found::add)
                if (name.startsWith("mkfs") || name.startsWith("newfs")) found += FORMAT
                val rest = names.drop(at + 1)
                for ((starts, actions, reason) in pairs) {
                    // Sudah disebut dengan nama aplikasinya.
                    if (reason in setOf(APPS, STOPS) && harms(words).isNotEmpty()) continue
                    if (name in starts && rest.any { word -> actions.any { it == word || it.endsWith("*") && word.startsWith(it.dropLast(1)) } }) {
                        found += reason
                    }
                }
                if (name in setOf("chmod", "chown", "chgrp", "restorecon") &&
                    rest.any { it == "--recursive" || flag.matches(it) && 'R' in it }
                ) {
                    found += "Mengubah izin banyak file sekaligus"
                }
                if (name == "find" && "-delete" in rest) found += DELETE
                if (name == "sed" && rest.any { it.startsWith("-i") || it == "--in-place" }) found += OVERWRITE
                if (name == "wm" && rest.size >= 2 && rest[0] in setOf("size", "density")) found += "Mengubah ukuran tampilan layar"
            }
            val first = names.first()
            val script = first in shells && words.drop(1).none { it.startsWith("-") && 'c' in it }
            if (script || first == "." || first == "source") found += "Menjalankan isi skrip yang tidak terlihat di sini"
            if (words.first().startsWith("$")) found += "Nama perintahnya disusun saat berjalan"
        }
        if ("/dev/block" in plain) found += "Menyentuh partisi penyimpanan secara langsung"
        if (redirect.findAll(plain).any { it.groupValues[1] != "/dev/null" }) found += OVERWRITE
        return Effects(found.toList(), warning)
    }

    private enum class Harm(val programs: Set<String>, val actions: Set<String>, val sentence: (String) -> String) {
        REMOVE(setOf("pm", "package"), setOf("uninstall", "uninstall-system-updates"), { "Menghapus $it beserta datanya" }),
        CLEAR(setOf("pm", "package"), setOf("clear"), { "$it kembali seperti baru. Akun, pengaturan, dan isinya hilang" }),
        DISABLE(
            setOf("pm", "package"), setOf("disable", "disable-user", "disable-until-used", "hide", "suspend"),
            { "$it mati dan hilang dari menu sampai diaktifkan lagi. Datanya tetap ada" },
        ),
        STOP(setOf("am", "activity"), setOf("force-stop"), { "Menutup $it sampai dibuka lagi. Notifikasinya ikut berhenti" }),
    }

    private fun harms(words: List<String>): List<Pair<Harm, String>> = Harm.entries.flatMap { harm ->
        val program = words.indexOfFirst { it.substringAfterLast('/') in harm.programs }
        val action = words.withIndex().indexOfFirst { (at, word) -> at > program && word in harm.actions }
        if (program < 0 || action < 0) emptyList()
        else words.drop(action + 1).map { it.substringBefore('/') }
            .filter { ('.' in it || it == "android") && AppRules.isPackageName(it) }.map { harm to it }
    }

    private fun cutsWireless(words: List<String>): Boolean {
        val names = words.map { it.substringAfterLast('/') }
        return wirelessCuts.any { cut -> names.windowed(cut.size).any { it == cut } }
    }

    /** Nilai yang perlu disimpan supaya animasi bisa dikembalikan. Null bila tidak ada yang berubah. */
    fun animationToRemember(command: String, now: List<String?>): List<String>? {
        if (!animationOff.containsMatchIn(command)) return null
        val values = now.map { value -> value?.takeIf { number.matches(it) } ?: "1" }
        return values.takeIf { all -> all.any { it.toDouble() != 0.0 } }
    }

    fun remember(history: List<String>, command: String): List<String> =
        if (command.length > MAX_REMEMBERED) history
        else (history.filterNot { it == command } + command).takeLast(MAX_HISTORY)

    private fun switchedOff(program: String, what: String?, state: String?): String? = when {
        program == "svc" && what == "bluetooth" && state == "disable" || program == "bluetooth_manager" && what == "disable" ->
            "Bluetooth mati, dan perangkat yang tersambung terputus"
        program == "svc" && what == "data" && state == "disable" || program == "phone" && what == "data" && state == "disable" ->
            "Data seluler mati sampai dinyalakan lagi"
        else -> null
    }

    /** Tiap bagian yang dimulai sebagai perintah baru, dipecah menjadi kata. */
    private fun pieces(text: String): List<List<String>> = text.split(separators)
        .map { piece -> piece.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }.dropWhile { assignment.matches(it) } }
        .filter { it.isNotEmpty() }

    private const val DELETE = "Menghapus file atau folder"
    private const val FORMAT = "Memformat atau menimpa penyimpanan"
    private const val OVERWRITE = "Menimpa atau mengubah isi file"
    private const val APPS = "Menghapus, menonaktifkan, atau mengosongkan aplikasi"
    private const val SETTING = "Mengubah setelan HP"
    private const val STOPS = "Menghentikan aplikasi atau proses"

    private const val CUT = "Terminal ini tersambung lewat ADB nirkabel yang butuh Wi-Fi, jadi sambungannya langsung terputus"

    private val wirelessCuts = listOf(
        "svc wifi disable", "wifi set-wifi-enabled disabled", "connectivity airplane-mode enable", "stop adbd",
        "global adb_wifi_enabled 0", "global adb_enabled 0", "global wifi_on 0", "global airplane_mode_on 1",
    ).map { it.split(' ') }
    private val animationOff = Regex("put\\s+global\\s+\\w+_animation_scale\\s+0")
    private val number = Regex("[0-9]{1,3}(\\.[0-9]{1,3})?")

    private const val ADB_ONLY = "Ini perintah untuk PC. Terminal ini sudah berada di dalam HP, " +
        "jadi tulis langsung isi setelah adb shell, misalnya pm list packages -3."

    private val adb = Regex("^adb\\s")
    private val adbShell = Regex("^adb\\s+shell(?:\\s+(.*))?$", RegexOption.DOT_MATCHES_ALL)
    private val separators = Regex("[;|&(){}`\n]+")
    private val assignment = Regex("[A-Za-z_][A-Za-z0-9_]*=.*")
    private val flag = Regex("-[A-Za-z]+")
    private val redirect = Regex("(?<!>)>\\|?\\s*(?!>|&)([^\\s;|&)]+)")
    private val editors = setOf("vi", "vim", "nano", "less", "more", "htop")
    private val shells = setOf("sh", "su", "bash", "mksh", "ash")

    private val single = buildMap {
        for (name in listOf("rm", "rmdir", "unlink", "shred")) put(name, DELETE)
        for (name in listOf("dd", "format", "wipe", "mke2fs", "make_f2fs", "blkdiscard")) put(name, FORMAT)
        for (name in listOf("truncate", "mv")) put(name, OVERWRITE)
        for (name in listOf("reboot", "shutdown", "halt", "poweroff", "recovery")) put(name, "HP dimulai ulang atau mati. Pekerjaan yang belum disimpan hilang")
        for (name in listOf("kill", "killall", "pkill")) put(name, STOPS)
        put("setprop", SETTING)
        put("setenforce", "Mengubah perlindungan Android")
        put("mount", "Mengubah pemasangan partisi")
        put("umount", "Mengubah pemasangan partisi")
    }

    private val pairs = listOf(
        Triple(
            setOf("pm", "package"),
            listOf("uninstall*", "clear", "disable*", "hide", "suspend", "remove-user", "trim-caches", "revoke", "grant", "reset-permissions"),
            APPS,
        ),
        Triple(setOf("settings", "device_config"), listOf("put", "delete", "reset*"), SETTING),
        Triple(setOf("content"), listOf("delete", "update", "insert"), "Mengubah data di HP"),
        Triple(setOf("appops"), listOf("set", "reset"), SETTING),
        Triple(setOf("am", "activity"), listOf("force-stop", "kill*", "stop-user", "switch-user", "crash"), STOPS),
        Triple(setOf("svc"), listOf("usb", "nfc", "reboot", "shutdown"), SETTING),
        Triple(setOf("sm"), listOf("partition", "format", "forget", "unmount"), FORMAT),
        Triple(setOf("locksettings", "lock_settings"), listOf("clear", "set-*"), "Mengubah kunci layar HP"),
        Triple(setOf("dpm", "device_policy"), listOf("set-*", "remove-*"), "Mengubah pengelola HP"),
        Triple(setOf("bmgr", "backup"), listOf("wipe"), DELETE),
    )
}

/**
 * Memisahkan tulisan kesalahan dari catatan skrip pembungkusnya. Tandanya acak tiap perintah,
 * dan bisa terpotong di antara dua bacaan.
 */
class TrailerSplitter(private val mark: ByteArray) {
    private var held = ByteArray(0)
    private var trailer = java.io.ByteArrayOutputStream()
    private var header: String? = null
    private var inHeader = false
    private var inTrailer = false

    /** Nomor proses shell, setelah baris pertamanya terbaca. */
    val pid: Int? get() = header?.toIntOrNull()

    /** Folder kerja, lalu variabelnya. Null bila perintahnya tidak sempat menutup diri. */
    val state: Pair<String, Map<String, String>>? get() {
        if (!inTrailer) return null
        val bytes = trailer.toByteArray()
        val end = bytes.indexOf('\n'.code.toByte())
        if (end <= 0) return null
        val variables = String(bytes, end + 1, bytes.size - end - 1).split('\u0000')
            .filter { it.indexOf('=') > 0 }.associate { it.substringBefore('=') to it.substringAfter('=') }
        return String(bytes, 0, end) to variables
    }

    /** Bagian yang memang tulisan perintahnya. */
    fun feed(bytes: ByteArray, count: Int = bytes.size): ByteArray {
        var data = held + bytes.copyOf(count)
        held = ByteArray(0)
        if (inTrailer) return keep(data)
        if (header == null) {
            if (!inHeader) {
                if (data.size < mark.size && starts(data, 0)) return hold(data)
                if (!starts(data, 0)) { header = ""; return feed(data) }
                inHeader = true
                data = data.copyOfRange(mark.size, data.size)
            }
            val end = data.indexOf('\n'.code.toByte())
            if (end < 0) return hold(data)
            header = String(data, 0, end)
            data = data.copyOfRange(end + 1, data.size)
        }
        for (at in data.indices) {
            if (!starts(data, at)) continue
            val before = data.copyOf(at)
            if (data.size - at < mark.size) {
                held = data.copyOfRange(at, data.size)
            } else {
                inTrailer = true
                keep(data.copyOfRange(at + mark.size, data.size))
            }
            return before
        }
        return data
    }

    /** Sisa yang ternyata bukan tanda. */
    fun rest(): ByteArray = (if (inTrailer) ByteArray(0) else held).also { held = ByteArray(0) }

    private fun hold(data: ByteArray): ByteArray { held = data; return ByteArray(0) }
    private fun keep(data: ByteArray): ByteArray {
        if (trailer.size() < MAX_TRAILER) trailer.write(data)
        return ByteArray(0)
    }

    private fun starts(data: ByteArray, at: Int): Boolean {
        for (i in 0 until minOf(mark.size, data.size - at)) if (data[at + i] != mark[i]) return false
        return true
    }

    private companion object {
        const val MAX_TRAILER = 1024 * 1024
    }
}

/** Satu proses dari `/proc/PID/stat`. */
data class ProcessLine(val pid: Int, val parent: Int, val session: Int, val started: Long) {
    companion object {
        fun parse(stat: String): ProcessLine? {
            // Nama prosesnya boleh berisi spasi dan kurung.
            val close = stat.lastIndexOf(')')
            if (close < 0) return null
            val rest = stat.substring(close + 1).trim().split(' ')
            if (rest.size < 20 || rest[0] == "Z") return null
            return ProcessLine(
                stat.substringBefore(' ').toIntOrNull() ?: return null,
                rest[1].toIntOrNull() ?: return null,
                rest[3].toIntOrNull() ?: return null,
                rest[19].toLongOrNull() ?: return null,
            )
        }

        /** Proses [root], keturunannya, dan semua yang masih satu sesi dengannya. */
        fun family(root: Int, all: List<ProcessLine>): Set<ProcessLine> {
            val found = all.filterTo(mutableSetOf()) { it.pid == root || it.session == root }
            while (true) {
                val ids = found.mapTo(mutableSetOf()) { it.pid }
                if (!found.addAll(all.filter { it.parent in ids })) return found
            }
        }
    }
}
