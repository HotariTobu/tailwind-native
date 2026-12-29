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
import SwiftUI
import TailwindSwiftUI

VStack(alignment: .leading, spacing: TW.spacing(4)) {
    Text("Welcome").text(.xl).font(TW.Weight.bold)
    Button("Continue", action: continueAction)
        .preflight()
        .px(4).py(2)
        .text(.white)
        .dark { view, active in
            view.bg(active ? TW.Palette.blue700 : TW.Palette.blue500)
        }
        .rounded(.lg)
}
.p(6)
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
