import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing uses a real keystore when one is configured. Otherwise the
// release APK is signed with the Android debug keystore so it can be sideloaded
// (an unsigned package is rejected by the package installer).
//
// Environment variables (CI secrets or a local shell):
//   ANDROID_KEYSTORE_PATH or KEYSTORE_PATH
//   ANDROID_KEYSTORE_PASSWORD or KEYSTORE_PASSWORD
//   ANDROID_KEY_ALIAS or KEY_ALIAS
//   ANDROID_KEY_PASSWORD or KEY_PASSWORD
//
// Or android/key.properties (gitignored), the usual Flutter layout:
//   storeFile, storePassword, keyAlias, keyPassword
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

fun String?.nonBlank(): String? = this?.trim()?.takeIf { it.isNotEmpty() }

fun signingValue(propertyName: String, vararg envNames: String): String? {
    val fromEnv = envNames.firstNotNullOfOrNull { System.getenv(it).nonBlank() }
    if (fromEnv != null) {
        return fromEnv
    }
    return keystoreProperties.getProperty(propertyName).nonBlank()
}

fun resolveStoreFile(path: String): File {
    val asGiven = File(path)
    if (asGiven.isAbsolute) return asGiven
    val fromApp = file(path)
    if (fromApp.exists()) return fromApp
    val fromAndroidRoot = rootProject.file(path)
    if (fromAndroidRoot.exists()) return fromAndroidRoot
    return fromApp
}

val releaseStorePath = signingValue("storeFile", "ANDROID_KEYSTORE_PATH", "KEYSTORE_PATH")
val releaseStorePassword = signingValue("storePassword", "ANDROID_KEYSTORE_PASSWORD", "KEYSTORE_PASSWORD")
val releaseKeyAlias = signingValue("keyAlias", "ANDROID_KEY_ALIAS", "KEY_ALIAS")
val releaseKeyPassword = signingValue("keyPassword", "ANDROID_KEY_PASSWORD", "KEY_PASSWORD")
val releaseStoreFile = releaseStorePath?.let { resolveStoreFile(it) }
val releaseSigningRequested = listOf(releaseStorePath, releaseStorePassword, releaseKeyAlias, releaseKeyPassword).any { it != null }
val hasReleaseKeystore = releaseStoreFile != null &&
    releaseStoreFile.exists() &&
    releaseStorePassword != null &&
    releaseKeyAlias != null &&
    releaseKeyPassword != null

if (releaseSigningRequested && !hasReleaseKeystore) {
    throw GradleException(
        "A release keystore setting is present, but the keystore file, store password, key alias, and key password must all be set and the file must exist. " +
            "Unset them to fall back to the debug sideload key.",
    )
}

android {
    namespace = "org.idh.hope_caravan"
    // Matches Flutter 3.50 (compile/target 36, engine floor minSdk 24).
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.idh.hope_caravan"
        minSdk = 24
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Store native libraries compressed inside the APK. Uncompressed .so files
    // are what make a universal Flutter APK too large to share; arm64 libflutter.so
    // and libapp.so drop by about half. Install is still fine on minSdk 24.
    packaging {
        jniLibs {
            useLegacyPackaging = true
            excludes += listOf(
                "**/armeabi-v7a/**",
                "**/x86/**",
                "**/x86_64/**",
                "**/armeabi/**",
            )
        }
    }

    signingConfigs {
        getByName("debug") {
            // v1 (JAR) plus v2/v3 so sideload installs succeed on Android 7+ and
            // both apksigner and jarsigner can see a signature.
            enableV1Signing = true
            enableV2Signing = true
            enableV3Signing = true
        }
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
                enableV1Signing = true
                enableV2Signing = true
                enableV3Signing = true
            }
        }
    }

    buildTypes {
        release {
            ndk {
                abiFilters += listOf("arm64-v8a")
            }
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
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
