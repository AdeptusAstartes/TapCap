// Kotlin support is built into AGP 9; only the Compose compiler plugin is applied separately.
plugins {
    id("com.android.application") version "9.5.1" apply false
    id("org.jetbrains.kotlin.plugin.compose") version "2.4.10" apply false
}
