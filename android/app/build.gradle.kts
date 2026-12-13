import java.net.URI
import java.util.Base64

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

/** The https host of COVE_WEB_ORIGIN, or null when it is unset or not https. */
val coveWebHost: String? = run {
    val defines = (project.findProperty("dart-defines") as String?) ?: ""
    val origin = defines.split(",")
        .filter { it.isNotBlank() }
        .map { runCatching { String(Base64.getDecoder().decode(it), Charsets.UTF_8) }.getOrDefault("") }
        .firstOrNull { it.startsWith("COVE_WEB_ORIGIN=") }
        ?.substringAfter("=")
        ?.trim()
        ?: ""
    val uri = runCatching { URI(origin) }.getOrNull()
    if (uri?.scheme == "https" && !uri.host.isNullOrBlank()) uri.host else null
}

android {
    namespace = "com.app.cove"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // V3.21j: the App Link host, from the same --dart-define as the app.
        manifestPlaceholders["coveWebHost"] = coveWebHost ?: ""
        applicationId = "com.app.cove"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

// V3.21j: the https App Link filter (src/appLinks/AndroidManifest.xml) is
// merged only when --dart-define=COVE_WEB_ORIGIN=https://<host> is set.
// Flutter hands the defines to Gradle as -Pdart-defines, a comma-separated
// list of base64 "KEY=VALUE" entries. tool/check_app_links_manifest.sh
// checks the merged manifest with and without it.
androidComponents {
    onVariants { variant ->
        if (coveWebHost != null) {
            variant.sources.manifests.addStaticManifestFile("src/appLinks/AndroidManifest.xml")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // AppCompat launch theme for local_auth on Android 8 and below (V3.8g).
    implementation("androidx.appcompat:appcompat:1.7.0")
}
