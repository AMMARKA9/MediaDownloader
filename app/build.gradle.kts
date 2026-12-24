plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}
android {
    namespace = "com.me.tanzil"
    compileSdk = 35
    defaultConfig {
        applicationId = "com.me.tanzil"
        minSdk = 29
        targetSdk = 35
        versionCode = (System.getenv("GITHUB_RUN_NUMBER") ?: "1").toInt()
        versionName = "1.1"
        ndk { abiFilters += "arm64-v8a" }
    }
    val ks = rootProject.file("release.jks")
    if (ks.exists()) signingConfigs.create("mine") {
        storeFile = ks
        storePassword = System.getenv("KEY_PASSWORD")
        keyAlias = "tanzil"
        keyPassword = System.getenv("KEY_PASSWORD")
    }
    buildTypes { getByName("debug") { if (ks.exists()) signingConfig = signingConfigs.getByName("mine") } }
    buildFeatures { compose = true }
    packaging { jniLibs { useLegacyPackaging = true } }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
}
dependencies {
    implementation(platform("androidx.compose:compose-bom:2024.12.01"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
    implementation("io.github.junkfood02.youtubedl-android:ffmpeg:0.18.1")
}
