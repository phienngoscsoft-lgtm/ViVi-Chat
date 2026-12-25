import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Khoá ký bản phát hành. File `android/key.properties` KHÔNG được commit (chứa
// mật khẩu) — xem android/key.properties.example và docs-app-chat/mobile-release-signing.md.
//
// Vì sao phải có: Android chỉ cho cập nhật đè khi bản mới ký CÙNG khoá với bản
// đang cài. Ký bằng debug keystore (mặc định của Flutter) thì mỗi máy build ra
// một chữ ký khác nhau, đổi máy là người dùng không update được nữa mà phải gỡ
// app — mất sạch dữ liệu cục bộ.
val keystoreProperties = Properties().apply {
    val keystorePropertiesFile = rootProject.file("key.properties")
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}

// Phân biệt BA trạng thái, vì mỗi trạng thái cần một cách xử lý khác nhau:
//
//  1. Chưa cấu hình gì (không có key.properties, hoặc mới `cp` từ file mẫu mà
//     chưa điền — nhận ra nhờ placeholder "<"): lùi về debug key kèm cảnh báo.
//     KHÔNG được fail build, nếu không người mới clone repo là tắc ngay.
//  2. Đã cấu hình nhưng file keystore không tồn tại (đổi máy mà quên chép file
//     .jks sang): FAIL với thông báo rõ ràng. Im lặng lùi về debug ở đây mới
//     nguy hiểm — sẽ phát nhầm APK ký debug mà không ai biết.
//  3. Cấu hình đầy đủ: ký bằng khoá thật.
val configuredStoreFile = keystoreProperties.getProperty("storeFile")
    ?.takeIf { it.isNotBlank() && !it.contains("<") }
val releaseKeystore = configuredStoreFile?.let { file(it) }
if (releaseKeystore != null && !releaseKeystore.exists()) {
    throw GradleException(
        "android/key.properties trỏ tới keystore không tồn tại: $releaseKeystore\n" +
            "Sửa dòng storeFile cho đúng, hoặc xoá android/key.properties để build " +
            "tạm bằng debug key. Xem docs-app-chat/mobile-release-signing.md."
    )
}
val hasReleaseKeystore = releaseKeystore != null

android {
    namespace = "com.vivichat.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.vivichat.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // Không có key.properties (máy dev mới clone, CI chưa cấu hình) thì lùi
            // về debug key để `flutter run --release` vẫn chạy được. Bản đó CHỈ để
            // thử tại chỗ — tuyệt đối không phát cho người dùng, vì chữ ký debug
            // khác nhau giữa các máy nên bản cập nhật sau sẽ không cài đè được.
            signingConfig = if (hasReleaseKeystore) {
                signingConfigs.getByName("release")
            } else {
                logger.warn(
                    "CẢNH BÁO: thiếu android/key.properties — APK release đang ký bằng " +
                        "debug key, KHÔNG dùng để phát hành."
                )
                signingConfigs.getByName("debug")
            }
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")

    // Nén video trước khi gửi (VideoTranscodeChannel.kt). Phải CÙNG phiên bản với
    // media3-exoplayer mà video_player_android kéo về: các module Media3 lệch
    // phiên bản nhau sẽ lỗi lúc chạy. Nâng video_player thì nâng theo ở đây.
    val media3Version = "1.9.2"
    implementation("androidx.media3:media3-transformer:$media3Version")
    implementation("androidx.media3:media3-effect:$media3Version")
    implementation("androidx.media3:media3-common:$media3Version")

    testImplementation("junit:junit:4.13.2")
}

flutter {
    source = "../.."
}

// Firebase (push) chỉ bật khi đã đặt google-services.json của project Firebase
// riêng cho ViVi Chat vào android/app/ — chưa có thì app vẫn build và chạy, chỉ
// thiếu thông báo đẩy.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}
