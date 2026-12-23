// This project's own classpath, locked in buildscript-gradle.lockfile
// (CI-1; how the locks work is in app/build.gradle.kts).
buildscript {
    configurations.classpath {
        resolutionStrategy.activateDependencyLocking()
    }
}

allprojects {
    repositories {
        google()
        // Flutter's own libraries are only in Flutter's repository, which
        // its plugin adds. Asked for here first, Maven Central's 429 (too
        // many requests) failed the build where its 404 would not.
        mavenCentral { content { excludeGroup("io.flutter") } }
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
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
