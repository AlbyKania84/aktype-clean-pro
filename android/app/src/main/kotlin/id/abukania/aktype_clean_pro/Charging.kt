package id.abukania.aktype_clean_pro

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/** Sesi pengisian dan setelan baterai. Hanya di HP ini, tidak ikut cadangan. */
class ChargeStore(private val keys: KeyStore) {
    var rule: CurrentRule
        get() = CurrentRule.parse(keys["arus"])
        set(value) {
            if (value != rule) keys.put("arus", value.line())
        }

    /** Kapasitas saat baru yang diisi pengguna. */
    var design: Long?
        get() = keys["kapasitas"]?.toLongOrNull()?.takeIf { it in DESIGN }
        set(value) {
            keys.put("kapasitas", value?.takeIf { it in DESIGN }?.toString())
        }

    val runs: List<ChargeRun>
        get() = try {
            val saved = JSONArray(keys["sesi"] ?: "[]")
            List(saved.length()) { saved.getJSONObject(it) }.map { run ->
                ChargeRun(
                    run.getLong("selesai"), run.getLong("dari"), run.getLong("sampai"), run.getLong("mah"),
                    if (run.getString("cara") == ChargeMethod.COUNTER.name) ChargeMethod.COUNTER else ChargeMethod.CURRENT,
                )
            }.filter { it.toPercent > it.fromPercent }
        } catch (_: JSONException) {
            emptyList()
        }

    fun begin() {
        keys.put("berjalan", "1")
        keys.put("masalah", null)
    }

    fun finish(end: ChargeEnd) {
        end.run?.let { save(runs + it) }
        keys.put("masalah", end.problem)
        keys.put("berjalan", null)
    }

    /** Setelan kapasitas dan arus tetap ada. */
    fun clear() {
        keys.put("sesi", null)
        keys.put("masalah", null)
    }

    fun health(running: ChargeRunning?, factory: Long?): BatteryHealth {
        if (running == null && keys["berjalan"] != null) {
            finish(ChargeEnd(null, "Pengukuran terakhir terputus karena aplikasi ini atau HP dimatikan."))
        }
        val capacity = design ?: factory
        val stats = ChargeStats(runs, capacity)
        return BatteryHealth(
            designMah = capacity, designChosen = design != null, capacityMah = stats.capacityMah,
            valid = stats.valid, discarded = stats.discarded, runs = stats.used,
            running = running, problem = keys["masalah"],
        )
    }

    private fun save(runs: List<ChargeRun>) {
        val saved = JSONArray()
        for (run in runs.sortedBy { it.endedMs }.takeLast(KEPT)) {
            saved.put(
                JSONObject().put("selesai", run.endedMs).put("dari", run.fromPercent).put("sampai", run.toPercent)
                    .put("mah", run.milliAmpHours).put("cara", run.method.name),
            )
        }
        keys.put("sesi", saved.toString())
    }

    companion object {
        private const val KEPT = 50
        val DESIGN = 500L..30_000L
    }
}

/** Pengukuran yang sedang berjalan, dipakai bersama oleh layar aplikasi dan [ChargeService]. */
class Charging private constructor(private val context: Context) {
    val battery = BatteryInfo(context)
    private val store get() = battery.store
    private val factory by lazy { battery.designCapacity() }
    private var ending = false

    @Volatile var running: ChargeRunning? = null
        private set

    fun health() = store.health(running, factory)

    fun setDesign(milliAmpHours: Long?): BatteryHealth {
        store.design = milliAmpHours
        return health()
    }

    fun clear(): BatteryHealth {
        store.clear()
        return health()
    }

    /** Null bila mulai. [activity] harus sedang tampil, supaya layanan boleh dijalankan. */
    fun start(activity: Context): String? {
        if (running != null) return "Pengukuran sudah berjalan"
        val now = battery.now()
        val percent = now.percent ?: return "Persen baterai tidak dibuka oleh HP ini"
        if (!now.plugged) return "Sambungkan pengisi daya dulu"
        if (percent > MOST) return "Baterai sudah $percent%. Mulai saat masih $MOST% atau kurang."
        ending = false
        running = ChargeRunning(percent, percent)
        store.begin()
        activity.startForegroundService(Intent(activity, ChargeService::class.java))
        return null
    }

    fun stop() {
        ending = true
    }

    /** Selesai saat dicabut, penuh, atau dihentikan. */
    suspend fun measure(onPercent: () -> Unit) {
        val meter = ChargeMeter()
        try {
            while (true) {
                val sample = battery.sample()
                val end = sample?.let(meter::add) ?: if (ending) meter.finish() else null
                if (end != null) {
                    store.finish(end)
                    return
                }
                val before = running
                if (sample != null && before != null && sample.percent != before.percent) {
                    running = ChargeRunning(before.fromPercent, sample.percent)
                    onPercent()
                }
                repeat((EVERY_MS / 1_000).toInt()) { if (!ending) delay(1_000) }
            }
        } finally {
            running = null
        }
    }

    companion object {
        private const val EVERY_MS = 5_000L

        /** Di atas ini 40 persen tidak mungkin tercapai. */
        private const val MOST = 58L

        @SuppressLint("StaticFieldLeak") // Hanya menyimpan konteks aplikasi.
        @Volatile private var shared: Charging? = null

        fun of(context: Context): Charging = shared ?: synchronized(this) {
            shared ?: Charging(context.applicationContext).also { shared = it }
        }
    }
}

/** Menjaga pengukuran tetap hidup selama mengisi, walau layar mati. */
class ChargeService : Service() {
    private val charging by lazy { Charging.of(this) }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var awake: PowerManager.WakeLock? = null
    private var started = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_END) charging.stop()
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(ID, notice(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(ID, notice())
        }
        if (charging.running == null) {
            finish()
        } else if (!started) {
            started = true
            // Hanya selama tersambung ke pengisi daya, dan ada batasnya bila sesuatu macet.
            awake = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "$packageName:ukur").also { it.acquire(LIMIT_MS) }
            scope.launch {
                charging.measure { getSystemService(NotificationManager::class.java).notify(ID, notice()) }
                finish()
            }
        }
        return START_NOT_STICKY
    }

    private fun finish() {
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun notice(): Notification {
        getSystemService(NotificationManager::class.java)
            .createNotificationChannel(NotificationChannel(CHANNEL, "Mengukur baterai", NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(
            this, 3,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val end = PendingIntent.getService(
            this, 4, Intent(this, ChargeService::class.java).setAction(ACTION_END), PendingIntent.FLAG_IMMUTABLE,
        )
        val now = charging.running
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Mengukur baterai")
            .setContentText(if (now == null) "" else "Dari ${now.fromPercent}% ke ${now.percent}%. Biarkan tersambung ke pengisi daya.")
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(
                Notification.Action.Builder(Icon.createWithResource(this, R.drawable.ic_notification), "Hentikan", end).build(),
            )
            .build()
    }

    override fun onDestroy() {
        scope.cancel()
        awake?.takeIf { it.isHeld }?.release()
        super.onDestroy()
    }

    private companion object {
        const val ACTION_END = "selesai"
        const val CHANNEL = "ukur_baterai"
        const val ID = 43
        const val LIMIT_MS = 12 * 3_600_000L
    }
}
