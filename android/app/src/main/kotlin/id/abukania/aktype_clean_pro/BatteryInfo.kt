package id.abukania.aktype_clean_pro

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import android.os.SystemClock
import java.io.File

/** Bagian yang bisa diuji tanpa Android. */
object BatteryReading {
    /** Muatan dalam µAh. Sebagian pembuat HP mengisinya dalam mAh. */
    fun counter(raw: Int): Long? = when {
        raw <= 0 || raw == Int.MAX_VALUE -> null
        raw < 20_000 -> raw * 1000L
        else -> raw.toLong()
    }

    /** Android memakai 1000 sebagai contoh bila pembuat HP tidak mengisinya. */
    fun capacity(milliAmpHours: Double?): Long? = milliAmpHours?.toLong()?.takeIf { it > 1000 }
}

/** Keadaan baterai saat ini menurut Android. Yang ditutup HP menjadi null. */
class BatteryInfo(private val context: Context) {
    val store = ChargeStore(PreferenceKeys(context, "baterai"))
    private val manager = context.getSystemService(BatteryManager::class.java)

    fun now(): BatteryLive {
        val state = state()
        fun number(key: String) = state?.getIntExtra(key, -1)?.takeIf { it > 0 }?.toLong()
        val status = state?.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
        val source = state?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0
        // Sesaat setelah dicabut, status bisa masih "diisi".
        val charging = source != 0 && status == BatteryManager.BATTERY_STATUS_CHARGING
        val filling = charging || status == BatteryManager.BATTERY_STATUS_FULL
        val raw = manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW)
        val rule = store.rule.learn(raw, source != 0, filling).also { store.rule = it }
        return BatteryLive(
            percent = percent(state),
            tenthsCelsius = state?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
                ?.takeIf { it > -400 }?.toLong(),
            milliVolts = number(BatteryManager.EXTRA_VOLTAGE),
            milliAmps = rule.milliAmps(raw, source != 0, filling),
            charging = charging,
            plugged = source != 0,
            health = (state?.getIntExtra(BatteryManager.EXTRA_HEALTH, 0) ?: 0).toLong(),
            technology = state?.getStringExtra(BatteryManager.EXTRA_TECHNOLOGY)?.ifBlank { null },
            cycles = (if (Build.VERSION.SDK_INT >= 34) number(BatteryManager.EXTRA_CYCLE_COUNT) else null) ?: cycleFile(),
            source = when (source) {
                BatteryManager.BATTERY_PLUGGED_AC -> PowerSource.AC
                BatteryManager.BATTERY_PLUGGED_USB -> PowerSource.USB
                BatteryManager.BATTERY_PLUGGED_WIRELESS -> PowerSource.WIRELESS
                PLUGGED_DOCK -> PowerSource.DOCK
                else -> null
            },
        )
    }

    /** Null bila persennya tidak terbaca. */
    fun sample(): ChargeSample? {
        val now = now()
        return ChargeSample(
            elapsedMs = SystemClock.elapsedRealtime(), wallMs = System.currentTimeMillis(),
            percent = now.percent ?: return null, plugged = now.plugged, full = now.plugged && !now.charging && now.percent == 100L,
            counterMicroAh = BatteryReading.counter(manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER)),
            milliAmps = now.milliAmps,
        )
    }

    /** Sebagian HP membukanya, sebagian menolak. */
    private fun cycleFile(): Long? = runCatching {
        File("/sys/class/power_supply/battery/cycle_count").readText().trim().toLong()
    }.getOrNull()?.takeIf { it > 0 }

    /** Kapasitas saat baru yang ditulis pembuat HP, dalam mAh. */
    fun designCapacity(): Long? = BatteryReading.capacity(
        runCatching {
            val type = Class.forName("com.android.internal.os.PowerProfile")
            val profile = type.getConstructor(Context::class.java).newInstance(context)
            type.getMethod("getBatteryCapacity").invoke(profile) as? Double
        }.getOrNull(),
    )

    private fun state(): Intent? = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))

    private fun percent(state: Intent?): Long? {
        val level = state?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: return null
        val scale = state.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
        return if (level < 0 || scale <= 0) null else level * 100L / scale
    }

    private companion object {
        /** `BatteryManager.BATTERY_PLUGGED_DOCK`, baru ada di Android 13. */
        const val PLUGGED_DOCK = 8
    }
}
