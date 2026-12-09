allprojects {
    repositories {
        maven {
            name = "MyketGoogleMirror"
            url = uri("https://maven.myket.ir")
            content {
                includeGroupByRegex("androidx(\\..*)?")
                includeGroupByRegex("com\\.android\\.tools(\\..*)?")
            }
        }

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
    // audio_service 0.18.19 pins its Android buildscript to AGP 9.0.1,
    // which is not published by the configured Google Maven endpoint.
    // Reuse the AGP version already declared by this Flutter host project.
    buildscript.configurations.getByName("classpath").resolutionStrategy.force(
        "com.android.tools.build:gradle:9.3.1",
    )
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
