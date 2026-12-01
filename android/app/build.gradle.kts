import java.net.URI
import java.time.ZoneId
import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "br.com.araragastos.mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "br.com.araragastos.mobile"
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

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}


val releaseDartDefines = providers.gradleProperty("dart-defines").orElse("")
val validateReleaseConfiguration = tasks.register("validateReleaseConfiguration") {
    inputs.property("dart-defines", releaseDartDefines)
    doLast {
        val defines = try {
            releaseDartDefines.get().split(',').filter(String::isNotEmpty).associate { encoded ->
                val decoded = Base64.getDecoder().decode(encoded).toString(Charsets.UTF_8)
                val separator = decoded.indexOf('=')
                require(separator > 0)
                decoded.substring(0, separator) to decoded.substring(separator + 1)
            }
        } catch (_: IllegalArgumentException) {
            throw GradleException("Configuração Flutter de release inválida em dart-defines.")
        }

        when (defines["APP_MODE"]) {
            "demo" -> Unit
            "normal" -> {
                val url = defines["API_BASE_URL"]?.let { raw ->
                    runCatching { URI(raw) }.getOrNull()
                }
                if (url == null || url.scheme != "https" || url.host.isNullOrBlank() ||
                    url.userInfo != null || url.rawQuery != null || url.rawFragment != null
                ) {
                    throw GradleException("Release normal exige API_BASE_URL HTTPS válida.")
                }
                val zone = defines["APP_TIMEZONE"]
                if (zone == null || zone !in ZoneId.getAvailableZoneIds()) {
                    throw GradleException("Release normal exige APP_TIMEZONE IANA válido.")
                }
            }
            else -> throw GradleException("Release exige APP_MODE explícito: normal ou demo.")
        }
    }
}

androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        val name = variant.name.replaceFirstChar { it.uppercaseChar() }
        tasks.matching { it.name == "pre${name}Build" }.configureEach {
            dependsOn(validateReleaseConfiguration)
        }
    }
}
