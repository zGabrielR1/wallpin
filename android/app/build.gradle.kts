plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.wallpin.app"
    compileSdk = flutter.compileSdkVersion
    // flutter_inappwebview's `jni` dependency compiles native interop; use the
    // NDK it requires (backward compatible with Flutter's default).
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.wallpin.app"
        // WallpaperManager.FLAG_LOCK (lock-screen wallpaper) needs API 24.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // CI passes the release key in the environment (.github/workflows/build.yml).
    val releaseKeystore = System.getenv("WALLPIN_KEYSTORE")?.takeIf { it.isNotEmpty() }
    if (releaseKeystore != null) {
        signingConfigs.create("release") {
            storeFile = file(releaseKeystore)
            storePassword = System.getenv("WALLPIN_KEYSTORE_PASSWORD")
            keyAlias = "wallpin"
            keyPassword = System.getenv("WALLPIN_KEYSTORE_PASSWORD")
        }
    }

    buildTypes {
        release {
            // Local builds without the key fall back to debug signing, so
            // `flutter build apk --release` still gives an installable APK.
            signingConfig = signingConfigs.getByName(if (releaseKeystore != null) "release" else "debug")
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
    // Native background worker (WallpaperWorker) — no Dart involved.
    implementation("androidx.work:work-runtime-ktx:2.9.0")
}
