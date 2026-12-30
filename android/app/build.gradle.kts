plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.hebsmsfilter.app"
    compileSdk = 35
    defaultConfig {
        applicationId = "com.hebsmsfilter.app"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "0.1"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}

// אותו מודל ואותו סמל כמו באייפון
val shared = tasks.register("copyShared") {
    doLast {
        copy { from("../../ios/Shared/model.bin"); into("src/main/assets") }
        copy { from("../../ios/App/Assets.xcassets/AppIcon.appiconset/icon.png"); into("src/main/res/drawable-nodpi") }
    }
}
tasks.named("preBuild") { dependsOn(shared) }
