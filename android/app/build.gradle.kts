import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // No kotlin-android here: with android.builtInKotlin=false the Flutter
    // Gradle plugin applies it (AGP 9 no longer lets a build script do so).
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The upload key lives in android/key.properties (gitignored). Without it a
// release build fails rather than quietly shipping with the debug key; set
// WEGOTPETS_ALLOW_DEBUG_SIGNED_RELEASE=true (or -Pwegotpets.allowDebugSignedRelease=true)
// for a local `flutter run --release` that is never distributed.
val keyPropertiesFile = rootProject.file("key.properties")
val keyProperties = Properties().apply {
    if (keyPropertiesFile.exists()) keyPropertiesFile.inputStream().use { load(it) }
}
val hasReleaseKey = keyPropertiesFile.exists()
val allowDebugSignedRelease =
    System.getenv("WEGOTPETS_ALLOW_DEBUG_SIGNED_RELEASE") == "true" ||
        (findProperty("wegotpets.allowDebugSignedRelease") as String?) == "true"

// The host of WeGotPets' shared links: the build's WEGOTPETS_LINK_HOST define
// (env.json), the same value the Dart code reads. Flutter hands the defines
// to Gradle as a comma-separated list of base64 "KEY=value" strings.
// Without it the App Links filter names a host that cannot exist (.invalid
// is reserved), so no web link opens the app.
val dartDefines: Map<String, String> =
    (findProperty("dart-defines") as String?)
        ?.split(",")
        ?.filter { it.isNotBlank() }
        ?.mapNotNull { runCatching { String(Base64.getDecoder().decode(it)) }.getOrNull() }
        ?.filter { it.contains("=") }
        ?.associate { it.substringBefore("=") to it.substringAfter("=") }
        ?: emptyMap()
val wegotpetsLinkHost: String =
    dartDefines["WEGOTPETS_LINK_HOST"]?.takeIf { it.isNotBlank() } ?: "links.wegotpets.invalid"

fun releaseKeyProperty(name: String): String =
    keyProperties.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: throw GradleException("android/key.properties is missing '$name'.")

android {
    namespace = "com.limi.pet_companion"
    // flutter_local_notifications 23 builds against Android 37 and needs the
    // app to as well (Flutter 3.50 defaults to 36). This only changes which
    // APIs the code can see: the app still targets targetSdk below.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // flutter_local_notifications schedules with java.time, which older
        // Android versions get through desugaring.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.limi.pet_companion"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["wegotpetsLinkHost"] = wegotpetsLinkHost
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                keyAlias = releaseKeyProperty("keyAlias")
                keyPassword = releaseKeyProperty("keyPassword")
                storeFile = rootProject.file(releaseKeyProperty("storeFile"))
                storePassword = releaseKeyProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = when {
                hasReleaseKey -> signingConfigs.getByName("release")
                allowDebugSignedRelease -> signingConfigs.getByName("debug")
                else -> null
            }
        }
    }
}

// Checked when a release variant is actually built, so debug builds and
// IDE syncs work without the key.
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    doFirst {
        if (!hasReleaseKey && !allowDebugSignedRelease) {
            throw GradleException(
                "Release signing is not configured. Create android/key.properties " +
                    "(storeFile, storePassword, keyAlias, keyPassword); see " +
                    "https://docs.flutter.dev/deployment/android#configure-signing-in-gradle. " +
                    "For a local, never-distributed release run set " +
                    "WEGOTPETS_ALLOW_DEBUG_SIGNED_RELEASE=true.",
            )
        }
        if (!hasReleaseKey) {
            logger.warn("WARNING: this release build is signed with the DEBUG key. Do not distribute it.")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

// Kotlin compiles for the same Java version as Java (17, compileOptions
// above). Without this it follows the JDK that runs Gradle (21 here), and
// the build stops with "Inconsistent JVM Target Compatibility".
tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
    compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
}
