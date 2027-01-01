// Antara shared KMP module — spec §1.
// Apple-only targets for now; androidMain exists as a dormant placeholder for
// the future Android reunification (§10 non-goals).
import java.util.Properties
import org.jetbrains.kotlin.gradle.plugin.mpp.KotlinNativeTarget
import org.jetbrains.kotlin.gradle.plugin.mpp.apple.XCFramework

plugins {
    kotlin("multiplatform")
    kotlin("plugin.serialization")
    id("com.rickclephas.kmp.nativecoroutines")
}

// The Intel Mac framework is a build of its own, on an older Kotlin; see
// settings.gradle.kts.
val macIntel = providers.gradleProperty("antara.macIntel").orNull == "true"

kotlin {
    // One combined XCFramework consumed by AppleApp (spec §1.1).
    val xcf = XCFramework("AntaraShared")

    val targets = if (macIntel) {
        // By name: Kotlin 2.5 refuses to compile a script that mentions the call.
        listOf(javaClass.getMethod("macosX64").invoke(this) as KotlinNativeTarget)
    } else {
        listOf(iosArm64(), iosSimulatorArm64(), macosArm64())
    }
    targets.forEach { target ->
        target.binaries.framework {
            baseName = "AntaraShared"
            binaryOption("bundleId", "com.sushil.antara.shared")
            // Every thread keeps pages of its own for every size of object. At
            // the standard 128 KB that held 75 MB for about 10 MB of objects.
            binaryOption("fixedBlockPageSize", "16")
            // One byte a character where that is enough, as it is for the
            // 3 MB player script and nearly every key and URL.
            binaryOption("latin1Strings", "true")
            isStatic = true
            xcf.add(this)
        }
    }

    sourceSets {
        commonMain.dependencies {
            implementation(project(":innertubex"))
            implementation("io.ktor:ktor-client-core:3.6.3")
            implementation("io.ktor:ktor-client-content-negotiation:3.6.3")
            implementation("io.ktor:ktor-serialization-kotlinx-json:3.6.3")
            implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
            implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
            implementation("com.rickclephas.kmp:kmp-nativecoroutines-core:${if (macIntel) "1.0.7" else "1.0.8"}")
            // sqldelight: add only if upstream Room usage is confirmed (spec §1.1).
        }

        commonTest.dependencies {
            implementation(kotlin("test"))
            implementation("io.ktor:ktor-client-mock:3.6.3")
            // For `runTest` only. Kotlin/Native's `kotlin.test` refuses a `suspend`
            // test function outright, and a `@Test` that blocks the test thread
            // instead is how a suspended read deadlocks in CI rather than in a
            // screenshot.
            implementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.11.0")
        }

        // The Darwin Ktor engine only resolves for Apple targets, so it lives in
        // appleMain — the common ancestor of every configured Apple target.
        appleMain.dependencies {
            implementation("io.ktor:ktor-client-darwin:3.6.3")
            // The party socket is NSURLSessionWebSocketTask, not Ktor: Ktor 3.2's
            // client websockets plugin is an empty shell on Darwin, and the platform
            // API is both shorter and gives the close code and ping/pong this
            // protocol needs.
        }
    }
}

// ---- Build-time configuration ---------------------------------------------
//
// Antara's own server is the default, as in the Android app. Both sources below are
// gitignored or outside the repository and replace it for one build; a blank value
// counts as unset. Listeners can still enter another server in the app.
val localProps = Properties().apply {
    val f = rootProject.file("local.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

/** The party server to bake in. */
val listenTogetherServer: String = (
    localProps.getProperty("LISTEN_TOGETHER_SERVER")?.takeIf { it.isNotBlank() }
        ?: System.getenv("LISTEN_TOGETHER_SERVER")?.takeIf { it.isNotBlank() }
        ?: "https://antara-listen-together.onrender.com"
    ).trim()

// Escaped for a Kotlin string literal, because a server address reaches this file
// from a text file a person edited and `\` or `"` in it must not become a syntax
// error in generated code.
val escaped = listenTogetherServer.replace("\\", "\\\\").replace("\"", "\\\"").replace("$", "\${'$'}")

val generatedDir = layout.buildDirectory.dir("generated/listentogether").get().asFile
val generateDefaults = tasks.register("generateDefaults") {
    val out = File(generatedDir, "com/sushil/antara/BuildDefaults.kt")
    val localFile = rootProject.file("local.properties")
    // Declared as an input, which it was not, and the consequence was that editing
    // `local.properties` did nothing: the task had an output and no inputs, so Gradle
    // considered it up to date and the address kept whatever it was generated with.
    // That is the worst possible failure for this file — a build-time value that
    // silently refuses to change, so a distributor who removes a server ships the
    // server anyway. A missing file is a legitimate input state, not an error: the
    // default above is the shipped one. `files` rather than `file(...).optional()`:
    // Gradle validates a single-file input as existing even when it is optional, so
    // a fresh checkout failed here; a file collection may name a file that is absent.
    inputs.files(localFile)
    inputs.property("listenTogetherServer", listenTogetherServer)
    outputs.file(out)
    doLast {
        out.parentFile.mkdirs()
        out.writeText(
            """
            |// GENERATED by shared/build.gradle.kts — do not edit, do not commit.
            |package com.sushil.antara
            |
            |/** Build-time configuration. See `shared/build.gradle.kts` for where each value comes from. */
            |object BuildDefaults {
            |    /**
            |     * The party server baked into this build: Antara's own, unless the
            |     * distributor named another. A server the listener enters wins over it.
            |     */
            |    const val LISTEN_TOGETHER_SERVER: String = "$escaped"
            |}
            |
            """.trimMargin(),
        )
    }
}

kotlin.sourceSets.commonMain.get().kotlin.srcDir(generatedDir)

// Every Kotlin compile in this module, by name: the klib-metadata task this
// project used to have no longer exists under that name, and a task that fails to
// resolve fails the *configuration*, not just a build.
tasks.matching { it.name.startsWith("compile") && it.name.contains("Kotlin") }
    .configureEach { dependsOn(generateDefaults) }
