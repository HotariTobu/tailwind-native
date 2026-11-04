import SwiftUI
import Testing
import Observation
@testable import swiftui

#if os(macOS)
import AppKit
import QuartzCore
import Metal

@MainActor @Observable private final class BackdropState {
    var percent = 100.0
    var blur: CGFloat = 4
    var edge: CGFloat = 80
    var blurInvert = false
    var backdropAlpha = 100.0
    var sourceOpacity = 1.0
    var invert = 100.0
    var reverseFilters = false
    var brightnessActive = true
    var x: CGFloat = 40
    var shown = true
    var secondShown = false
    var text = "Kept"
    var acceptsInput = true
    var extent: CGFloat = 60
    var clicks = 0
    var background = Color(.sRGB, red: 1, green: 0, blue: 0)
}
enum BackdropTestEffect: CaseIterable, Sendable { case invert, brightness, contrast, saturate, grayscale, sepia, hueRotate, blur, opacity }
private struct BackdropScene: View {
    @Bindable var state: BackdropState
    var input = false
    var effect: BackdropTestEffect = .invert
    var body: some View {
        ZStack(alignment: .topLeading) {
            state.background
            if state.shown {
                if input {
                    TextField("Input", text: $state.text).textFieldStyle(.plain)
                        .frame(width: 120, height: 40).backdropTestEffect(state.percent, effect: effect)
                        .offset(x: 20, y: 20)
                } else {
                    Button { state.clicks += 1 } label: {
                        Color(.sRGB, red: 1, green: 0, blue: 1).frame(width: 20, height: 20)
                    }.buttonStyle(.plain).frame(width: state.extent, height: 60)
                        .backdropTestEffect(state.percent, effect: effect).allowsHitTesting(state.acceptsInput).offset(x: state.x, y: 20)
                }
            }
            if state.secondShown {
                Button {} label: { Color.blue.frame(width: 10, height: 10) }
                    .buttonStyle(.plain).frame(width: 40, height: 40).backdropTestEffect(state.percent, effect: effect)
                    .allowsHitTesting(state.acceptsInput).offset(x: 110, y: 20)
            }
        }.frame(width: 160, height: 100)
    }
}
private struct BackdropBlurScene: View {
    @Bindable var state: BackdropState
    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.sRGB, red: 0, green: 0, blue: 1)
            HStack(spacing: 0) {
                Color(.sRGB, red: 1, green: 0, blue: 0).opacity(state.sourceOpacity).frame(width: state.edge)
                Color(.sRGB, red: 0, green: 0, blue: 1)
            }
            if state.shown {
                Button { state.clicks += 1 } label: {
                    Color(.sRGB, red: 1, green: 0, blue: 1).frame(width: 20, height: 20)
                }.buttonStyle(.plain).frame(width: 60, height: 60)
                    .backdropInvert(state.blurInvert ? 100 : 0).backdropBlur(state.blur).backdropOpacity(state.backdropAlpha)
                    .allowsHitTesting(state.acceptsInput).offset(x: state.x, y: 20)
            }
        }.frame(width: 160, height: 100)
    }
}
private struct BackdropCompositionScene: View {
    @Bindable var state: BackdropState
    var input = false
    var body: some View {
        ZStack(alignment: .topLeading) {
            state.background
            if state.shown {
                if input {
                    TextField("Input", text: $state.text).textFieldStyle(.plain).frame(width: 120, height: 40)
                        .backdropTestComposition(state).offset(x: 20, y: 20)
                } else {
                    Color(.sRGB, red: 1, green: 0, blue: 1).frame(width: 20, height: 20)
                        .frame(width: 60, height: 60).backdropTestComposition(state).offset(x: 40, y: 20)
                }
            }
        }.frame(width: 160, height: 100)
    }
}
private extension View {
    @ViewBuilder func backdropTestComposition(_ state: BackdropState) -> some View {
        if state.reverseFilters {
            backdropInvert(state.invert).backdropBrightnessPercent(150)
                .variant(state.brightnessActive) { view, active in view.backdropBrightnessPercent(active ? state.percent : 100) }
        } else {
            backdropBrightnessPercent(150).backdropInvert(state.invert)
                .variant(state.brightnessActive) { view, active in view.backdropBrightnessPercent(active ? state.percent : 100) }
        }
    }

