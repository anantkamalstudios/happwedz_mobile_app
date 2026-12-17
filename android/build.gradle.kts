buildscript {
    repositories {
        google()
        mavenCentral()
    }
    dependencies {
        // classpath("com.android.tools.build:gradle:8.9.1") // keep your AGP version
        // classpath("com.google.gms:google-services:4.3.15")
        // Kept in step with settings.gradle.kts (2026-12-12).
        classpath("com.android.tools.build:gradle:9.3.1")
        classpath("com.google.gms:google-services:4.6.0")

    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}
val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
// Some plugins still compile against an old Android API (media_store_plus
// 0.1.3 uses 33) while their AndroidX dependencies need 34+, which fails
// the AAR metadata check under AGP 9. Every Android library is compiled
// against the app's SDK instead (2026-12-12). Must come before
// evaluationDependsOn below, while the plugin projects are not evaluated yet.
subprojects {
    if (!state.executed) {
        afterEvaluate {
            if (plugins.hasPlugin("com.android.library")) {
                extensions.configure<com.android.build.api.dsl.LibraryExtension>("android") {
                    // compileSdk = 36
                    // 2026-12-16: 37, same as the app — androidx.core 1.19
                    // (flutter_local_notifications) needs compileSdk 37+.
                    compileSdk = 37
                }
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
