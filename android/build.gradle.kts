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
// Modules Android anciens compilés contre une version trop vieille d'Android (ex.
// native_device_orientation 1.2.1, apporté par apivideo_live_stream : android-31, alors que
// androidx demande 34 ou plus) : ils sont compilés contre l'Android de l'application (37).
// N'élève que la version de compilation, jamais la version minimale des appareils.
subprojects {
    afterEvaluate {
        if (plugins.hasPlugin("com.android.library")) {
            withGroovyBuilder { "android" { "compileSdkVersion"(37) } }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
