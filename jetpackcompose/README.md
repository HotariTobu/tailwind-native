# Tailwind Native for Jetpack Compose

Requires JDK 25 and Android SDK 37, with minimum Android API 31.

Add the repository to your app's `settings.gradle.kts`:

```kotlin
dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://dl.cloudsmith.io/public/hotaritobu/tailwind-native/maven/") }
    }
}
```

Add the dependency to your app module's `build.gradle.kts`:

```kotlin
dependencies {
    implementation("io.github.hotaritobu:tailwind-jetpackcompose:0.1.0")
}
```

```kotlin
import io.github.hotaritobu.tailwind.jetpackcompose.*
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight

Column(modifier = Modifier.p(6), verticalArrangement = TW.gap(4)) {
    BasicText("Welcome", style = TextStyle.Default.preflight().text(TW.TextSize.Xl).font(FontWeight.Bold))
    Box(Modifier.rounded(TW.Radius.Lg).bg(TW.Palette.blue500)
        .clickable(role = Role.Button, onClick = ::continueAction).px(4).py(2)) {
        BasicText("Continue", style = TextStyle.Default.preflight().text(TW.Palette.white))
    }
}
```

## Development

Run the following in this directory:

```sh
ANDROID_SDK_ACCEPT_LICENSES=1 mise install
mise run fmt
mise run lint
mise run build
mise run test
```
