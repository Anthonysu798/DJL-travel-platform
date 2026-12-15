import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing comes from android/key.properties (gitignored) or from
// environment variables in CI. There is no fallback to the debug key: a
// release build without signing inputs fails before any task runs.
val keystoreProperties = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) FileInputStream(file).use { load(it) }
}

fun signingInput(property: String, environment: String): String? =
    (keystoreProperties.getProperty(property) ?: System.getenv(environment))
        ?.takeIf { it.isNotBlank() }

val releaseStoreFile = signingInput("storeFile", "DJL_ANDROID_KEYSTORE_PATH")
val releaseStorePassword = signingInput("storePassword", "DJL_ANDROID_KEYSTORE_PASSWORD")
val releaseKeyAlias = signingInput("keyAlias", "DJL_ANDROID_KEY_ALIAS")
val releaseKeyPassword = signingInput("keyPassword", "DJL_ANDROID_KEY_PASSWORD")
val releaseSigningReady = listOf(
    releaseStoreFile,
    releaseStorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
).all { it != null } && rootProject.file(releaseStoreFile!!).exists()

android {
    namespace = "com.djltravel.djl_travel"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.djltravel.djl_travel"
        minSdk = maxOf(23, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningReady) {
            create("release") {
                storeFile = rootProject.file(releaseStoreFile!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // Null when inputs are missing; the task-graph check below then
            // stops the build with instructions instead of signing with debug.
            signingConfig = if (releaseSigningReady) signingConfigs.getByName("release") else null
        }
    }
}

gradle.taskGraph.whenReady {
    val buildsRelease = allTasks.any { task ->
        task.project == project &&
            task.name.contains("Release") &&
            listOf("assemble", "bundle", "package", "sign", "install").any { task.name.startsWith(it) }
    }
    if (buildsRelease && !releaseSigningReady) {
        throw GradleException(
            "Release signing is not configured. Provide android/key.properties with " +
                "storeFile, storePassword, keyAlias and keyPassword, or set " +
                "DJL_ANDROID_KEYSTORE_PATH, DJL_ANDROID_KEYSTORE_PASSWORD, " +
                "DJL_ANDROID_KEY_ALIAS and DJL_ANDROID_KEY_PASSWORD. " +
                "Release builds are never signed with the debug key.",
        )
    }
}

flutter {
    source = "../.."
}
