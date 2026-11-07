#if os(macOS)
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class CircularAccentState: ObservableObject {
    @Published var active = false
    @Published var restored = false
    @Published var removeSecond = false
}

private struct CircularAccentScene: View {
    @ObservedObject var state: CircularAccentState

    var body: some View {
        HStack(spacing: 0) {
            ProgressView { Text("Stock") }
                .progressViewStyle(.circular)
                .frame(width: 84, height: 72)
            ProgressView { Text("First") }
                .circularAccent(Color(.sRGB, red: 1, green: 0, blue: 0), state.active)
                .accentAuto(state.restored)
                .frame(width: 84, height: 72)
            if !state.removeSecond {
                ProgressView { Text("Second") }
                    .circularAccent(Color(.sRGB, red: 0, green: 1, blue: 0), state.active)
                    .frame(width: 84, height: 72)
            }
        }
    }
}

extension NativeControlTests {
    @Test func circularProgressAccentScopesFiltersToTheirOriginalSpinners() async throws {
        try await withNativeApplication(testName: "circularProgressAccentScopesFiltersToTheirOriginalSpinners") {
            let state = CircularAccentState()
            let host = NSHostingView(rootView: CircularAccentScene(state: state))
            host.frame = CGRect(x: 0, y: 0, width: 252, height: 72)
            let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.close() }
            window.makeKeyAndOrderFront(nil)

            @MainActor func settle() async throws {
                for _ in 0..<5 {
                    host.layoutSubtreeIfNeeded()
                    try await Task.sleep(for: .milliseconds(30))
                }
            }
            @MainActor func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
            @MainActor func spinners() -> [NSProgressIndicator] {
                descendants(host).compactMap { $0 as? NSProgressIndicator }
                    .sorted { $0.convert($0.bounds, to: host).midX < $1.convert($1.bounds, to: host).midX }
            }
            @MainActor func filters(_ view: NSView) -> [ObjectIdentifier] { view.contentFilters.map(ObjectIdentifier.init) }
            @MainActor func bias(_ filter: CIFilter?) throws -> CIVector {
                let filter = try #require(filter)
                let key = "inputBiasVector"
                try #require(filter.name == "CIColorMatrix" && filter.inputKeys.contains(key))
                return try #require(filter.value(forKey: key) as? CIVector)
            }

            try await settle()
            let originals = spinners()
            try #require(originals.count == 3)
            try #require(originals.allSatisfy { $0.isIndeterminate && $0.style == .spinning })
            let roles = originals.map { $0.accessibilityRole() }
            let layers = originals.map { $0.layer }
            try #require(layers.allSatisfy { $0 != nil })
            try #require(roles[0] != nil && roles.allSatisfy { $0 == roles[0] })
            let stock = originals[0], first = originals[1], second = originals[2]
            let caller = CIFilter.colorMatrix()
            first.contentFilters.append(caller)
            try #require(first.contentFilters.contains { $0 === caller })
            let stockFilters = filters(stock), firstFilters = filters(first), secondFilters = filters(second)

            state.active = true
            try await settle()
            try #require(spinners().map(ObjectIdentifier.init) == originals.map(ObjectIdentifier.init))
            try #require(filters(stock) == stockFilters)
            try #require(filters(first).dropLast() == firstFilters[...])
            try #require(filters(second).dropLast() == secondFilters[...])
            let red = try bias(first.contentFilters.last)
            let green = try bias(second.contentFilters.last)
            try #require(red.x == 1 && red.y == 0 && red.z == 0)
            try #require(green.x == 0 && green.y == 1 && green.z == 0)
            try #require(zip(originals, layers).allSatisfy { $0.0.layer === $0.1 })
            try #require(originals.map { $0.accessibilityRole() } == roles)

            state.removeSecond = true
            try await settle()
            try #require(second.window == nil && filters(second) == secondFilters)
            try #require(spinners().map(ObjectIdentifier.init) == [stock, first].map(ObjectIdentifier.init))
            try #require(filters(first).count == firstFilters.count + 1)
            state.restored = true
            try await settle()
            try #require(filters(first) == firstFilters)
            try #require(filters(stock) == stockFilters)
            try #require(first.layer === layers[1] && first.accessibilityRole() == roles[1])
        }
    }
}
#endif
