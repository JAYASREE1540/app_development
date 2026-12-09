import java.net.InetSocketAddress
import java.net.Socket
import java.util.Properties
import java.util.concurrent.TimeUnit

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.sai.marg"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.sai.marg"
        // Firebase Core / Messaging and geolocator require minSdk >= 23.
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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
}

// Automatically starts the local Python Flask backend and sets up USB
// `adb reverse tcp:5000 tcp:5000` when running `flutter run` on Android,
// so physical phones work over USB without sharing a Wi-Fi/LAN network.
val ensureMargBackend = tasks.register("ensureMargBackend") {
    doLast {
        val backendDir = rootProject.projectDir.parentFile.resolve("backend")
        val appPy = backendDir.resolve("app.py")
        if (!appPy.exists()) return@doLast

        fun portOpen(): Boolean {
            return try {
                Socket().use { s ->
                    s.connect(InetSocketAddress("127.0.0.1", 5000), 250)
                    true
                }
            } catch (_: Exception) {
                false
            }
        }

        if (!portOpen()) {
            val osName = System.getProperty("os.name").lowercase()
            val pyExe = if (osName.contains("win")) "python" else "python3"
            val logFile = backendDir.resolve("flask.log")
            try {
                ProcessBuilder(pyExe, appPy.absolutePath)
                    .directory(backendDir)
                    .redirectInput(ProcessBuilder.Redirect.DISCARD)
                    .redirectErrorStream(true)
                    .redirectOutput(ProcessBuilder.Redirect.appendTo(logFile))
                    .start()

                for (i in 0 until 20) {
                    if (portOpen()) break
                    Thread.sleep(200)
                }
            } catch (e: Exception) {
                logger.warn("MARG: Could not auto-start Flask backend: ${e.message}")
            }
        }

        val localProps = rootProject.file("local.properties")
        val sdkDir = if (localProps.exists()) {
            Properties().apply { localProps.inputStream().use { load(it) } }.getProperty("sdk.dir")
        } else null
        if (!sdkDir.isNullOrBlank()) {
            val osName = System.getProperty("os.name").lowercase()
            val adbName = if (osName.contains("win")) "adb.exe" else "adb"
            val adb = file("$sdkDir/platform-tools/$adbName")
            if (adb.exists()) {
                try {
                    ProcessBuilder(adb.absolutePath, "reverse", "tcp:5000", "tcp:5000")
                        .redirectErrorStream(true)
                        .start()
                        .waitFor(3, TimeUnit.SECONDS)
                } catch (_: Exception) {
                    // Ignore when no USB device is attached (e.g. offline build or emulator).
                }
            }
        }
    }
}

tasks.matching { it.name == "preBuild" }.configureEach {
    dependsOn(ensureMargBackend)
}
