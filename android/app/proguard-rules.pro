# Mizo Live — R8 / ProGuard keep rules (Batch 11, APK hardening).
#
# R8 strips and obfuscates the release build. The Flutter engine
# and its plugins are reached through the embedding + platform
# channels, so their entry points must be kept; everything else
# may be shrunk. Plugin AARs apply their own consumer rules on
# top of this file.

# Flutter embedding + plugins (reached via reflection / JNI).
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# This app's own entry points.
-keep class com.mizolive.app.** { *; }

# Platform channels are invoked by name from Dart — keep the
# method channel handler signatures intact.
-keepclassmembers class * {
    @io.flutter.plugin.common.MethodChannel* *;
}

# flutter_secure_storage / EncryptedSharedPreferences internals.
-keep class androidx.security.crypto.** { *; }

# Play Core — referenced by Flutter's embedding (deferred-components /
# Play Store split code) but the library is not on the classpath and
# the app never uses it: the Batch 10 APK's dex has zero Play Core
# refs. Batch 11 fix: R8 run #115 failed with "Missing classes
# detected" on these 11 classes; -dontwarn is what R8's own
# missing_rules.txt prescribes. Do NOT add the Play Core dependency.
-dontwarn com.google.android.play.core.**

# Gson-style model classes are not used, but keep any
# Serializable/Parcelable payload the engine may cross.
-keepclassmembers class * implements android.os.Parcelable {
    public static final android.os.Parcelable$Creator *;
}

# Agora RTC (live rooms / audio): the native engine reaches Java
# classes through JNI by name, so R8 must not strip or rename them.
# Without this the release APK can crash as soon as a room opens.
-keep class io.agora.** { *; }
-keep class org.webrtc.** { *; }
-dontwarn io.agora.**

# Firebase / Google Play services (push, Google Sign-In).
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# Keep line numbers so crash reports from testers are readable.
-keepattributes SourceFile,LineNumberTable,*Annotation*,Signature,InnerClasses,EnclosingMethod
