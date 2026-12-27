package id.abukania.aktype_clean_pro

/** Keadaan sebelum dicegah menyala. Null berarti tidak terbaca, jadi tidak diubah dan tidak dikembalikan. */
data class PriorStart(val maker: Boolean?, val background: Boolean?, val bucket: Int?) {
    fun line() = listOf(maker?.let(::flag), background?.let(::flag), bucket).joinToString(",") { "${it ?: ""}" }

    private fun flag(on: Boolean) = if (on) 1 else 0

    companion object {
        fun parse(line: String): PriorStart? {
            val f = line.split(',').map { it.toIntOrNull() }
            return if (f.size == 3) PriorStart(f[0]?.let { it == 1 }, f[1]?.let { it == 1 }, f[2]) else null
        }
    }
}

/** Menghentikan aplikasi dan mencegahnya menyala lagi. Satu kali percobaan, tanpa mengulang terus. */
class StayStopped(private val shell: ShellOperations, private val user: Int, private val pause: (Long) -> Unit) {
    private fun starts(packageName: String, uid: Int): List<Boolean?> {
        val row = shell.startStates(user, listOf("$packageName\t$uid")).firstOrNull()?.split('\t')
        return listOf(1, 2).map { row?.getOrNull(it)?.toIntOrNull()?.let(PhoneShell::isAllowed) }
    }

    fun prior(packageName: String, uid: Int, hasMaker: Boolean): PriorStart {
        val (maker, background) = starts(packageName, uid)
        return PriorStart(maker.takeIf { hasMaker }, background, shell.standby(user, packageName).takeIf { it > 0 })
    }

    /** Bagian yang tidak berlaku, dalam kalimat untuk pengguna. */
    fun prevent(packageName: String, uid: Int, prior: PriorStart): List<String> = buildList {
        if (prior.maker == true) step("Autostart belum mati", shell.setStart(user, packageName, uid, true, false))
        if (prior.background == null) {
            add("Latar belakangnya tidak bisa dibatasi")
        } else if (prior.background) {
            step("Latar belakangnya belum dibatasi", shell.setStart(user, packageName, uid, false, false))
        }
        if (prior.bucket == null) {
            add("Prioritasnya tidak bisa diturunkan")
        } else if (prior.bucket != RESTRICTED) {
            step("Prioritasnya belum turun", shell.setStandby(user, packageName, uid, RESTRICTED))
        }
    }

    /** Kosong bila semuanya terbukti kembali. */
    fun undo(packageName: String, uid: Int, prior: PriorStart): List<String> = buildList {
        if (prior.maker == true) step("Autostart belum kembali", shell.setStart(user, packageName, uid, true, true))
        if (prior.background == true) {
            step("Latar belakangnya belum kembali", shell.setStart(user, packageName, uid, false, true))
        }
        val bucket = prior.bucket
        if (bucket != null && bucket != RESTRICTED) {
            // Yang tadinya dikecualikan Android tidak bisa disetel langsung; paling dekat adalah aktif.
            step("Prioritasnya belum kembali", shell.setStandby(user, packageName, uid, bucket.coerceAtLeast(ACTIVE)))
        }
    }

    private fun MutableList<String>.step(what: String, reply: String) {
        if (reply.isNotEmpty()) add("$what\t$reply")
    }

    /** Kosong bila berhenti dan tetap berhenti beberapa detik kemudian. */
    fun stop(packageName: String, uid: Int): String {
        val reply = shell.stopApp(user, packageName, uid)
        if (reply.isNotEmpty()) return reply
        pause(WATCH_MS)
        val back = shell.runningApps().mapNotNull(RunningProcess::parse).any { it.uid == uid && packageName in it.packages }
        return if (back) PhoneShell.RESTARTED else ""
    }

    companion object {
        const val ACTIVE = 10
        const val RESTRICTED = 45
        const val WATCH_MS = 4_000L
    }
}
