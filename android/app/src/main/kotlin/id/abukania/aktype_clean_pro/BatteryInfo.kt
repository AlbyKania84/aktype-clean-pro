package id.abukania.aktype_clean_pro

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import kotlin.math.abs

/** Bagian yang bisa diuji tanpa Android. */
object BatteryReading {
    // Arus HP tidak pernah mencapai 10 A, dan arus saat layar menyala selalu di atas 10 mA,
    // jadi besarnya angka cukup untuk membedakan mA dan µA.
    private const val MICRO_FROM = 10_000L

    /** Pembuat HP berbeda soal satuan dan tanda; arahnya diambil dari status pengisian. */
    fun milliAmps(raw: Int, charging: Boolean): Long? {
        if (raw == 0 || raw == Int.MIN_VALUE || raw == Int.MAX_VALUE) return null
        val size = abs(raw.toLong())
        val milli = if (size >= MICRO_FROM) size / 1000 else size
        return if (charging) milli else -milli
    }

    /** Android memakai 1000 sebagai contoh bila pembuat HP tidak mengisinya. */
    fun capacity(milliAmpHours: Double?): Long? = milliAmpHours?.toLong()?.takeIf { it > 1000 }
}

/** Keadaan baterai saat ini menurut Android. Yang ditutup HP menjadi null. */
class BatteryInfo(private val context: Context) {
    private val manager = context.getSystemService(BatteryManager::class.java)

    fun now(): BatteryLive {
        val state = state()
        fun number(key: String) = state?.getIntExtra(key, -1)?.takeIf { it > 0 }?.toLong()
        val status = state?.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
        val charging = status == BatteryManager.BATTERY_STATUS_CHARGING
        return BatteryLive(
            percent = percent(state),
            tenthsCelsius = state?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
                ?.takeIf { it > -400 }?.toLong(),
            milliVolts = number(BatteryManager.EXTRA_VOLTAGE),
            milliAmps = BatteryReading.milliAmps(
                manager.getIntProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW),
                charging || status == BatteryManager.BATTERY_STATUS_FULL,
            ),
            charging = charging,
            plugged = (state?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0,
            health = (state?.getIntExtra(BatteryManager.EXTRA_HEALTH, 0) ?: 0).toLong(),
            technology = state?.getStringExtra(BatteryManager.EXTRA_TECHNOLOGY)?.ifBlank { null },
            cycles = if (Build.VERSION.SDK_INT >= 34) number(BatteryManager.EXTRA_CYCLE_COUNT) else null,
        )
    }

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
}
