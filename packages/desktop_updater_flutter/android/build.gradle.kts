// Código Android do desktop_updater_flutter: instala o .apk pela sessão do
// PackageInstaller (com resultado), pede a permissão "Instalar apps
// desconhecidos" e lê o espaço livre. Sem dependências além do Android.
group = "dev.shipkit.desktop_updater_flutter"
version = "1.0"

buildscript {
    val kotlinVersion = "2.2.20"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:8.11.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

plugins {
    id("com.android.library")
    id("kotlin-android")
}

android {
    namespace = "dev.shipkit.desktop_updater_flutter"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
    }

    defaultConfig {
        // Não sobe o mínimo do app. Permissão por app a partir do 26 (8.0).
        minSdk = 21
    }
}