    @ViewBuilder func backdropTestEffect(_ percent: Double, effect: BackdropTestEffect) -> some View {
        switch effect {
        case .opacity: backdropInvert().backdropOpacity(percent)
        case .blur: backdropBlur(CGFloat(percent))
        case .invert: backdropInvert(percent)
        case .brightness: backdropBrightnessPercent(percent)
        case .contrast: backdropContrastPercent(percent)
        case .saturate: backdropSaturate(percent)
        case .grayscale: backdropGrayscalePercent(percent)
        case .sepia: backdropSepia(percent)
        case .hueRotate: backdropHueRotate(percent)
        }
    }
}
private struct BackdropPixels {
    let width: Int
    let height: Int
    let bytes: [UInt8]
    func rgb(_ x: Int, _ y: Int) -> [Int] {
        let index = ((height - y - 1) * width + x) * 4
        return [Int(bytes[index + 2]), Int(bytes[index + 1]), Int(bytes[index])]
    }
}
@MainActor private func finishBackdropCommands(_ queue: MTLCommandQueue) throws {
    let fence = try #require(queue.makeCommandBuffer())
    fence.commit(); fence.waitUntilCompleted()
}
@MainActor private func clearBackdropTarget(_ texture: MTLTexture, queue: MTLCommandQueue) throws {
    let command = try #require(queue.makeCommandBuffer())
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = texture
    pass.colorAttachments[0].loadAction = .clear
    pass.colorAttachments[0].storeAction = .store
    pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
    let encoder = try #require(command.makeRenderCommandEncoder(descriptor: pass))
    encoder.endEncoding()
    // The renderer and its completion fence use this same queue.
    command.commit()
}

