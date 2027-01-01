buildscript { dependencies { classpath(libs.kotlin.gradle.plugin) } }

plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.kotlin.compose)
    id("maven-publish")
}

group = "io.github.hotaritobu"

version = providers.gradleProperty("releaseVersion").getOrElse("0.0.0-SNAPSHOT")

android {
    namespace = "io.github.hotaritobu.tailwind.jetpackcompose"
    compileSdk = 37
    defaultConfig { minSdk = 31 }
    buildFeatures { compose = true }
    testOptions {
        unitTests.isIncludeAndroidResources = true
        // Robolectric's documented JDK 17+ reflection requirement, scoped to tests.
        val visualParityDir = providers.gradleProperty("visualParityDir")
        unitTests.all {
            it.maxHeapSize = "2g"
            it.jvmArgs(
                "--add-opens=java.base/jdk.internal.access=ALL-UNNAMED",
                "--enable-native-access=ALL-UNNAMED",
            )
            visualParityDir.orNull?.let { dir ->
                val refDir = file(dir)
                it.systemProperty("visualParityDir", dir)
                it.inputs
                    .file(refDir.resolve("cases.json"))
                    .withPropertyName("visualParityCases")
                    .withPathSensitivity(PathSensitivity.RELATIVE)
                    .optional()
                it.inputs
                    .dir(refDir.resolve("fonts"))
                    .withPropertyName("visualParityFonts")
                    .withPathSensitivity(PathSensitivity.RELATIVE)
                    .optional()
                it.inputs
                    .dir(refDir.resolve("browser"))
                    .withPropertyName("visualParityBrowserRefs")
                    .withPathSensitivity(PathSensitivity.RELATIVE)
                    .optional()
            }
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }
    publishing { singleVariant("release") { withSourcesJar() } }
}

kotlin {
    jvmToolchain(25)
    compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_21) }
}

dependencies {
    api(platform(libs.compose.bom))
    api(libs.compose.foundation)
    api(libs.compose.ui)
    testImplementation(libs.junit)
    testImplementation(libs.robolectric)
    testImplementation(libs.espresso.core)
    testImplementation(libs.compose.test.junit4)
    debugImplementation(libs.compose.test.manifest)
}

afterEvaluate {
    val registryUsername = providers.environmentVariable("REGISTRY_USERNAME")
    val registryPassword = providers.environmentVariable("REGISTRY_PASSWORD")
    publishing {
        repositories {
            maven {
                name = "Cloudsmith"
                url = uri("https://maven.cloudsmith.io/hotaritobu/tailwind-native/")
                credentials {
                    username = registryUsername.orNull
                    password = registryPassword.orNull
                }
            }
        }
        publications {
            register<MavenPublication>("release") {
                from(components["release"])
                artifactId = "tailwind-jetpackcompose"
                pom {
                    name.set("Tailwind Jetpack Compose")
                    description.set("Tailwind CSS v4 utilities for Jetpack Compose.")
                    url.set("https://github.com/HotariTobu/tailwind-native")
                    licenses {
                        license {
                            name.set("CC0 1.0 Universal")
                            url.set("https://creativecommons.org/publicdomain/zero/1.0/")
                        }
                        license {
                            name.set("MIT License (Tailwind CSS upstream notice)")
                            url.set("https://github.com/tailwindlabs/tailwindcss/blob/main/LICENSE")
                        }
                    }
                    developers {
                        developer {
                            id.set("HotariTobu")
                            url.set("https://github.com/HotariTobu")
                        }
                    }
                    scm {
                        url.set("https://github.com/HotariTobu/tailwind-native")
                        connection.set("scm:git:git://github.com/HotariTobu/tailwind-native.git")
                        developerConnection.set(
                            "scm:git:ssh://git@github.com/HotariTobu/tailwind-native.git",
                        )
                    }
                }
            }
        }
    }
}

// AGP's source archive omits Android resources; preserve the upstream notice there too.
tasks.withType<org.gradle.jvm.tasks.Jar>().configureEach {
    if (name == "sourceReleaseJar") {
        from("src/main/resources/META-INF/tailwind-jetpackcompose/LICENSE.tailwind") {
            into("META-INF/tailwind-jetpackcompose")
        }
    }
}
