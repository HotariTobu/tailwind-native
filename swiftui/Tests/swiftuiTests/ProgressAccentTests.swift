#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import swiftui

@MainActor private final class ProgressAccentState: ObservableObject {
    @Published var enabled = false
    @Published var color = Color(red: 1, green: 0.5, blue: 0)
}

private struct ProgressAccentScene: View {
    @ObservedObject var state: ProgressAccentState

    private var progress: ProgressView<Text, Text> {
        ProgressView(value: 0.4) { Text("Transfer") } currentValueLabel: { Text("In progress") }
    }

    var body: some View {
        VStack(spacing: 0) {
            progress.progressViewStyle(state.enabled ? LinearProgressViewStyle(tint: state.color) : LinearProgressViewStyle())
                .frame(width: 200, height: 48)
            progress.linearAccent(TW.ThemeColor("progress", fallback: .purple), state.enabled)
                .frame(width: 200, height: 48)
        }
        .theme(colors: ["progress": state.color])
        .tint(.blue)
        .frame(width: 230, height: 110)
        .background(Color(white: 0.45))
        .transaction { $0.disablesAnimations = true }
    }
}

@MainActor private func progressControls(in view: NSView) -> [NSProgressIndicator] {
    (view as? NSProgressIndicator).map { [$0] } ?? view.subviews.flatMap { progressControls(in: $0) }
}

extension NativeControlTests {
    @Test func linearProgressAccentUsesThemeChangedWhileInactive() async throws {
        try await withNativeApplication(testName: "linearProgressAccentUsesThemeChangedWhileInactive") {
            let state = ProgressAccentState()
            let host = NSHostingView(rootView: ProgressAccentScene(state: state))
            let window = NSWindow(contentRect: CGRect(x: 80, y: 80, width: 230, height: 110),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.appearance = NSAppearance(named: .aqua)
            defer { window.close() }
            NSApplication.shared.activate()
            window.makeKeyAndOrderFront(nil)

            @MainActor func settle() async throws {
                try await Task.sleep(for: .milliseconds(150))
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
            }

            try await settle()
            try #require(window.isKeyWindow)
            let originals = progressControls(in: host).sorted {
                $0.convert($0.bounds, to: host).midY < $1.convert($1.bounds, to: host).midY
            }
            try #require(originals.count == 2)

            @MainActor func matchingPixels() async throws -> Data {
                try await settle()
                let current = progressControls(in: host)
                try #require(current.count == originals.count && originals.allSatisfy { original in
                    current.contains { $0 === original } && original.doubleValue == 0.4
                })
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let image = try #require(bitmap.cgImage)
                let scale = CGFloat(image.width) / host.bounds.width
                let transform = CGAffineTransform(scaleX: scale, y: scale)
                let pixels = try originals.map { original in
                    let frame = original.convert(original.bounds, to: host).integral.applying(transform).integral
                    let crop = try #require(image.cropping(to: frame))
                    var pixels = Data(count: crop.width * crop.height * 4)
                    try pixels.withUnsafeMutableBytes { (bytes: UnsafeMutableRawBufferPointer) in
                        let context = try #require(CGContext(data: bytes.baseAddress, width: crop.width,
                            height: crop.height, bitsPerComponent: 8, bytesPerRow: crop.width * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                        context.draw(crop, in: CGRect(x: 0, y: 0, width: crop.width, height: crop.height))
                    }
                    return pixels
                }
                try #require(pixels[0] == pixels[1])
                return pixels[0]
            }

            let baseline = try await matchingPixels()
            state.enabled = true
            let orange = try await matchingPixels()
            try #require(orange != baseline)

            state.enabled = false
            let restored = try await matchingPixels()
            try #require(restored == baseline)
            state.color = Color(red: 0, green: 1, blue: 0)
            let inactive = try await matchingPixels()
            try #require(inactive == baseline)

            state.enabled = true
            let green = try await matchingPixels()
            try #require(green != orange && green != baseline)
        }
    }
}
#endif
