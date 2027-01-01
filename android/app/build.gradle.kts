plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Definidos pelo GitHub Actions. Sem eles, vale a chave de testes deste computador.
val arquivoDaChave: String? = System.getenv("CHAVE_ARQUIVO")

android {
    namespace = "br.com.ericikeda.gestao_financeira_inteligente"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "br.com.ericikeda.gestao_financeira_inteligente"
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
        if (arquivoDaChave != null) {
            create("propria") {
                storeFile = file(arquivoDaChave)
                storePassword = System.getenv("CHAVE_SENHA")
                keyAlias = "gestao"
                keyPassword = System.getenv("CHAVE_SENHA")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (arquivoDaChave != null) "propria" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // FileProvider, usado para abrir a atualização baixada.
    implementation("androidx.core:core:1.13.1")
    // Leitor de QR Code do Google, usado nas notas fiscais. A câmera é dele.
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
}

flutter {
    source = "../.."
}
