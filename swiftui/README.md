# Tailwind Native for SwiftUI

Clone this repository and add this directory as a local Swift Package dependency. Link the `TailwindSwiftUI` product. Requires Swift 6.4 and macOS 26 / iOS 26 / tvOS 26 or later.

```swift
.package(path: "../tailwind-native/swiftui")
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
mise run build
mise run test
```

Full Xcode is required for iOS and tvOS device builds and simulator tests.
