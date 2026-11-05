// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "TailwindNative",
    platforms: [.iOS(.v26), .macOS(.v26), .tvOS(.v26), .watchOS(.v26)],
    products: [.library(name: "swiftui", targets: ["swiftui"])],
    targets: [
        .target(name: "swiftui", resources: [.copy("Resources/LICENSE.tailwind")]),
        .testTarget(name: "swiftuiTests", dependencies: ["swiftui"], resources: [.copy("Fixtures/TransformChain")])
    ],
    swiftLanguageModes: [.v6]
)
