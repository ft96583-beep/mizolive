package com.mizolive.app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/// Mizo Live host activity.
///
/// Two platform channels:
///  • `mizolive/payment` — hands the user over to the gateway's
///    payment page (JazzCash / EasyPaisa) in their browser or
///    wallet app. The app itself never collects card/wallet
///    credentials. (Batch 11: the URL is allowlisted — https only,
///    gateway + own hosts — before any Intent is fired.)
///  • `mizolive/security` (Batch 11, APK hardening) — FLAG_SECURE
///    (no screenshots / screen recording while a sensitive screen
///    is on top) and a lightweight root check.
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

        /// Lightweight root signals (no root-management app is
        /// queried, so no false positives from merely having one
        /// installed): test-keys build, su binary in a known
        /// location, Superuser/Magisk traces on disk.
        private fun isRooted(): Boolean {
            if (Build.TAGS?.contains("test-keys") == true) return true
            val suPaths = arrayOf(
                "/system/bin/su", "/system/xbin/su", "/sbin/su",
                "/system/sd/xbin/su", "/system/bin/failsafe/su",
                "/data/local/xbin/su", "/data/local/bin/su",
                "/data/local/su", "/system/app/Superuser.apk",
                "/sbin/magisk", "/data/adb/magisk"
            )
            return suPaths.any { File(it).exists() }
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
                    else -> result.notImplemented()
                }
            }
    }
}
