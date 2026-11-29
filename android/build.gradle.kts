// Batch 12+13+14 fix (2026-11-29): Agora RTC Engine reads the
// root project's ext.compileSdkVersion (default 31) — its
// androidx.fragment 1.7.1 dependency needs compileSdk 34+.
// Set it to 37 to match the app's compileSdk (permission_handler
// needs 37+; Agora needs 34+).
extra["compileSdkVersion"] = 37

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
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach {
        enabled = false
    }
}
