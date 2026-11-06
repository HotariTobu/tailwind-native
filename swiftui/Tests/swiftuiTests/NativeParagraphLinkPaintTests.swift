#if os(macOS)
import AppKit
import SwiftUI
import QuartzCore
import Testing
@testable import swiftui

@MainActor private func nativeLinkActivationState(_ window: NSWindow, label: String) throws {
    let state = "\(Date()) label=\(label) pid=\(ProcessInfo.processInfo.processIdentifier) policy=\(NSApp.activationPolicy().rawValue) active=\(NSApp.isActive) hidden=\(NSApp.isHidden) key=\(window.isKeyWindow) visible=\(window.isVisible) frontmost=\(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "nil")"
    try state.write(toFile: "/tmp/tailwind-native-link-activation-state.txt", atomically: true, encoding: .utf8)
}

@MainActor private func nativeLinkLayerColors(_ root: NSView, viewport: NSRect? = nil) throws -> (red: Int, blue: Int, green: Int, black: Int, white: Int) {
    let layer = try #require(root.layer)
    let scale = try #require(root.window?.backingScaleFactor)
    let bounds = viewport ?? root.bounds
    let width = Int(ceil(bounds.width * scale)), height = Int(ceil(bounds.height * scale))
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    try bytes.withUnsafeMutableBytes { pixels in
        let context = try #require(CGContext(data: pixels.baseAddress, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -bounds.minX, y: -bounds.minY)
        layer.render(in: context)
    }
    var red = 0, blue = 0, green = 0, black = 0, white = 0
    for i in stride(from: 0, to: bytes.count, by: 4) where bytes[i + 3] > 230 {
        let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
        if r > 200 && g < 60 && b < 60 { red += 1 }
        if b > r + 40 && b > g + 20 { blue += 1 }
        if g > 180 && r < 60 && b < 60 { green += 1 }
        if r < 50 && g < 50 && b < 50 { black += 1 }
        if r > 230 && g > 230 && b > 230 { white += 1 }
    }
    return (red, blue, green, black, white)
}

