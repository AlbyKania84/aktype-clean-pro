package id.abukania.aktype_clean_pro

import android.content.Context
import android.os.Build
import io.github.muntashirakon.adb.AbsAdbConnectionManager
import io.github.muntashirakon.adb.AdbAuthenticationFailedException
import io.github.muntashirakon.adb.AdbPairingRequiredException
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.net.ConnectException
import java.security.KeyFactory
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.PrivateKey
import java.security.Signature
import java.security.cert.Certificate
import java.security.cert.CertificateFactory
import java.security.cert.X509Certificate
import java.security.spec.PKCS8EncodedKeySpec
import java.util.concurrent.TimeUnit

/** ADB di aplikasi ini hanya boleh menuju HP ini sendiri. */
object Loopback {
    const val HOST = "127.0.0.1"

    fun check(host: String) = require(host == HOST) { "Hanya sambungan ke HP ini yang diizinkan" }
    fun checkPort(port: Int) = require(port in 1..65535) { "Port harus antara 1 dan 65535" }
}

/** Kunci ADB milik aplikasi ini, hanya di penyimpanan privat yang tidak ikut dicadangkan. */
private class AdbKeys(context: Context) {
    private val keyFile = File(context.noBackupFilesDir, "adb_kunci.der")
    private val certificateFile = File(context.noBackupFilesDir, "adb_sertifikat.der")
    val privateKey: PrivateKey
    val certificate: X509Certificate

    init {
        if (!keyFile.exists() || !certificateFile.exists()) {
            val pair = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }.generateKeyPair()
            keyFile.writeBytes(pair.private.encoded)
            certificateFile.writeBytes(SelfSigned.certificate(pair, "Aktype Clean Pro"))
        }
        privateKey = KeyFactory.getInstance("RSA").generatePrivate(PKCS8EncodedKeySpec(keyFile.readBytes()))
        certificate = SelfSigned.parse(certificateFile.readBytes())
    }
}

/** Sertifikat X.509 sederhana. ADB hanya mengambil kunci publiknya. */
object SelfSigned {
    fun parse(der: ByteArray) = CertificateFactory.getInstance("X.509")
        .generateCertificate(ByteArrayInputStream(der)) as X509Certificate

    fun certificate(pair: KeyPair, name: String): ByteArray {
        val algorithm = tag(0x30, hex("06092A864886F70D01010B0500")) // sha256WithRSAEncryption
        val subject = tag(0x30, tag(0x31, tag(0x30, hex("0603550403") + tag(0x0C, name.toByteArray()))))
        val validity = tag(0x30, utc("200101000000Z") + utc("491231235959Z"))
        val body = tag(
            0x30,
            tag(0xA0, hex("020102")) + hex("020101") + algorithm + subject + validity + subject + pair.public.encoded,
        )
        val signature = Signature.getInstance("SHA256withRSA").run {
            initSign(pair.private)
            update(body)
            sign()
        }
        return tag(0x30, body + algorithm + tag(0x03, byteArrayOf(0) + signature))
    }

    private fun utc(time: String) = tag(0x17, time.toByteArray())
    private fun hex(text: String) = text.chunked(2).map { it.toInt(16).toByte() }.toByteArray()

    private fun tag(type: Int, content: ByteArray): ByteArray {
        val out = ByteArrayOutputStream()
        out.write(type)
        if (content.size < 128) {
            out.write(content.size)
        } else {
            val size = content.size.toBigInteger().toByteArray().dropWhile { it == 0.toByte() }.toByteArray()
            out.write(0x80 or size.size)
            out.write(size)
        }
        out.write(content)
        return out.toByteArray()
    }
}

/** Klien ADB yang menolak semua alamat selain 127.0.0.1. */
class LoopbackManager(
    private val key: PrivateKey,
    private val ownCertificate: Certificate,
) : AbsAdbConnectionManager() {
    init {
        setApi(Build.VERSION.SDK_INT)
        setTimeout(8, TimeUnit.SECONDS)
        setThrowOnUnauthorised(true)
    }

    override fun getPrivateKey(): PrivateKey = key
    override fun getCertificate(): Certificate = ownCertificate
    override fun getDeviceName() = "AktypeCleanPro" // Android hanya menampilkan sampai spasi pertama.

    override fun setHostAddress(hostAddress: String) {
        Loopback.check(hostAddress)
        super.setHostAddress(hostAddress)
    }

    override fun connect(host: String, port: Int): Boolean {
        Loopback.check(host)
        Loopback.checkPort(port)
        return super.connect(host, port)
    }

    override fun pair(host: String, port: Int, pairingCode: String): Boolean {
        Loopback.check(host)
        Loopback.checkPort(port)
        return super.pair(host, port, pairingCode)
    }

    // Pencarian bawaan pustaka memakai alamat dari jaringan, jadi ditutup.
    override fun autoConnect(context: Context, timeoutMillis: Long) = refuse()
    override fun connectTls(context: Context, timeoutMillis: Long) = refuse()
    override fun connectTcp(context: Context, timeoutMillis: Long) = refuse()

    private fun refuse(): Boolean = throw UnsupportedOperationException()
}

class AdbClient(private val context: Context) {
    private val manager by lazy(::newManager)

    /** Sambungan sendiri, supaya pembersih dan terminal tidak saling memutus. */
    private val terminalManager by lazy(::newManager)

    private fun newManager() = AdbKeys(context).run { LoopbackManager(privateKey, certificate) }

    /** Kode salah membuat ADB menutup sambungan tanpa penjelasan. */
    fun pair(port: Int, code: String) {
        PairingInput.problem(port, code)?.let { throw IOException(it) }
        try {
            manager.pair(Loopback.HOST, port, code)
        } catch (e: ConnectException) {
            throw IOException("Port penyandingan tertutup. Buka lagi dialog kode di Debugging nirkabel.", e)
        } catch (e: IOException) {
            throw IOException("Kode salah atau sudah kedaluwarsa. Buka dialog kode baru lalu coba lagi.", e)
        }
    }

    fun open(port: Int): RemoteOperations = connected(manager, port) {
        val stream = manager.openStream("exec:" + ShellMain.command(context.applicationInfo.sourceDir))
        RemoteOperations(stream.openInputStream(), stream.openOutputStream(), "ADB") { manager.disconnect() }
    }

    fun openTerminal(port: Int): TerminalSession = connected(terminalManager, port) {
        val stream = terminalManager.openStream("exec:" + TerminalMain.command(context.applicationInfo.sourceDir))
        TerminalSession(stream.openInputStream(), stream.openOutputStream(), "ADB") { terminalManager.disconnect() }
    }

    private fun <T> connected(manager: LoopbackManager, port: Int, use: () -> T): T {
        try {
            manager.disconnect()
            manager.connect(Loopback.HOST, port)
            if (!manager.isConnected) throw IOException("ADB tidak merespons")
            return use()
        } catch (e: AdbPairingRequiredException) {
            throw AdbNotPairedException().initCause(e)
        } catch (e: AdbAuthenticationFailedException) {
            throw AdbNotPairedException().initCause(e)
        } catch (e: IOException) {
            runCatching { manager.disconnect() }
            throw e
        }
    }
}

object PairingInput {
    private val sixDigits = Regex("[0-9]{6}")

    /** Null bila bisa dipakai. */
    fun problem(port: Int, code: String): String? = when {
        !sixDigits.matches(code) -> "Kode harus 6 angka"
        port !in 1..65535 -> "Port harus antara 1 dan 65535"
        else -> null
    }
}
