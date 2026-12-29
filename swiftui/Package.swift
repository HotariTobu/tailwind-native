// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "TailwindSwiftUI",
    platforms: [.macOS(.v26), .iOS(.v26), .tvOS(.v26)],
    products: [.library(name: "TailwindSwiftUI", targets: ["TailwindSwiftUI"])],
    targets: [
        .target(name: "TailwindSwiftUI", resources: [.copy("Resources/LICENSE.tailwind")]),
        .testTarget(name: "TailwindSwiftUITests", dependencies: ["TailwindSwiftUI"]),
    ],
    swiftLanguageModes: [.v6]
)