extension NativeControlTests {
    @Test func nativeParagraphLinkForegroundUsesActualNativeWindowLayers() async throws {
        try await withNativeApplication(testName: "nativeParagraphLinkForegroundUsesActualNativeWindowLayers") {
            try #require(NSApp.setActivationPolicy(.regular))
            var proofs: [String] = []
            try? FileManager.default.removeItem(atPath: "/tmp/tailwind-native-link-paint-mode-observations.txt")
            for mode in [nil, .pre, .nowrap] as [TW.ParagraphWhitespace?] {
                try? FileManager.default.removeItem(atPath: "/tmp/tailwind-native-link-color-baseline.txt")
                try? FileManager.default.removeItem(atPath: "/tmp/tailwind-native-link-color-observation.txt")
                let raw = NSMutableAttributedString(string: "link black",
                    attributes: [.font: NSFont.monospacedSystemFont(ofSize: 24, weight: .regular), .foregroundColor: NSColor.black])
                let link = NSRange(location: 0, length: 4)
                let url = try #require(URL(string: "https://example.invalid/color"))
                raw.addAttributes([.link: url, .foregroundColor: NSColor.red], range: link)
                let view = NSTextView(frame: CGRect(x: 0, y: 0, width: 190, height: 120))
                view.isEditable = false; view.isSelectable = true
                view.textContainerInset = .zero; view.textContainer?.lineFragmentPadding = 0
                view.drawsBackground = true; view.backgroundColor = .white; view.wantsLayer = true
                view.textStorage?.setAttributedString(raw)
                let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 220), styleMask: [.titled], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false; window.contentView = view
                defer { window.close() }
                try #require(NSApp.activationPolicy() == .regular)
                NSApp.activate(); window.makeKeyAndOrderFront(nil)
                for _ in 0..<20 {
                    if NSApp.isActive && window.isKeyWindow { break }
                    try await Task.sleep(for: .milliseconds(20))
                }
                try nativeLinkActivationState(window, label: "color-\(String(describing: mode))")
                try #require(NSApp.isActive && window.isKeyWindow)
                view.needsDisplay = true; window.displayIfNeeded()
                try await Task.sleep(for: .milliseconds(60))
                let nativeManager = try #require(view.layoutManager)
                let nativeContainer = try #require(view.textContainer)
                nativeManager.ensureLayout(for: nativeContainer)
                let glyphRect = nativeManager.boundingRect(forGlyphRange: nativeManager.glyphRange(forCharacterRange: link, actualCharacterRange: nil), in: nativeContainer)
                    .offsetBy(dx: view.textContainerOrigin.x, dy: view.textContainerOrigin.y).insetBy(dx: -2, dy: -2)
                let defaultLink = try nativeLinkLayerColors(view, viewport: glyphRect)
                let defaultColors = try nativeLinkLayerColors(view)
                try "default=\(defaultColors)".write(toFile: "/tmp/tailwind-native-link-color-baseline.txt", atomically: true, encoding: .utf8)
                view.linkTextAttributes = [.foregroundColor: NSColor.blue]
                view.needsDisplay = true; window.displayIfNeeded()
                try await Task.sleep(for: .milliseconds(60))
                let blue = try nativeLinkLayerColors(view)
                try "default=\(defaultColors) blue=\(blue)".write(toFile: "/tmp/tailwind-native-link-color-baseline.txt", atomically: true, encoding: .utf8)
                try #require(blue.blue > 10 && blue.black > 10 && blue.white > 100, "Independent native link/glyph/background paint positives")
                view.linkTextAttributes = [.foregroundColor: NSColor.red]
                view.layoutManager?.invalidateDisplay(forCharacterRange: NSRange(location: 0, length: raw.length))
                view.needsDisplay = true; view.displayIfNeeded(); window.displayIfNeeded(); CATransaction.flush()
                try await Task.sleep(for: .milliseconds(60))
                let red = try nativeLinkLayerColors(view)
                let redLink = try nativeLinkLayerColors(view, viewport: glyphRect)
                let temporary = view.layoutManager?.temporaryAttributes(atCharacterIndex: 0, effectiveRange: nil) ?? [:]
                try "default=\(defaultColors) blue=\(blue) red=\(red) defaultLink=\(defaultLink) redLink=\(redLink) current=\(view.linkTextAttributes ?? [:]) temporary=\(temporary)".write(toFile: "/tmp/tailwind-native-link-color-baseline.txt", atomically: true, encoding: .utf8)
                try #require(red.red > 10 && red.blue == 0 && red.black > 10 && red.white > 100)
                try #require(redLink.red > 10 && redLink.blue == 0 && defaultLink.blue > 10)
                let observation = ParagraphLinkColorObservation()
                let source = raw.linkStyles(TW.LinkStyles(style: [.foregroundColor: NSColor.red]), in: link)
                let host = NSHostingView(rootView: ParagraphLinkColorScene(source: source, observation: observation, whitespace: mode))
                host.frame = CGRect(x: 0, y: 0, width: 400, height: 220); host.wantsLayer = true
                window.contentView = host
                try await Task.sleep(for: .milliseconds(100)); host.layoutSubtreeIfNeeded()
                @MainActor func find(_ node: NSView) -> TWNativeParagraphColumnsView? {
                    (node as? TWNativeParagraphColumnsView) ?? node.subviews.lazy.compactMap { find($0) }.first
                }
                let native = try #require(find(host))
                let text = try #require(native.textViews.first)
                let storage = native.storage; let manager = native.manager
                text.drawsBackground = true; text.backgroundColor = .white
                text.needsDisplay = true; window.displayIfNeeded()
                try await Task.sleep(for: .milliseconds(60))
                let utility = try nativeLinkLayerColors(host)
                let utilityContainer = try #require(text.textContainer)
                manager.ensureLayout(for: utilityContainer)
                let utilityRect = manager.boundingRect(forGlyphRange: manager.glyphRange(forCharacterRange: link, actualCharacterRange: nil), in: utilityContainer)
                    .offsetBy(dx: text.textContainerOrigin.x, dy: text.textContainerOrigin.y)
                let utilityViewport = text.convert(utilityRect, to: host).insetBy(dx: -2, dy: -2)
                let utilityLink = try nativeLinkLayerColors(host, viewport: utilityViewport)
                let output = "NATIVE_LINK_COLOR default=\(defaultColors) blue=\(blue) red=\(red) utility=\(utility) defaultLink=\(defaultLink) redLink=\(redLink) utilityLink=\(utilityLink)"
                try output.write(toFile: "/tmp/tailwind-native-link-color-observation.txt", atomically: true, encoding: .utf8)
                try #require(native.storage === storage && native.manager === manager && text.textStorage === storage)
                try #require(storage.attribute(.link, at: 0, effectiveRange: nil) as? URL == url)
                try #require(utilityLink.red > 10 && utilityLink.blue == 0 && utility.black > 10 && utility.white > 100,
                             "Native source link style must affect actual window-backed link glyph colors")
                let baselineWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 220),
                    styleMask: [.titled], backing: .buffered, defer: false)
                baselineWindow.isReleasedWhenClosed = false; baselineWindow.contentView = view
                defer { baselineWindow.close() }
                baselineWindow.makeKeyAndOrderFront(nil)
                try #require(baselineWindow.makeFirstResponder(view))
                view.selectedTextAttributes = [.foregroundColor: NSColor.green, .backgroundColor: NSColor.white]
                view.setSelectedRange(link)
                view.layoutManager?.invalidateDisplay(forCharacterRange: link)
                view.needsDisplay = true; baselineWindow.displayIfNeeded(); CATransaction.flush()
                try await Task.sleep(for: .milliseconds(80))
                try #require(NSApp.isActive && baselineWindow.isKeyWindow && baselineWindow.firstResponder === view)
                let nativeSelected = try nativeLinkLayerColors(view, viewport: glyphRect)
                try "nativeSelected=\(nativeSelected)".write(toFile: "/tmp/tailwind-native-link-selected-color.txt", atomically: true, encoding: .utf8)
                try #require(nativeSelected.green > 10 && nativeSelected.red == 0 && nativeSelected.blue == 0,
                             "Independent native selected-link glyph color positive")
                baselineWindow.orderOut(nil)
                window.makeKeyAndOrderFront(nil)
                try #require(window.makeFirstResponder(text))
                text.selectedTextAttributes = [.foregroundColor: NSColor.green, .backgroundColor: NSColor.white]
                text.setSelectedRange(link)
                manager.invalidateDisplay(forCharacterRange: link)
                text.needsDisplay = true; window.displayIfNeeded(); CATransaction.flush()
                try await Task.sleep(for: .milliseconds(80))
                try #require(NSApp.isActive && window.isKeyWindow && window.firstResponder === text)
                let utilitySelected = try nativeLinkLayerColors(host, viewport: utilityViewport)
                try "nativeSelected=\(nativeSelected) utilitySelected=\(utilitySelected)".write(toFile: "/tmp/tailwind-native-link-selected-color.txt", atomically: true, encoding: .utf8)
                try #require(utilitySelected.green > 10 && utilitySelected.red == 0 && utilitySelected.blue == 0,
                             "Native selectedTextAttributes must retain glyph precedence over explicit link paint")
                try #require(text.selectedRange() == link && native.storage === storage && native.manager === manager)
                try #require(storage.attribute(.link, at: 0, effectiveRange: nil) as? URL == url)
                let fontOnlySource = raw.linkStyles(TW.LinkStyles(style: [.font: NSFont.monospacedSystemFont(ofSize: 24, weight: .regular)]), in: link)
                let fontOnlyHost = NSHostingView(rootView: ParagraphLinkColorScene(source: fontOnlySource, observation: observation, whitespace: mode))
                fontOnlyHost.frame = host.frame; fontOnlyHost.wantsLayer = true
                window.contentView = fontOnlyHost; window.makeKeyAndOrderFront(nil)
                try await Task.sleep(for: .milliseconds(100)); fontOnlyHost.layoutSubtreeIfNeeded()
                let fontOnlyNative = try #require(find(fontOnlyHost))
                let fontOnlyText = try #require(fontOnlyNative.textViews.first)
                let fontOnlyContainer = try #require(fontOnlyText.textContainer)
                fontOnlyText.drawsBackground = true; fontOnlyText.backgroundColor = .white
                fontOnlyText.needsDisplay = true; window.displayIfNeeded(); CATransaction.flush()
                try await Task.sleep(for: .milliseconds(60))
                fontOnlyNative.manager.ensureLayout(for: fontOnlyContainer)
                let fontOnlyRect = fontOnlyNative.manager.boundingRect(forGlyphRange: fontOnlyNative.manager.glyphRange(forCharacterRange: link, actualCharacterRange: nil), in: fontOnlyContainer)
                    .offsetBy(dx: fontOnlyText.textContainerOrigin.x, dy: fontOnlyText.textContainerOrigin.y)
                let fontOnlyViewport = fontOnlyText.convert(fontOnlyRect, to: fontOnlyHost).insetBy(dx: -2, dy: -2)
                let fontOnly = try nativeLinkLayerColors(fontOnlyHost, viewport: fontOnlyViewport)
                try "nativeDefaultLink=\(defaultLink) fontOnlyLink=\(fontOnly)".write(toFile: "/tmp/tailwind-native-link-default-color.txt", atomically: true, encoding: .utf8)
                try #require(fontOnlyNative.storage.attribute(twNativeParagraphLinkPaintKey, at: 0, effectiveRange: nil) == nil)
                try #require(fontOnly.blue > 10 && fontOnly.red == 0 && fontOnly.green == 0,
                             "A font-only style must retain the ordinary native link paint default")
                proofs.append("mode=\(String(describing: mode)) red=\(utilityLink) selectedNative=\(nativeSelected) selectedUtility=\(utilitySelected) fontOnly=\(fontOnly)")
                try proofs.joined(separator: "\n").write(toFile: "/tmp/tailwind-native-link-paint-mode-observations.txt", atomically: true, encoding: .utf8)
            }
        }
    }
}

@MainActor private final class ParagraphLinkColorObservation { var urls: [URL] = [] }
@MainActor private struct ParagraphLinkColorScene: View {
    let source: NSAttributedString
    let observation: ParagraphLinkColorObservation
    var whitespace: TW.ParagraphWhitespace? = nil
    var body: some View {
        TW.columns(source, count: 2, columnGap: 20, whitespace: whitespace).frame(width: 400, height: 220, alignment: .topLeading)
            .background(Color.white)
            .environment(\.openURL, OpenURLAction { observation.urls.append($0); return .handled })
    }
}
#endif
