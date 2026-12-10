plugins {
    id("com.android.application")
}

android {
    namespace = "com.example.gappstoggle"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.example.gappstoggle"  // change to your own ID before publishing
        minSdk = 29                                 // Tile.setSubtitle needs API 29+
        targetSdk = 37
        versionCode = 2
        versionName = "1.1"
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
