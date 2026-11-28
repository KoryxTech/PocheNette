import java.util.Properties
import java.security.KeyStore
import java.security.MessageDigest

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseSigningFile = rootProject.file("key.properties")
val releaseSigning = Properties().apply {
    if (releaseSigningFile.isFile) {
        releaseSigningFile.inputStream().use { load(it) }
    }
}

android {
    namespace = "net.koryx.pochenette"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "net.koryx.pochenette"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseSigningFile.isFile) {
            create("release") {
                storeFile = rootProject.file(releaseSigning.getProperty("storeFile"))
                storePassword = releaseSigning.getProperty("storePassword")
                keyAlias = releaseSigning.getProperty("keyAlias")
                keyPassword = releaseSigning.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

dependencies {
    implementation("androidx.work:work-runtime-ktx:2.11.2")
    implementation("com.google.android.gms:play-services-auth:21.6.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// Refuse a release signed with the debug key or an unrelated upload certificate.
val verifyPochenetteReleaseKey by tasks.registering {
    doLast {
        check(releaseSigningFile.isFile) { "Missing android/key.properties for the PocheNette release." }
        val file = rootProject.file(releaseSigning.getProperty("storeFile"))
        val store = KeyStore.getInstance(file, releaseSigning.getProperty("storePassword").toCharArray())
        val certificate = store.getCertificate(releaseSigning.getProperty("keyAlias"))
            ?: error("PocheNette upload certificate not found.")
        val fingerprint = MessageDigest.getInstance("SHA-1").digest(certificate.encoded)
            .joinToString(":") { "%02X".format(it.toInt() and 255) }
        check(fingerprint == "6C:A3:F7:2C:F0:55:E8:6F:0F:2F:FC:33:44:A2:7D:94:DE:C9:C8:DC") {
            "Wrong PocheNette upload certificate: $fingerprint"
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach { dependsOn(verifyPochenetteReleaseKey) }
