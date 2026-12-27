package id.abukania.aktype_clean_pro

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.drawable.ColorDrawable
import android.hardware.biometrics.BiometricManager.Authenticators
import android.hardware.biometrics.BiometricPrompt
import android.os.Bundle
import android.os.CancellationSignal

/** Meminta pola, sidik jari, atau kunci layar HP sebelum pengaturan kunci diubah. */
open class LockActivity : Activity() {
    protected val locks by lazy { Locks.of(this) }
    protected var panel: LockPanel? = null
    private var prompt: CancellationSignal? = null
    private var atFocus: (() -> Unit)? = null

    /** Sidik jari diminta setelah layarnya di depan. Lebih awal, sebagian HP langsung membatalkannya. */
    protected fun whenFocused(act: () -> Unit) {
        if (hasWindowFocus()) act() else atFocus = act
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) atFocus?.let {
            atFocus = null
            it()
        }
    }

    private val ask get() = LockAsk.entries.getOrNull(intent.getIntExtra(ASK, 0)) ?: LockAsk.VERIFY

    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        // LockPanel memberi jarak sendiri dari bilah HP.
        window.setDecorFitsSystemWindows(false)
        window.setBackgroundDrawable(ColorDrawable(Appearance(this).shade.ink))
        build()
    }

    protected open fun build() = when (ask) {
        LockAsk.VERIFY -> verify()
        LockAsk.CREATE -> if (locks.mayChange) create() else finish()
        LockAsk.RESET -> reset()
    }

    private fun verify() {
        val fingerprint = { askFingerprint("Buka pengaturan kunci", ::passed) }.takeIf { locks.useFingerprint && locks.fingerprintReady }
        show(
            LockPanel(this, locks, false, "Kunci aplikasi", null, ::passed, ::finish, fingerprint, "Lupa pola" to ::reset),
        )
        fingerprint?.let(::whenFocused)
    }

    private fun create() = show(LockPanel(this, locks, true, "Pola baru", null, ::passed, ::finish))

    /** Pola yang lupa diganti setelah kunci layar HP dibuka. Pola lama tetap berlaku sampai yang baru jadi. */
    private fun reset() {
        if (!locks.phoneSecure) {
            panel?.say("HP ini tidak punya kunci layar, jadi polanya tidak bisa diganti dari sini", wrong = true)
            if (panel == null) finish()
            return
        }
        prompt?.cancel()
        val asking = CancellationSignal().also { prompt = it }
        BiometricPrompt.Builder(this)
            .setTitle("Ganti pola")
            .setSubtitle("Buka dengan kunci layar HP Anda")
            .setAllowedAuthenticators(Authenticators.DEVICE_CREDENTIAL)
            .build()
            .authenticate(asking, mainExecutor, answer(ifFailed = { if (panel == null) finish() }) {
                locks.allowChanges()
                create()
            })
    }

    private fun passed() {
        locks.allowChanges()
        setResult(RESULT_OK)
        finish()
    }

    protected fun show(next: LockPanel) {
        panel = next
        setContentView(next)
    }

    protected fun askFingerprint(title: String, then: () -> Unit) {
        prompt?.cancel()
        val asking = CancellationSignal().also { prompt = it }
        BiometricPrompt.Builder(this)
            .setTitle(title)
            .setAllowedAuthenticators(Authenticators.BIOMETRIC_WEAK)
            .setConfirmationRequired(false)
            .setNegativeButton("Pakai pola", mainExecutor) { _, _ -> }
            .build()
            .authenticate(asking, mainExecutor, answer(then = then))
    }

    private fun answer(ifFailed: () -> Unit = {}, then: () -> Unit) = object : BiometricPrompt.AuthenticationCallback() {
        override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult?) = then()

        override fun onAuthenticationError(code: Int, text: CharSequence?) {
            // Dibatalkan pengguna atau sistem bukan kesalahan yang perlu ditampilkan.
            if (code !in setOf(QUIET_CANCEL, QUIET_USER, QUIET_NEGATIVE)) panel?.say("$text", wrong = true)
            ifFailed()
        }
    }

    override fun onDestroy() {
        prompt?.cancel()
        super.onDestroy()
    }

    companion object {
        const val ASK = "minta"
        private const val QUIET_CANCEL = 5
        private const val QUIET_USER = 10
        private const val QUIET_NEGATIVE = 13

        fun ask(context: Context, what: LockAsk) =
            Intent(context, LockActivity::class.java).putExtra(ASK, what.ordinal)
    }
}

/** Layar kunci di atas aplikasi yang dikunci. Dibutuhkan karena sidik jari tidak bisa dibaca dari lapisan. */
class LockOverActivity : LockActivity() {
    private val app get() = intent.getStringExtra(APP)

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        build()
    }

    override fun build() {
        val name = app ?: return finish()
        val open = {
            locks.session.open(name)
            finish()
        }
        val fingerprint = { askFingerprint("Buka ${LockScreens.label(this, name)}", open) }
        show(LockScreens.panel(this, locks, name, open, ::leave, fingerprint))
        whenFocused(fingerprint)
    }

    private fun leave() {
        LockScreens.home(this)
        finish()
    }

    @Deprecated("Dipakai sebelum Android 13")
    override fun onBackPressed() = leave()

    override fun onResume() {
        super.onResume()
        locks.shownFor = app
    }

    override fun onStop() {
        locks.shownFor = null
        super.onStop()
        finish()
    }

    companion object {
        private const val APP = "aplikasi"

        fun over(context: Context, packageName: String): Intent = Intent(context, LockOverActivity::class.java)
            .putExtra(APP, packageName)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
    }
}

object LockScreens {
    fun label(context: Context, packageName: String): String = runCatching {
        val packages = context.packageManager
        AppReading.label(packages, packages.getApplicationInfo(packageName, 0))
    }.getOrDefault(packageName)

    fun panel(
        context: Context, locks: Locks, packageName: String, open: () -> Unit, leave: () -> Unit, fingerprint: (() -> Unit)?,
    ) = LockPanel(
        context, locks, false, label(context, packageName),
        runCatching { context.packageManager.getApplicationIcon(packageName) }.getOrNull(),
        open, leave, fingerprint,
        // Aplikasi ini tidak pernah dikunci, jadi selalu bisa dipakai untuk memulihkan.
        "Lupa pola? Buka Aktype Clean Pro" to {
            runCatching {
                context.startActivity(
                    Intent(context, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                )
            }
        },
    )

    fun home(context: Context) {
        runCatching {
            context.startActivity(
                Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }
}
