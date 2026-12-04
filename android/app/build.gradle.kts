import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release builds are signed with the upload key (decision record 0010): from
// android/key.properties on a PC, or from SAHAI_UPLOAD_* environment variables
// in the release workflow. Neither exists in PR CI or on a contributor's
// machine, so release builds there keep the debug key and still build. The
// owner's PC has no key.properties on purpose: its builds must stay
// debug-signed so they keep installing over the OnePlus without an uninstall.
val keyProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

fun uploadSetting(property: String, environment: String): String? =
    keyProperties.getProperty(property) ?: System.getenv(environment)

val uploadStoreFile = uploadSetting("storeFile", "SAHAI_UPLOAD_STORE_FILE")

// Once a keystore is named, a missing password is an error rather than a quiet
// fallback to the debug key, so a tagged release can't ship debug-signed.
fun requiredUploadSetting(property: String, environment: String): String =
    uploadSetting(property, environment)
        ?: error("Upload signing: $property (or $environment) is missing.")

android {
    namespace = "com.finusam.sahai"
    // Google Play requires target API 36 since 2026-08-31 (docs/tech-plan, section 2).
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications needs desugaring for scheduled
        // notifications on older Android versions (M3 plan, approved 2026-11-05).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.finusam.sahai"
        // Android 8.0 minimum (PRD 3).
        minSdk = 26
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (uploadStoreFile != null) {
            create("upload") {
                storeFile = file(uploadStoreFile)
                storePassword =
                    requiredUploadSetting("storePassword", "SAHAI_UPLOAD_STORE_PASSWORD")
                keyAlias = requiredUploadSetting("keyAlias", "SAHAI_UPLOAD_KEY_ALIAS")
                keyPassword = requiredUploadSetting("keyPassword", "SAHAI_UPLOAD_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                if (uploadStoreFile != null) {
                    signingConfigs.getByName("upload")
                } else {
                    signingConfigs.getByName("debug")
                }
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

dependencies {
    // Pinned; the version flutter_local_notifications documents.
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
