package id.abukania.aktype_clean_pro

import android.content.ComponentName
import android.content.Context
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.os.IBinder
import java.io.IOException
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import rikka.shizuku.Shizuku

class ShizukuGateway(private val context: Context) : ShellExecutor {
    override val isConfigured get() = isGranted

    val isInstalled: Boolean
        get() = try {
            context.packageManager.getPackageInfo(MANAGER_PACKAGE, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }

    val isRunning: Boolean
        get() = Shizuku.pingBinder()

    val isGranted: Boolean
        get() = try {
            isRunning && !Shizuku.isPreV11() &&
                Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
        } catch (_: RuntimeException) {
            false // Layanan mati di antara dua panggilan.
        }

    private var waitedForBinder = false

    /** Shizuku mengirim sambungannya sesaat setelah aplikasi dibuka, jadi ditunggu sekali. */
    suspend fun awaitFirstBinder() {
        if (waitedForBinder || isRunning || !isInstalled) return
        waitedForBinder = true
        withTimeoutOrNull(FIRST_BINDER_MS) {
            suspendCancellableCoroutine<Unit> { continuation ->
                val listener = object : Shizuku.OnBinderReceivedListener {
                    override fun onBinderReceived() {
                        Shizuku.removeBinderReceivedListener(this)
                        if (continuation.isActive) continuation.resume(Unit)
                    }
                }
                continuation.invokeOnCancellation { Shizuku.removeBinderReceivedListener(listener) }
                Shizuku.addBinderReceivedListenerSticky(listener)
            }
        }
    }

    suspend fun requestPermission(): Boolean {
        if (isGranted) return true
        if (!isRunning || Shizuku.isPreV11()) return false
        return suspendCancellableCoroutine { continuation ->
            val listener = object : Shizuku.OnRequestPermissionResultListener {
                override fun onRequestPermissionResult(requestCode: Int, grantResult: Int) {
                    if (requestCode != REQUEST_CODE) return
                    Shizuku.removeRequestPermissionResultListener(this)
                    if (continuation.isActive) {
                        continuation.resume(grantResult == PackageManager.PERMISSION_GRANTED)
                    }
                }
            }
            continuation.invokeOnCancellation {
                Shizuku.removeRequestPermissionResultListener(listener)
            }
            Shizuku.addRequestPermissionResultListener(listener)
            Shizuku.requestPermission(REQUEST_CODE)
        }
    }

    private var cleaner: IBinder? = null

    override suspend fun connect(mayEnable: Boolean): ShellOperations {
        val binder = cleaner?.takeIf { it.pingBinder() }
            ?: withTimeoutOrNull(BIND_TIMEOUT_MS) { bind() }
            ?: withTimeoutOrNull(BIND_TIMEOUT_MS) { bind() }
            ?: throw IOException("Layanan Shizuku tidak merespons")
        cleaner = binder
        return ShizukuOperations(IShellCleaner.Stub.asInterface(binder))
    }

    // Sambungan sengaja tidak dilepas di antara dua pemakaian. Shizuku menyimpan satu
    // sambungan per tag, jadi kabar matinya layanan lama bisa menghapus sambungan baru
    // yang dibuka tepat sesudahnya. Karena daemon(false), layanan berhenti bersama aplikasi.
    private suspend fun bind(): IBinder {
        val args = Shizuku.UserServiceArgs(
            ComponentName(context.packageName, ShellCleaner::class.java.name),
        )
            .daemon(false)
            .tag("cleaner")
            .processNameSuffix("cleaner")
            .debuggable(BuildConfig.DEBUG)
            .version(BuildConfig.VERSION_CODE)

        return suspendCancellableCoroutine { continuation ->
            val connection = object : ServiceConnection {
                override fun onServiceConnected(name: ComponentName, service: IBinder) {
                    if (continuation.isActive) continuation.resume(service)
                }

                override fun onServiceDisconnected(name: ComponentName) = Unit
            }
            continuation.invokeOnCancellation {
                runCatching { Shizuku.unbindUserService(args, connection, true) }
            }
            try {
                Shizuku.bindUserService(args, connection)
            } catch (e: RuntimeException) {
                // Shizuku mati tepat sebelum disambung.
                if (continuation.isActive) continuation.resumeWithException(IOException("Shizuku tidak berjalan", e))
            }
        }
    }

    companion object {
        // Shizuku Next memakai nama paket yang sama dengan Shizuku asli.
        const val MANAGER_PACKAGE = "moe.shizuku.privileged.api"
        private const val REQUEST_CODE = 4107
        private const val BIND_TIMEOUT_MS = 8_000L
        private const val FIRST_BINDER_MS = 1_500L
    }
}
