plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // FCM push (2026-11-29 §11): applies the google-services
    // plugin so Firebase reads android/app/google-services.json.
    id("com.google.gms.google-services")
}

// Batch 3 — fixed release keystore: the CI workflow writes
// android/key.properties from GitHub secrets (KEYSTORE_BASE64,
// KEYSTORE_PASSWORD, KEY_ALIAS, KEY_PASSWORD). When the file is
// absent (local dev / secrets not set yet) the debug signing is
// used, so nothing breaks before the keystore exists.
// NOTE: `java.util` / `java.io` must NOT be written fully
// qualified here — `java` is shadowed by the Java plugin
// extension accessor in the Kotlin DSL (build #44 failed on it),
// so import the types and use File.inputStream() instead.
import java.util.Properties

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(keystorePropertiesFile.inputStream())
}
val releaseStorePath = keystoreProperties.getProperty("storeFile")
val releaseStore = releaseStorePath?.let { file(it) }
val releaseSigningReady = keystorePropertiesFile.exists() &&
    !keystoreProperties.getProperty("storePassword").isNullOrBlank() &&
    !keystoreProperties.getProperty("keyPassword").isNullOrBlank() &&
    !keystoreProperties.getProperty("keyAlias").isNullOrBlank() &&
    releaseStore != null && releaseStore.isFile

android {
    namespace = "com.mizolive.app"
    // Compiling against 37: permission_handler_android needs
    // compileSdk 37+ (its AAR metadata check fails below that).
    compileSdk = 37

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.mizolive.app"
        minSdk = flutter.minSdkVersion
        targetSdk = 35
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it as String) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            // Production release must never silently fall back to debug signing.
            if (!releaseSigningReady) {
                throw GradleException("Release signing is not configured. Supply a valid android/key.properties and release keystore.")
            }
            signingConfig = signingConfigs.getByName("release")
            // Batch 11 (APK hardening): R8 minification + resource
            // shrinking — dead code, debug symbols and unused
            // resources are stripped from the release APK, and
            // class/method names are obfuscated. Plugin consumer
            // ProGuard rules still apply; app-specific keeps live
            // in proguard-rules.pro. Verify on the next CI build.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
