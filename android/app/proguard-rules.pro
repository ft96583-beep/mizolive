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

# Gson-style model classes are not used, but keep any
# Serializable/Parcelable payload the engine may cross.
-keepclassmembers class * implements android.os.Parcelable {
    public static final android.os.Parcelable$Creator *;
}
