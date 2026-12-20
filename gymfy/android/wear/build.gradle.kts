import java.util.Properties

// The Wear OS companion, as its OWN module.
//
// This is the difference from Phase 11, which was deleted. Those home-screen
// widgets put Kotlin/Glance and the Compose compiler inside `:app`, so every
// phone build compiled Compose and the cold build went from ~11s to ~94s.
// Nothing here is on `:app`'s compile path — `flutter run` does not build this
// module at all. See TODO.md, Phase 12, for the measurements.

// No `org.jetbrains.kotlin.android` here, as in :app. Since AGP 9 that plugin
// is on its way out: Flutter applies it for every module that leaves it off
// while `android.builtInKotlin=false`, and once that flag goes true AGP
// compiles Kotlin itself. Naming it here is what Flutter's build warns about
// (under :app's name, though this is the module that triggers it).
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

// The same upload key as the phone app (see android/key.properties.example):
// Play only pairs a watch build with its phone app when both carry the same
// package name AND the same signature.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties: Properties? = if (keystorePropertiesFile.exists()) {
    Properties().apply { keystorePropertiesFile.inputStream().use { load(it) } }
} else {
    null
}

// The version comes from pubspec.yaml, like the phone app's, so one bump
// there moves both. The version CODE cannot be the same number, though: Play
// refuses a version code that any earlier upload of this package already
// used, phone or watch. So the watch counts from WEAR_VERSION_CODE_OFFSET up:
// phone build 7 is watch build 1_000_007. The phone will not reach a million
// builds, so the two ranges never meet.
val WEAR_VERSION_CODE_OFFSET = 1_000_000
val pubspecVersion: MatchResult = Regex("""(?m)^version:\s*([^+\s]+)\+(\d+)""")
    .find(rootProject.file("../pubspec.yaml").readText())
    ?: error("pubspec.yaml needs a `version: x.y.z+build` line for the Wear build")

android {
    namespace = "de.kopten.gymfy.wear"
    compileSdk = 36

    defaultConfig {
        // Deliberately the SAME applicationId as the phone app. Play pairs a
        // watch APK with its phone app by package name and signature; a
        // different id would publish as an unrelated app that happens to look
        // similar.
        applicationId = "de.kopten.gymfy"

        // Wear OS 3 and up. Wear 2 uses a different, older app model, and the
        // watch on the wrist here is the thing worth supporting.
        minSdk = 30
        targetSdk = 36
        versionCode = WEAR_VERSION_CODE_OFFSET + pubspecVersion.groupValues[2].toInt()
        versionName = pubspecVersion.groupValues[1]
    }

    signingConfigs {
        create("release") {
            // Only wired up when android/key.properties exists, exactly as in
            // :app. Neither that file nor the .jks it names is in git.
            if (keystoreProperties != null) {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = keystoreProperties.getProperty("storeFile")?.let { file(it) }
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
    }

    buildTypes {
        release {
            // Same fallback as the phone app: the debug key until
            // android/key.properties exists. A debug-signed watch bundle is
            // rejected by Play and would not pair with the phone app anyway.
            signingConfig = if (keystoreProperties != null) {
                signingConfigs.getByName("release")
            } else {
                println("WARNING Gymfy Wear: no android/key.properties — signing release with the DEBUG key. This build cannot be uploaded to Play.")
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

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.05.00"))
    implementation("androidx.wear.compose:compose-material3:1.5.6")
    implementation("androidx.wear.compose:compose-foundation:1.5.6")
    implementation("androidx.activity:activity-compose:1.12.0")
    implementation("androidx.core:core-ktx:1.17.0")
    // Phone ↔ watch messaging. Present from the start because the whole point
    // of stage 1 is the phone pushing the live workout across.
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    // `await()` on a Play Services Task, so sending a command reads as a
    // suspend call rather than a callback pyramid.
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-play-services:1.10.2")
}
