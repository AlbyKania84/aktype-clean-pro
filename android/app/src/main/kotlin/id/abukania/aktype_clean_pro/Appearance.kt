package id.abukania.aktype_clean_pro

import android.app.Activity
import android.content.Context
import android.content.res.Configuration
import android.graphics.drawable.ColorDrawable
import android.os.Build

/** Warna untuk layar yang digambar tanpa Flutter. Nilainya sama dengan theme.dart. */
enum class Shade(
    val ink: Int, val text: Int, val soft: Int, val edge: Int, val idle: Int, val cyan: Int, val orange: Int, val light: Boolean,
) {
    DARK(
        0xFF04060C.toInt(), 0xFFF3F7FF.toInt(), 0xFFC3CDE0.toInt(), 0xFF26304A.toInt(), 0xFF26304A.toInt(),
        0xFF1FF2D5.toInt(), 0xFFFF7A2F.toInt(), false,
    ),
    AMOLED(
        0xFF000000.toInt(), 0xFFF3F7FF.toInt(), 0xFFC3CDE0.toInt(), 0xFF5F6F99.toInt(), 0xFF3A486B.toInt(),
        0xFF1FF2D5.toInt(), 0xFFFF7A2F.toInt(), false,
    ),
    LIGHT(
        0xFFF4F7FC.toInt(), 0xFF0B1220.toInt(), 0xFF46536B.toInt(), 0xFF7C8AA8.toInt(), 0xFFD5DDEB.toInt(),
        0xFF007A6B.toInt(), 0xFFB34700.toInt(), true,
    ),
}

object LookRules {
    fun shade(look: Look, night: Boolean): Shade = when (look.theme) {
        AppTheme.DARK -> Shade.DARK
        AppTheme.AMOLED -> Shade.AMOLED
        AppTheme.LIGHT -> Shade.LIGHT
        AppTheme.PHONE -> if (!night) Shade.LIGHT else if (look.amoledAtNight) Shade.AMOLED else Shade.DARK
    }

    /** Nama yang tidak dikenal, misalnya dari versi lebih baru, kembali ke bawaan. */
    fun read(theme: String?, amoledAtNight: Boolean, effect: String?) = Look(
        theme = AppTheme.entries.firstOrNull { it.name == theme } ?: AppTheme.DARK,
        amoledAtNight = amoledAtNight,
        effect = HoldEffect.entries.firstOrNull { it.name == effect } ?: HoldEffect.COLLAPSE,
    )

    /** Android memakai tema ini untuk layar awal sebelum aplikasi sempat berjalan. */
    fun launch(look: Look): Int = when (look.theme) {
        AppTheme.DARK -> R.style.LaunchTheme
        AppTheme.AMOLED -> R.style.LaunchAmoled
        AppTheme.LIGHT -> R.style.LaunchLight
        AppTheme.PHONE -> if (look.amoledAtNight) R.style.LaunchPhoneAmoled else R.style.LaunchPhone
    }
}

class Appearance(private val context: Context) {
    private val store = context.getSharedPreferences("tampilan", Context.MODE_PRIVATE)

    var look: Look
        get() = LookRules.read(store.getString(THEME, null), store.getBoolean(NIGHT, false), store.getString(EFFECT, null))
        set(value) = store.edit()
            .putString(THEME, value.theme.name)
            .putBoolean(NIGHT, value.amoledAtNight)
            .putString(EFFECT, value.effect.name)
            .apply()

    val shade: Shade
        get() {
            val mode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
            return LookRules.shade(look, mode == Configuration.UI_MODE_NIGHT_YES)
        }

    /** Android 11 tidak bisa mengganti layar awalnya, jadi di sana tetap gelap sesaat. */
    fun applyTo(activity: Activity) {
        activity.window.setBackgroundDrawable(ColorDrawable(shade.ink))
        if (Build.VERSION.SDK_INT >= 31) activity.splashScreen.setSplashScreenTheme(LookRules.launch(look))
    }

    private companion object {
        const val THEME = "tema"
        const val NIGHT = "amoled_saat_gelap"
        const val EFFECT = "efek"
    }
}
