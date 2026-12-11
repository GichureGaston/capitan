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

// Flutter plugins (e.g. flutter_timezone) may declare older JVM targets than
// the app/AGP expect. Align Java and Kotlin compile targets across subprojects
// to avoid "Inconsistent JVM Target Compatibility" build failures.
subprojects {
    fun configureAndroidJvm() {
        val androidExt = extensions.findByName("android") ?: return
        runCatching {
            val compileOptions = androidExt.javaClass.getMethod("getCompileOptions").invoke(androidExt)
            compileOptions.javaClass.getMethod("setSourceCompatibility", JavaVersion::class.java)
                .invoke(compileOptions, JavaVersion.VERSION_17)
            compileOptions.javaClass.getMethod("setTargetCompatibility", JavaVersion::class.java)
                .invoke(compileOptions, JavaVersion.VERSION_17)
        }
    }

    // Configure as soon as the Android plugin is applied, so extension values
    // are in place before tasks are finalized.
    pluginManager.withPlugin("com.android.library") { configureAndroidJvm() }
    pluginManager.withPlugin("com.android.application") { configureAndroidJvm() }

    afterEvaluate {
        configureAndroidJvm()
    }

    tasks.withType<JavaCompile>().configureEach {
        sourceCompatibility = JavaVersion.VERSION_17.toString()
        targetCompatibility = JavaVersion.VERSION_17.toString()
    }

    tasks.configureEach {
        if (!name.startsWith("compile") || !name.contains("Kotlin")) return@configureEach
        runCatching {
            val getCompilerOptions = javaClass.getMethod("getCompilerOptions")
            val compilerOptions = getCompilerOptions.invoke(this)
            val getJvmTarget = compilerOptions.javaClass.getMethod("getJvmTarget")
            @Suppress("UNCHECKED_CAST")
            val jvmTarget = getJvmTarget.invoke(compilerOptions) as org.gradle.api.provider.Property<Any>
            val jvmTargetClass = Class.forName("org.jetbrains.kotlin.gradle.dsl.JvmTarget")
            val jvm17 = jvmTargetClass.getMethod("fromTarget", String::class.java).invoke(null, "17")!!
            jvmTarget.set(jvm17)
        }.recoverCatching {
            // Older Kotlin Gradle plugin API fallback.
            val getKotlinOptions = javaClass.getMethod("getKotlinOptions")
            val kotlinOptions = getKotlinOptions.invoke(this)
            kotlinOptions.javaClass.getMethod("setJvmTarget", String::class.java).invoke(kotlinOptions, "17")
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
