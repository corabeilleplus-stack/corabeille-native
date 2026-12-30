import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Signature de publication : lue dans android/key.properties, que la compilation automatique
// (GitHub Actions) écrit à partir des secrets du dépôt. Ce fichier et la clé ne sont jamais
// versionnés (.gitignore). Sans eux, la version « release » est signée avec la clé de test et
// ne doit pas être distribuée.
val keyProps = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}
val hasReleaseKey = keyProps.getProperty("storeFile")?.let { rootProject.file(it).exists() } == true

// Notifications : configuration Firebase présente seulement dans la compilation automatique
// (secret GOOGLE_SERVICES_JSON). Sans elle, l'application se construit et marche, sans notification.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

android {
    // Vérification « lint » de Google : elle plante sur un fichier du module photo
    // (image_picker_android, ExifDataCopier.java : erreur interne de l'outil, pas du code).
    // L'analyse Flutter et les tests restent obligatoires avant chaque envoi.
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
    namespace = "com.corabeille.app"
    // 37 : exigé par permission_handler (autorisations du guide d'ouverture).
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Exigé par flutter_local_notifications (notifications de premier plan).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.corabeille.app"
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
        if (hasReleaseKey) {
            create("release") {
                storeFile = rootProject.file(keyProps.getProperty("storeFile"))
                storePassword = keyProps.getProperty("storePassword")
                keyAlias = keyProps.getProperty("keyAlias")
                keyPassword = keyProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig =
                if (hasReleaseKey) signingConfigs.getByName("release")
                else signingConfigs.getByName("debug")
            // Règles R8 de l'application (voir proguard-rules.pro), en plus de celles de Flutter.
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
    // FileProvider : remet le fichier de mise à jour à l'installateur d'Android.
    implementation("androidx.core:core:1.13.1")
}
