// An app with a free and a paid build, each with its own ID. It also has a test runner of its own, and a build
// folder that isn't where it usually is.
plugins {
    id("com.android.application")
}

layout.buildDirectory = rootProject.layout.projectDirectory.dir("build/somewhere-else")

android {
    namespace = "com.example.variants"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.example.variants"
        minSdk = 30
        targetSdk = 36
        versionCode = 1
        versionName = "1.0"
        testInstrumentationRunner = "com.example.variants.CustomRunner"
    }

    flavorDimensions += "price"

    productFlavors {
        create("free") {
            dimension = "price"
            applicationIdSuffix = ".free"
        }
        create("paid") {
            dimension = "price"
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

dependencies {
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test.ext:junit:1.3.0")
    androidTestImplementation("androidx.test.espresso:espresso-core:3.7.0")
}