@MainActor private func backdropPixels(_ host: NSView) async throws -> BackdropPixels {
    host.layoutSubtreeIfNeeded(); host.displayIfNeeded()
    let device = try #require(MTLCreateSystemDefaultDevice())
    let queue = try #require(device.makeCommandQueue())
    let width = Int(host.bounds.width), height = Int(host.bounds.height)
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
    descriptor.usage = [.renderTarget, .shaderRead, .shaderWrite]
    descriptor.storageMode = .shared
    let texture = try #require(device.makeTexture(descriptor: descriptor))
    let renderer = CARenderer(mtlTexture: texture, options: [kCARendererMetalCommandQueue: queue,
        kCARendererColorSpace: try #require(CGColorSpace(name: CGColorSpace.sRGB))])
    renderer.layer = try #require(host.layer)
    renderer.bounds = host.bounds
    CATransaction.flush()
    try await Task.sleep(for: .milliseconds(30))
    for _ in 0..<2 {
        try clearBackdropTarget(texture, queue: queue)
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render(); renderer.endFrame()
        try finishBackdropCommands(queue)
    }
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
    return BackdropPixels(width: width, height: height, bytes: bytes)
}
@MainActor private func filteredBackdropLayers(_ root: CALayer) -> [CALayer] {
    ((root.backgroundFilters ?? []).isEmpty ? [] : [root]) + (root.sublayers ?? []).flatMap { filteredBackdropLayers($0) }
}
@MainActor private func backdropViews(_ root: NSView) -> [NSView] {
    [root] + root.subviews.flatMap { backdropViews($0) }
}
@MainActor private func backdropRenderOwners(_ host: NSView) -> [NSView] {
    let views = backdropViews(host)
    guard let root = host.layer else { return [] }
    return filteredBackdropLayers(root).compactMap { layer in
        var ancestor: CALayer? = layer
        while let value = ancestor {
            if let owner = views.first(where: { $0.layer === value }) { return owner }
            ancestor = value.superlayer
        }
        return nil
    }
}
@MainActor private func backdropField(_ root: NSView) -> NSTextField? {
    if let field = root as? NSTextField, field.isEditable { return field }
    return root.subviews.lazy.compactMap { backdropField($0) }.first
}

extension NativeControlTests {
    @Test func backdropCapturePreservesTransparentAlphaAcrossRepeatedFrames() async throws {
        let host = NSView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        host.wantsLayer = true
        let source = CALayer()
        source.frame = CGRect(x: 4, y: 4, width: 32, height: 32)
        try #require(host.layer).addSublayer(source)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        for alpha: CGFloat in [0.25, 0.5, 0.75] {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            source.backgroundColor = CGColor(colorSpace: space, components: [1, 0, 0, alpha])
            CATransaction.commit()
            let captured = try await backdropPixels(host)
            let expectedAlpha = Int((alpha * 255).rounded())
            let center = ((captured.height - 10 - 1) * captured.width + 10) * 4
            #expect(abs(Int(captured.bytes[center + 3]) - expectedAlpha) <= 1)
            #expect(zip(captured.rgb(10, 10), [expectedAlpha, 0, 0]).allSatisfy { abs($0 - $1) <= 1 })
            #expect(captured.bytes[3] == 0 && captured.rgb(0, 0) == [0, 0, 0])
        }
    }

    @Test func backdropInvertChangesOnlyItsBoundsAndKeepsNativeButtonActivation() async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        let host = NSHostingView(rootView: BackdropScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100)
        host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(80))
        for (amount, x, acceptsInput, extent) in [(100.0, CGFloat(40), true, CGFloat(60)), (50, 60, true, 60),
            (0, 40, true, 60), (25, 40, false, 60), (25, 40, true, 60.3), (100, 40, true, 60), (100, 40, false, 60), (100, 40, true, 60)] {
            state.percent = amount; state.x = x; state.acceptsInput = acceptsInput; state.extent = extent
            try await Task.sleep(for: .milliseconds(40))
            let pixels = try await backdropPixels(host)
            let expected = amount == 100 ? [0, 255, 255] : amount == 50 ? [128, 128, 128] : amount == 25 ? [191, 64, 64] : [255, 0, 0]
            let actual = pixels.rgb(Int(x) + 50, 50)
            #expect(zip(expected, actual).allSatisfy { abs($0 - $1) <= 2 }, "amount \(amount), hit testing \(acceptsInput), extent \(extent), filtered \(host.layer.map { filteredBackdropLayers($0).map { $0.bounds } } ?? []): \(actual)")
            #expect(pixels.rgb(10, 50) == [255, 0, 0])
            #expect(pixels.rgb(Int(x) + 30, 50) == [255, 0, 255], "native button foreground remains unchanged")
        }
        state.background = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6)
        try await Task.sleep(for: .milliseconds(40))
        let mixed = try await backdropPixels(host)
        #expect(zip(mixed.rgb(90, 50), [204, 153, 102]).allSatisfy { abs($0 - $1) <= 2 })
        window.makeKeyAndOrderFront(nil)
        host.layoutSubtreeIfNeeded()
        let point = host.convert(CGPoint(x: 70, y: 50), to: nil)
        let time = ProcessInfo.processInfo.systemUptime
        for (type, delta) in [(NSEvent.EventType.leftMouseDown, 0.0), (.leftMouseUp, 0.02)] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: time + delta,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
        }
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.clicks == 1)
        let parents = filteredBackdropLayers(try #require(host.layer))
        try #require(!parents.isEmpty)
        state.shown = false
        try await Task.sleep(for: .milliseconds(60))
        host.layoutSubtreeIfNeeded()
        #expect(parents.allSatisfy { ($0.backgroundFilters ?? []).isEmpty })
        #expect(filteredBackdropLayers(try #require(host.layer)).isEmpty)
    }

    @Test(arguments: [BackdropTestEffect.brightness, .contrast])
    func backdropColorMatrixUsesEncodedComponentsAndLeavesNativeForegroundUnchanged(effect: BackdropTestEffect) async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        state.background = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6)
        let host = NSHostingView(rootView: BackdropScene(state: state, effect: effect))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100)
        host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(80))
        for percent in [0.0, 50, 100, 150, 200, 100, 25] {
            state.percent = percent
            state.acceptsInput.toggle()
            try await Task.sleep(for: .milliseconds(40))
            let pixels = try await backdropPixels(host)
            let expected = [51.0, 102, 153].map { value in
                let bias = effect == .contrast ? 255 * (1 - percent / 100) / 2 : 0
                return max(0, min(255, Int((value * percent / 100 + bias).rounded())))
            }
            #expect(zip(pixels.rgb(90, 50), expected).allSatisfy { abs($0 - $1) <= 2 },
                "\(effect) \(percent): \(pixels.rgb(90, 50)), expected \(expected)")
            #expect(zip(pixels.rgb(10, 50), [51, 102, 153]).allSatisfy { abs($0 - $1) <= 2 })
            #expect(pixels.rgb(70, 50) == [255, 0, 255])
            if percent == 100 { #expect(filteredBackdropLayers(try #require(host.layer)).isEmpty) }
        }
        let layers = filteredBackdropLayers(try #require(host.layer))
        try #require(!layers.isEmpty)
        state.shown = false
        try await Task.sleep(for: .milliseconds(60))
        _ = try await backdropPixels(host)
        #expect(layers.allSatisfy { ($0.backgroundFilters ?? []).isEmpty })
    }

    @Test(arguments: [BackdropTestEffect.saturate, .grayscale, .sepia, .hueRotate])
    func backdropColorTransformsMatchSRGBFixturesAndKeepForeground(effect: BackdropTestEffect) async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        state.background = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6)
        let host = NSHostingView(rootView: BackdropScene(state: state, effect: effect))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100)
        host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(80))
        let fixtures: [(Double, [Int])]
        switch effect {
        case .saturate: fixtures = [(0, [95, 95, 95]), (50, [73, 98, 124]), (100, [51, 102, 153]), (200, [7, 109, 211]), (150, [29, 106, 182])]
        case .grayscale: fixtures = [(100, [95, 95, 95]), (50, [73, 98, 124]), (0, [51, 102, 153]), (200, [95, 95, 95])]
        case .sepia: fixtures = [(100, [127, 113, 88]), (50, [89, 108, 121]), (0, [51, 102, 153]), (200, [127, 113, 88])]
        case .hueRotate: fixtures = [(90, [153, 73, 139]), (-90, [37, 117, 51]), (0, [51, 102, 153]), (450, [153, 73, 139]), (180, [139, 88, 37])]
        default: Issue.record("Unexpected effect"); return
        }
        for (amount, expected) in fixtures {
            state.percent = amount; state.acceptsInput.toggle()
            try await Task.sleep(for: .milliseconds(40))
            let pixels = try await backdropPixels(host)
            #expect(zip(pixels.rgb(90, 50), expected).allSatisfy { abs($0 - $1) <= 2 },
                "\(effect) \(amount): \(pixels.rgb(90, 50)), expected \(expected)")
            #expect(zip(pixels.rgb(10, 50), [51, 102, 153]).allSatisfy { abs($0 - $1) <= 2 })
            #expect(pixels.rgb(70, 50) == [255, 0, 255])
            let unchanged = effect == .saturate ? amount == 100 : amount == 0
            if unchanged { #expect(filteredBackdropLayers(try #require(host.layer)).isEmpty) }
        }
        let layers = filteredBackdropLayers(try #require(host.layer))
        try #require(!layers.isEmpty)
        state.shown = false
        try await Task.sleep(for: .milliseconds(60))
        _ = try await backdropPixels(host)
        #expect(layers.allSatisfy { ($0.backgroundFilters ?? []).isEmpty })
    }

    @Test func backdropCompositionUsesTailwindOrderAndResetsIndividualEffects() async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        state.background = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6)
        let host = NSHostingView(rootView: BackdropCompositionScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100); host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(80))
        for reverse in [false, true] {
            state.reverseFilters = reverse
            for (brightness, invert, expected) in [(50.0, 100.0, [230, 204, 179]), (100, 100, [204, 153, 102]),
                (50, 0, [26, 51, 77]), (100, 0, [51, 102, 153]), (200, 100, [153, 51, 0])] {
                state.percent = brightness; state.invert = invert
                try await Task.sleep(for: .milliseconds(60))
                let pixels = try await backdropPixels(host)
                #expect(zip(pixels.rgb(90, 50), expected).allSatisfy { abs($0 - $1) <= 2 },
                    "reverse \(reverse), brightness \(brightness), invert \(invert): \(pixels.rgb(90, 50)), expected \(expected)")
                #expect(pixels.rgb(70, 50) == [255, 0, 255])
                #expect(zip(pixels.rgb(10, 50), [51, 102, 153]).allSatisfy { abs($0 - $1) <= 2 })
            }
            state.percent = 50; state.invert = 100
            for active in [false, true, false] {
                state.brightnessActive = active
                try await Task.sleep(for: .milliseconds(60))
                let pixels = try await backdropPixels(host)
                let expected = active ? [230, 204, 179] : [204, 153, 102]
                #expect(zip(pixels.rgb(90, 50), expected).allSatisfy { abs($0 - $1) <= 2 })
                #expect(filteredBackdropLayers(try #require(host.layer)).count == 1)
            }
            state.brightnessActive = true
        }
    }

    @Test(arguments: [false, true])
    func backdropCompositionKeepsNativeInputAndMarkedText(reverse: Bool) async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        state.reverseFilters = reverse
        let host = NSHostingView(rootView: BackdropCompositionScene(state: state, input: true))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100); host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(80))
        let field = try #require(backdropField(host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
        try #require(editor.hasMarkedText())
        for active in [true, false, true] {
            state.brightnessActive = active
            for (brightness, invert) in [(50.0, 100.0), (100, 0), (200, 100)] {
                state.percent = brightness; state.invert = invert
                try await Task.sleep(for: .milliseconds(40))
                _ = try await backdropPixels(host)
                #expect(backdropField(host) === field && field.currentEditor() === editor)
                #expect(window.firstResponder === editor)
                #expect(editor.hasMarkedText() && editor.markedRange() == marked)
                #expect(editor.string == text && editor.selectedRange() == selection)
            }
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == expected)
    }

    @Test func backdropBlurSamplesBeyondItsBoundsAndLeavesTheNativeButtonSharp() async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        let host = NSHostingView(rootView: BackdropBlurScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100); host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(80))
        for (sigma, edge, invert, x) in [(CGFloat(4), CGFloat(80), false, CGFloat(40)), (8, 80, false, 40),
            (4, 100, false, 40), (4, 80, true, 40), (0, 80, false, 40), (4, 100, false, 50),
            (0.1, 80, false, 40), (0.01, 80, false, 40), (1e-30, 80, false, 40), (0, 80, false, 40)] {
            state.blur = sigma; state.edge = edge; state.blurInvert = invert; state.x = x
            state.acceptsInput.toggle()
            try await Task.sleep(for: .milliseconds(60))
            let pixels = try await backdropPixels(host)
            let right = Int(x) + 60
            for px in stride(from: max(Int(x) + 1, Int(edge) - 8), to: min(right, Int(edge) + 9), by: 2) {
                // Integrate the Gaussian over this pixel's position relative to the edge.
                let red = sigma == 0 ? (CGFloat(px) < edge ? 255.0 : 0) :
                    255 * 0.5 * erfc((Double(px) + 0.5 - Double(edge)) / (Double(sigma) * sqrt(2)))
                let base = [red, 0, 255 - red]
                let expected = base.map { Int((invert ? 255 - $0 : $0).rounded()) }
                let actual = pixels.rgb(px, 30)
                #expect(zip(actual, expected).allSatisfy { abs($0 - $1) <= 4 },
                    "sigma \(sigma), edge \(edge), x \(px), invert \(invert): \(actual), expected \(expected)")
            }
            #expect(pixels.rgb(Int(x) + 30, 50) == [255, 0, 255])
            #expect(pixels.rgb(10, 30) == [255, 0, 0])
            #expect(pixels.rgb(150, 30) == [0, 0, 255])
        }
        state.blur = 4
        try await Task.sleep(for: .milliseconds(60))
        window.makeKeyAndOrderFront(nil)
        host.layoutSubtreeIfNeeded()
        let point = host.convert(CGPoint(x: state.x + 30, y: 50), to: nil)
        let time = ProcessInfo.processInfo.systemUptime
        for (type, delta) in [(NSEvent.EventType.leftMouseDown, 0.0), (.leftMouseUp, 0.02)] {
            let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: time + delta,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            window.sendEvent(event)
        }
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.clicks == 1)
        let layers = filteredBackdropLayers(try #require(host.layer))
        try #require(!layers.isEmpty)
        state.shown = false
        try await Task.sleep(for: .milliseconds(60))
        _ = try await backdropPixels(host)
        #expect(layers.allSatisfy { ($0.backgroundFilters ?? []).isEmpty })
    }

    @Test func backdropBlurPreservesTranslucentBackgroundColorsWithoutDarkHalos() async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        state.sourceOpacity = 0.5; state.blur = 0
        let host = NSHostingView(rootView: BackdropBlurScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100); host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(80))
        let original = try await backdropPixels(host)
        let left = original.rgb(10, 30), right = original.rgb(150, 30)
        try #require(left[0] > 0 && left[0] < 255 && left[2] > 0 && left[2] < 255)
        #expect(right == [0, 0, 255])
        for sigma in [CGFloat(4), 8, 0, 4] {
            state.blur = sigma
            try await Task.sleep(for: .milliseconds(60))
            let pixels = try await backdropPixels(host)
            for x in stride(from: 72, through: 88, by: 2) {
                let weight = sigma == 0 ? (x < 80 ? 1.0 : 0) :
                    0.5 * erfc((Double(x) + 0.5 - 80) / (Double(sigma) * sqrt(2)))
                let expected = zip(left, right).map { Int((Double($0) * weight + Double($1) * (1 - weight)).rounded()) }
                #expect(zip(pixels.rgb(x, 30), expected).allSatisfy { abs($0 - $1) <= 4 },
                    "sigma \(sigma), x \(x): \(pixels.rgb(x, 30)), expected \(expected)")
            }
            #expect(pixels.rgb(10, 30) == left && pixels.rgb(150, 30) == right)
            #expect(pixels.rgb(70, 50) == [255, 0, 255])
        }
    }

    @Test func backdropOpacityMixesFilteredAndOriginalBackgroundWithoutFadingTheForeground() async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        state.background = Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6)
        let host = NSHostingView(rootView: BackdropScene(state: state, effect: .opacity))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100); host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(80))
        for (percent, expected) in [(0.0, [51, 102, 153]), (50, [128, 128, 128]), (100, [204, 153, 102]),
            (25, [89, 115, 140]), (200, [204, 153, 102]), (0, [51, 102, 153])] {
            state.percent = percent; state.acceptsInput.toggle()
            try await Task.sleep(for: .milliseconds(60))
            let pixels = try await backdropPixels(host)
            #expect(zip(pixels.rgb(90, 50), expected).allSatisfy { abs($0 - $1) <= 2 },
                "opacity \(percent): \(pixels.rgb(90, 50)), expected \(expected)")
            #expect(pixels.rgb(70, 50) == [255, 0, 255])
            #expect(zip(pixels.rgb(10, 50), [51, 102, 153]).allSatisfy { abs($0 - $1) <= 2 })
        }
    }

    @Test func backdropOpacityCompositesBlurredAndInvertedPixelsOverTheirOriginalPositions() async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        state.blurInvert = true
        let host = NSHostingView(rootView: BackdropBlurScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100); host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        try await Task.sleep(for: .milliseconds(80))
        for percent in [0.0, 25, 50, 100, 200, 50] {
            state.backdropAlpha = percent
            try await Task.sleep(for: .milliseconds(60))
            let pixels = try await backdropPixels(host)
            let alpha = min(1, percent / 100)
            for x in stride(from: 72, through: 88, by: 2) {
                let weight = 0.5 * erfc((Double(x) + 0.5 - 80) / (4 * sqrt(2)))
                let filtered = [255 * (1 - weight), 255, 255 * weight]
                let original = x < 80 ? [255.0, 0, 0] : [0.0, 0, 255]
                let expected = zip(filtered, original).map { Int(($0 * alpha + $1 * (1 - alpha)).rounded()) }
                #expect(zip(pixels.rgb(x, 30), expected).allSatisfy { abs($0 - $1) <= 4 },
                    "opacity \(percent), x \(x): \(pixels.rgb(x, 30)), expected \(expected)")
            }
            #expect(pixels.rgb(70, 50) == [255, 0, 255])
            #expect(pixels.rgb(10, 30) == [255, 0, 0] && pixels.rgb(150, 30) == [0, 0, 255])
        }
    }

    @Test func backdropRenderModeRemainsActiveUntilTheLastSiblingIsRemoved() async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        state.percent = 0; state.secondShown = true; state.acceptsInput = false
        let host = NSHostingView(rootView: BackdropScene(state: state))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100)
        host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(60))
        _ = try await backdropPixels(host)
        let originalViews = backdropViews(host)
        let original = Dictionary(uniqueKeysWithValues: originalViews.map { (ObjectIdentifier($0), $0.layerUsesCoreImageFilters) })
        state.percent = 100
        try await Task.sleep(for: .milliseconds(60))
        _ = try await backdropPixels(host)
        let owners = backdropRenderOwners(host)
        try #require(owners.count == 2)
        #expect(owners.allSatisfy { $0.layerUsesCoreImageFilters })
        state.shown = false
        try await Task.sleep(for: .milliseconds(60))
        let remaining = try await backdropPixels(host)
        #expect(remaining.rgb(145, 40) == [0, 255, 255])
        #expect(backdropRenderOwners(host).allSatisfy { $0.layerUsesCoreImageFilters },
            "one removed receiver must not disable its sibling's render mode")
        state.secondShown = false
        try await Task.sleep(for: .milliseconds(60))
        _ = try await backdropPixels(host)
        for view in originalViews {
            #expect(view.layerUsesCoreImageFilters == original[ObjectIdentifier(view)])
        }
    }

    @Test(arguments: BackdropTestEffect.allCases)
    func backdropUpdatesKeepNativeTextFieldFocusSelectionAndMarkedText(effect: BackdropTestEffect) async throws {
        _ = NSApplication.shared
        let state = BackdropState()
        let host = NSHostingView(rootView: BackdropScene(state: state, input: true, effect: effect))
        host.frame = CGRect(x: 0, y: 0, width: 160, height: 100)
        host.wantsLayer = true
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(80))
        let field = try #require(backdropField(host))
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: 1, length: 2))
        let marked = editor.markedRange(), selection = editor.selectedRange(), text = editor.string
        try #require(editor.hasMarkedText())
        for percent in [50.0, 0, 100] {
            state.percent = percent
            try await Task.sleep(for: .milliseconds(40))
            _ = try await backdropPixels(host)
            #expect(backdropField(host) === field && field.currentEditor() === editor)
            #expect(window.firstResponder === editor)
            #expect(editor.hasMarkedText() && editor.markedRange() == marked)
            #expect(editor.string == text && editor.selectedRange() == selection)
        }
        editor.unmarkText()
        let expected = (editor.string as NSString).replacingCharacters(in: editor.selectedRange(), with: "!")
        editor.insertText("!", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(30))
        #expect(state.text == expected)
    }
}
#endif
