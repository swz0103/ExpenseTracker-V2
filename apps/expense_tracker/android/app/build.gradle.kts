import java.util.Properties

// The Flutter Gradle Plugin's own dependencies come on this classpath:
// locked in app/buildscript-gradle.lockfile (see `dependencyLocking` below).
buildscript {
    configurations.classpath {
        resolutionStrategy.activateDependencyLocking()
    }
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing comes from android/key.properties (storeFile, storePassword,
// keyAlias, keyPassword), which is never committed. Without it a release
// build FAILS (see the task graph check below), unless it is asked for
// explicitly with -PallowDebugSignedRelease=true (flutter build ... -P
// allowDebugSignedRelease=true): then it is signed with the debug key, which
// cannot update the released app. CI builds that way and re-signs the
// APK in its `sign` job (.github/workflows/android.yml).
val allowDebugSignedRelease =
    providers.gradleProperty("allowDebugSignedRelease").orNull == "true"
// The play flavor's application id suffix, for Google Play only; none by
// default (see the play flavor below).
val playApplicationIdSuffix =
    providers.gradleProperty("playApplicationIdSuffix").orNull?.takeIf { it.isNotBlank() }
// Copies the device tests to the phone before they are installed, instead
// of streaming them: adb waits for ever now and then for an Android 7 to
// take a streamed one. Asked for by android-versions.yml alone: the option
// is adb's, and `installSideloadDebug` does not install with adb.
val copiedInstalls = providers.gradleProperty("copiedInstalls").orNull == "true"
val keyProperties =
    Properties().apply {
        val file = rootProject.file("key.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }

android {
    namespace = "io.github.swz0103.expensetracker"
    // Written out rather than taken from Flutter's defaults, so a Flutter
    // upgrade cannot move them unseen (Flutter 3.47.5 gives 36, 24, 36).
    // Compiled against 36.1, the minor release androidx.biometric 1.4.0
    // asks for (its AAR metadata); the target stays 36.
    compileSdk {
        version = release(36) { minorApiLevel = 1 }
    }
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Tests on a phone or the emulator (src/androidTest), run by emulator.yml.
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        applicationId = "io.github.swz0103.expensetracker"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 24
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Two builds of the same app (the package name is the same for now):
    //   sideload  what is published on GitHub Releases: it updates itself
    //             (src/sideload: UpdateHandler.kt, UpdateWorker.kt, the
    //             REQUEST_INSTALL_PACKAGES permission, the FileProvider path
    //             of the downloaded APK).
    //   play      for Google Play, which does not allow an app to update
    //             itself by other means: none of that is in it (src/play
    //             has no-op stand-ins). Not published yet.
    // Dart reads the flavor as `appFlavor` (lib/src/core/platform/
    // distribution.dart).
    flavorDimensions += "distribution"
    productFlavors {
        create("sideload") { dimension = "distribution" }
        create("play") {
            dimension = "distribution"
            // Reserved for Google Play (docs/release.md "上架
            // Google Play 前"): an id of its own, so the Play build and
            // the sideloaded one (signed with different keys) install side
            // by side instead of refusing each other. Off unless asked
            // (-PplayApplicationIdSuffix=.play); nothing builds with it yet.
            playApplicationIdSuffix?.let { applicationIdSuffix = it }
        }
    }

    signingConfigs {
        if (!keyProperties.isEmpty()) {
            create("release") {
                storeFile = rootProject.file(keyProperties.getProperty("storeFile"))
                storePassword = keyProperties.getProperty("storePassword")
                keyAlias = keyProperties.getProperty("keyAlias")
                keyPassword = keyProperties.getProperty("keyPassword")
            }
        }
    }

    // Android Lint, run by CI (.github/workflows/android.yml): an error
    // fails the build. The warnings found when it was added are kept in
    // lint-baseline.xml (each judged not worth a change: preview texts in
    // the widgets' layouts, attributes newer Android reads and older
    // ignores, library versions only the lockfiles' workflow can move);
    // a new warning is reported.
    lint {
        baseline = file("lint-baseline.xml")
        abortOnError = true
    }

    if (copiedInstalls) installation.installOptions += "--no-streaming"

    testOptions {
        unitTests.all {
            // The app's shared test fixtures (test/fixtures), by an absolute
            // path, so a Kotlin test reads them from any working directory.
            it.systemProperty(
                "expensetracker.fixtures",
                file("../../test/fixtures").absolutePath,
            )
        }
    }

    buildTypes {
        // What is run from a computer has an id of its own, and stands
        // beside the app a person keeps their books in: `flutter
        // run`, `flutter drive` and connectedAndroidTest uninstall the app
        // of the same id, and its books go with it.
        listOf("debug", "profile").forEach { type ->
            getByName(type) { applicationIdSuffix = ".dev" }
        }
        release {
            // Phones in use are 64-bit ARM: a release carries only that
            // architecture (as CI's --target-platform android-arm64 builds
            // it). Set here rather than in defaultConfig, so debug and
            // profile builds still run on the x86_64 emulator
            // (emulator.yml).
            ndk {
                abiFilters += listOf("arm64-v8a")
            }
            // R8 keeps what is found by name at run time (WorkManager's
            // database and workers).
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // Without the key only an explicit opt-in gets this far (the
            // check below the android block): then the debug key signs it.
            signingConfig =
                if (keyProperties.isEmpty()) {
                    signingConfigs.getByName("debug")
                } else {
                    signingConfigs.getByName("release")
                }
        }
    }
}

// The long-press shortcuts (src/main/shortcuts/shortcuts.xml) name the
// app they open by its application id, which the play flavor may change
// (-PplayApplicationIdSuffix): res/xml/shortcuts.xml is written for each
// build with that build's own id, so a shortcut never opens the other app.
abstract class ShortcutsTask : DefaultTask() {
    @get:InputFile
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val template: RegularFileProperty

    @get:Input
    abstract val applicationId: Property<String>

    @get:OutputDirectory
    abstract val outputDir: DirectoryProperty

    @TaskAction
    fun write() {
        val xml = outputDir.get().dir("xml").asFile
        xml.deleteRecursively()
        xml.mkdirs()
        val text = template.get().asFile.readText()
        check("\${applicationId}" in text) { "shortcuts.xml names no \${applicationId}" }
        xml.resolve("shortcuts.xml").writeText(text.replace("\${applicationId}", applicationId.get()))
    }
}

androidComponents {
    onVariants { variant ->
        val shortcuts =
            tasks.register<ShortcutsTask>("write${variant.name.replaceFirstChar { it.uppercase() }}Shortcuts") {
                template.set(file("src/main/shortcuts/shortcuts.xml"))
                applicationId.set(variant.applicationId)
            }
        variant.sources.res?.addGeneratedSourceDirectory(shortcuts, ShortcutsTask::outputDir)
    }
}

// A release APK or bundle without the release key is refused, so nobody
// ships (or is handed) one that the released app cannot be updated from.
gradle.taskGraph.whenReady {
    val packagesRelease =
        allTasks.any {
            it.project == project &&
                Regex("^(assemble|package|bundle)[A-Za-z]*Release$").matches(it.name)
        }
    if (packagesRelease && keyProperties.isEmpty && !allowDebugSignedRelease) {
        throw GradleException(
            "No release key: android/key.properties is missing, so this release " +
                "build would be signed with the debug key and could not update " +
                "the released app. Create android/key.properties (storeFile, " +
                "storePassword, keyAlias, keyPassword), or, to build a " +
                "debug-signed release on purpose (CI does, then re-signs it), " +
                "pass -PallowDebugSignedRelease=true.",
        )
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

// Dependency locking: the versions every Android library resolves
// to, direct and transitive, are kept in app/gradle.lockfile for what
// ships (the release builds) and what the Kotlin tests run on (the debug
// builds), and the plugins' in the buildscript lockfiles (here, android/
// and settings). An update to any of them is then a reviewed change of
// the lockfile, which Dependabot cannot slip by and the supply-chain scan
// (osv-scanner) reads.
//
// Gradle checks a lockfile only once it exists (the default lock mode):
// a build that resolves a version other than the locked one, or a library
// the lockfile does not list, fails. The lockfiles are written where the
// Flutter engine's own Maven repository can be reached, by.
// github/workflows/gradle-locks.yml (on a pull request that changes the
// Android build, a Dependabot one too, or any workflow, or by hand), which
// keeps them
// as an artifact to commit and fails while they differ from the committed
// ones. tooling/architecture_checks/test/gradle_locking_test.dart keeps
// this set-up in place.
//
// Left out of the locks:
// - io.flutter:*, the engine's own artifacts (libflutter.so, the
//   embedding): their version is the engine's commit, set by the Flutter
//   SDK the workflows pin, and which architectures come depends on
//   --target-platform. The libraries the embedding depends on
//   (androidx.window, androidx.fragment, androidx.tracing, relinker, ...)
//   are locked like any other, so a Flutter SDK bump needs fresh
//   lockfiles: gradle-locks.yml runs on any workflow change, which is
//   where the SDK is pinned.
// - -PlenientDependencyLocks=true: the emulator workflow adds
//   integration_test to the debug build on purpose (emulator.yml), which
//   brings test libraries no lockfile lists; it only warns there.
val lockedClasspath = Regex("^\\w+(Debug|Release)RuntimeClasspath$")
configurations.matching { lockedClasspath.matches(it.name) }.configureEach {
    resolutionStrategy.activateDependencyLocking()
}
dependencyLocking {
    ignoredDependencies.add("io.flutter:*")
    if (providers.gradleProperty("lenientDependencyLocks").orNull == "true") {
        lockMode.set(LockMode.LENIENT)
    }
}

dependencies {
    // BiometricPrompt for the Keystore key in MainActivity.kt.
    implementation("androidx.biometric:biometric:1.4.0")
    // EXIF read alike on every Android version, mirrored photos included.
    implementation("androidx.exifinterface:exifinterface:1.4.1")
    // Google sign-in for backups on Drive (drive.file), in MainActivity.kt.
    implementation("com.google.android.gms:play-services-auth:22.0.0")
    // X25519 and HKDF for sealing items into the ledger's inbox
    // (InboxWriter.kt), on every Android version the app runs on.
    implementation("com.google.crypto.tink:tink-android:1.24.0")
    // Reading paper e-invoices' QR codes with Google's scanner (ScanHandler.kt).
    // It brings Google's data transport (com.google.android.datatransport),
    // which ML Kit's own classes call: excluded, the scanner would fail
    // when it logs. What would send its reports is taken out of the
    // manifest instead (AndroidManifest.xml, TelemetryManifestTest.kt).
    implementation("com.google.android.gms:play-services-code-scanner:16.1.0")
    // Fetching that scanner on first use when the app was not installed
    // from Play (ModuleInstall in ScanHandler.kt).
    implementation("com.google.android.gms:play-services-base:18.11.1")
    // Backups delivered while the app is closed (BackupWorker.kt).
    implementation("androidx.work:work-runtime:2.12.0")
    testImplementation("junit:junit:4.13.2")
    // On the emulator: the Keystore, notifications and their alarms, photos,
    // the background backup (src/androidTest).
    // The versions integration_test brings (runner 1.3.0, rules 1.2.0, the
    // emulator workflow adds it): the debug build pins them for the tests.
    androidTestImplementation("androidx.test.ext:junit:1.1.2")
    androidTestImplementation("androidx.test:runner:1.3.0")
    androidTestImplementation("androidx.test:rules:1.2.0")
    // Runs the background backup job in the test, without waiting hours.
    androidTestImplementation("androidx.work:work-testing:2.12.0")
}
