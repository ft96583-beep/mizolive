package com.mizolive.app

import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

/// Mizo Live host activity.
///
/// Two platform channels:
///  • `mizolive/payment` — hands the user over to the gateway's
///    payment page (JazzCash / EasyPaisa) in their browser or
///    wallet app. The app itself never collects card/wallet
///    credentials. (Batch 11: the URL is allowlisted — https only,
///    gateway + own hosts — before any Intent is fired.)
///  • `mizolive/security` (Batch 11, APK hardening; Batch 14
///    extended) — FLAG_SECURE (no screenshots / screen recording
///    while a sensitive screen is on top), root detection,
///    emulator detection, debuggable check, and the APK signing
///    certificate SHA-256 (compared Dart-side with the admin-set
///    `expected_apk_signature_sha256` from /config).
class MainActivity : FlutterActivity() {

    companion object {
        /// Hosts the payment channel may open. The backend returns
        /// the gateway URL; the app never invents one, and this
        /// list is the second gate (the first is Dart-side
        /// SafeLinks). Add the backend host here when
        /// ApiConfig.baseUrl is set.
        private val paymentHosts = setOf(
            "jazzcash.com.pk", "www.jazzcash.com.pk",
            "easypaisa.com.pk", "www.easypaisa.com.pk",
            "mizolive.store", "www.mizolive.store",
            "api.mizolive.app"
        )

        private fun isPaymentUrlAllowed(url: String): Boolean {
            val uri = try {
                Uri.parse(url)
            } catch (e: Exception) {
                return false
            }
            if (uri.scheme != "https") return false
            val host = uri.host?.lowercase() ?: return false
            if (uri.userInfo != null) return false
            if (paymentHosts.contains(host)) return true
            return paymentHosts.any { base ->
                host.endsWith(".$base") && (base == "jazzcash.com.pk" || base == "easypaisa.com.pk")
            }
        }

        /// Root signals (Batch 11, hardened Batch 14 — still no
        /// root-management app is queried, so merely having one
        /// installed is not a false positive): test-keys build,
        /// su binary in a known location, `which su` on PATH,
        /// Superuser/Magisk traces on disk, and the system
        /// properties ro.debuggable=1 / ro.secure=0.
        private fun isRooted(): Boolean {
            if (Build.TAGS?.contains("test-keys") == true) return true
            val suPaths = arrayOf(
                "/system/bin/su", "/system/xbin/su", "/sbin/su",
                "/system/sd/xbin/su", "/system/bin/failsafe/su",
                "/data/local/xbin/su", "/data/local/bin/su",
                "/data/local/su", "/system/app/Superuser.apk",
                "/sbin/magisk", "/data/adb/magisk",
                "/data/adb/modules", "/sbin/.magisk",
                "/system/etc/init/magisk", "/data/adb/magisk.db",
                "/system/bin/magisk", "/system/xbin/magisk"
            )
            if (suPaths.any { File(it).exists() }) return true
            // `su` reachable on PATH (covers non-standard locations).
            try {
                val p = Runtime.getRuntime().exec(arrayOf("which", "su"))
                val out = p.inputStream.bufferedReader().readText().trim()
                p.waitFor()
                if (out.isNotEmpty()) return true
            } catch (e: Exception) {
                // exec unavailable — fall through to prop checks.
            }
            // A production phone must be secure (ro.secure=1) and
            // not debuggable (ro.debuggable=0).
            return systemProp("ro.debuggable") == "1" || systemProp("ro.secure") == "0"
        }

        private fun systemProp(name: String): String {
            return try {
                val p = Runtime.getRuntime().exec(arrayOf("getprop", name))
                val out = p.inputStream.bufferedReader().readText().trim()
                p.waitFor()
                out
            } catch (e: Exception) {
                ""
            }
        }

        /// Emulator signals (Batch 14): generic fingerprints,
        /// SDK model names, goldfish/ranchu virtual hardware.
        /// A real phone never matches these; an emulator always
        /// matches at least one.
        private fun isEmulator(): Boolean {
            val fp = Build.FINGERPRINT ?: ""
            if (fp.startsWith("generic") || fp.contains("sdk_gphone") || fp.contains("google_sdk") ||
                fp.contains("emulator") || fp.contains("vbox")) return true
            val model = Build.MODEL ?: ""
            if (model.contains("Emulator") || model.contains("Android SDK") || model.contains("google_sdk")) return true
            val brand = Build.BRAND ?: ""
            if (brand.startsWith("generic")) return true
            val product = Build.PRODUCT ?: ""
            if (product == "sdk" || product.startsWith("sdk_") || product.contains("google_sdk") ||
                product.contains("sdk_gphone") || product.contains("emulator") || product.contains("vbox")) return true
            val hardware = Build.HARDWARE ?: ""
            if (hardware.contains("goldfish") || hardware.contains("ranchu") || hardware.contains("vbox")) return true
            return Build.MANUFACTURER?.contains("Genymotion") == true
        }

        /// True when this APK was built debuggable. A release
        /// build must never be debuggable — if it is, the APK
        /// was rebuilt from a debug build or tampered with.
        private fun isDebuggable(activity: MainActivity): Boolean {
            return (activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        }

        /// SHA-256 (lowercase hex) of the APK's signing
        /// certificate — compared Dart-side with the admin-set
        /// expected fingerprint from /config. Empty on error.
        private fun signatureSha256(activity: MainActivity): String {
            return try {
                val pm = activity.packageManager
                val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    val info = pm.getPackageInfo(activity.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                    info.signingInfo?.apkContentsSigners
                } else {
                    @Suppress("DEPRECATION")
                    pm.getPackageInfo(activity.packageName, PackageManager.GET_SIGNATURES).signatures
                } ?: return ""
                val first = signatures.firstOrNull() ?: return ""
                val digest = MessageDigest.getInstance("SHA-256").digest(first.toByteArray())
                digest.joinToString("") { "%02x".format(it) }
            } catch (e: Exception) {
                ""
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mizolive/payment")
            .setMethodCallHandler { call, result ->
                if (call.method == "openUrl") {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank() || !isPaymentUrlAllowed(url)) {
                        result.success(false)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mizolive/security")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setSecure" -> {
                        val secure = call.argument<Boolean>("secure") ?: false
                        if (secure) {
                            window.setFlags(
                                WindowManager.LayoutParams.FLAG_SECURE,
                                WindowManager.LayoutParams.FLAG_SECURE
                            )
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(true)
                    }
                    "isRooted" -> result.success(isRooted())
                    "isEmulator" -> result.success(isEmulator())
                    "isDebuggable" -> result.success(isDebuggable(this@MainActivity))
                    "signatureSha256" -> result.success(signatureSha256(this@MainActivity))
                    else -> result.notImplemented()
                }
            }
    }
}
