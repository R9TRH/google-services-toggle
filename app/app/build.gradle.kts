plugins {
    alias(libs.plugins.android.application)
}

android {
    namespace = "com.example.gappstoggle"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.example.gappstoggle"  // change to your own ID before publishing
        minSdk = 29                                 // Tile.setSubtitle needs API 29+
        targetSdk = 37
        versionCode = 3
        versionName = "2.0"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}

dependencies {
    implementation(libs.androidx.appcompat)
    implementation(libs.material)
}
