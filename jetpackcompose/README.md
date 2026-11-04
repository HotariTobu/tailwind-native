# Tailwind Native for Jetpack Compose

Requires JDK 25 and Android SDK 37, with minimum Android API 31. Add a composite build in your app's `settings.gradle.kts`:

```kotlin
includeBuild("../tailwind-native/jetpackcompose")
```

Add `implementation("dev.tailwind:tailwind-jetpackcompose:0.1.0")` to your dependencies. To use a local Maven artifact instead, run `mise run publish` in `jetpackcompose/` and add `mavenLocal()` to the consumer's repositories.

```kotlin
import dev.tailwind.nativeui.*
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
    Box(Modifier.rounded(TW.Radius.Lg).bg(Palette.blue500)
        .clickable(role = Role.Button, onClick = ::continueAction).px(4).py(2)) {
        BasicText("Continue", style = TextStyle.Default.preflight().text(Palette.white))
    }
}
```

## Development

Install [mise](https://mise.jdx.dev/) and Android SDK API 37. Set `ANDROID_HOME` to the SDK directory, or set `sdk.dir` in an untracked `local.properties` in this directory.

Run the following in this directory:

```sh
mise install
mise run test
mise run build
mise run lint
```
