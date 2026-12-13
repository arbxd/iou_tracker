import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingFile = rootProject.file("key.properties")
val signing = Properties().apply {
    if (signingFile.isFile) signingFile.inputStream().use { load(it) }
}
fun credential(property: String, environment: String): String? =
    System.getenv(environment)?.takeIf { it.isNotBlank() } ?: signing.getProperty(property)

val releaseStore = credential("storeFile", "IOU_STORE_FILE")
val releaseStorePassword = credential("storePassword", "IOU_STORE_PASSWORD")
val releaseAlias = credential("keyAlias", "IOU_KEY_ALIAS")
val releaseKeyPassword = credential("keyPassword", "IOU_KEY_PASSWORD")

android {
    namespace = "com.example.iou_tracker"
    // 37 is the minimum flutter_local_notifications builds against.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Needed by flutter_local_notifications for scheduling on older Android.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // Existing APK installations and Android OAuth clients use this ID.
        applicationId = "com.example.iou_tracker"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("production") {
            storeFile = releaseStore?.let { rootProject.file(it) }
            storePassword = releaseStorePassword
            keyAlias = releaseAlias
            keyPassword = releaseKeyPassword
        }
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("production")
        }
    }
}

tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        check(listOf(releaseStore, releaseStorePassword, releaseAlias, releaseKeyPassword)
            .all { !it.isNullOrBlank() } && rootProject.file(releaseStore!!).isFile) {
            "Configure Android release signing in android/key.properties or IOU_* variables. See README.md."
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
    // The app lock's biometric prompt needs an AppCompat launch theme.
    implementation("androidx.appcompat:appcompat:1.7.1")
}
