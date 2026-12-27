package id.abukania.aktype_clean_pro

/** Aturan Mode Gaming tanpa ketergantungan Android. */
object GameRules {
    /**
     * Paket yang kategorinya diperiksa di Google Play pada 2026-12-27. Yang tidak ada di sini
     * tidak ditebak dari namanya; pengguna bisa memilih sendiri.
     */
    private val known: Map<String, GameCategory> = mapOf(
        GameCategory.MOBA to listOf(
            "com.mobile.legends", "com.levelinfinite.sgameGlobal", "com.garena.game.kgid", "com.garena.game.kgth",
            "com.garena.game.kgtw", "com.garena.game.kgvn", "com.ngame.allstar.eu", "com.riotgames.league.wildrift",
            "com.riotgames.league.wildrifttw", "com.riotgames.league.wildriftvn", "jp.pokemon.pokemonunite",
            "com.netease.g78na.gb",
        ),
        // Termasuk battle royale.
        GameCategory.SHOOTER to listOf(
            "com.tencent.ig", "com.pubg.krmobile", "com.pubg.imobile", "com.pubg.newstate", "com.rekoo.pubgm",
            "com.vng.pubgmobile", "com.dts.freefireth", "com.dts.freefiremax", "com.activision.callofduty.shooter",
            "com.garena.game.codm", "com.garena.game.df", "com.proxima.dfm", "com.proximabeta.mf.uamo",
            "com.criticalforceentertainment.criticalops", "com.axlebolt.standoff2", "com.netease.newspike",
            "com.miraclegames.farlight84", "com.epicgames.fortnite", "com.supercell.brawlstars",
        ),
        GameCategory.RACING to listOf(
            "com.gameloft.android.ANMP.GloftA9HM", "com.gameloft.android.ANMP.GloftA8HM", "com.ea.game.nfs14_row",
            "com.carxtech.sr", "com.carxtech.carxdr2", "com.carxtech.rally", "com.fingersoft.hillclimb",
            "com.fingersoft.hcr2", "com.aim.racing", "com.nintendo.zaka",
        ),
        GameCategory.SPORT to listOf(
            "jp.konami.pesam", "com.ea.gp.fifamobile", "com.ea.gp.maddennfl21mobile", "com.firsttouchgames.dls7",
            "com.firsttouchgames.smp", "com.firsttouchgames.story", "com.miniclip.footballstrike",
            "com.miniclip.eightballpool",
        ),
    ).flatMap { (category, names) -> names.map { it to category } }.toMap()

    fun category(packageName: String) = known[packageName] ?: GameCategory.NONE

    /** Hanya titik awal. Tidak berarti kategorinya membuat game lebih cepat. */
    fun startingScale(category: GameCategory): Long = when (category) {
        GameCategory.SHOOTER -> 80
        GameCategory.RACING, GameCategory.SPORT -> 90
        GameCategory.MOBA, GameCategory.NONE -> 100
    }

    /** Dijaga sejak awal bila terpasang, selain telepon dan SMS bawaan. */
    val keptFromStart = listOf(
        "com.whatsapp", "com.whatsapp.w4b", "org.telegram.messenger", "com.facebook.orca",
        "jp.naver.line.android", "org.thoughtcrime.securesms", "com.discord", "com.google.android.gm",
    )

    /**
     * Aplikasi yang boleh ditutup. [ordinary] berisi aplikasi yang bukan bawaan HP. Yang sedang
     * dipakai, memutar musik, atau punya layanan depan selalu di bawah [BACKGROUND].
     */
    fun closable(
        running: List<RunningProcess>,
        user: Int,
        ordinary: Set<String>,
        protected: Set<String>,
    ): List<String> {
        val own = running.filter { it.uid / PER_USER == user }
        val busy = own.filter { process -> process.importance < BACKGROUND || process.packages.any { it in protected } }
            .flatMapTo(HashSet()) { it.packages }
        return own.flatMap { it.packages }.distinct().filter { it in ordinary && it !in protected && it !in busy }
    }

    private val makers = listOf("com.samsung.", "com.sec.")

    /** Yang bertanda tangan sama dengan Android, atau buatan pembuat HP, mengatur HP-nya sendiri. */
    fun isOrdinary(packageName: String, system: Boolean, platformSigned: Boolean) =
        !system && !platformSigned && makers.none(packageName::startsWith)

    /** Pemberitahuan sistem, seperti "tampil di atas aplikasi lain", bukan pesan untuk pemain. */
    fun isMessage(packageName: String, own: String) = packageName != own && packageName != "android"

    private const val PER_USER = 100_000

    /** `RunningAppProcessInfo.IMPORTANCE_SERVICE`. */
    private const val BACKGROUND = 300
}

/** [ordinary] bukan bawaan HP; [protected] tidak boleh ditutup. */
class GameGuard(val ordinary: Set<String>, val protected: Set<String>)

/** Mengikuti kejadian activity, supaya layar terbagi dan pindah layar di dalam game terhitung benar. */
class FrontApps {
    private val resumed = LinkedHashSet<Pair<String, String?>>()

    fun add(event: Int, packageName: String, activity: String?) {
        when (event) {
            RESUMED -> resumed += packageName to activity
            PAUSED, STOPPED -> resumed -= packageName to activity
        }
    }

    operator fun contains(packageName: String) = resumed.any { it.first == packageName }

    /** Nilai `UsageEvents.Event`. */
    companion object {
        const val RESUMED = 1
        const val PAUSED = 2
        const val STOPPED = 23
    }
}

/** Cara menampilkan hasil saat sesi berakhir. */
enum class ResultView {
    IN_APP, OPEN, NOTIFY;

    companion object {
        /** Aplikasi lain yang sedang dipakai tidak pernah ditimpa. */
        fun of(visible: Boolean, atHome: Boolean, mayOpen: Boolean) = when {
            visible -> IN_APP
            atHome && mayOpen -> OPEN
            else -> NOTIFY
        }
    }
}

/** Titik grafik, digabung bila sesinya panjang. */
class FpsPoints private constructor(val fps: List<Double?>, val pointMs: Long) {
    companion object {
        private const val MAX = 60

        fun of(buckets: List<FrameSample?>, bucketMs: Long): FpsPoints {
            val size = maxOf(1, (buckets.size + MAX - 1) / MAX)
            return FpsPoints(buckets.chunked(size) { it.filterNotNull().sum()?.fps }, bucketMs * size)
        }
    }
}

fun List<FrameSample>.sum(): FrameSample? =
    if (isEmpty()) null else FrameSample(sumOf { it.frames }, sumOf { it.spanNs })
