allprojects {
    repositories {
        google()
        mavenCentral()
        maven("https://jitpack.io") {
            // Hanya untuk libadb-android dan pustaka SPAKE2 miliknya.
            content { includeGroupByRegex("com\\.github\\.MuntashirAkon.*") }
        }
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
