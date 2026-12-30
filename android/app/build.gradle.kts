import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // Plugin của Flutter phải đứng sau plugin của Android và Kotlin.
    id("dev.flutter.flutter-gradle-plugin")
}

// Các giá trị --dart-define, Flutter truyền sang dạng Base64 cách nhau bằng dấu phẩy.
val dartDefines: Map<String, String> = (findProperty("dart-defines") as String? ?: "")
    .split(",").filter { it.isNotEmpty() }
    .associate { String(Base64.getDecoder().decode(it)).run { substringBefore("=") to substringAfter("=") } }

// Khoá ký phát hành: tệp android/key.properties, hoặc biến môi trường trên máy dựng tự động.
val keyProperties = Properties().apply {
    rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) }
}
fun signing(name: String, env: String): String? = keyProperties.getProperty(name) ?: System.getenv(env)?.ifEmpty { null }
val keystore = signing("storeFile", "HTC_KEYSTORE")

android {
    namespace = "vn.hitechcloud.authenticator"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "vn.hitechcloud.authenticator"
        minSdk = maxOf(24, flutter.minSdkVersion)
        targetSdk = flutter.targetSdkVersion
        // Các bản trước tách theo kiến trúc nên mang số từ 1000 tới 4999. Tệp chung phải lớn hơn mới cài đè được.
        versionCode = 5000 + flutter.versionCode
        versionName = flutter.versionName

        // Google quy định địa chỉ trả về là mã ứng dụng viết ngược; Dropbox là db-<khoá>.
        val google = dartDefines["GOOGLE_CLIENT_ID_ANDROID"].orEmpty()
        val dropbox = dartDefines["DROPBOX_APP_KEY"].orEmpty()
        manifestPlaceholders["googleScheme"] =
            if (google.isEmpty()) "vn.hitechcloud.authenticator.google" else google.split(".").reversed().joinToString(".")
        manifestPlaceholders["dropboxScheme"] =
            if (dropbox.isEmpty()) "vn.hitechcloud.authenticator.dropbox" else "db-$dropbox"
    }

    // Một tệp dùng cho mọi máy: nén thư viện gốc lại để tệp tải về không phình ra.
    packaging.jniLibs.useLegacyPackaging = true

    signingConfigs {
        if (keystore != null) create("release") {
            storeFile = file(keystore)
            storePassword = signing("storePassword", "HTC_KEYSTORE_PASSWORD")
            keyAlias = signing("keyAlias", "HTC_KEY_ALIAS")
            keyPassword = signing("keyPassword", "HTC_KEY_PASSWORD") ?: storePassword
        }
    }

    // Kiểm thử phần gốc chạy ngay trên máy dựng, không cần máy ảo: ./gradlew :app:testDebugUnitTest
    testOptions.unitTests.isIncludeAndroidResources = true

    buildTypes {
        release {
            // Không có khoá phát hành thì ký bằng khoá gỡ lỗi, chỉ để cài thử.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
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
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16")
}

// Plugin Flutter chép tài nguyên vào cùng chỗ mà quên báo thứ tự cho phần kiểm thử.
tasks.matching { it.name == "packageDebugUnitTestForUnitTest" }.configureEach { dependsOn("copyFlutterAssetsDebug") }

// Bản Android 7 và 14 chạy trên máy dựng. Để Gradle tải và nhớ sẵn, vì Robolectric tự tải thì không dùng bộ nhớ đệm.
val androidJars = tasks.register<Sync>("androidJars") {
    for (v in listOf("7.0.0_r1-robolectric-r1-i7", "14-robolectric-10818077-i7")) {
        from(configurations.detachedConfiguration(dependencies.create("org.robolectric:android-all-instrumented:$v")).apply { isTransitive = false })
    }
    into(layout.buildDirectory.dir("android-jars"))
}
tasks.withType<Test>().configureEach {
    dependsOn(androidJars)
    systemProperty("robolectric.offline", "true")
    systemProperty("robolectric.dependency.dir", layout.buildDirectory.dir("android-jars").get().asFile.path)
}
