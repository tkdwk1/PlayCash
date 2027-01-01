import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.playcash"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.playcash"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        val envJsonFile = rootProject.file("../.env.json")
        val envAdmobAppId: String? = if (envJsonFile.exists()) {
            Regex(""""ADMOB_ANDROID_APP_ID"\s*:\s*"([^"]+)"""")
                .find(envJsonFile.readText())
                ?.groupValues
                ?.getOrNull(1)
                ?.takeIf { it.isNotBlank() }
        } else null
        manifestPlaceholders["admobAppId"] =
            (project.findProperty("ADMOB_ANDROID_APP_ID") as String?)
                ?: System.getenv("ADMOB_ANDROID_APP_ID")
                ?: envAdmobAppId
                ?: "ca-app-pub-3940256099942544~3347511713"
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            val keystoreProperties = Properties()
            val keystorePropertiesFile = rootProject.file("key.properties")
            if (keystorePropertiesFile.exists()) {
                FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
            }

            val resolvedStoreFile =
                System.getenv("PLAYCASH_KEYSTORE_PATH")?.takeIf { it.isNotBlank() }
                    ?: keystoreProperties.getProperty("storeFile")
            val resolvedStorePassword =
                System.getenv("PLAYCASH_STORE_PASSWORD")?.takeIf { it.isNotBlank() }
                    ?: keystoreProperties.getProperty("storePassword")
            val resolvedKeyAlias =
                System.getenv("PLAYCASH_KEY_ALIAS")?.takeIf { it.isNotBlank() }
                    ?: keystoreProperties.getProperty("keyAlias")
            val resolvedKeyPassword =
                System.getenv("PLAYCASH_KEY_PASSWORD")?.takeIf { it.isNotBlank() }
                    ?: keystoreProperties.getProperty("keyPassword")

            if (!resolvedStoreFile.isNullOrBlank()) {
                storeFile = file(resolvedStoreFile)
            }
            storePassword = resolvedStorePassword
            keyAlias = resolvedKeyAlias
            keyPassword = resolvedKeyPassword
        }
    }

    buildTypes {
        release {
            val releaseSigning = signingConfigs.getByName("release")
            val hasReleaseKey = releaseSigning.storeFile?.exists() == true &&
                !releaseSigning.storePassword.isNullOrBlank() &&
                !releaseSigning.keyAlias.isNullOrBlank() &&
                !releaseSigning.keyPassword.isNullOrBlank()

            val isReleaseTask = gradle.startParameter.taskNames.any {
                it.contains("Release", ignoreCase = true)
            }
            if (!hasReleaseKey && isReleaseTask) {
                throw GradleException(
                    "Release signing config is missing! Copy android/app/upload-keystore.jks and android/key.properties (see android/key.properties.example) so all APKs share the same signature."
                )
            }

            signingConfig = if (hasReleaseKey) {
                releaseSigning
            } else {
                signingConfigs.getByName("debug")
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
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
