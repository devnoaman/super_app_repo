package iq.gov.gudea.super_app_dpop

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyInfo
import android.security.keystore.KeyProperties
import android.security.keystore.StrongBoxUnavailableException
import android.util.Base64
import io.flutter.embedding.engine.plugins.FlutterPlugin
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.math.BigInteger
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec

/**
 * Keeps an ES256 key in the Android Keystore. The private key is created
 * inside the Keystore (StrongBox when the phone has it, else the TEE) and
 * cannot be exported: the app can only ask the Keystore to sign with it.
 */
class SuperAppDpopPlugin : FlutterPlugin, DeviceKeyApi {
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        DeviceKeyApi.setUp(binding.binaryMessenger, this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        DeviceKeyApi.setUp(binding.binaryMessenger, null)
    }

    private fun keyStore(): KeyStore = KeyStore.getInstance(PROVIDER).apply { load(null) }

    override suspend fun getKey(alias: String): DeviceKeyInfo? = withContext(Dispatchers.IO) {
        val ks = keyStore()
        val cert = ks.getCertificate(alias) ?: return@withContext null
        val private = ks.getKey(alias, null) as? PrivateKey ?: return@withContext null
        info(cert.publicKey as ECPublicKey, private)
    }

    override suspend fun createKey(alias: String): DeviceKeyInfo = withContext(Dispatchers.IO) {
        val ks = keyStore()
        if (ks.containsAlias(alias)) ks.deleteEntry(alias)
        val pair = try {
            generate(alias, strongBox = Build.VERSION.SDK_INT >= Build.VERSION_CODES.P)
        } catch (e: Exception) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && e is StrongBoxUnavailableException) {
                generate(alias, strongBox = false)
            } else {
                throw FlutterError("create_failed", e.message, null)
            }
        }
        val result = info(pair.public as ECPublicKey, pair.private)
        if (!result.hardwareBacked) {
            ks.deleteEntry(alias)
            throw FlutterError("no_hardware", "This phone has no secure key hardware", null)
        }
        result
    }

    private fun generate(alias: String, strongBox: Boolean) =
        KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, PROVIDER).run {
            val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_SIGN)
                .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                .setDigests(KeyProperties.DIGEST_SHA256)
            if (strongBox && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                spec.setIsStrongBoxBacked(true)
            }
            initialize(spec.build())
            generateKeyPair()
        }

    override suspend fun sign(alias: String, data: ByteArray): ByteArray = withContext(Dispatchers.IO) {
        val private = keyStore().getKey(alias, null) as? PrivateKey
            ?: throw FlutterError("key_not_found", "No device key '$alias'", null)
        val der = Signature.getInstance("SHA256withECDSA").run {
            initSign(private)
            update(data)
            sign()
        }
        derToRaw(der)
    }

    override suspend fun deleteKey(alias: String) {
        withContext(Dispatchers.IO) {
            val ks = keyStore()
            if (ks.containsAlias(alias)) ks.deleteEntry(alias)
        }
    }

    private fun info(public: ECPublicKey, private: PrivateKey): DeviceKeyInfo {
        val level = securityLevel(private)
        return DeviceKeyInfo(
            x = b64(fixed32(public.w.affineX)),
            y = b64(fixed32(public.w.affineY)),
            hardwareBacked = level != "software",
            securityLevel = level,
        )
    }

    @Suppress("DEPRECATION")
    private fun securityLevel(private: PrivateKey): String {
        val ki = KeyFactory.getInstance(private.algorithm, PROVIDER)
            .getKeySpec(private, KeyInfo::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return when (ki.securityLevel) {
                KeyProperties.SECURITY_LEVEL_STRONGBOX -> "strongbox"
                KeyProperties.SECURITY_LEVEL_TRUSTED_ENVIRONMENT -> "tee"
                else -> "software"
            }
        }
        return if (ki.isInsideSecureHardware) "tee" else "software"
    }

    companion object {
        private const val PROVIDER = "AndroidKeyStore"

        private fun b64(bytes: ByteArray): String =
            Base64.encodeToString(bytes, Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP)

        /** A P-256 coordinate as exactly 32 big-endian bytes. */
        internal fun fixed32(n: BigInteger): ByteArray {
            val b = n.toByteArray()
            return when {
                b.size == 32 -> b
                b.size > 32 -> b.copyOfRange(b.size - 32, b.size)
                else -> ByteArray(32 - b.size) + b
            }
        }

        /** DER `SEQUENCE { INTEGER r, INTEGER s }` to raw `r || s`. */
        internal fun derToRaw(der: ByteArray): ByteArray {
            var i = 2
            if (der[1].toInt() and 0x80 != 0) i += der[1].toInt() and 0x7f
            fun readInt(): BigInteger {
                require(der[i].toInt() == 0x02) { "Bad ECDSA signature" }
                val len = der[i + 1].toInt() and 0xff
                val v = BigInteger(1, der.copyOfRange(i + 2, i + 2 + len))
                i += 2 + len
                return v
            }
            val r = readInt()
            val s = readInt()
            return fixed32(r) + fixed32(s)
        }
    }
}
