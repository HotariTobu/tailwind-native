pluginManagement {
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories { google(); mavenCentral() }
}
rootProject.name = "tailwind-jetpackcompose"

if (providers.gradleProperty("tailwind.material3").orNull == "true") {
    include(":material3")
}
