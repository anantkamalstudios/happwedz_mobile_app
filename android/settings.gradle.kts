//pluginManagement {
//    val flutterSdkPath = run {
//        val properties = java.util.Properties()
//        file("local.properties").inputStream().use { properties.load(it) }
//        val flutterSdkPath = properties.getProperty("flutter.sdk")
//        require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
//        flutterSdkPath
//    }
//
//    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")
//
//    repositories {
//        google()
//        mavenCentral()
//        gradlePluginPortal()
//    }
//}
//
//plugins {
//    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
//    id("com.android.application") version "8.7.3" apply false
//    // START: FlutterFire Configuration
//    id("com.google.gms.google-services") version("4.3.15") apply false
//    // END: FlutterFire Configuration
//    id("org.jetbrains.kotlin.android") version "2.1.0" apply false
//}
//
//include(":app")





pluginManagement {
    val flutterSdkPath = run {
        val properties = java.util.Properties()
        file("local.properties").inputStream().use { properties.load(it) }
        val flutterSdkPath = properties.getProperty("flutter.sdk")
        require(flutterSdkPath != null) { "flutter.sdk not set in local.properties" }
        flutterSdkPath
    }

    includeBuild("$flutterSdkPath/packages/flutter_tools/gradle")

    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"

    // ✅ Update AGP from 8.7.3 → 8.9.1
    // id("com.android.application") version "8.11.1" apply false
    // id("com.android.library") version "8.11.1" apply false
    // Flutter 3.50 needs AGP >= 9.1.1; 9.3.1 is its template default (2026-12-12).
    id("com.android.application") version "9.3.1" apply false
    id("com.android.library") version "9.3.1" apply false

    // FlutterFire
    // id("com.google.gms.google-services") version("4.3.15") apply false
    id("com.google.gms.google-services") version("4.6.0") apply false

    // Kotlin – keep your version
    // id("org.jetbrains.kotlin.android") version "2.2.20" apply false
    // Flutter 3.50 needs Kotlin >= 2.4.10.
    id("org.jetbrains.kotlin.android") version "2.4.20" apply false
}

include(":app")
