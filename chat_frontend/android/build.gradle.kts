allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")

    // Một số plugin bên thứ ba (vd receive_sharing_intent, audioplayers) compile Java ở
    // 1.8 nhưng Kotlin ở phiên bản mới → lệch JVM target khiến build fail. Ép mọi
    // subproject về cùng 17. Java phải chỉnh qua android.compileOptions trong afterEvaluate
    // vì AGP ghi đè cấu hình JavaCompile khi evaluate.
    tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
        compilerOptions {
            jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
        }
    }
    // :app đã cấu hình 17 và đã evaluate xong (do evaluationDependsOn) nên bỏ qua để
    // tránh lỗi "finalized". Chỉnh trong afterEvaluate để chạy sau build.gradle của plugin
    // (nếu không plugin sẽ set lại 1.8 và ghi đè cấu hình của ta).
    if (name != "app") {
        afterEvaluate {
            extensions.findByType<com.android.build.gradle.BaseExtension>()?.compileOptions {
                sourceCompatibility = JavaVersion.VERSION_17
                targetCompatibility = JavaVersion.VERSION_17
            }
        }
    }
}

// Đồng bộ Kotlin jvmTarget = 17 cho MỌI module (kể cả plugin bên thứ ba). Khi
// Gradle chạy bằng JDK 21 (JBR của Android Studio), một số plugin để Kotlin nhảy
// lên 21 trong khi Java vẫn 1.8 → lỗi build. Ép Kotlin về 17 giữ bytecode nhất
// quán. Mức chênh Java(1.8)/Kotlin(17) còn lại được hạ xuống warning trong
// gradle.properties (kotlin.jvm.target.validation.mode=warning) — an toàn với Android.
subprojects {
    tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
        compilerOptions {
            jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
