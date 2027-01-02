# Tailwind Native for SwiftUI

Requires Swift 6.4 and macOS 26 / iOS 26 / tvOS 26 or later.

Configure the registry in your consuming project:

```sh
swift package-registry set --scope hotaritobu https://swift.cloudsmith.io/hotaritobu/tailwind-native/
```

Add the package dependency to `Package.swift`:

```swift
.package(id: "hotaritobu.tailwind-swiftui", from: "0.1.0")
```

Add the `TailwindSwiftUI` product to your target's dependencies:

```swift
.product(name: "TailwindSwiftUI", package: "hotaritobu.tailwind-swiftui")
```

```swift
import TailwindSwiftUI

TW.Preflight {
    TW.Box(
        .flex(.col).items(.start).gap(4).p(6)
        .bg(.white).dark(.bg(.slate900))
        .border(color: .slate200).dark(.border(color: .slate800))
        .rounded(.xl)
    ) {
        TW.Heading(
            "Welcome",
            .text(.xl).font(.bold).text(.slate900).dark(.text(.white)),
            level: .h1
        )
        TW.Text(
            "Build native UIs with Tailwind utilities.",
            .text(.sm).text(.slate600).dark(.text(.slate400))
        )
        TW.Box(.flex().items(.center).gap(3)) {
            TW.Button(
                onClick: continueAction,
                .px(4).py(2).rounded(.lg)
                .bg(.blue500).hover(.bg(.blue600)).dark(.bg(.blue700))
                .text(.sm).font(.semibold).text(.white)
            ) {
                TW.Text("Continue")
            }
            TW.Button(onClick: cancelAction) {
                TW.Text("Cancel")
            }
        }
    }
}
```

## Development

Run the following in this directory:

```sh
mise install
mise run fmt
mise run lint
mise run build
mise run test
```

Full Xcode is required for iOS and tvOS device builds and simulator tests.
