package id.abukania.aktype_clean_pro

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import java.io.IOException
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.ServerSocket
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.firstOrNull
import kotlinx.coroutines.launch
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.withTimeoutOrNull

/** Mencari port ADB lewat mDNS. HP lain di Wi-Fi yang sama diabaikan. */
class AdbFinder(context: Context) {
    private val nsd = context.getSystemService(NsdManager::class.java)

    suspend fun first(type: String, timeoutMs: Long): Int? =
        withTimeoutOrNull(timeoutMs) { ports(type).firstOrNull() }

    fun ports(type: String): Flow<Int> = callbackFlow {
        val found = Channel<NsdServiceInfo>(Channel.UNLIMITED)
        val listener = object : NsdManager.DiscoveryListener {
            override fun onServiceFound(service: NsdServiceInfo) {
                found.trySend(service)
            }

            override fun onServiceLost(service: NsdServiceInfo) = Unit
            override fun onDiscoveryStarted(serviceType: String) = Unit
            override fun onDiscoveryStopped(serviceType: String) = Unit
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) = Unit
            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                close()
            }
        }
        nsd.discoverServices(type, NsdManager.PROTOCOL_DNS_SD, listener)
        launch {
            // Satu per satu: Android lama menolak dua pencarian alamat sekaligus.
            for (service in found) {
                val resolved = resolve(service) ?: continue
                @Suppress("DEPRECATION")
                val host = resolved.host ?: continue
                if (isThisPhone(host) && isInUse(resolved.port)) trySend(resolved.port)
            }
        }
        awaitClose { runCatching { nsd.stopServiceDiscovery(listener) } }
    }

    private suspend fun resolve(service: NsdServiceInfo): NsdServiceInfo? {
        val answer = CompletableDeferred<NsdServiceInfo?>()
        @Suppress("DEPRECATION")
        nsd.resolveService(service, object : NsdManager.ResolveListener {
            override fun onResolveFailed(info: NsdServiceInfo, errorCode: Int) {
                answer.complete(null)
            }

            override fun onServiceResolved(info: NsdServiceInfo) {
                answer.complete(info)
            }
        })
        return withTimeoutOrNull(3_000) { answer.await() }
    }

    private fun isThisPhone(host: InetAddress) = NetworkInterface.getNetworkInterfaces().asSequence()
        .flatMap { it.inetAddresses.asSequence() }
        .any { it.hostAddress?.substringBefore('%') == host.hostAddress?.substringBefore('%') }

    private fun isInUse(port: Int) = try {
        ServerSocket().use { it.bind(InetSocketAddress(Loopback.HOST, port), 1) }
        false
    } catch (_: IOException) {
        true
    }

    companion object {
        const val CONNECT = "_adb-tls-connect._tcp"
        const val PAIRING = "_adb-tls-pairing._tcp"
    }
}
