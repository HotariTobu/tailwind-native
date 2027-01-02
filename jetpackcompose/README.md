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

TW.Preflight {
    TW.Box(
        TW.flex(TW.FlexDirection.Col).items(TW.AlignItems.Start).gap(4).p(6)
            .bg(TW.Color.White).dark(TW.bg(TW.Color.Slate900))
            .border(color = TW.Color.Slate200).dark(TW.border(color = TW.Color.Slate800))
            .rounded(TW.Radius.Xl),
    ) {
        TW.Heading(
            "Welcome",
            TW.text(TW.TextSize.Xl).font(TW.FontWeight.Bold)
                .text(TW.Color.Slate900).dark(TW.text(TW.Color.White)),
            level = TW.HeadingLevel.H1,
        )
        TW.Text(
            "Build native UIs with Tailwind utilities.",
            TW.text(TW.TextSize.Sm)
                .text(TW.Color.Slate600).dark(TW.text(TW.Color.Slate400)),
        )
        TW.Box(TW.flex().items(TW.AlignItems.Center).gap(3)) {
            TW.Button(
                onClick = ::continueAction,
                TW.px(4).py(2).rounded(TW.Radius.Lg)
                    .bg(TW.Color.Blue500).hover(TW.bg(TW.Color.Blue600)).dark(TW.bg(TW.Color.Blue700))
                    .text(TW.TextSize.Sm).font(TW.FontWeight.Semibold).text(TW.Color.White),
            ) {
                TW.Text("Continue")
            }
            TW.Button(onClick = ::cancelAction) {
                TW.Text("Cancel")
            }
        }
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
