import CoreGraphics
import CoreText
import Foundation
import ImageIO
import SwiftUI
import TailwindSwiftUI
import Testing
import UniformTypeIdentifiers

#if os(macOS)
    import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
#endif

private enum BundledFonts {
    static let registerOnce: Void = {
        let env = ProcessInfo.processInfo.environment
        let refDir: URL
        if let refDirPath = env["VISUAL_PARITY_DIR"], !refDirPath.isEmpty {
            refDir = URL(fileURLWithPath: refDirPath, isDirectory: true)
        } else {
            refDir = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()  // VisualParity
                .deletingLastPathComponent()  // TailwindSwiftUITests
                .deletingLastPathComponent()  // Tests
                .deletingLastPathComponent()  // swiftui
                .deletingLastPathComponent()  // repo root
                .appendingPathComponent(".visual-parity", isDirectory: true)
        }
        let fontsDir = refDir.appendingPathComponent("fonts", isDirectory: true)
        guard
            let entries = try? FileManager.default.contentsOfDirectory(
                at: fontsDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            )
        else {
            return
        }
        for url in entries where url.pathExtension == "ttf" || url.pathExtension == "otf" {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }()
}

private struct CasesManifest: Decodable {
    let version: Int
    let cases: [VisualCase]
}

private struct ViewportSpec: Decodable {
    let width: Double
    let height: Double
}

private struct VisualCase: Decodable {
    let id: String
    let browserRefKey: String
    let direction: String
    let colorScheme: String
    let media: String
    let scale: Double
    let viewportSize: ViewportSpec?
    let maxAeRatio: Double?
    let uaDashBandRects: [[Int]]?
    let theme: [String: String]
    let root: ElementNode
}

private struct FragmentationSpec: Decodable {
    let avoidInside: Bool?
    let orphans: Int?
    let widows: Int?
}

private enum NodeChild: Decodable {
    case text(String)
    case element(ElementNode)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            self = .text(str)
        } else {
            self = .element(try container.decode(ElementNode.self))
        }
    }
}

private struct ElementNode: Decodable {
    let kind: String
    let classes: [String]?
    let bgImage: String?
    let image: String?
    let shape: String?
    let rowSpan: Int?
    let colSpan: Int?
    let fragmentation: FragmentationSpec?
    let children: [NodeChild]?

    var elementChildren: [ElementNode] {
        (children ?? []).compactMap {
            if case .element(let el) = $0 { return el }
            return nil
        }
    }
}

private func hasViewportSizedClass(_ node: ElementNode) -> Bool {
    let vpSuffixes = ["-screen", "-svw", "-lvw", "-dvw", "-svh", "-lvh", "-dvh", "vw]", "vh]"]
    if (node.classes ?? []).contains(where: { cls in vpSuffixes.contains(where: { cls.hasSuffix($0) }) }) {
        return true
    }
    return node.elementChildren.contains(where: hasViewportSizedClass)
}

private func hasContainerQuery(_ node: ElementNode) -> Bool {
    if (node.classes ?? []).contains(where: { $0 == "@container" || $0.hasPrefix("@container/") }) { return true }
    return node.elementChildren.contains(where: hasContainerQuery)
}

private func hasNativeParagraphColumns(_ node: ElementNode) -> Bool {
    if node.kind == "paragraph" { return true }
    return node.elementChildren.contains(where: hasNativeParagraphColumns)
}

private func hasBackdropFilter(_ node: ElementNode) -> Bool {
    if (node.classes ?? []).contains(where: { $0.hasPrefix("backdrop-") || $0.hasPrefix("-backdrop-") }) {
        return true
    }
    return node.elementChildren.contains(where: hasBackdropFilter)
}

@Suite
struct VisualParityTests {
    @Test
    @MainActor
    func visualParityMatchesBrowser() async throws {
        _ = BundledFonts.registerOnce
        let env = ProcessInfo.processInfo.environment
        guard let refDirPath = env["VISUAL_PARITY_DIR"], !refDirPath.isEmpty else {
            Issue.record("VISUAL_PARITY_DIR is not set.")
            return
        }

        let refDir = URL(fileURLWithPath: refDirPath, isDirectory: true)
        let casesURL = refDir.appendingPathComponent("cases.json")
        let browserDir = refDir.appendingPathComponent("browser", isDirectory: true)
        guard FileManager.default.fileExists(atPath: casesURL.path) else {
            Issue.record("Missing reference cases manifest: \(casesURL.path)")
            return
        }

        let data = try Data(contentsOf: casesURL)
        let manifest = try JSONDecoder().decode(CasesManifest.self, from: data)
        let failureDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("tailwind-swiftui-visual-parity-failures", isDirectory: true)
        try? FileManager.default.removeItem(at: failureDir)

        var passed = 0
        var failed = 0
        let refCache = BrowserRefCache()
        let maxInFlight = max(2, ProcessInfo.processInfo.activeProcessorCount)
        let maxInFlightBytes = 64 * 1024 * 1024

        try await withThrowingTaskGroup(of: ComparisonTaskResult.self) { group in
            var inFlight = 0
            var inFlightBytes = 0

            for visualCase in manifest.cases {
                #if !(os(macOS) || os(iOS) || os(tvOS) || os(visionOS))
                    if hasNativeParagraphColumns(visualCase.root) {
                        continue
                    }
                #endif
                let browserPNG = browserDir.appendingPathComponent("\(visualCase.browserRefKey).png")
                guard FileManager.default.fileExists(atPath: browserPNG.path) else {
                    Issue.record("MISSING reference browser PNG for \(visualCase.id): \(browserPNG.path)")
                    failed += 1
                    continue
                }

                let lengths = parseThemeLengths(visualCase.theme)
                let colors = parseThemeColors(visualCase.theme)
                let containers = parseThemePrefixLengths(visualCase.theme, prefix: "--container-")
                let breakpoints = parseThemePrefixLengths(visualCase.theme, prefix: "--breakpoint-")
                let twTheme = TW.Theme(
                    colors: colors, breakpoints: breakpoints, containers: containers, lengths: lengths)
                let direction: LayoutDirection = visualCase.direction == "rtl" ? .rightToLeft : .leftToRight
                let scheme: ColorScheme = visualCase.colorScheme == "dark" ? .dark : .light
                let isPrint = visualCase.media == "print"
                let rootView = try buildNode(
                    visualCase.root, theme: visualCase.theme, twTheme: twTheme, viewport: visualCase.viewportSize
                )
                .font(.custom("Noto Sans", size: 16))
                .foregroundStyle(TW.Palette.black)
                .theme(colors: colors, breakpoints: breakpoints, containers: containers, lengths: lengths)
                .environment(\.layoutDirection, direction)
                .environment(\.colorScheme, scheme)
                .printMode(isPrint)

                let nativeRGBA: RGBAImage
                if let viewport = visualCase.viewportSize {
                    let fitContent =
                        !hasViewportSizedClass(visualCase.root) || visualCase.root.kind == "flex"
                        || visualCase.root.kind == "vstack" || visualCase.root.kind == "hstack"
                    nativeRGBA = try await renderInViewport(
                        rootView, width: viewport.width, height: viewport.height, scale: visualCase.scale,
                        fitContent: fitContent, caseId: visualCase.id)
                } else if hasContainerQuery(visualCase.root) {
                    nativeRGBA = try await renderInViewport(
                        rootView, width: 1200, height: 1024, scale: visualCase.scale,
                        fitContent: true, caseId: visualCase.id)
                } else if hasNativeParagraphColumns(visualCase.root) || hasBackdropFilter(visualCase.root) {
                    nativeRGBA = try await renderViaNSHostingView(
                        rootView, scale: visualCase.scale, caseId: visualCase.id)
                } else {
                    nativeRGBA = try await renderImageRendererReliably(
                        rootView, scale: visualCase.scale, caseId: visualCase.id)
                }

                let taskBytes = nativeRGBA.bytes.count
                while inFlight >= maxInFlight || (inFlight > 0 && inFlightBytes + taskBytes > maxInFlightBytes) {
                    if let completed = try await group.next() {
                        inFlight -= 1
                        inFlightBytes -= completed.bytes
                        switch completed.outcome {
                        case .pass:
                            passed += 1
                        case .fail(let message):
                            failed += 1
                            Issue.record(Comment(rawValue: message))
                        }
                    }
                }
                inFlight += 1
                inFlightBytes += taskBytes
                let caseId = visualCase.id
                let refKey = visualCase.browserRefKey
                let isRTL = visualCase.direction == "rtl"
                let maxAe = visualCase.maxAeRatio ?? defaultMaxAeRatio(for: visualCase.root)
                let rawDashRects = visualCase.uaDashBandRects
                group.addTask {
                    let outcome = try compareCaseInBackground(
                        caseId: caseId,
                        refKey: refKey,
                        browserPNG: browserPNG,
                        nativeRGBA: nativeRGBA,
                        isRTL: isRTL,
                        maxAeRatio: maxAe,
                        rawDashRects: rawDashRects,
                        failureDir: failureDir,
                        refCache: refCache
                    )
                    return ComparisonTaskResult(bytes: taskBytes, outcome: outcome)
                }
            }

            while inFlight > 0 {
                if let completed = try await group.next() {
                    inFlight -= 1
                    inFlightBytes -= completed.bytes
                    switch completed.outcome {
                    case .pass:
                        passed += 1
                    case .fail(let message):
                        failed += 1
                        Issue.record(Comment(rawValue: message))
                    }
                }
            }
        }

        print("Visual parity (SwiftUI): \(passed)/\(manifest.cases.count) passed")
        #expect(failed == 0, "Visual parity failed for \(failed)/\(manifest.cases.count) cases")
    }
}

private struct VisualRenderError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private func defaultMaxAeRatio(for node: ElementNode) -> Double {
    if hasTextOrSoftEffect(node) { return 0.035 }
    return 0.003
}

private func hasTextOrSoftEffect(_ node: ElementNode) -> Bool {
    if node.kind == "text" || node.kind == "span" || node.kind == "paragraph" || node.kind == "ul" || node.kind == "ol"
    {
        return true
    }
    let classes = node.classes ?? []
    if classes.contains(where: { cls in
        if cls == "shadow-none" || cls == "inset-shadow-none" || cls == "drop-shadow-none"
            || cls == "blur-none" || cls == "backdrop-blur-none" || cls == "backdrop-filter-none"
            || cls == "mask-none" || cls == "text-shadow-none"
            || cls == "rotate-0" || cls == "-rotate-0"
            || cls == "rotate-x-0" || cls == "rotate-y-0" || cls == "rotate-z-0"
            || cls == "skew-0" || cls == "skew-x-0" || cls == "skew-y-0"
        {
            return false
        }
        return cls.contains("blur") || cls.contains("shadow") || cls.contains("backdrop-")
            || cls.contains("drop-shadow") || cls.contains("rotate-") || cls.contains("skew-")
            || cls.contains("mask-")
    }) {
        return true
    }
    for child in node.children ?? [] {
        switch child {
        case .text(let s) where !s.isEmpty: return true
        case .text: continue
        case .element(let el):
            if hasTextOrSoftEffect(el) { return true }
        }
    }
    return false
}

@MainActor
private func renderInViewport<V: View>(
    _ content: V, width: Double, height: Double, scale: Double = 1, fitContent: Bool = false, caseId: String
) async throws -> RGBAImage {
    let measuredSize = ViewportSizeBox()
    let sizedContent: AnyView = fitContent ? AnyView(content.fixedSize()) : AnyView(content)
    let viewportRoot =
        sizedContent
        .onGeometryChange(for: CGSize.self, of: { $0.size }) { measuredSize.size = $0 }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .frame(width: width, height: height, alignment: .topLeading)
        .queryViewport()
    let renderer = ImageRenderer(content: viewportRoot)
    renderer.scale = scale
    renderer.proposedSize = ProposedViewSize(width: width, height: height)

    for _ in 0..<4 {
        autoreleasepool { _ = renderer.cgImage }
        try await Task.sleep(for: .milliseconds(10))
    }

    let contentSize = measuredSize.size ?? CGSize(width: width, height: height)
    let cropW = max(1, Int(ceil(contentSize.width * scale)))
    let cropH = max(1, Int(ceil(contentSize.height * scale)))
    let fullW = max(Int(ceil(contentSize.width)), Int(ceil(width)))
    let fullH = max(Int(ceil(contentSize.height)), Int(ceil(height)))

    if fullW != Int(ceil(width)) || fullH != Int(ceil(height)) {
        renderer.proposedSize = ProposedViewSize(width: Double(fullW), height: Double(fullH))
        autoreleasepool { _ = renderer.cgImage }
        try await Task.sleep(for: .milliseconds(10))
    }

    let fullImage = try await captureImageRendererReliably(renderer, caseId: caseId)
    let clampedW = min(cropW, fullImage.width)
    let clampedH = min(cropH, fullImage.height)
    if clampedW == fullImage.width && clampedH == fullImage.height {
        return fullImage
    }
    return cropRGBA(fullImage, width: clampedW, height: clampedH)
}

private func cropRGBA(_ image: RGBAImage, width: Int, height: Int) -> RGBAImage {
    var cropped = [UInt8](repeating: 0, count: width * height * 4)
    let srcRowBytes = image.width * 4
    let dstRowBytes = width * 4
    for y in 0..<height {
        let srcStart = y * srcRowBytes
        let dstStart = y * dstRowBytes
        cropped.replaceSubrange(
            dstStart..<(dstStart + dstRowBytes), with: image.bytes[srcStart..<(srcStart + dstRowBytes)])
    }
    return RGBAImage(width: width, height: height, bytes: cropped)
}

private final class ViewportSizeBox {
    var size: CGSize?
}

private struct RenderedSample {
    let width: Int
    let height: Int
    let pixels: [UInt8]
    let alphaSum: Int
}

private func sampleImage(_ image: CGImage) -> RenderedSample? {
    let w = image.width
    let h = image.height
    guard w > 0, h > 0 else { return nil }
    let bytesPerRow = w * 4
    var pixels = [UInt8](repeating: 0, count: bytesPerRow * h)
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
        let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    else {
        return nil
    }
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var alphaSum = 0
    var idx = 3
    while idx < pixels.count {
        alphaSum += Int(pixels[idx])
        idx += 4
    }
    return RenderedSample(width: w, height: h, pixels: pixels, alphaSum: alphaSum)
}

@MainActor
private func captureImageRendererReliably<V: View>(_ renderer: ImageRenderer<V>, caseId: String) async throws
    -> RGBAImage
{
    var best: RenderedSample?
    var previous: RenderedSample?
    for attempt in 0..<8 {
        let sample: RenderedSample? = autoreleasepool {
            guard let candidate = renderer.cgImage else { return nil }
            return sampleImage(candidate)
        }
        if let sample {
            if best == nil || sample.alphaSum > best!.alphaSum {
                best = sample
            }
            if let prev = previous,
                prev.width == sample.width,
                prev.height == sample.height,
                prev.pixels == sample.pixels,
                sample.alphaSum > 0 || attempt >= 2
            {
                var pixels = sample.pixels
                unpremultiplyInPlace(&pixels)
                return RGBAImage(width: sample.width, height: sample.height, bytes: pixels)
            }
            previous = sample
        }
        if attempt < 7 {
            if attempt == 0 {
                await Task.yield()
            } else {
                try await Task.sleep(for: .milliseconds(15))
            }
        }
    }
    guard var best else {
        throw VisualRenderError(message: "Failed to render image for case \(caseId)")
    }
    var pixels = best.pixels
    best = RenderedSample(width: best.width, height: best.height, pixels: [], alphaSum: best.alphaSum)
    unpremultiplyInPlace(&pixels)
    return RGBAImage(width: best.width, height: best.height, bytes: pixels)
}

@MainActor
private func renderImageRendererReliably<V: View>(_ content: V, scale: Double, caseId: String) async throws -> RGBAImage
{
    let renderer = ImageRenderer(content: content)
    renderer.scale = scale
    let image = try await captureImageRendererReliably(renderer, caseId: caseId)
    // Playwright's element.screenshot() rounds clip bounds to integer CSS pixels (always multiples of `scale`
    // in device pixels), whereas SwiftUI ImageRenderer preserves sub-point heights (e.g. text-sm leading-relaxed
    // = 14pt * 1.625 = 22.75pt -> 529.5pt = 1059px at 2x vs Playwright's 530 * 2 = 1060px).
    let scaleInt = Int(scale.rounded())
    if scaleInt > 1 && (image.width % scaleInt != 0 || image.height % scaleInt != 0) {
        let snappedWidth = ceil(Double(image.width) / scale)
        let snappedHeight = ceil(Double(image.height) / scale)
        let snapped = ImageRenderer(
            content: content.frame(width: snappedWidth, height: snappedHeight, alignment: .topLeading))
        snapped.scale = scale
        return try await captureImageRendererReliably(snapped, caseId: caseId)
    }
    return image
}

@MainActor
private func renderViaNSHostingView<V: View>(_ content: V, scale: Double, caseId: String) async throws -> RGBAImage {
    #if os(macOS)
        let hostingView = NSHostingView(rootView: content)
        let initialSize = hostingView.fittingSize
        let w = max(1, Int(ceil(initialSize.width)))
        let h = max(1, Int(ceil(initialSize.height)))
        hostingView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: w, height: h),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = hostingView
        defer {
            window.contentView = nil
            window.close()
        }
        hostingView.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        hostingView.layoutSubtreeIfNeeded()
        let finalSize = hostingView.fittingSize
        let fw = max(1, Int(ceil(finalSize.width)))
        let fh = max(1, Int(ceil(finalSize.height)))
        if fw != w || fh != h {
            window.setContentSize(NSSize(width: fw, height: fh))
            hostingView.frame = NSRect(x: 0, y: 0, width: fw, height: fh)
            hostingView.layoutSubtreeIfNeeded()
        }
        let pixelW = max(1, Int(round(Double(fw) * scale)))
        let pixelH = max(1, Int(round(Double(fh) * scale)))
        guard
            let baseRep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: pixelW,
                pixelsHigh: pixelH,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .calibratedRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ),
            let rep = baseRep.retagging(with: .sRGB)
        else {
            throw VisualRenderError(message: "Failed to allocate sRGB bitmap rep for case \(caseId)")
        }
        rep.size = NSSize(width: fw, height: fh)
        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        guard let cg = rep.cgImage else {
            throw VisualRenderError(message: "Failed to capture CGImage for case \(caseId)")
        }
        return try cgImageToRGBA(cg)
    #elseif os(iOS) || os(tvOS) || os(visionOS)
        let controller = UIHostingController(rootView: content)
        controller.safeAreaRegions = []
        controller.view.backgroundColor = .clear
        let initialSize = controller.sizeThatFits(
            in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
        let w = max(1, Int(ceil(initialSize.width)))
        let h = max(1, Int(ceil(initialSize.height)))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: w, height: h))
        window.backgroundColor = .clear
        window.rootViewController = controller
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        controller.view.frame = window.bounds
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        let finalSize = controller.sizeThatFits(
            in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
        let fw = max(1, Int(ceil(finalSize.width)))
        let fh = max(1, Int(ceil(finalSize.height)))
        if fw != w || fh != h {
            window.frame = CGRect(x: 0, y: 0, width: fw, height: fh)
            controller.view.frame = window.bounds
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: fw, height: fh), format: format)
        let image = renderer.image { ctx in
            controller.view.layer.render(in: ctx.cgContext)
        }
        guard let cg = image.cgImage else {
            throw VisualRenderError(message: "Failed to capture UIKit CGImage for case \(caseId)")
        }
        return try cgImageToRGBA(cg)
    #else
        return try await renderImageRendererReliably(content, scale: scale, caseId: caseId)
    #endif
}

private func parseThemeLengths(_ theme: [String: String]) -> [String: Double] {
    var result: [String: Double] = [:]
    for (key, value) in theme {
        guard key.hasPrefix("--"), let px = parseCSSLengthPx(value) else { continue }
        result[String(key.dropFirst(2))] = px
    }
    return result
}

private func parseThemePrefixLengths(_ theme: [String: String], prefix: String) -> [String: Double] {
    var result: [String: Double] = [:]
    for (key, value) in theme {
        guard key.hasPrefix(prefix), let px = parseCSSLengthPx(value) else { continue }
        result[String(key.dropFirst(prefix.count))] = px
    }
    return result
}

private func parseThemeColors(_ theme: [String: String]) -> [String: Color] {
    var result: [String: Color] = [:]
    for (key, value) in theme {
        guard key.hasPrefix("--"), let color = try? parseHexColor(value) else { continue }
        result[String(key.dropFirst(2))] = color
    }
    return result
}

private func parseCSSLengthPx(_ raw: String) -> Double? {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.hasSuffix("px"), let v = Double(s.dropLast(2)) { return v }
    if s.hasSuffix("rem"), let v = Double(s.dropLast(3)) { return v * 16 }
    return nil
}

private func parseHexColor(_ raw: String) throws -> Color {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard s.hasPrefix("#") else {
        throw VisualRenderError(message: "Unsupported color: \(raw)")
    }
    let hex = String(s.dropFirst())
    guard hex.count == 6, let value = UInt32(hex, radix: 16) else {
        throw VisualRenderError(message: "Unsupported hex color: \(raw)")
    }
    let r = Double((value >> 16) & 0xFF) / 255.0
    let g = Double((value >> 8) & 0xFF) / 255.0
    let b = Double(value & 0xFF) / 255.0
    return Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
}

private func parseAlphaPercent(_ raw: String) throws -> Double {
    if raw.hasPrefix("[") && raw.hasSuffix("]") {
        let inner = String(raw.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        if inner.hasSuffix("%"), let v = Double(inner.dropLast()) {
            return v
        }
        if let v = Double(inner) {
            return v * 100.0
        }
        throw VisualRenderError(message: "Unsupported alpha modifier: \(raw)")
    }
    guard let v = Double(raw) else {
        throw VisualRenderError(message: "Unsupported alpha modifier: \(raw)")
    }
    return v
}

/// Deliberately wrong sentinel values ensure tests verify TailwindSwiftUI's TWTheme lookup
/// rather than silently passing via baked-in expected fallbacks.
private let sentinelThemeColor = Color(.sRGB, red: 0.99, green: 0.01, blue: 0.99, opacity: 1)
private let sentinelThemeLength: Double = 9999

private enum ColorValue {
    case direct(Color)
    case theme(TW.ThemeColor)
}

private func parseColorToken(_ raw: String, namespace: String, theme: [String: String]) throws -> ColorValue {
    let parts = raw.split(separator: "/", maxSplits: 1).map(String.init)
    let base = parts[0]
    let alphaPercent = parts.count > 1 ? try parseAlphaPercent(parts[1]) : 100.0

    if base == "current" {
        let c = TW.Palette.black
        return .direct(alphaPercent < 100.0 ? c.opacity(alphaPercent / 100.0) : c)
    }
    if base == "[black]" {
        let c = TW.Palette.black
        return .direct(alphaPercent < 100.0 ? c.opacity(alphaPercent / 100.0) : c)
    }
    if base == "[white]" {
        let c = TW.Palette.white
        return .direct(alphaPercent < 100.0 ? c.opacity(alphaPercent / 100.0) : c)
    }
    if base.hasPrefix("[") && base.hasSuffix("]") {
        let inner = String(base.dropFirst().dropLast())
        let c = try parseHexColor(inner)
        return .direct(alphaPercent < 100.0 ? c.opacity(alphaPercent / 100.0) : c)
    }

    let nsKey = "--\(namespace)-\(base)"
    if let val = theme[nsKey], (try? parseHexColor(val)) != nil {
        return .theme(TW.ThemeColor("\(namespace)-\(base)", fallback: sentinelThemeColor, opacityPercent: alphaPercent))
    }
    let colorKey = "--color-\(base)"
    if let val = theme[colorKey], (try? parseHexColor(val)) != nil {
        return .theme(TW.ThemeColor("color-\(base)", fallback: sentinelThemeColor, opacityPercent: alphaPercent))
    }
    if let palette = visualParityPaletteColors[base] {
        return .direct(alphaPercent < 100.0 ? palette.opacity(alphaPercent / 100.0) : palette)
    }
    throw VisualRenderError(message: "Unsupported color token in SwiftUI renderer: \(raw)")
}

private enum LengthValue {
    case scale(Double)
    case theme(TW.ThemeLength)
}

private func parseUtilityLength(
    _ arg: String,
    theme: [String: String],
    extraNamespaces: [String] = []
) throws -> LengthValue {
    if arg.hasPrefix("[") && arg.hasSuffix("]") {
        let inner = String(arg.dropFirst().dropLast())
        guard let px = parseCSSLengthPx(inner) else {
            throw VisualRenderError(message: "Unsupported arbitrary length: \(arg)")
        }
        return .theme(TW.ThemeLength("arbitrary-\(px)", fallback: px))
    }
    if let num = Double(arg) {
        if let override = theme["--spacing-\(arg)"], parseCSSLengthPx(override) != nil {
            return .theme(TW.ThemeLength("spacing-\(arg)", fallback: sentinelThemeLength))
        }
        if let baseRaw = theme["--spacing"], let basePx = parseCSSLengthPx(baseRaw), basePx != 4 {
            return .theme(TW.ThemeLength("scaled-\(num * basePx)", fallback: num * basePx))
        }
        return .scale(num)
    }
    for ns in ["spacing"] + extraNamespaces {
        if let raw = theme["--\(ns)-\(arg)"], parseCSSLengthPx(raw) != nil {
            return .theme(TW.ThemeLength("\(ns)-\(arg)", fallback: sentinelThemeLength))
        }
    }
    throw VisualRenderError(message: "Unsupported length token: \(arg)")
}

private func parseFraction(_ raw: String) -> Double? {
    let parts = raw.split(separator: "/")
    guard parts.count == 2, let num = Double(parts[0]), let den = Double(parts[1]), den > 0 else { return nil }
    return num / den
}

private func parseAspect(_ arg: String, theme: [String: String]) throws -> CGFloat {
    if arg == "square" { return 1 }
    if arg == "video" { return 16.0 / 9.0 }
    let expr: String
    if arg.hasPrefix("[") && arg.hasSuffix("]") {
        expr = String(arg.dropFirst().dropLast())
    } else if let themed = theme["--aspect-\(arg)"] {
        expr = themed
    } else {
        expr = arg
    }
    let parts = expr.split(separator: "/").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    guard parts.count == 2, let num = Double(parts[0]), let den = Double(parts[1]), num > 0, den > 0 else {
        throw VisualRenderError(message: "Unsupported aspect ratio: \(arg)")
    }
    return CGFloat(num / den)
}

private func resolvePoints(_ value: LengthValue, twTheme: TW.Theme) -> Double {
    switch value {
    case .scale(let n): return n * TW.spacingUnit
    case .theme(let token): return twTheme.length(token)
    }
}

private func parseLineStyle(_ raw: String) -> TW.LineStyle? {
    switch raw {
    case "solid": return .solid
    case "dashed": return .dashed
    case "dotted": return .dotted
    case "double": return .double
    case "none", "hidden": return TW.LineStyle.none
    default: return nil
    }
}

private func parseLineWidth(_ arg: String, theme: [String: String], defaultVar: String) -> CGFloat? {
    if arg.isEmpty {
        if let raw = theme[defaultVar], let px = parseCSSLengthPx(raw) { return CGFloat(px) }
        return 1
    }
    if let n = Double(arg), n >= 0 { return CGFloat(n) }
    if arg.hasPrefix("[") && arg.hasSuffix("]") {
        let inner = String(arg.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        switch inner {
        case "thin": return 1
        case "medium": return 3
        case "thick": return 5
        default:
            if let n = Double(inner), n >= 0 { return CGFloat(n) }
            if let px = parseCSSLengthPx(inner), px >= 0 { return CGFloat(px) }
            return nil
        }
    }
    return nil
}

private func parseRadius(_ arg: String, theme: [String: String]) throws -> TW.Radius {
    if arg.isEmpty {
        if let raw = theme["--radius"], let px = parseCSSLengthPx(raw) { return TW.Radius(px) }
        return .sm
    }
    if arg == "none" {
        if let raw = theme["--radius-none"], let px = parseCSSLengthPx(raw) { return TW.Radius(px) }
        return .none
    }
    if arg == "full" { return .full }
    if arg.hasPrefix("[") && arg.hasSuffix("]") {
        let inner = String(arg.dropFirst().dropLast())
        guard let px = parseCSSLengthPx(inner) else {
            throw VisualRenderError(message: "Unsupported arbitrary radius: \(arg)")
        }
        return TW.Radius(px)
    }
    if let raw = theme["--radius-\(arg)"], let px = parseCSSLengthPx(raw) {
        return TW.Radius(px)
    }
    switch arg {
    case "xs": return .xs
    case "sm": return .sm
    case "md": return .md
    case "lg": return .lg
    case "xl": return .xl
    case "2xl": return .xxl
    case "3xl": return .xxxl
    case "4xl": return .x4l
    default:
        throw VisualRenderError(message: "Unsupported radius token: \(arg)")
    }
}

private enum RoundedTarget {
    case all, t, r, b, l, s, e, tl, tr, br, bl, ss, se, ee, es
}

private struct DivideSpec {
    var horizontal: Bool
    var width: CGFloat
    var color: ColorValue
    var style: TW.LineStyle
    var reverse: Bool
}

private enum ElementModifierOp {
    case textLeft
    case textCenter
    case textRight
    case textStart
    case textEnd
    case p(LengthValue)
    case px(LengthValue)
    case py(LengthValue)
    case pt(LengthValue)
    case pr(LengthValue)
    case pb(LengthValue)
    case pl(LengthValue)
    case ps(LengthValue)
    case pe(LengthValue)
    case pbs(LengthValue)
    case pbe(LengthValue)
    case w(LengthValue)
    case h(LengthValue)
    case size(LengthValue)
    case inlineSize(LengthValue)
    case blockSize(LengthValue)
    case minW(LengthValue)
    case maxW(LengthValue)
    case minH(LengthValue)
    case maxH(LengthValue)
    case minInline(LengthValue)
    case maxInline(LengthValue)
    case minBlock(LengthValue)
    case maxBlock(LengthValue)
    case wFull
    case hFull
    case inlineFull
    case blockFull
    case wFraction(Double)
    case hFraction(Double)
    case inlineFraction(Double)
    case blockFraction(Double)
    case wAuto
    case hAuto
    case wMax
    case hMax
    case maxWNone
    case maxHNone
    case wScreen
    case wViewport(Double)
    case hScreen
    case hViewport(Double)
    case minWViewport(Double)
    case maxWViewport(Double)
    case minHScreen
    case minHViewport(Double)
    case maxHScreen
    case maxHViewport(Double)
    case aspect(CGFloat)
    case boxBorder
    case boxContent
    case bg(ColorValue)
    case darkBg(ColorValue)
    case darkBorder(ColorValue)
    case printBg(ColorValue)
    case printHidden
    case ltrBg(ColorValue)
    case rtlBg(ColorValue)
    case ltrHidden
    case rtlHidden
    case landscapeBg(ColorValue, width: Double, height: Double)
    case portraitBg(ColorValue, width: Double, height: Double)
    case landscapeHidden(width: Double, height: Double)
    case portraitHidden(width: Double, height: Double)
    case containerBg(TW.Container, name: String?, ColorValue)
    case childBg(TW.ChildCondition, Int, Int, ColorValue)
    case childRounded(TW.ChildCondition, Int, Int, RoundedTarget, TW.Radius)
    case textColor(ColorValue)
    case darkTextColor(ColorValue)
    case opacityPercent(Double)
    case rounded(RoundedTarget, TW.Radius)
    case borderEdges(Set<TW.Edge>, ColorValue, CGFloat, TW.LineStyle)
    case outline(ColorValue, CGFloat, CGFloat, TW.LineStyle)
    case ring(ColorValue, CGFloat, Bool)
    case divideX(ColorValue, Int, Int, CGFloat, Bool, TW.LineStyle)
    case divideY(ColorValue, Int, Int, CGFloat, Bool, TW.LineStyle)
    case overflowHidden
    case invisible(Bool)
    case displayNone(Bool)
    case isolate
    case z(Int)
    case zAuto
    case subgridColumns
    case subgridRows
    // Outer layout ops (applied after element-internal ops in SwiftUI)
    case m(LengthValue, negative: Bool)
    case mx(LengthValue, negative: Bool)
    case my(LengthValue, negative: Bool)
    case mt(LengthValue, negative: Bool)
    case mr(LengthValue, negative: Bool)
    case mb(LengthValue, negative: Bool)
    case ml(LengthValue, negative: Bool)
    case ms(LengthValue, negative: Bool)
    case me(LengthValue, negative: Bool)
    case mbs(LengthValue, negative: Bool)
    case mbe(LengthValue, negative: Bool)
    case autoMargins(Set<TW.Edge>)
    case spaceX(Double, Int, Int, Bool)
    case spaceY(Double, Int, Int, Bool)
    case grow(Double)
    case shrink(Double)
    case basis(TW.FlexBasis)
    case flexShorthand(Double, Double, TW.FlexBasis)
    case order(Int)
    case selfAlign(TW.Align, Bool)
    case gridItem(GridItemSpec)
    case absolutePos(PositionSpec)
    case relativePos(PositionSpec)
    case bgClipped(Color, TW.BackgroundBox)
    case bgGradient(GradientSpec)
    case bgImage(Image, TW.BackgroundSize, TW.ObjectPosition, TW.BackgroundRepeat)
    case outerShadow([TW.ShadowLayer], Color)
    case innerShadow([TW.ShadowLayer], Color)
    case filterOp(FilterOp)
    case backdropFilters([BackdropFilterOp])
    case blendModeOp(BlendMode)
    case maskLinearWhiteToClear(TW.MaskMode)
    case maskRadialWhiteToClear(TW.MaskMode)
    case maskConicWhiteToClear(TW.MaskMode)
    case maskLinearWhiteToBlackRight(TW.MaskMode)
    case maskRadialWhiteToBlack(TW.MaskMode)
    case maskCompositeCross(TW.MaskComposite, TW.MaskMode)
    case transformOp(TransformSpec, perspective: Double?)
    case queryContainerOp(name: String?)
}

private func resolveDirectColor(_ cv: ColorValue, twTheme: TW.Theme) -> Color {
    switch cv {
    case .direct(let c): return c
    case .theme(let t): return twTheme.color(t)
    }
}

private let viewportWidthTokens: Set<String> = ["screen", "svw", "lvw", "dvw"]
private let viewportHeightTokens: Set<String> = ["screen", "svh", "lvh", "dvh"]

private func parseViewportWidthFraction(_ arg: String) -> Double? {
    guard arg.hasPrefix("[") && arg.hasSuffix("]") else { return nil }
    let inner = String(arg.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
    guard inner.hasSuffix("vw"), let pct = Double(inner.dropLast(2)) else { return nil }
    return pct / 100.0
}

private func parseViewportHeightFraction(_ arg: String) -> Double? {
    guard arg.hasPrefix("[") && arg.hasSuffix("]") else { return nil }
    let inner = String(arg.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
    guard inner.hasSuffix("vh"), let pct = Double(inner.dropLast(2)) else { return nil }
    return pct / 100.0
}

private func parseBorderEdges(_ cls: String) -> (Set<TW.Edge>, String)? {
    let prefixes: [(String, Set<TW.Edge>)] = [
        ("border-bs", [.top]),
        ("border-be", [.bottom]),
        ("border-x", [.left, .right]),
        ("border-y", [.top, .bottom]),
        ("border-t", [.top]),
        ("border-r", [.right]),
        ("border-b", [.bottom]),
        ("border-l", [.left]),
        ("border-s", [.start]),
        ("border-e", [.end]),
        ("border", [.top, .right, .bottom, .left]),
    ]
    for (p, edges) in prefixes {
        if cls == p { return (edges, "") }
        if cls.hasPrefix("\(p)-") { return (edges, String(cls.dropFirst(p.count + 1))) }
    }
    return nil
}

private func parseTableBorderStyle(_ raw: String) -> TW.TableBorderStyle? {
    switch raw {
    case "solid": return .solid
    case "dashed": return .dashed
    case "dotted": return .dotted
    case "double": return .double
    case "none": return TW.TableBorderStyle.none
    case "hidden": return .hidden
    default: return nil
    }
}

private func extractTableCellProps(
    _ cell: ElementNode,
    theme: [String: String],
    twTheme: TW.Theme
) throws -> (ElementNode, TW.TableCellBorders, Alignment, CGFloat?) {
    var remaining: [String] = []
    var edgeWidths: [TW.Edge: CGFloat] = [:]
    var edgeColors: [TW.Edge: ColorValue] = [:]
    var defaultColor: ColorValue = .direct(TW.Palette.black)
    var style: TW.TableBorderStyle = .solid
    var vertical: VerticalAlignment = .top
    var cellWidth: CGFloat? = nil

    for cls in cell.classes ?? [] {
        switch cls {
        case "align-top":
            vertical = .top
            continue
        case "align-middle":
            vertical = .center
            continue
        case "align-bottom":
            vertical = .bottom
            continue
        default:
            break
        }
        if cls.hasPrefix("w-") {
            let arg = String(cls.dropFirst(2))
            if arg != "full" && arg != "auto" && arg != "max" && !viewportWidthTokens.contains(arg)
                && parseViewportWidthFraction(arg) == nil && parseFraction(arg) == nil,
                let len = try? parseUtilityLength(arg, theme: theme, extraNamespaces: ["width", "container"])
            {
                cellWidth = CGFloat(resolvePoints(len, twTheme: twTheme))
                continue
            }
        }
        if let (edges, arg) = parseBorderEdges(cls) {
            if edges.count == 4, let s = parseTableBorderStyle(arg) {
                style = s
            } else if let w = parseLineWidth(arg, theme: theme, defaultVar: "--default-border-width") {
                for e in edges { edgeWidths[e] = w }
            } else {
                let c = try parseColorToken(arg, namespace: "border-color", theme: theme)
                if edges.count == 4 { defaultColor = c } else { for e in edges { edgeColors[e] = c } }
            }
            continue
        }
        remaining.append(cls)
    }

    func borderFor(_ edges: [TW.Edge]) -> TW.TableBorder {
        for e in edges {
            if let w = edgeWidths[e] {
                let c = resolveDirectColor(edgeColors[e] ?? defaultColor, twTheme: twTheme)
                return TW.TableBorder(c, width: w, style: style)
            }
        }
        return .none
    }

    let borders = TW.TableCellBorders(
        top: borderFor([.top]),
        end: borderFor([.end, .right]),
        bottom: borderFor([.bottom]),
        start: borderFor([.start, .left])
    )
    let stripped = ElementNode(
        kind: cell.kind,
        classes: remaining,
        bgImage: cell.bgImage,
        image: cell.image,
        shape: cell.shape,
        rowSpan: cell.rowSpan,
        colSpan: cell.colSpan,
        fragmentation: cell.fragmentation,
        children: cell.children
    )
    return (stripped, borders, Alignment(horizontal: .leading, vertical: vertical), cellWidth)
}

private func parseRoundedOp(_ cls: String, theme: [String: String]) throws -> ElementModifierOp? {
    let prefixes: [(String, RoundedTarget)] = [
        ("rounded-tl", .tl), ("rounded-tr", .tr), ("rounded-br", .br), ("rounded-bl", .bl),
        ("rounded-ss", .ss), ("rounded-se", .se), ("rounded-ee", .ee), ("rounded-es", .es),
        ("rounded-t", .t), ("rounded-r", .r), ("rounded-b", .b), ("rounded-l", .l),
        ("rounded-s", .s), ("rounded-e", .e), ("rounded", .all),
    ]
    for (p, target) in prefixes {
        if cls == p { return .rounded(target, try parseRadius("", theme: theme)) }
        if cls.hasPrefix("\(p)-") {
            return .rounded(target, try parseRadius(String(cls.dropFirst(p.count + 1)), theme: theme))
        }
    }
    return nil
}

private func parseDivideSpec(_ classes: [String], theme: [String: String]) throws -> DivideSpec? {
    var horizontal: Bool? = nil
    var width: CGFloat? = nil
    var color: ColorValue = .direct(TW.Palette.black)
    var style: TW.LineStyle = .solid
    var reverse = false

    for cls in classes where cls.hasPrefix("divide-") {
        if cls == "divide-x-reverse" {
            horizontal = true
            reverse = true
            continue
        }
        if cls == "divide-y-reverse" {
            horizontal = false
            reverse = true
            continue
        }
        if cls == "divide-x" {
            horizontal = true
            width = parseLineWidth("", theme: theme, defaultVar: "--default-border-width") ?? 1
            continue
        }
        if cls == "divide-y" {
            horizontal = false
            width = parseLineWidth("", theme: theme, defaultVar: "--default-border-width") ?? 1
            continue
        }
        if cls.hasPrefix("divide-x-") {
            horizontal = true
            width = parseLineWidth(String(cls.dropFirst(9)), theme: theme, defaultVar: "--default-border-width")
            continue
        }
        if cls.hasPrefix("divide-y-") {
            horizontal = false
            width = parseLineWidth(String(cls.dropFirst(9)), theme: theme, defaultVar: "--default-border-width")
            continue
        }
        let rest = String(cls.dropFirst(7))
        if let s = parseLineStyle(rest) {
            style = s
            continue
        }
        color = try parseColorToken(rest, namespace: "border-color", theme: theme)
    }
    guard let h = horizontal, let w = width else { return nil }
    return DivideSpec(horizontal: h, width: w, color: color, style: style, reverse: reverse)
}

private func collectModifierOps(
    node: ElementNode,
    theme: [String: String],
    twTheme: TW.Theme,
    viewport: ViewportSpec? = nil,
    divide: (DivideSpec, Int, Int)? = nil,
    space: (SpaceSpec, Int, Int)? = nil,
    gridParent: GridChildDefaults? = nil,
    parentPerspective: Double? = nil,
    siblingIndex: Int = 0,
    siblingCount: Int = 1
) throws -> [ElementModifierOp] {
    var innerOps: [ElementModifierOp] = []
    var outerOps: [ElementModifierOp] = []

    var inferredBoxW: Double = 0
    var inferredBoxH: Double = 0
    for cls in node.classes ?? [] {
        if cls.hasPrefix("w-") {
            let arg = String(cls.dropFirst(2))
            if let len = try? parseUtilityLength(arg, theme: theme, extraNamespaces: ["width", "container"]) {
                inferredBoxW = resolvePoints(len, twTheme: twTheme)
            }
        } else if cls.hasPrefix("h-") {
            let arg = String(cls.dropFirst(2))
            if let len = try? parseUtilityLength(arg, theme: theme, extraNamespaces: ["height"]) {
                inferredBoxH = resolvePoints(len, twTheme: twTheme)
            }
        } else if cls.hasPrefix("size-") {
            let arg = String(cls.dropFirst(5))
            if let len = try? parseUtilityLength(arg, theme: theme) {
                let pts = resolvePoints(len, twTheme: twTheme)
                inferredBoxW = pts
                inferredBoxH = pts
            }
        }
    }

    // Aggregate border / outline / ring / position / grid item declarations on this element
    var borderEdgeWidths: [TW.Edge: CGFloat] = [:]
    var borderEdgeColors: [TW.Edge: ColorValue] = [:]
    var borderColor: ColorValue = .direct(TW.Palette.black)
    var borderStyle: TW.LineStyle = .solid

    var hasOutline = false
    var outlineWidth: CGFloat = 1
    var outlineColor: ColorValue = .direct(TW.Palette.black)
    var outlineStyle: TW.LineStyle = .solid
    var outlineOffset: CGFloat = 0

    var hasOutsetRing = false
    var ringWidth: CGFloat = 1
    var ringColor: ColorValue = .direct(TW.Palette.black)
    var ringInset = false

    var hasInsetRing = false
    var insetRingWidth: CGFloat = 1
    var insetRingColor: ColorValue = .direct(TW.Palette.black)

    var posSpec = PositionSpec()
    var hasInsetProp = false

    var gridSpec: GridItemSpec? = gridParent.map { defaults in
        GridItemSpec(
            alignment: gridUnitPoint(justify: defaults.justifyItems, align: defaults.alignItems),
            stretchWidth: defaults.justifyItems == "stretch",
            stretchHeight: defaults.alignItems == "stretch",
            justifySafe: defaults.justifySafe,
            alignSafe: defaults.alignSafe
        )
    }
    var gridJustifySelf = gridParent?.justifyItems ?? "stretch"
    var gridAlignSelf = gridParent?.alignItems ?? "stretch"
    var gridJustifySafe = gridParent?.justifySafe ?? false
    var gridAlignSafe = gridParent?.alignSafe ?? false

    var gradSpec = GradientSpec()
    var hasBgClip = false
    let hasBgClipText = (node.classes ?? []).contains("bg-clip-text")
    var bgImageSize: TW.BackgroundSize = .auto
    var bgImagePosition: TW.ObjectPosition = .topLeft
    var bgImageRepeat: TW.BackgroundRepeat = .repeat
    var clippedBgColor: Color? = nil
    var outerShadowSpec = ShadowSpec()
    var innerShadowSpec = ShadowSpec()
    var blendModeVal: BlendMode? = nil
    var hasMaskWhiteToClear = false
    var hasMaskRadialWhiteToClear = false
    var hasMaskConicWhiteToClear = false
    var hasMaskLinearWhiteToBlackRight = false
    var hasMaskRadialWhiteToBlack = false
    var hasMaskCompositeCross = false
    var maskMode: TW.MaskMode = .alpha
    var maskComposite: TW.MaskComposite = .add

    let resolveColorClosure: (String, String?) throws -> Color = { raw, ns in
        let cv = try parseColorToken(raw, namespace: ns ?? "color", theme: theme)
        return resolveDirectColor(cv, twTheme: twTheme)
    }
    var consumedEffects: Set<String> = []
    let filterOps = try parseFilterClasses(
        node.classes ?? [], theme: theme, resolveColor: resolveColorClosure, consumed: &consumedEffects)
    let backdropOps = parseBackdropFilterClasses(node.classes ?? [], theme: theme, consumed: &consumedEffects)
    let transformSpec = parseTransformSpec(
        node.classes ?? [], theme: theme, boxW: inferredBoxW, boxH: inferredBoxH, consumed: &consumedEffects)
    let hasTransform =
        transformSpec.translateX != nil || transformSpec.translateY != nil
        || transformSpec.rotateZ != nil || transformSpec.rotateX != nil || transformSpec.rotateY != nil
        || transformSpec.scaleX != nil || transformSpec.scaleY != nil
        || transformSpec.skewX != nil || transformSpec.skewY != nil

    for cls in node.classes ?? [] {
        if node.kind == "flex" && isFlexContainerClass(cls) { continue }
        if node.kind == "grid" && isGridContainerClass(cls) { continue }
        if (node.kind == "hstack" || node.kind == "vstack")
            && (cls.hasPrefix("items-") || cls.hasPrefix("gap-"))
        {
            continue
        }
        if node.kind == "zstack"
            && (cls.hasPrefix("place-items-") || cls.hasPrefix("items-") || cls.hasPrefix("justify-"))
        {
            continue
        }
        if node.kind == "table"
            && (cls.hasPrefix("table-") || cls == "border-collapse" || cls == "border-separate"
                || cls.hasPrefix("border-spacing") || parseBorderEdges(cls) != nil)
        {
            continue
        }
        if (node.kind == "columns" || node.kind == "paragraph")
            && (cls.hasPrefix("columns-") || cls == "col-gap-16" || cls.hasPrefix("gap-x-") || cls.hasPrefix("gap-")
                || cls.hasPrefix("indent-"))
        {
            continue
        }
        if node.kind == "img" && isImageObjectClass(cls) { continue }
        if (node.kind == "ol" || node.kind == "ul")
            && (cls == "list-outside" || cls == "list-inside" || cls == "list-decimal" || cls == "list-disc"
                || cls == "list-circle" || cls == "list-square" || cls == "list-none")
        {
            continue
        }
        if cls == "break-inside-avoid" || cls == "[column-span:all]" || cls == "flex-col-root" || cls == "w-fit"
            || cls == "flow-root" || cls.hasPrefix("float-") || cls.hasPrefix("clear-")
            || isVariantClass(cls)
        {
            continue
        }
        if cls == "truncate" || cls.hasPrefix("line-clamp-") || cls.hasPrefix("text-shadow-")
            || cls.hasPrefix("leading-")
        {
            continue
        }
        if cls == "underline" || cls == "line-through" || cls == "no-underline" { continue }
        if cls == "uppercase" || cls == "lowercase" || cls == "capitalize" || cls == "normal-case" { continue }
        if cls == "text-left" {
            innerOps.append(.textLeft)
            continue
        }
        if cls == "text-center" {
            innerOps.append(.textCenter)
            continue
        }
        if cls == "text-right" {
            innerOps.append(.textRight)
            continue
        }
        if cls == "text-start" {
            innerOps.append(.textStart)
            continue
        }
        if cls == "text-end" {
            innerOps.append(.textEnd)
            continue
        }
        if cls == "tabular-nums" || cls == "slashed-zero" || cls == "oldstyle-nums" || cls == "diagonal-fractions"
            || cls == "stacked-fractions" || cls == "lining-nums" || cls == "proportional-nums" || cls == "ordinal"
            || cls == "normal-nums"
        {
            continue
        }
        if cls.hasPrefix("font-stretch-") { continue }
        if cls.hasPrefix("whitespace-") || cls.hasPrefix("[tab-size:") { continue }
        if node.kind == "svg" && (cls.hasPrefix("fill-") || cls.hasPrefix("stroke-") || cls.hasPrefix("[fill-rule:")) {
            continue
        }
        if node.bgImage != nil {
            if cls == "bg-cover" {
                bgImageSize = .cover
                continue
            }
            if cls == "bg-contain" {
                bgImageSize = .contain
                continue
            }
            if cls == "bg-auto" {
                bgImageSize = .auto
                continue
            }
            if cls.hasPrefix("bg-[length:") && cls.hasSuffix("]") {
                let inner = String(cls.dropFirst(11).dropLast())
                let dims = inner.split(separator: "_").map(String.init)
                let w = dims.first.flatMap { parseCSSLengthPx($0) }
                let h = dims.count > 1 ? parseCSSLengthPx(dims[1]) : nil
                bgImageSize = .points(width: w, height: h)
                continue
            }
            if cls == "bg-center" {
                bgImagePosition = .center
                continue
            }
            if cls == "bg-top" {
                bgImagePosition = .top
                continue
            }
            if cls == "bg-bottom" {
                bgImagePosition = .bottom
                continue
            }
            if cls == "bg-left" {
                bgImagePosition = .left
                continue
            }
            if cls == "bg-right" {
                bgImagePosition = .right
                continue
            }
            if cls == "bg-left-top" || cls == "bg-top-left" {
                bgImagePosition = .topLeft
                continue
            }
            if cls == "bg-right-top" || cls == "bg-top-right" {
                bgImagePosition = .topRight
                continue
            }
            if cls == "bg-left-bottom" || cls == "bg-bottom-left" {
                bgImagePosition = .bottomLeft
                continue
            }
            if cls == "bg-right-bottom" || cls == "bg-bottom-right" {
                bgImagePosition = .bottomRight
                continue
            }
            if cls == "bg-repeat" {
                bgImageRepeat = .repeat
                continue
            }
            if cls == "bg-no-repeat" {
                bgImageRepeat = .noRepeat
                continue
            }
            if cls == "bg-repeat-x" {
                bgImageRepeat = .repeatX
                continue
            }
            if cls == "bg-repeat-y" {
                bgImageRepeat = .repeatY
                continue
            }
            if cls == "bg-repeat-space" {
                bgImageRepeat = .space
                continue
            }
            if cls == "bg-repeat-round" {
                bgImageRepeat = .round
                continue
            }
        }
        if cls == "wrap-normal" || cls == "wrap-anywhere" || cls == "wrap-break-word" { continue }
        if (node.kind == "text" || node.kind == "span") && cls == "w-min" { continue }
        if cls == "font-sans" || cls == "font-serif" || cls == "font-mono" || cls == "font-light"
            || cls == "font-medium" || cls == "font-semibold" || cls == "font-bold" || cls == "italic"
            || cls == "not-italic"
        {
            continue
        }
        if cls == "text-xs" || cls == "text-sm" || cls == "text-base" || cls == "text-lg" || cls == "text-xl"
            || cls == "text-2xl"
        {
            continue
        }
        if cls.hasPrefix("divide-") || isSpaceClass(cls) { continue }

        // Effects (gradients, clip/origin, shadow, inset-shadow, filters, blend, mask, transforms, perspective)
        if cls == "mask-none" || cls.hasPrefix("perspective-") || cls.hasPrefix("origin-") { continue }
        if cls == "mask-alpha" {
            maskMode = .alpha
            continue
        }
        if cls == "mask-luminance" {
            maskMode = .luminance
            continue
        }
        if cls == "mask-add" {
            maskComposite = .add
            continue
        }
        if cls == "mask-subtract" {
            maskComposite = .subtract
            continue
        }
        if cls == "mask-intersect" {
            maskComposite = .intersect
            continue
        }
        if cls == "mask-exclude" {
            maskComposite = .exclude
            continue
        }
        if cls == "mask-[linear-gradient(#ffff,#0000)]" {
            hasMaskWhiteToClear = true
            continue
        }
        if cls == "mask-[radial-gradient(#ffff,#0000)]" {
            hasMaskRadialWhiteToClear = true
            continue
        }
        if cls == "mask-[conic-gradient(#ffff,#0000)]" {
            hasMaskConicWhiteToClear = true
            continue
        }
        if cls == "mask-[linear-gradient(to_right,#ffffff,#000000)]" {
            hasMaskLinearWhiteToBlackRight = true
            continue
        }
        if cls == "mask-[radial-gradient(#ffffff,#000000)]" {
            hasMaskRadialWhiteToBlack = true
            continue
        }
        if cls == "mask-[linear-gradient(to_right,#ffff,#0000),linear-gradient(to_bottom,#ffff,#0000)]" {
            hasMaskCompositeCross = true
            continue
        }
        if let bm = parseBlendModeSwift(cls) {
            blendModeVal = bm
            continue
        }
        if cls == "bg-clip-text" {
            continue
        }
        if cls.hasPrefix("bg-clip-") {
            if let b = parseBackgroundBox(String(cls.dropFirst(8))) {
                gradSpec.clip = b
                hasBgClip = true
                continue
            }
            throw VisualRenderError(message: "Unsupported bg-clip class: \(cls)")
        }
        if try parseGradientClass(cls, spec: &gradSpec, resolveColor: resolveColorClosure) { continue }
        if try parseShadowClass(
            cls, inset: true, spec: &innerShadowSpec, theme: theme, resolveColor: resolveColorClosure)
        {
            continue
        }
        if try parseShadowClass(
            cls, inset: false, spec: &outerShadowSpec, theme: theme, resolveColor: resolveColorClosure)
        {
            continue
        }
        if consumedEffects.contains(cls) { continue }

        // Display / visibility / isolation / overflow
        if cls == "block" || cls == "isolation-auto" || cls == "overflow-visible" || cls == "overflow-x-visible"
            || cls == "overflow-y-visible" || cls == "static"
        {
            continue
        }
        if cls == "isolate" {
            innerOps.append(.isolate)
            continue
        }
        if cls == "overflow-hidden" || cls == "overflow-clip" || cls == "overflow-x-hidden" || cls == "overflow-x-clip"
            || cls == "overflow-y-hidden" || cls == "overflow-y-clip"
        {
            innerOps.append(.overflowHidden)
            continue
        }
        if cls == "visible" {
            innerOps.append(.invisible(false))
            continue
        }
        if cls == "invisible" || cls == "collapse" {
            innerOps.append(.invisible(true))
            continue
        }
        if cls == "hidden" {
            innerOps.append(.displayNone(true))
            continue
        }

        // Z-index
        if cls == "z-auto" {
            if let themed = theme["--z-index-auto"], let n = Int(themed.trimmingCharacters(in: .whitespaces)) {
                innerOps.append(.z(n))
            } else {
                innerOps.append(.zAuto)
            }
            continue
        }
        if cls.hasPrefix("z-") || cls.hasPrefix("-z-") {
            let neg = cls.hasPrefix("-")
            var raw = String(cls.dropFirst(neg ? 3 : 2))
            if raw.hasPrefix("[") && raw.hasSuffix("]") { raw = String(raw.dropFirst().dropLast()) }
            guard let n = Int(raw) else { throw VisualRenderError(message: "Unsupported z-index: \(cls)") }
            innerOps.append(.z(neg ? -n : n))
            continue
        }

        // Position & Insets
        if cls == "relative" {
            posSpec.isRelative = true
            continue
        }
        if cls == "absolute" {
            posSpec.isAbsolute = true
            continue
        }
        if cls == "fixed" { continue }
        if try applyInsetClass(cls, to: &posSpec, theme: theme, twTheme: twTheme) {
            hasInsetProp = true
            continue
        }

        // Order
        if cls == "order-first" {
            let n = theme["--order-first"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? -9999
            outerOps.append(.order(n))
            continue
        }
        if cls == "order-last" {
            let n = theme["--order-last"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 9999
            outerOps.append(.order(n))
            continue
        }
        if cls == "order-none" {
            let n = theme["--order-none"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0
            outerOps.append(.order(n))
            continue
        }
        if cls.hasPrefix("order-") || cls.hasPrefix("-order-") {
            let neg = cls.hasPrefix("-")
            var raw = String(cls.dropFirst(neg ? 7 : 6))
            if raw.hasPrefix("[") && raw.hasSuffix("]") { raw = String(raw.dropFirst().dropLast()) }
            guard let n = Int(raw) else { throw VisualRenderError(message: "Unsupported order: \(cls)") }
            outerOps.append(.order(neg ? -n : n))
            continue
        }

        // Flex item utilities
        if cls == "flex-auto" {
            outerOps.append(.flexShorthand(1, 1, .auto))
            continue
        }
        if cls == "flex-initial" {
            outerOps.append(.flexShorthand(0, 1, .auto))
            continue
        }
        if cls == "flex-none" {
            outerOps.append(.flexShorthand(0, 0, .auto))
            continue
        }
        if cls.hasPrefix("flex-") && !isFlexContainerClass(cls) {
            let arg = String(cls.dropFirst(5))
            if let frac = parseFraction(arg) {
                outerOps.append(.flexShorthand(1, 1, .fraction(frac)))
                continue
            }
            var raw = arg
            if raw.hasPrefix("[") && raw.hasSuffix("]") { raw = String(raw.dropFirst().dropLast()) }
            if let n = Double(raw) {
                outerOps.append(.flexShorthand(n, 1, .fraction(0)))
                continue
            }
        }
        if cls == "grow" {
            outerOps.append(.grow(1))
            continue
        }
        if cls.hasPrefix("grow-") {
            var raw = String(cls.dropFirst(5))
            if raw.hasPrefix("[") && raw.hasSuffix("]") { raw = String(raw.dropFirst().dropLast()) }
            guard let n = Double(raw) else { throw VisualRenderError(message: "Unsupported grow: \(cls)") }
            outerOps.append(.grow(n))
            continue
        }
        if cls == "shrink" {
            outerOps.append(.shrink(1))
            continue
        }
        if cls.hasPrefix("shrink-") {
            var raw = String(cls.dropFirst(7))
            if raw.hasPrefix("[") && raw.hasSuffix("]") { raw = String(raw.dropFirst().dropLast()) }
            guard let n = Double(raw) else { throw VisualRenderError(message: "Unsupported shrink: \(cls)") }
            outerOps.append(.shrink(n))
            continue
        }
        if cls.hasPrefix("basis-") {
            let arg = String(cls.dropFirst(6))
            if arg == "auto" {
                outerOps.append(.basis(.auto))
                continue
            }
            if arg == "full" {
                outerOps.append(.basis(.fraction(1)))
                continue
            }
            if let frac = parseFraction(arg) {
                outerOps.append(.basis(.fraction(frac)))
                continue
            }
            let len = try parseUtilityLength(arg, theme: theme, extraNamespaces: ["container"])
            outerOps.append(.basis(.spacing(resolvePoints(len, twTheme: twTheme) / TW.spacingUnit)))
            continue
        }

        // Grid item placement & alignment
        if gridParent != nil {
            if cls.hasPrefix("col-") || cls.hasPrefix("-col-") || cls.hasPrefix("row-") || cls.hasPrefix("-row-") {
                if var spec = gridSpec {
                    try applyGridPlacementClass(cls, to: &spec, theme: theme)
                    gridSpec = spec
                    continue
                }
            }
            if cls.hasPrefix("place-self-") {
                let raw = String(cls.dropFirst("place-self-".count))
                let safe = raw.hasSuffix("-safe")
                let base = safe ? String(raw.dropLast(5)) : raw
                if base == "auto" {
                    gridJustifySelf = gridParent?.justifyItems ?? "stretch"
                    gridAlignSelf = gridParent?.alignItems ?? "stretch"
                } else {
                    gridJustifySelf = base
                    gridAlignSelf = base
                    gridJustifySafe = safe
                    gridAlignSafe = safe
                }
                continue
            }
            if cls.hasPrefix("justify-self-") {
                let raw = String(cls.dropFirst("justify-self-".count))
                let safe = raw.hasSuffix("-safe")
                let base = safe ? String(raw.dropLast(5)) : raw
                if base == "auto" {
                    gridJustifySelf = gridParent?.justifyItems ?? "stretch"
                } else {
                    gridJustifySelf = base
                    gridJustifySafe = safe
                }
                continue
            }
            if cls.hasPrefix("self-") {
                let raw = String(cls.dropFirst("self-".count))
                let safe = raw.hasSuffix("-safe")
                let base = safe ? String(raw.dropLast(5)) : raw
                if base == "auto" {
                    gridAlignSelf = gridParent?.alignItems ?? "stretch"
                } else {
                    gridAlignSelf = base
                    gridAlignSafe = safe
                }
                continue
            }
        } else if cls.hasPrefix("self-") {
            let raw = String(cls.dropFirst(5))
            if raw != "auto", let (align, safe) = parseAlignValue(raw) {
                outerOps.append(.selfAlign(align, safe))
            }
            continue
        }

        // Rounded
        if let rOp = try parseRoundedOp(cls, theme: theme) {
            innerOps.append(rOp)
            continue
        }

        // Border
        if let (edges, arg) = parseBorderEdges(cls) {
            if edges.count == 4, let s = parseLineStyle(arg) {
                borderStyle = s
            } else if let w = parseLineWidth(arg, theme: theme, defaultVar: "--default-border-width") {
                for edge in edges { borderEdgeWidths[edge] = w }
            } else {
                let c = try parseColorToken(arg, namespace: "border-color", theme: theme)
                if edges.count == 4 {
                    borderColor = c
                } else {
                    for edge in edges { borderEdgeColors[edge] = c }
                }
            }
            continue
        }

        // Outline
        if cls == "outline" || cls.hasPrefix("outline-") || cls.hasPrefix("-outline-offset-") {
            if cls.hasPrefix("-outline-offset-") {
                let raw = String(cls.dropFirst("-outline-offset-".count))
                guard let n = Double(raw) else {
                    throw VisualRenderError(message: "Unsupported outline-offset: \(cls)")
                }
                outlineOffset = CGFloat(-n)
                continue
            }
            if cls.hasPrefix("outline-offset-") {
                let raw = String(cls.dropFirst("outline-offset-".count))
                guard let n = Double(raw) else {
                    throw VisualRenderError(message: "Unsupported outline-offset: \(cls)")
                }
                outlineOffset = CGFloat(n)
                continue
            }
            hasOutline = true
            let arg = cls == "outline" ? "" : String(cls.dropFirst("outline-".count))
            if let s = parseLineStyle(arg) {
                outlineStyle = s
            } else if let w = parseLineWidth(arg, theme: theme, defaultVar: "--default-outline-width") {
                outlineWidth = w
            } else {
                outlineColor = try parseColorToken(arg, namespace: "outline-color", theme: theme)
            }
            continue
        }

        // Inset ring
        if cls == "inset-ring" || cls.hasPrefix("inset-ring-") {
            hasInsetRing = true
            let arg = cls == "inset-ring" ? "" : String(cls.dropFirst("inset-ring-".count))
            if let w = parseLineWidth(arg, theme: theme, defaultVar: "--default-inset-ring-width") {
                insetRingWidth = w
            } else {
                insetRingColor = try parseColorToken(arg, namespace: "inset-ring-color", theme: theme)
            }
            continue
        }

        // Ring
        if cls == "ring" || cls.hasPrefix("ring-") {
            hasOutsetRing = true
            if cls == "ring-inset" {
                ringInset = true
                continue
            }
            let arg = cls == "ring" ? "" : String(cls.dropFirst("ring-".count))
            if let w = parseLineWidth(arg, theme: theme, defaultVar: "--default-ring-width") {
                ringWidth = w
            } else {
                ringColor = try parseColorToken(arg, namespace: "ring-color", theme: theme)
            }
            continue
        }
        // Box sizing
        if cls == "box-border" {
            innerOps.append(.boxBorder)
            continue
        }
        if cls == "box-content" {
            innerOps.append(.boxContent)
            continue
        }

        // Aspect ratio
        if cls.hasPrefix("aspect-") {
            innerOps.append(.aspect(try parseAspect(String(cls.dropFirst(7)), theme: theme)))
            continue
        }

        // Opacity
        if cls.hasPrefix("opacity-") {
            guard let pct = Double(cls.dropFirst(8)) else {
                throw VisualRenderError(message: "Unsupported opacity: \(cls)")
            }
            innerOps.append(.opacityPercent(pct))
            continue
        }

        // Background & foreground color (including dark: variant overrides)
        if cls == "bg-current" {
            continue
        }
        if cls.hasPrefix("dark:bg-") {
            let token = String(cls.dropFirst(8))
            let colorVal = try parseColorToken(token, namespace: "background-color", theme: theme)
            innerOps.append(.darkBg(colorVal))
            continue
        }
        if cls.hasPrefix("dark:border-") {
            let token = String(cls.dropFirst(12))
            let colorVal = try parseColorToken(token, namespace: "border-color", theme: theme)
            innerOps.append(.darkBorder(colorVal))
            continue
        }
        if cls.hasPrefix("print:bg-") {
            let token = String(cls.dropFirst(9))
            let colorVal = try parseColorToken(token, namespace: "background-color", theme: theme)
            innerOps.append(.printBg(colorVal))
            continue
        }
        if cls == "print:hidden" {
            innerOps.append(.printHidden)
            continue
        }
        if cls.hasPrefix("ltr:bg-") {
            let token = String(cls.dropFirst(7))
            let colorVal = try parseColorToken(token, namespace: "background-color", theme: theme)
            innerOps.append(.ltrBg(colorVal))
            continue
        }
        if cls.hasPrefix("rtl:bg-") {
            let token = String(cls.dropFirst(7))
            let colorVal = try parseColorToken(token, namespace: "background-color", theme: theme)
            innerOps.append(.rtlBg(colorVal))
            continue
        }
        if cls == "ltr:hidden" {
            innerOps.append(.ltrHidden)
            continue
        }
        if cls == "rtl:hidden" {
            innerOps.append(.rtlHidden)
            continue
        }
        if cls.hasPrefix("landscape:bg-") {
            let token = String(cls.dropFirst(13))
            let colorVal = try parseColorToken(token, namespace: "background-color", theme: theme)
            if let vp = viewport {
                innerOps.append(.landscapeBg(colorVal, width: vp.width, height: vp.height))
            }
            continue
        }
        if cls.hasPrefix("portrait:bg-") {
            let token = String(cls.dropFirst(12))
            let colorVal = try parseColorToken(token, namespace: "background-color", theme: theme)
            if let vp = viewport {
                innerOps.append(.portraitBg(colorVal, width: vp.width, height: vp.height))
            }
            continue
        }
        if cls == "landscape:hidden" {
            if let vp = viewport {
                innerOps.append(.landscapeHidden(width: vp.width, height: vp.height))
            }
            continue
        }
        if cls == "portrait:hidden" {
            if let vp = viewport {
                innerOps.append(.portraitHidden(width: vp.width, height: vp.height))
            }
            continue
        }
        if cls.hasPrefix("@"), let colonIdx = cls.firstIndex(of: ":") {
            let prefix = String(cls[cls.index(after: cls.startIndex)..<colonIdx])
            let utility = String(cls[cls.index(after: colonIdx)...])
            if utility.hasPrefix("bg-") {
                let parts = prefix.split(separator: "/", maxSplits: 1).map(String.init)
                if let container = parseContainerToken(parts[0]) {
                    let containerName: String? = parts.count == 2 ? parts[1] : nil
                    let colorVal = try parseColorToken(
                        String(utility.dropFirst(3)), namespace: "background-color", theme: theme)
                    innerOps.append(.containerBg(container, name: containerName, colorVal))
                    continue
                }
            }
        }
        if let colonIdx = cls.firstIndex(of: ":") {
            let prefix = String(cls[..<colonIdx])
            let utility = String(cls[cls.index(after: colonIdx)...])
            if let cond = parseChildCondition(prefix) {
                if utility.hasPrefix("bg-") {
                    let colorVal = try parseColorToken(
                        String(utility.dropFirst(3)), namespace: "background-color", theme: theme)
                    innerOps.append(.childBg(cond, siblingIndex, siblingCount, colorVal))
                    continue
                }
                if case .rounded(let target, let radius)? = try parseRoundedOp(utility, theme: theme) {
                    innerOps.append(.childRounded(cond, siblingIndex, siblingCount, target, radius))
                    continue
                }
            }
        }
        if cls.hasPrefix("dark:text-") {
            let token = String(cls.dropFirst(10))
            let colorVal = try parseColorToken(token, namespace: "color", theme: theme)
            innerOps.append(.darkTextColor(colorVal))
            continue
        }
        if cls.hasPrefix("text-") {
            let token = String(cls.dropFirst(5))
            let colorVal = try parseColorToken(token, namespace: "color", theme: theme)
            innerOps.append(.textColor(colorVal))
            continue
        }
        if cls.hasPrefix("bg-") {
            let token = String(cls.dropFirst(3))
            let colorVal = try parseColorToken(token, namespace: "background-color", theme: theme)
            if hasBgClip || (node.classes ?? []).contains(where: { $0.hasPrefix("bg-clip-") }) {
                clippedBgColor = resolveDirectColor(colorVal, twTheme: twTheme)
            } else {
                innerOps.append(.bg(colorVal))
            }
            continue
        }

        // Margins (positive & negative)
        let isNegative = cls.hasPrefix("-")
        let bodyCls = isNegative ? String(cls.dropFirst()) : cls
        if let marginOp = try parseMarginOp(bodyCls, negative: isNegative, theme: theme) {
            outerOps.append(marginOp)
            continue
        }

        // Padding
        if cls.hasPrefix("pbs-") {
            innerOps.append(.pbs(try parseUtilityLength(String(cls.dropFirst(4)), theme: theme)))
        } else if cls.hasPrefix("pbe-") {
            innerOps.append(.pbe(try parseUtilityLength(String(cls.dropFirst(4)), theme: theme)))
        } else if cls.hasPrefix("px-") {
            innerOps.append(.px(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme)))
        } else if cls.hasPrefix("py-") {
            innerOps.append(.py(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme)))
        } else if cls.hasPrefix("pt-") {
            innerOps.append(.pt(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme)))
        } else if cls.hasPrefix("pr-") {
            innerOps.append(.pr(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme)))
        } else if cls.hasPrefix("pb-") {
            innerOps.append(.pb(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme)))
        } else if cls.hasPrefix("pl-") {
            innerOps.append(.pl(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme)))
        } else if cls.hasPrefix("ps-") {
            innerOps.append(.ps(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme)))
        } else if cls.hasPrefix("pe-") {
            innerOps.append(.pe(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme)))
        } else if cls.hasPrefix("p-") {
            innerOps.append(.p(try parseUtilityLength(String(cls.dropFirst(2)), theme: theme)))
        }
        // Sizing
        else if cls.hasPrefix("min-inline-") {
            let arg = String(cls.dropFirst(11))
            innerOps.append(.minInline(try parseUtilityLength(arg, theme: theme, extraNamespaces: ["container"])))
        } else if cls.hasPrefix("max-inline-") {
            let arg = String(cls.dropFirst(11))
            if arg == "none" {
                innerOps.append(.maxWNone)
            } else {
                innerOps.append(.maxInline(try parseUtilityLength(arg, theme: theme, extraNamespaces: ["container"])))
            }
        } else if cls.hasPrefix("min-block-") {
            let arg = String(cls.dropFirst(10))
            if viewportHeightTokens.contains(arg) {
                innerOps.append(.minHScreen)
            } else {
                innerOps.append(.minBlock(try parseUtilityLength(arg, theme: theme)))
            }
        } else if cls.hasPrefix("max-block-") {
            let arg = String(cls.dropFirst(10))
            if arg == "none" {
                innerOps.append(.maxHNone)
            } else if viewportHeightTokens.contains(arg) {
                innerOps.append(.maxHScreen)
            } else {
                innerOps.append(.maxBlock(try parseUtilityLength(arg, theme: theme)))
            }
        } else if cls.hasPrefix("min-w-") {
            let arg = String(cls.dropFirst(6))
            if let vpFrac = parseViewportWidthFraction(arg) {
                innerOps.append(.minWViewport(vpFrac))
            } else {
                innerOps.append(.minW(try parseUtilityLength(arg, theme: theme, extraNamespaces: ["container"])))
            }
        } else if cls.hasPrefix("max-w-") {
            let arg = String(cls.dropFirst(6))
            if arg == "none" {
                innerOps.append(.maxWNone)
            } else if let vpFrac = parseViewportWidthFraction(arg) {
                innerOps.append(.maxWViewport(vpFrac))
            } else {
                innerOps.append(.maxW(try parseUtilityLength(arg, theme: theme, extraNamespaces: ["container"])))
            }
        } else if cls.hasPrefix("min-h-") {
            let arg = String(cls.dropFirst(6))
            if viewportHeightTokens.contains(arg) {
                innerOps.append(.minHScreen)
            } else if let vpFrac = parseViewportHeightFraction(arg) {
                innerOps.append(.minHViewport(vpFrac))
            } else {
                innerOps.append(.minH(try parseUtilityLength(arg, theme: theme)))
            }
        } else if cls.hasPrefix("max-h-") {
            let arg = String(cls.dropFirst(6))
            if arg == "none" {
                innerOps.append(.maxHNone)
            } else if viewportHeightTokens.contains(arg) {
                innerOps.append(.maxHScreen)
            } else if let vpFrac = parseViewportHeightFraction(arg) {
                innerOps.append(.maxHViewport(vpFrac))
            } else {
                innerOps.append(.maxH(try parseUtilityLength(arg, theme: theme)))
            }
        } else if cls.hasPrefix("inline-") {
            let arg = String(cls.dropFirst(7))
            if arg == "full" {
                innerOps.append(.inlineFull)
            } else if arg == "auto" {
                innerOps.append(.wAuto)
            } else if arg == "max" {
                innerOps.append(.wMax)
            } else if viewportWidthTokens.contains(arg) {
                innerOps.append(.wScreen)
            } else if let frac = parseFraction(arg) {
                innerOps.append(.inlineFraction(frac))
            } else {
                innerOps.append(
                    .inlineSize(try parseUtilityLength(arg, theme: theme, extraNamespaces: ["width", "container"])))
            }
        } else if cls.hasPrefix("block-") {
            let arg = String(cls.dropFirst(6))
            if arg == "full" {
                innerOps.append(.blockFull)
            } else if arg == "auto" {
                innerOps.append(.hAuto)
            } else if arg == "max" {
                innerOps.append(.hMax)
            } else if viewportHeightTokens.contains(arg) {
                innerOps.append(.hScreen)
            } else if let frac = parseFraction(arg) {
                innerOps.append(.blockFraction(frac))
            } else {
                innerOps.append(.blockSize(try parseUtilityLength(arg, theme: theme, extraNamespaces: ["height"])))
            }
        } else if cls.hasPrefix("w-") {
            let arg = String(cls.dropFirst(2))
            if arg == "full" {
                innerOps.append(.wFull)
            } else if arg == "auto" {
                innerOps.append(.wAuto)
            } else if arg == "max" {
                innerOps.append(.wMax)
            } else if viewportWidthTokens.contains(arg) {
                innerOps.append(.wScreen)
            } else if let vpFrac = parseViewportWidthFraction(arg) {
                innerOps.append(.wViewport(vpFrac))
            } else if let frac = parseFraction(arg) {
                innerOps.append(.wFraction(frac))
            } else {
                innerOps.append(.w(try parseUtilityLength(arg, theme: theme, extraNamespaces: ["width", "container"])))
            }
        } else if cls.hasPrefix("h-") {
            let arg = String(cls.dropFirst(2))
            if arg == "full" {
                innerOps.append(.hFull)
            } else if arg == "auto" {
                innerOps.append(.hAuto)
            } else if arg == "max" {
                innerOps.append(.hMax)
            } else if viewportHeightTokens.contains(arg) {
                innerOps.append(.hScreen)
            } else if let vpFrac = parseViewportHeightFraction(arg) {
                innerOps.append(.hViewport(vpFrac))
            } else if let frac = parseFraction(arg) {
                innerOps.append(.hFraction(frac))
            } else {
                innerOps.append(.h(try parseUtilityLength(arg, theme: theme, extraNamespaces: ["height"])))
            }
        } else if cls.hasPrefix("size-") {
            let arg = String(cls.dropFirst(5))
            if arg == "full" {
                innerOps.append(.wFull)
                innerOps.append(.hFull)
            } else if arg == "auto" {
                innerOps.append(.wAuto)
                innerOps.append(.hAuto)
            } else if arg == "max" {
                innerOps.append(.wMax)
                innerOps.append(.hMax)
            } else if let frac = parseFraction(arg) {
                innerOps.append(.wFraction(frac))
                innerOps.append(.hFraction(frac))
            } else {
                innerOps.append(.size(try parseUtilityLength(arg, theme: theme)))
            }
        } else {
            throw VisualRenderError(message: "Unsupported Tailwind class in SwiftUI renderer: \(cls)")
        }
    }
    if let c = clippedBgColor, hasBgClip {
        innerOps.append(.bgClipped(c, gradSpec.clip))
    }
    if gradSpec.kind != nil && !hasBgClipText {
        innerOps.append(.bgGradient(gradSpec))
    }
    if let bgImgName = node.bgImage {
        let img = try makeTestImage(bgImgName)
        innerOps.append(.bgImage(img, bgImageSize, bgImagePosition, bgImageRepeat))
    }
    if !borderEdgeWidths.isEmpty {
        let uniqueWidths = Set(borderEdgeWidths.values)
        if uniqueWidths.count == 1, borderEdgeColors.isEmpty, let bw = uniqueWidths.first {
            innerOps.append(.borderEdges(Set(borderEdgeWidths.keys), borderColor, bw, borderStyle))
        } else {
            let edgeOrder: [TW.Edge] = [.top, .right, .bottom, .left, .start, .end]
            for edge in edgeOrder {
                if let bw = borderEdgeWidths[edge] {
                    innerOps.append(.borderEdges([edge], borderEdgeColors[edge] ?? borderColor, bw, borderStyle))
                }
            }
        }
    }
    if let layers = innerShadowSpec.layers, !innerShadowSpec.isNone {
        innerOps.append(.innerShadow(layers, innerShadowSpec.color))
    }
    if let layers = outerShadowSpec.layers, !outerShadowSpec.isNone {
        innerOps.append(.outerShadow(layers, outerShadowSpec.color))
    }
    if hasOutline {
        innerOps.append(.outline(outlineColor, outlineWidth, outlineOffset, outlineStyle))
    }
    if hasInsetRing {
        innerOps.append(.ring(insetRingColor, insetRingWidth, true))
    }
    if hasOutsetRing {
        innerOps.append(.ring(ringColor, ringWidth, ringInset))
    }
    if hasMaskWhiteToClear {
        innerOps.append(.maskLinearWhiteToClear(maskMode))
    }
    if hasMaskRadialWhiteToClear {
        innerOps.append(.maskRadialWhiteToClear(maskMode))
    }
    if hasMaskConicWhiteToClear {
        innerOps.append(.maskConicWhiteToClear(maskMode))
    }
    if hasMaskLinearWhiteToBlackRight {
        innerOps.append(.maskLinearWhiteToBlackRight(maskMode))
    }
    if hasMaskRadialWhiteToBlack {
        innerOps.append(.maskRadialWhiteToBlack(maskMode))
    }
    if hasMaskCompositeCross {
        innerOps.append(.maskCompositeCross(maskComposite, maskMode))
    }
    if !backdropOps.isEmpty {
        innerOps.append(.backdropFilters(backdropOps))
    }
    for fop in filterOps {
        innerOps.append(.filterOp(fop))
    }
    if let bm = blendModeVal {
        innerOps.append(.blendModeOp(bm))
    }
    if hasTransform {
        innerOps.append(.transformOp(transformSpec, perspective: parentPerspective))
    }
    let cq = parseContainerName(node.classes ?? [])
    if cq.enabled {
        outerOps.append(.queryContainerOp(name: cq.name))
    }
    if let (spec, idx, cnt) = divide {
        if spec.horizontal {
            innerOps.append(.divideX(spec.color, idx, cnt, spec.width, spec.reverse, spec.style))
        } else {
            innerOps.append(.divideY(spec.color, idx, cnt, spec.width, spec.reverse, spec.style))
        }
    }
    if let (spec, idx, cnt) = space {
        if spec.horizontal {
            outerOps.append(.spaceX(spec.units, idx, cnt, spec.reverse))
        } else {
            outerOps.append(.spaceY(spec.units, idx, cnt, spec.reverse))
        }
    }
    if var spec = gridSpec {
        spec.alignment = gridUnitPoint(justify: gridJustifySelf, align: gridAlignSelf)
        spec.stretchWidth = gridJustifySelf == "stretch"
        spec.stretchHeight = gridAlignSelf == "stretch"
        spec.justifySafe = gridJustifySafe
        spec.alignSafe = gridAlignSafe
        outerOps.append(.gridItem(spec))
    }
    if posSpec.isAbsolute {
        outerOps.append(.absolutePos(posSpec))
    } else if posSpec.isRelative && hasInsetProp {
        outerOps.append(.relativePos(posSpec))
    }
    if node.kind == "grid" {
        if (node.classes ?? []).contains("grid-cols-subgrid") { innerOps.append(.subgridColumns) }
        if (node.classes ?? []).contains("grid-rows-subgrid") { innerOps.append(.subgridRows) }
    }
    return innerOps + outerOps
}

private func applyInsetClass(
    _ cls: String, to spec: inout PositionSpec, theme: [String: String], twTheme: TW.Theme
) throws -> Bool {
    let neg = cls.hasPrefix("-")
    let body = neg ? String(cls.dropFirst()) : cls
    if body == "inset-ring" || body.hasPrefix("inset-ring-") || body == "inset-shadow"
        || body.hasPrefix("inset-shadow-")
    {
        return false
    }
    let prefixes = [
        "inset-bs-", "inset-be-", "inset-x-", "inset-y-", "inset-s-", "inset-e-", "inset-", "top-", "right-", "bottom-",
        "left-", "start-", "end-",
    ]
    for prefix in prefixes {
        if body.hasPrefix(prefix) {
            let arg = String(body.dropFirst(prefix.count))
            if arg == "auto" { return true }
            let len = try parseUtilityLength(arg, theme: theme)
            let units = (neg ? -1.0 : 1.0) * resolvePoints(len, twTheme: twTheme) / TW.spacingUnit
            switch prefix {
            case "inset-":
                spec.top = units
                spec.right = units
                spec.bottom = units
                spec.left = units
            case "inset-x-":
                spec.start = units
                spec.end = units
            case "inset-y-":
                spec.top = units
                spec.bottom = units
            case "inset-s-", "start-": spec.start = units
            case "inset-e-", "end-": spec.end = units
            case "inset-bs-", "top-": spec.top = units
            case "inset-be-", "bottom-": spec.bottom = units
            case "right-": spec.right = units
            case "left-": spec.left = units
            default: break
            }
            return true
        }
    }
    return false
}

private func applyGridPlacementClass(_ cls: String, to spec: inout GridItemSpec, theme: [String: String]) throws {
    let neg = cls.hasPrefix("-")
    let body = neg ? String(cls.dropFirst()) : cls
    if body == "col-auto" {
        if let themed = theme["--grid-column-auto"], let n = Int(themed.trimmingCharacters(in: .whitespaces)) {
            spec.column = n
            spec.columnEnd = 0
            spec.columnSpan = nil
        } else {
            spec.column = 0
            spec.columnEnd = 0
            spec.columnSpan = nil
        }
        return
    }
    if body == "row-auto" {
        if let themed = theme["--grid-row-auto"], let n = Int(themed.trimmingCharacters(in: .whitespaces)) {
            spec.row = n
            spec.rowEnd = 0
            spec.rowSpan = nil
        } else {
            spec.row = 0
            spec.rowEnd = 0
            spec.rowSpan = nil
        }
        return
    }
    if body == "col-span-full" {
        spec.column = 1
        spec.columnEnd = -1
        return
    }
    if body == "row-span-full" {
        spec.row = 1
        spec.rowEnd = -1
        return
    }
    if body.hasPrefix("col-span-"), let n = Int(body.dropFirst(9)) {
        spec.columnSpan = n
        return
    }
    if body.hasPrefix("row-span-"), let n = Int(body.dropFirst(9)) {
        spec.rowSpan = n
        return
    }
    if body.hasPrefix("col-start-") {
        let raw = String(body.dropFirst(10))
        if raw == "auto" {
            spec.column =
                theme["--grid-column-start-auto"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0
        } else if let n = Int(raw) {
            spec.column = neg ? -n : n
        }
        return
    }
    if body.hasPrefix("col-end-") {
        let raw = String(body.dropFirst(8))
        if raw == "auto" {
            spec.columnEnd =
                theme["--grid-column-end-auto"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0
        } else if let n = Int(raw) {
            spec.columnEnd = neg ? -n : n
        }
        return
    }
    if body.hasPrefix("row-start-") {
        let raw = String(body.dropFirst(10))
        if raw == "auto" {
            spec.row = theme["--grid-row-start-auto"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0
        } else if let n = Int(raw) {
            spec.row = neg ? -n : n
        }
        return
    }
    if body.hasPrefix("row-end-") {
        let raw = String(body.dropFirst(8))
        if raw == "auto" {
            spec.rowEnd = theme["--grid-row-end-auto"].flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0
        } else if let n = Int(raw) {
            spec.rowEnd = neg ? -n : n
        }
        return
    }
    if body.hasPrefix("col-"), let n = Int(body.dropFirst(4)) {
        spec.column = neg ? -n : n
        return
    }
    if body.hasPrefix("row-"), let n = Int(body.dropFirst(4)) {
        spec.row = neg ? -n : n
        return
    }
    throw VisualRenderError(message: "Unsupported grid placement class: \(cls)")
}

private func parseMarginOp(_ cls: String, negative: Bool, theme: [String: String]) throws -> ElementModifierOp? {
    if !negative {
        if cls == "m-auto" { return .autoMargins([.top, .right, .bottom, .left]) }
        if cls == "mx-auto" { return .autoMargins([.start, .end]) }
        if cls == "my-auto" { return .autoMargins([.top, .bottom]) }
        if cls == "mt-auto" || cls == "mbs-auto" { return .autoMargins([.top]) }
        if cls == "mb-auto" || cls == "mbe-auto" { return .autoMargins([.bottom]) }
        if cls == "ml-auto" { return .autoMargins([.left]) }
        if cls == "mr-auto" { return .autoMargins([.right]) }
        if cls == "ms-auto" { return .autoMargins([.start]) }
        if cls == "me-auto" { return .autoMargins([.end]) }
    }
    if cls.hasPrefix("mbs-") {
        return .mbs(try parseUtilityLength(String(cls.dropFirst(4)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("mbe-") {
        return .mbe(try parseUtilityLength(String(cls.dropFirst(4)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("mx-") {
        return .mx(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("my-") {
        return .my(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("mt-") {
        return .mt(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("mr-") {
        return .mr(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("mb-") {
        return .mb(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("ml-") {
        return .ml(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("ms-") {
        return .ms(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("me-") {
        return .me(try parseUtilityLength(String(cls.dropFirst(3)), theme: theme), negative: negative)
    }
    if cls.hasPrefix("m-") {
        return .m(try parseUtilityLength(String(cls.dropFirst(2)), theme: theme), negative: negative)
    }
    return nil
}

/// Applies modifiers without intervening AnyView type erasure so TailwindSwiftUI's
/// shared element declaration chain remains intact across padding, sizing, and background.
@MainActor
private func applyOps<V: View>(_ view: V, _ ops: ArraySlice<ElementModifierOp>) -> AnyView {
    guard let op = ops.first else {
        return AnyView(view)
    }
    let rest = ops.dropFirst()
    switch op {
    case .textLeft: return applyOps(view.textLeft(), rest)
    case .textCenter: return applyOps(view.textCenter(), rest)
    case .textRight: return applyOps(view.textRight(), rest)
    case .textStart: return applyOps(view.textStart(), rest)
    case .textEnd: return applyOps(view.textEnd(), rest)
    case .p(.scale(let n)): return applyOps(view.p(n), rest)
    case .p(.theme(let t)): return applyOps(view.p(t), rest)
    case .px(.scale(let n)): return applyOps(view.px(n), rest)
    case .px(.theme(let t)): return applyOps(view.px(t), rest)
    case .py(.scale(let n)): return applyOps(view.py(n), rest)
    case .py(.theme(let t)): return applyOps(view.py(t), rest)
    case .pt(.scale(let n)): return applyOps(view.pt(n), rest)
    case .pt(.theme(let t)): return applyOps(view.pt(t), rest)
    case .pr(.scale(let n)): return applyOps(view.pr(n), rest)
    case .pr(.theme(let t)): return applyOps(view.pr(t), rest)
    case .pb(.scale(let n)): return applyOps(view.pb(n), rest)
    case .pb(.theme(let t)): return applyOps(view.pb(t), rest)
    case .pl(.scale(let n)): return applyOps(view.pl(n), rest)
    case .pl(.theme(let t)): return applyOps(view.pl(t), rest)
    case .ps(.scale(let n)): return applyOps(view.ps(n), rest)
    case .ps(.theme(let t)): return applyOps(view.ps(t), rest)
    case .pe(.scale(let n)): return applyOps(view.pe(n), rest)
    case .pe(.theme(let t)): return applyOps(view.pe(t), rest)
    case .pbs(.scale(let n)): return applyOps(view.pbs(n), rest)
    case .pbs(.theme(let t)): return applyOps(view.pbs(t), rest)
    case .pbe(.scale(let n)): return applyOps(view.pbe(n), rest)
    case .pbe(.theme(let t)): return applyOps(view.pbe(t), rest)
    case .w(.scale(let n)): return applyOps(view.w(n), rest)
    case .w(.theme(let t)): return applyOps(view.w(t), rest)
    case .h(.scale(let n)): return applyOps(view.h(n), rest)
    case .h(.theme(let t)): return applyOps(view.h(t), rest)
    case .size(.scale(let n)): return applyOps(view.size(n), rest)
    case .size(.theme(let t)): return applyOps(view.size(t), rest)
    case .inlineSize(.scale(let n)): return applyOps(view.inlineSize(n), rest)
    case .inlineSize(.theme(let t)): return applyOps(view.inlineSize(t), rest)
    case .blockSize(.scale(let n)): return applyOps(view.blockSize(n), rest)
    case .blockSize(.theme(let t)): return applyOps(view.blockSize(t), rest)
    case .minW(.scale(let n)): return applyOps(view.minW(n), rest)
    case .minW(.theme(let t)): return applyOps(view.minW(t), rest)
    case .maxW(.scale(let n)): return applyOps(view.maxW(n), rest)
    case .maxW(.theme(let t)): return applyOps(view.maxW(t), rest)
    case .minH(.scale(let n)): return applyOps(view.minH(n), rest)
    case .minH(.theme(let t)): return applyOps(view.minH(t), rest)
    case .maxH(.scale(let n)): return applyOps(view.maxH(n), rest)
    case .maxH(.theme(let t)): return applyOps(view.maxH(t), rest)
    case .minInline(.scale(let n)): return applyOps(view.minInlineSize(n), rest)
    case .minInline(.theme(let t)): return applyOps(view.minInlineSize(t), rest)
    case .maxInline(.scale(let n)): return applyOps(view.maxInlineSize(n), rest)
    case .maxInline(.theme(let t)): return applyOps(view.maxInlineSize(t), rest)
    case .minBlock(.scale(let n)): return applyOps(view.minBlockSize(n), rest)
    case .minBlock(.theme(let t)): return applyOps(view.minBlockSize(t), rest)
    case .maxBlock(.scale(let n)): return applyOps(view.maxBlockSize(n), rest)
    case .maxBlock(.theme(let t)): return applyOps(view.maxBlockSize(t), rest)
    case .wFull: return applyOps(view.wFull(), rest)
    case .hFull: return applyOps(view.hFull(), rest)
    case .inlineFull: return applyOps(view.inlineFull(), rest)
    case .blockFull: return applyOps(view.blockFull(), rest)
    case .wFraction(let f): return applyOps(view.wFraction(f), rest)
    case .hFraction(let f): return applyOps(view.hFraction(f), rest)
    case .inlineFraction(let f): return applyOps(view.inlineFraction(f), rest)
    case .blockFraction(let f): return applyOps(view.blockFraction(f), rest)
    case .wAuto: return applyOps(view.wAuto(), rest)
    case .hAuto: return applyOps(view.hAuto(), rest)
    case .wMax: return applyOps(view.wMax(), rest)
    case .hMax: return applyOps(view.hMax(), rest)
    case .maxWNone: return applyOps(view.maxWNone(), rest)
    case .maxHNone: return applyOps(view.maxHNone(), rest)
    case .wScreen: return applyOps(view.wScreen(), rest)
    case .wViewport(let fraction): return applyOps(view.wViewport(fraction), rest)
    case .hScreen: return applyOps(view.hScreen(), rest)
    case .hViewport(let fraction): return applyOps(view.hViewport(fraction), rest)
    case .minWViewport(let fraction): return applyOps(view.minWViewport(fraction), rest)
    case .maxWViewport(let fraction): return applyOps(view.maxWViewport(fraction), rest)
    case .minHScreen: return applyOps(view.minHScreen(), rest)
    case .minHViewport(let fraction): return applyOps(view.minHViewport(fraction), rest)
    case .maxHScreen: return applyOps(view.maxHScreen(), rest)
    case .maxHViewport(let fraction): return applyOps(view.maxHViewport(fraction), rest)
    case .aspect(let ratio): return applyOps(view.aspect(ratio), rest)
    case .boxBorder: return applyOps(view.boxBorder(), rest)
    case .boxContent: return applyOps(view.boxContent(), rest)
    case .bg(.direct(let color)): return applyOps(view.bg(color), rest)
    case .bg(.theme(let token)): return applyOps(view.bg(token), rest)
    case .darkBg(.direct(let color)):
        return applyOps(view.dark { v, active in if active { v.bg(color) } else { v } }, rest)
    case .darkBg(.theme(let token)):
        return applyOps(view.dark { v, active in if active { v.bg(token) } else { v } }, rest)
    case .darkBorder(.direct(let color)):
        return applyOps(view.dark { v, active in if active { v.border(color) } else { v } }, rest)
    case .darkBorder(.theme(let token)):
        return applyOps(view.dark { v, active in if active { v.border(token) } else { v } }, rest)
    case .printBg(.direct(let color)):
        return applyOps(view.print { v, active in if active { v.bg(color) } else { v } }, rest)
    case .printBg(.theme(let token)):
        return applyOps(view.print { v, active in if active { v.bg(token) } else { v } }, rest)
    case .printHidden: return applyOps(view.print { v, active in if active { v.displayNone(true) } else { v } }, rest)
    case .ltrBg(.direct(let color)):
        return applyOps(view.ltr { v, active in if active { v.bg(color) } else { v } }, rest)
    case .ltrBg(.theme(let token)):
        return applyOps(view.ltr { v, active in if active { v.bg(token) } else { v } }, rest)
    case .rtlBg(.direct(let color)):
        return applyOps(view.rtl { v, active in if active { v.bg(color) } else { v } }, rest)
    case .rtlBg(.theme(let token)):
        return applyOps(view.rtl { v, active in if active { v.bg(token) } else { v } }, rest)
    case .ltrHidden: return applyOps(view.ltr { v, active in if active { v.displayNone(true) } else { v } }, rest)
    case .rtlHidden: return applyOps(view.rtl { v, active in if active { v.displayNone(true) } else { v } }, rest)
    case .landscapeBg(.direct(let color), let w, let h):
        return applyOps(view.landscape(width: w, height: h) { v, active in if active { v.bg(color) } else { v } }, rest)
    case .landscapeBg(.theme(let token), let w, let h):
        return applyOps(view.landscape(width: w, height: h) { v, active in if active { v.bg(token) } else { v } }, rest)
    case .portraitBg(.direct(let color), let w, let h):
        return applyOps(view.portrait(width: w, height: h) { v, active in if active { v.bg(color) } else { v } }, rest)
    case .portraitBg(.theme(let token), let w, let h):
        return applyOps(view.portrait(width: w, height: h) { v, active in if active { v.bg(token) } else { v } }, rest)
    case .landscapeHidden(let w, let h):
        return applyOps(
            view.landscape(width: w, height: h) { v, active in if active { v.displayNone(true) } else { v } }, rest)
    case .portraitHidden(let w, let h):
        return applyOps(
            view.portrait(width: w, height: h) { v, active in if active { v.displayNone(true) } else { v } }, rest)
    case .containerBg(let container, let name, .direct(let color)):
        return applyOps(
            view.atContainer(container, name: name) { v, matched in if matched { v.bg(color) } else { v } }, rest)
    case .containerBg(let container, let name, .theme(let token)):
        return applyOps(
            view.atContainer(container, name: name) { v, matched in if matched { v.bg(token) } else { v } }, rest)
    case .childBg(let cond, let idx, let cnt, .direct(let color)):
        return applyOps(
            view.atChild(cond, index: idx, count: cnt) { v, active in if active { v.bg(color) } else { v } }, rest)
    case .childBg(let cond, let idx, let cnt, .theme(let token)):
        return applyOps(
            view.atChild(cond, index: idx, count: cnt) { v, active in if active { v.bg(token) } else { v } }, rest)
    case .childRounded(let cond, let idx, let cnt, let target, let radius):
        return applyOps(
            view.atChild(cond, index: idx, count: cnt) { v, active in
                if active {
                    switch target {
                    case .all: v.rounded(radius)
                    case .t: v.roundedT(radius)
                    case .r: v.roundedR(radius)
                    case .b: v.roundedB(radius)
                    case .l: v.roundedL(radius)
                    case .s: v.roundedS(radius)
                    case .e: v.roundedE(radius)
                    case .tl: v.roundedTL(radius)
                    case .tr: v.roundedTR(radius)
                    case .br: v.roundedBR(radius)
                    case .bl: v.roundedBL(radius)
                    case .ss: v.roundedSS(radius)
                    case .se: v.roundedSE(radius)
                    case .ee: v.roundedEE(radius)
                    case .es: v.roundedES(radius)
                    }
                } else {
                    v
                }
            }, rest)
    case .textColor(.direct(let color)): return applyOps(view.text(color), rest)
    case .textColor(.theme(let token)): return applyOps(view.text(token), rest)
    case .darkTextColor(.direct(let color)):
        return applyOps(view.dark { v, active in if active { v.text(color) } else { v } }, rest)
    case .darkTextColor(.theme(let token)):
        return applyOps(view.dark { v, active in if active { v.text(token) } else { v } }, rest)
    case .opacityPercent(let pct): return applyOps(view.opacityPercent(pct), rest)
    case .rounded(let target, let radius):
        switch target {
        case .all: return applyOps(view.rounded(radius), rest)
        case .t: return applyOps(view.roundedT(radius), rest)
        case .r: return applyOps(view.roundedR(radius), rest)
        case .b: return applyOps(view.roundedB(radius), rest)
        case .l: return applyOps(view.roundedL(radius), rest)
        case .s: return applyOps(view.roundedS(radius), rest)
        case .e: return applyOps(view.roundedE(radius), rest)
        case .tl: return applyOps(view.roundedTL(radius), rest)
        case .tr: return applyOps(view.roundedTR(radius), rest)
        case .br: return applyOps(view.roundedBR(radius), rest)
        case .bl: return applyOps(view.roundedBL(radius), rest)
        case .ss: return applyOps(view.roundedSS(radius), rest)
        case .se: return applyOps(view.roundedSE(radius), rest)
        case .ee: return applyOps(view.roundedEE(radius), rest)
        case .es: return applyOps(view.roundedES(radius), rest)
        }
    case .borderEdges(let edges, .direct(let color), let width, let style):
        return applyOps(view.borderEdges(edges, color, width: width, style: style), rest)
    case .borderEdges(let edges, .theme(let token), let width, let style):
        return applyOps(view.borderEdges(edges, token, width: width, style: style), rest)
    case .outline(.direct(let color), let width, let offset, let style):
        return applyOps(view.outline(color, width: width, offset: offset, style: style), rest)
    case .outline(.theme(let token), let width, let offset, let style):
        return applyOps(view.outline(token, width: width, offset: offset, style: style), rest)
    case .ring(.direct(let color), let width, let inset):
        return applyOps(view.ring(color, width: width, inset: inset), rest)
    case .ring(.theme(let token), let width, let inset):
        return applyOps(view.ring(token, width: width, inset: inset), rest)
    case .divideX(.direct(let color), let idx, let cnt, let width, let rev, let style):
        return applyOps(view.divideX(color, index: idx, count: cnt, width: width, reverse: rev, style: style), rest)
    case .divideX(.theme(let token), let idx, let cnt, let width, let rev, let style):
        return applyOps(view.divideX(token, index: idx, count: cnt, width: width, reverse: rev, style: style), rest)
    case .divideY(.direct(let color), let idx, let cnt, let width, let rev, let style):
        return applyOps(view.divideY(color, index: idx, count: cnt, width: width, reverse: rev, style: style), rest)
    case .divideY(.theme(let token), let idx, let cnt, let width, let rev, let style):
        return applyOps(view.divideY(token, index: idx, count: cnt, width: width, reverse: rev, style: style), rest)
    case .overflowHidden: return applyOps(view.overflowHidden(), rest)
    case .invisible(let hidden): return applyOps(view.invisible(hidden), rest)
    case .displayNone(let hidden): return applyOps(view.displayNone(hidden), rest)
    case .isolate: return applyOps(view.isolate(), rest)
    case .z(let v): return applyOps(view.z(v), rest)
    case .zAuto: return applyOps(view.zAuto(), rest)
    case .subgridColumns: return applyOps(view.subgridColumns(), rest)
    case .subgridRows: return applyOps(view.subgridRows(), rest)
    case .m(.scale(let n), let neg): return applyOps(view.m(neg ? -n : n), rest)
    case .m(.theme(let t), let neg): return applyOps(view.m(t, negative: neg), rest)
    case .mx(.scale(let n), let neg): return applyOps(view.mx(neg ? -n : n), rest)
    case .mx(.theme(let t), let neg): return applyOps(view.mx(t, negative: neg), rest)
    case .my(.scale(let n), let neg): return applyOps(view.my(neg ? -n : n), rest)
    case .my(.theme(let t), let neg): return applyOps(view.my(t, negative: neg), rest)
    case .mt(.scale(let n), let neg): return applyOps(view.mt(neg ? -n : n), rest)
    case .mt(.theme(let t), let neg): return applyOps(view.mt(t, negative: neg), rest)
    case .mr(.scale(let n), let neg): return applyOps(view.mr(neg ? -n : n), rest)
    case .mr(.theme(let t), let neg): return applyOps(view.mr(t, negative: neg), rest)
    case .mb(.scale(let n), let neg): return applyOps(view.mb(neg ? -n : n), rest)
    case .mb(.theme(let t), let neg): return applyOps(view.mb(t, negative: neg), rest)
    case .ml(.scale(let n), let neg): return applyOps(view.ml(neg ? -n : n), rest)
    case .ml(.theme(let t), let neg): return applyOps(view.ml(t, negative: neg), rest)
    case .ms(.scale(let n), let neg): return applyOps(view.ms(neg ? -n : n), rest)
    case .ms(.theme(let t), let neg): return applyOps(view.ms(t, negative: neg), rest)
    case .me(.scale(let n), let neg): return applyOps(view.me(neg ? -n : n), rest)
    case .me(.theme(let t), let neg): return applyOps(view.me(t, negative: neg), rest)
    case .mbs(.scale(let n), let neg): return applyOps(view.mbs(neg ? -n : n), rest)
    case .mbs(.theme(let t), let neg): return applyOps(view.mbs(t, negative: neg), rest)
    case .mbe(.scale(let n), let neg): return applyOps(view.mbe(neg ? -n : n), rest)
    case .mbe(.theme(let t), let neg): return applyOps(view.mbe(t, negative: neg), rest)
    case .autoMargins(let edges): return applyOps(view.autoMargins(edges), rest)
    case .spaceX(let u, let idx, let cnt, let rev):
        return applyOps(view.spaceX(u, index: idx, count: cnt, reverse: rev), rest)
    case .spaceY(let u, let idx, let cnt, let rev):
        return applyOps(view.spaceY(u, index: idx, count: cnt, reverse: rev), rest)
    case .grow(let g): return applyOps(view.grow(g), rest)
    case .shrink(let s): return applyOps(view.shrink(s), rest)
    case .basis(let b): return applyOps(view.basis(b), rest)
    case .flexShorthand(let g, let s, let b): return applyOps(view.flex(g, shrink: s, basis: b), rest)
    case .order(let o): return applyOps(view.order(o), rest)
    case .selfAlign(let a, let safe): return applyOps(view.selfAlign(a, safe: safe), rest)
    case .gridItem(let spec):
        return applyOps(
            view.gridItem(
                row: spec.row, column: spec.column, rowSpan: spec.rowSpan, columnSpan: spec.columnSpan,
                alignment: spec.alignment, rowEnd: spec.rowEnd, columnEnd: spec.columnEnd,
                stretchWidth: spec.stretchWidth, stretchHeight: spec.stretchHeight,
                justifySafe: spec.justifySafe, alignSafe: spec.alignSafe
            ), rest)
    case .absolutePos(let p):
        return applyOps(
            view.absolute(top: p.top, right: p.right, bottom: p.bottom, left: p.left, start: p.start, end: p.end), rest)
    case .relativePos(let p):
        return applyOps(
            view.relativeInset(top: p.top, right: p.right, bottom: p.bottom, left: p.left, start: p.start, end: p.end),
            rest)
    case .bgClipped(let color, let clipBox):
        return applyOps(view.bg(color, clip: clipBox), rest)
    case .bgGradient(let spec):
        let stops = buildGradientStops(spec)
        switch spec.kind! {
        case .linear(let deg):
            return applyOps(
                view.bgLinear(
                    stops, degrees: deg, interpolation: spec.interpolation, origin: spec.origin, clip: spec.clip), rest)
        case .radial(let center, let shape):
            return applyOps(
                view.bgRadial(
                    stops, center: center, shape: shape, interpolation: spec.interpolation, origin: spec.origin,
                    clip: spec.clip), rest)
        case .conic(let center, let deg):
            return applyOps(
                view.bgConic(
                    stops, center: center, degrees: deg, interpolation: spec.interpolation, origin: spec.origin,
                    clip: spec.clip), rest)
        }
    case .bgImage(let img, let size, let position, let repetition):
        return applyOps(view.bgImage(img, size: size, position: position, repeat: repetition), rest)
    case .outerShadow(let layers, let color):
        return applyOps(view.shadow(layers: layers, color: color), rest)
    case .innerShadow(let layers, let color):
        return applyOps(view.insetShadow(layers: layers, color: color), rest)
    case .filterOp(let fop):
        switch fop {
        case .blur(let px): return applyOps(view.blur(px), rest)
        case .brightness(let pct): return applyOps(view.brightnessPercent(pct), rest)
        case .contrast(let pct): return applyOps(view.contrastPercent(pct), rest)
        case .grayscale(let pct): return applyOps(view.grayscalePercent(pct), rest)
        case .hueRotate(let deg): return applyOps(view.hueRotate(deg), rest)
        case .invert(let pct): return applyOps(view.invert(pct), rest)
        case .saturate(let pct): return applyOps(view.saturate(pct), rest)
        case .sepia(let pct): return applyOps(view.sepia(pct), rest)
        case .dropShadow(let c, let b, let x, let y):
            return applyOps(view.dropShadow(color: c, blur: b, x: x, y: y), rest)
        case .dropShadowToken(let token, let color):
            return applyOps(view.dropShadow(token, color: color), rest)
        }
    case .backdropFilters(let bops):
        return applyOps(applyBackdropFilters(view, bops), rest)
    case .blendModeOp(let bm):
        return applyOps(view.blendMode(bm), rest)
    case .maskLinearWhiteToClear(let mode):
        let stops: [Gradient.Stop] = [.init(color: .white, location: 0), .init(color: .clear, location: 1)]
        return applyOps(view.maskLinear(stops, degrees: 180, interpolation: .sRGB, mode: mode), rest)
    case .maskRadialWhiteToClear(let mode):
        let stops: [Gradient.Stop] = [.init(color: .white, location: 0), .init(color: .clear, location: 1)]
        return applyOps(
            view.maskRadial(stops, center: .center, shape: .ellipse, interpolation: .sRGB, mode: mode), rest)
    case .maskConicWhiteToClear(let mode):
        let stops: [Gradient.Stop] = [.init(color: .white, location: 0), .init(color: .clear, location: 1)]
        return applyOps(view.maskConic(stops, center: .center, degrees: 0, interpolation: .sRGB, mode: mode), rest)
    case .maskLinearWhiteToBlackRight(let mode):
        let stops: [Gradient.Stop] = [
            .init(color: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 1), location: 0),
            .init(color: Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 1), location: 1),
        ]
        return applyOps(view.maskLinear(stops, degrees: 90, interpolation: .sRGB, mode: mode), rest)
    case .maskRadialWhiteToBlack(let mode):
        let stops: [Gradient.Stop] = [
            .init(color: Color(.sRGB, red: 1, green: 1, blue: 1, opacity: 1), location: 0),
            .init(color: Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 1), location: 1),
        ]
        return applyOps(
            view.maskRadial(stops, center: .center, shape: .ellipse, interpolation: .sRGB, mode: mode), rest)
    case .maskCompositeCross(let composite, let mode):
        let stops: [Gradient.Stop] = [.init(color: .white, location: 0), .init(color: .clear, location: 1)]
        let layers: [TW.MaskLayer] = [
            .linear(stops, degrees: 90, interpolation: .sRGB, composite: composite, mode: mode),
            .linear(stops, degrees: 180, interpolation: .sRGB, composite: .add, mode: mode),
        ]
        return applyOps(view.maskLayers(layers), rest)
    case .transformOp(let t, let persp):
        var v = AnyView(view)
        if let sx = t.skewX { v = AnyView(v.skewX(sx, origin: t.origin)) }
        if let sy = t.skewY { v = AnyView(v.skewY(sy, origin: t.origin)) }
        if let sx = t.scaleX, let sy = t.scaleY, sx == sy {
            v = AnyView(v.scale(sx, origin: t.origin))
        } else {
            if let sx = t.scaleX { v = AnyView(v.scaleX(sx, origin: t.origin)) }
            if let sy = t.scaleY { v = AnyView(v.scaleY(sy, origin: t.origin)) }
        }
        if t.rotateX != nil || t.rotateY != nil {
            v = AnyView(
                v.rotate3D(
                    x: t.rotateX ?? 0, y: t.rotateY ?? 0, z: t.rotateZ ?? 0, perspective: persp, origin: t.origin,
                    backface: t.backface))
        } else if let rz = t.rotateZ {
            v = AnyView(v.rotate(rz, origin: t.origin))
        }
        if let tx = t.translateX { v = AnyView(v.translateX(tx / TW.spacingUnit)) }
        if let ty = t.translateY { v = AnyView(v.translateY(ty / TW.spacingUnit)) }
        return applyOps(v, rest)
    case .queryContainerOp(let name):
        return applyOps(view.queryContainer(name: name), rest)
    }
}

@MainActor
private func applyFirstBackdrop<V: View>(_ view: V, _ op: BackdropFilterOp) -> ModifiedContent<V, TWBackdropModifier> {
    switch op {
    case .blur(let px): return view.backdropBlur(px)
    case .blurToken(let token): return view.backdropBlur(token)
    case .brightness(let pct): return view.backdropBrightnessPercent(pct)
    case .contrast(let pct): return view.backdropContrastPercent(pct)
    case .grayscale(let pct): return view.backdropGrayscalePercent(pct)
    case .hueRotate(let deg): return view.backdropHueRotate(deg)
    case .invert(let pct): return view.backdropInvert(pct)
    case .opacity(let pct): return view.backdropOpacity(pct)
    case .saturate(let pct): return view.backdropSaturate(pct)
    case .sepia(let pct): return view.backdropSepia(pct)
    }
}

@MainActor
private func applyChainedBackdrop<V: View>(
    _ view: ModifiedContent<V, TWBackdropModifier>, _ op: BackdropFilterOp
) -> ModifiedContent<V, TWBackdropModifier> {
    switch op {
    case .blur(let px): return view.backdropBlur(px)
    case .blurToken(let token): return view.backdropBlur(token)
    case .brightness(let pct): return view.backdropBrightnessPercent(pct)
    case .contrast(let pct): return view.backdropContrastPercent(pct)
    case .grayscale(let pct): return view.backdropGrayscalePercent(pct)
    case .hueRotate(let deg): return view.backdropHueRotate(deg)
    case .invert(let pct): return view.backdropInvert(pct)
    case .opacity(let pct): return view.backdropOpacity(pct)
    case .saturate(let pct): return view.backdropSaturate(pct)
    case .sepia(let pct): return view.backdropSepia(pct)
    }
}

@MainActor
private func applyBackdropFilters<V: View>(_ view: V, _ ops: [BackdropFilterOp]) -> AnyView {
    guard let first = ops.first else { return AnyView(view) }
    var acc = applyFirstBackdrop(view, first)
    for op in ops.dropFirst() {
        acc = applyChainedBackdrop(acc, op)
    }
    return AnyView(acc)
}

private func plainText(of node: ElementNode) -> String {
    (node.children ?? []).map { child in
        switch child {
        case .text(let s): return s
        case .element(let el): return plainText(of: el)
        }
    }.joined()
}

@MainActor
private func applyTypographyFontModifiers<V: View>(_ view: V, classes: [String]) -> AnyView {
    var result = AnyView(view)
    var textSize: TW.TextSize? = nil
    var fontFamilyName: String? = nil
    var fontWeight: TW.Weight? = nil
    var isItalic: Bool? = nil

    for cls in classes {
        switch cls {
        case "text-xs": textSize = .xs
        case "text-sm": textSize = .sm
        case "text-base": textSize = .base
        case "text-lg": textSize = .lg
        case "text-xl": textSize = .xl
        case "text-2xl": textSize = .xxl
        case "font-sans": fontFamilyName = "Noto Sans"
        case "font-serif": fontFamilyName = "Noto Serif"
        case "font-mono": fontFamilyName = "Noto Sans Mono"
        case "font-light": fontWeight = .light
        case "font-medium": fontWeight = .medium
        case "font-semibold": fontWeight = .semibold
        case "font-bold": fontWeight = .bold
        case "italic": isItalic = true
        case "not-italic": isItalic = false
        default: break
        }
    }

    if let isItalic {
        result = AnyView(isItalic ? AnyView(result.italicText()) : AnyView(result.notItalic()))
    }
    if let textSize {
        result = AnyView(result.text(textSize))
    }
    if let fontWeight {
        result = AnyView(result.font(fontWeight))
    }
    if let fontFamilyName {
        // Browser reference PNGs render with bundled Noto faces; SwiftUI's .fontSans()/.fontSerif()/.fontMono()
        // set .fontDesign(...) which selects Apple system fonts (SF/New York/SF Mono) and overrides Font.custom.
        // Set the bundled Noto face in the outer environment so TWTextSizeModifier (.text(size)),
        // .font(TW.Weight), and TWFontStyle (.italicText()) all resolve through TailwindSwiftUI.
        result = AnyView(result.font(.custom(fontFamilyName, size: 16)))
    }
    return result
}

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    private func buildParagraphAttributedString(
        from children: [NodeChild],
        parentClasses: [String],
        theme: [String: String],
        twTheme: TW.Theme
    ) throws -> NSAttributedString {
        var baseSize: CGFloat = 16
        var baseFamily = "Noto Sans"
        for cls in parentClasses {
            switch cls {
            case "text-xs": baseSize = 12
            case "text-sm": baseSize = 14
            case "text-base": baseSize = 16
            case "text-lg": baseSize = 18
            case "text-xl": baseSize = 20
            case "text-2xl": baseSize = 24
            case "font-sans": baseFamily = "Noto Sans"
            case "font-serif": baseFamily = "Noto Serif"
            case "font-mono": baseFamily = "Noto Sans Mono"
            default: break
            }
        }

        let result = NSMutableAttributedString()

        func appendSpan(_ span: ElementNode) throws {
            let text = plainText(of: span)
            guard !text.isEmpty else { return }
            var attrs: [NSAttributedString.Key: Any] = [:]
            var weightName: String? = nil
            var spanColor: Color? = nil
            for cls in span.classes ?? [] {
                switch cls {
                case "font-light": weightName = "Light"
                case "font-medium": weightName = "Medium"
                case "font-semibold": weightName = "SemiBold"
                case "font-bold": weightName = "Bold"
                default:
                    if cls.hasPrefix("text-")
                        && !["text-xs", "text-sm", "text-base", "text-lg", "text-xl", "text-2xl"].contains(cls)
                    {
                        if let cv = try? parseColorToken(String(cls.dropFirst(5)), namespace: "color", theme: theme) {
                            spanColor = resolveDirectColor(cv, twTheme: twTheme)
                        }
                    }
                }
            }
            if let weightName {
                let psName = "\(baseFamily.replacingOccurrences(of: " ", with: ""))-\(weightName)"
                #if os(macOS)
                    if let f = NSFont(name: psName, size: baseSize) {
                        attrs[.font] = f
                    }
                #elseif os(iOS) || os(tvOS) || os(visionOS)
                    if let f = UIFont(name: psName, size: baseSize) {
                        attrs[.font] = f
                    }
                #endif
            }
            if let spanColor {
                #if os(macOS)
                    attrs[.foregroundColor] = NSColor(spanColor)
                #elseif os(iOS) || os(tvOS) || os(visionOS)
                    attrs[.foregroundColor] = UIColor(spanColor)
                #endif
            }
            result.append(NSAttributedString(string: text, attributes: attrs))
        }

        for child in children {
            switch child {
            case .text(let s):
                result.append(NSAttributedString(string: s))
            case .element(let el) where el.kind == "span":
                try appendSpan(el)
            case .element:
                break
            }
        }
        return result
    }
#endif

@MainActor
private func buildNode(
    _ node: ElementNode,
    theme: [String: String],
    twTheme: TW.Theme,
    viewport: ViewportSpec? = nil,
    divide: (DivideSpec, Int, Int)? = nil,
    space: (SpaceSpec, Int, Int)? = nil,
    gridParent: GridChildDefaults? = nil,
    parentPerspective: Double? = nil,
    siblingIndex: Int = 0,
    siblingCount: Int = 1
) throws -> AnyView {
    let classes = node.classes ?? []
    let rawChildren = node.children ?? []
    let children = node.elementChildren
    let ops = try collectModifierOps(
        node: node, theme: theme, twTheme: twTheme, viewport: viewport, divide: divide, space: space,
        gridParent: gridParent,
        parentPerspective: parentPerspective, siblingIndex: siblingIndex, siblingCount: siblingCount)
    let childDivide = try parseDivideSpec(classes, theme: theme)
    let childSpace = parseSpaceSpec(classes, theme: theme) { raw in
        (try? parseUtilityLength(raw, theme: theme)).map { resolvePoints($0, twTheme: twTheme) }
    }
    let ownPerspective = parsePerspectivePx(classes, theme: theme)

    if node.kind == "flex" {
        var direction: TW.FlexDirection = .row
        var wrap: TW.FlexWrap = .nowrap
        var gapX: Double = 0
        var gapY: Double = 0
        var gapXToken: TW.ThemeLength? = nil
        var gapYToken: TW.ThemeLength? = nil
        var justify: TW.Justify = .start
        var justifySafe = false
        var items: TW.Align = .stretch
        var itemsSafe = false
        var contentAlign: TW.AlignContent = .stretch
        var alignSafe = false

        for cls in classes {
            switch cls {
            case "flex", "flex-row": direction = .row
            case "flex-col": direction = .column
            case "flex-row-reverse": direction = .rowReverse
            case "flex-col-reverse": direction = .columnReverse
            case "flex-nowrap": wrap = .nowrap
            case "flex-wrap": wrap = .wrap
            case "flex-wrap-reverse": wrap = .wrapReverse
            default:
                if cls.hasPrefix("gap-x-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(6)), theme: theme)
                    switch v {
                    case .scale(let u):
                        gapX = u
                        gapXToken = nil
                    case .theme(let t): gapXToken = t
                    }
                } else if cls.hasPrefix("gap-y-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(6)), theme: theme)
                    switch v {
                    case .scale(let u):
                        gapY = u
                        gapYToken = nil
                    case .theme(let t): gapYToken = t
                    }
                } else if cls.hasPrefix("gap-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(4)), theme: theme)
                    switch v {
                    case .scale(let u):
                        gapX = u
                        gapY = u
                        gapXToken = nil
                        gapYToken = nil
                    case .theme(let t):
                        gapXToken = t
                        gapYToken = t
                    }
                } else if cls.hasPrefix("justify-") {
                    let (j, safe) = parseJustifyValue(String(cls.dropFirst(8)))
                    justify = j
                    justifySafe = safe
                } else if cls.hasPrefix("items-") {
                    if let (a, safe) = parseAlignValue(String(cls.dropFirst(6))) {
                        items = a
                        itemsSafe = safe
                    }
                } else if cls.hasPrefix("content-") {
                    let (c, safe) = parseAlignContentValue(String(cls.dropFirst(8)))
                    contentAlign = c
                    alignSafe = safe
                }
            }
        }

        let builtChildren = try children.enumerated().map { idx, child in
            try buildNode(
                child, theme: theme, twTheme: twTheme, viewport: viewport,
                divide: childDivide.map { ($0, idx, children.count) },
                space: childSpace.map { ($0, idx, children.count) },
                siblingIndex: idx,
                siblingCount: children.count
            )
        }
        var flexView = TWFlex(
            direction: direction, wrap: wrap, gapX: gapX, gapY: gapY,
            justify: justify, items: items, contentAlignment: contentAlign,
            justifySafe: justifySafe, alignSafe: alignSafe, itemsSafe: itemsSafe
        ) {
            ForEach(Array(builtChildren.enumerated()), id: \.offset) { _, child in
                child
            }
        }
        if let tx = gapXToken, let ty = gapYToken, tx.name == ty.name {
            flexView = flexView.gap(tx)
        } else {
            if let tx = gapXToken { flexView = flexView.gapX(tx) }
            if let ty = gapYToken { flexView = flexView.gapY(ty) }
        }
        return applyOps(flexView, ops[...])
    } else if node.kind == "hstack" {
        var alignment: VerticalAlignment = .center
        var spacing: CGFloat = 0
        for cls in classes {
            switch cls {
            case "items-start": alignment = .top
            case "items-center": alignment = .center
            case "items-end": alignment = .bottom
            default:
                if cls.hasPrefix("gap-x-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(6)), theme: theme)
                    spacing = CGFloat(resolvePoints(v, twTheme: twTheme))
                } else if cls.hasPrefix("gap-") && !cls.hasPrefix("gap-y-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(4)), theme: theme)
                    spacing = CGFloat(resolvePoints(v, twTheme: twTheme))
                }
            }
        }
        let builtChildren = try children.enumerated().map { idx, child in
            try buildNode(
                child, theme: theme, twTheme: twTheme, viewport: viewport,
                divide: childDivide.map { ($0, idx, children.count) },
                space: childSpace.map { ($0, idx, children.count) },
                parentPerspective: ownPerspective,
                siblingIndex: idx,
                siblingCount: children.count
            )
        }
        let stack = HStack(alignment: alignment, spacing: spacing) {
            ForEach(Array(builtChildren.enumerated()), id: \.offset) { _, child in
                child
            }
        }
        return applyOps(stack, ops[...])
    } else if node.kind == "vstack" {
        var alignment: HorizontalAlignment = .leading
        var spacing: CGFloat = 0
        for cls in classes {
            switch cls {
            case "items-start": alignment = .leading
            case "items-center": alignment = .center
            case "items-end": alignment = .trailing
            default:
                if cls.hasPrefix("gap-y-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(6)), theme: theme)
                    spacing = CGFloat(resolvePoints(v, twTheme: twTheme))
                } else if cls.hasPrefix("gap-") && !cls.hasPrefix("gap-x-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(4)), theme: theme)
                    spacing = CGFloat(resolvePoints(v, twTheme: twTheme))
                }
            }
        }
        let builtChildren = try children.enumerated().map { idx, child in
            try buildNode(
                child, theme: theme, twTheme: twTheme, viewport: viewport,
                divide: childDivide.map { ($0, idx, children.count) },
                space: childSpace.map { ($0, idx, children.count) },
                parentPerspective: ownPerspective,
                siblingIndex: idx,
                siblingCount: children.count
            )
        }
        let stack = VStack(alignment: alignment, spacing: spacing) {
            ForEach(Array(builtChildren.enumerated()), id: \.offset) { _, child in
                child
            }
        }
        return applyOps(stack, ops[...])
    } else if node.kind == "zstack" {
        var horizontal: HorizontalAlignment = .leading
        var vertical: VerticalAlignment = .top
        for cls in classes {
            switch cls {
            case "place-items-start":
                horizontal = .leading
                vertical = .top
            case "place-items-center":
                horizontal = .center
                vertical = .center
            case "place-items-end":
                horizontal = .trailing
                vertical = .bottom
            case "justify-start": horizontal = .leading
            case "justify-center": horizontal = .center
            case "justify-end": horizontal = .trailing
            case "items-start": vertical = .top
            case "items-center": vertical = .center
            case "items-end": vertical = .bottom
            default: break
            }
        }
        let builtChildren = try children.enumerated().map { idx, child in
            try buildNode(
                child, theme: theme, twTheme: twTheme, viewport: viewport,
                parentPerspective: ownPerspective,
                siblingIndex: idx,
                siblingCount: children.count
            )
        }
        let stack = ZStack(alignment: Alignment(horizontal: horizontal, vertical: vertical)) {
            ForEach(Array(builtChildren.enumerated()), id: \.offset) { _, child in
                child
            }
        }
        return applyOps(stack, ops[...])
    } else if node.kind == "grid" {
        var columns: [TW.GridTrack] = []
        var rows: [TW.GridTrack] = []
        var flow: TW.GridFlow = .row
        var autoCols: [TW.GridTrack] = [.auto]
        var autoRows: [TW.GridTrack] = []
        var gapX: Double? = nil
        var gapY: Double? = nil
        var justifyContent: TW.Justify = .stretch
        var alignContent: TW.Justify = .stretch
        var justifySafe = false
        var alignSafe = false
        var defaults = GridChildDefaults()

        for cls in classes {
            if cls.hasPrefix("grid-cols-") {
                let arg = String(cls.dropFirst(10))
                if let tracks = parseGridTemplateTracks(arg, theme: theme, namespace: "grid-template-columns") {
                    columns = tracks
                } else if arg == "none" {
                    columns = []
                }
            } else if cls.hasPrefix("grid-rows-") {
                let arg = String(cls.dropFirst(10))
                if let tracks = parseGridTemplateTracks(arg, theme: theme, namespace: "grid-template-rows") {
                    rows = tracks
                } else if arg == "none" {
                    rows = []
                }
            } else if cls == "grid-flow-row" {
                flow = .row
            } else if cls == "grid-flow-col" {
                flow = .column
            } else if cls == "grid-flow-dense" || cls == "grid-flow-row-dense" {
                flow = .rowDense
            } else if cls == "grid-flow-col-dense" {
                flow = .columnDense
            } else if cls.hasPrefix("auto-cols-") {
                if let t = parseGridTrack(String(cls.dropFirst(10)), theme: theme, namespace: "grid-auto-columns") {
                    autoCols = [t]
                }
            } else if cls.hasPrefix("auto-rows-") {
                if let t = parseGridTrack(String(cls.dropFirst(10)), theme: theme, namespace: "grid-auto-rows") {
                    autoRows = [t]
                }
            } else if cls.hasPrefix("gap-x-") {
                let v = try parseUtilityLength(String(cls.dropFirst(6)), theme: theme)
                gapX = resolvePoints(v, twTheme: twTheme) / TW.spacingUnit
            } else if cls.hasPrefix("gap-y-") {
                let v = try parseUtilityLength(String(cls.dropFirst(6)), theme: theme)
                gapY = resolvePoints(v, twTheme: twTheme) / TW.spacingUnit
            } else if cls.hasPrefix("gap-") {
                let v = try parseUtilityLength(String(cls.dropFirst(4)), theme: theme)
                let u = resolvePoints(v, twTheme: twTheme) / TW.spacingUnit
                gapX = u
                gapY = u
            } else if cls.hasPrefix("place-content-") {
                let (j, safe) = parseGridContentJustify(String(cls.dropFirst(14)))
                justifyContent = j
                alignContent = j
                justifySafe = safe
                alignSafe = safe
            } else if cls.hasPrefix("justify-items-") {
                let raw = String(cls.dropFirst(14))
                let safe = raw.hasSuffix("-safe")
                defaults.justifyItems = safe ? String(raw.dropLast(5)) : raw
                defaults.justifySafe = safe
            } else if cls.hasPrefix("place-items-") {
                let raw = String(cls.dropFirst(12))
                let safe = raw.hasSuffix("-safe")
                let base = safe ? String(raw.dropLast(5)) : raw
                defaults.justifyItems = base
                defaults.alignItems = base
                defaults.justifySafe = safe
                defaults.alignSafe = safe
            } else if cls.hasPrefix("items-") {
                let raw = String(cls.dropFirst(6))
                let safe = raw.hasSuffix("-safe")
                defaults.alignItems = safe ? String(raw.dropLast(5)) : raw
                defaults.alignSafe = safe
            } else if cls.hasPrefix("justify-") {
                let (j, safe) = parseGridContentJustify(String(cls.dropFirst(8)))
                justifyContent = j
                justifySafe = safe
            } else if cls.hasPrefix("content-") {
                let (j, safe) = parseGridContentJustify(String(cls.dropFirst(8)))
                alignContent = j
                alignSafe = safe
            }
        }

        let builtChildren = try children.enumerated().map { idx, child in
            try buildNode(
                child, theme: theme, twTheme: twTheme, viewport: viewport,
                divide: childDivide.map { ($0, idx, children.count) },
                space: childSpace.map { ($0, idx, children.count) },
                gridParent: defaults,
                parentPerspective: ownPerspective,
                siblingIndex: idx,
                siblingCount: children.count
            )
        }
        let gridLayout = TWGridLayout(
            columns: columns, rows: rows, flow: flow,
            gapX: gapX, gapY: gapY, autoRows: autoRows, autoColumns: autoCols,
            justifyContent: justifyContent, alignContent: alignContent,
            justifySafe: justifySafe, alignSafe: alignSafe
        )
        let gridView = gridLayout {
            ForEach(Array(builtChildren.enumerated()), id: \.offset) { _, child in
                child
            }
        }
        return applyOps(gridView, ops[...])
    } else if node.kind == "table" {
        var mode: TW.TableLayoutMode = .auto
        var borderModel: TW.TableBorderModel = .separate
        var spacingX: Double = 0
        var spacingY: Double = 0
        var tableBorderWidth: CGFloat? = nil
        var tableBorderColor: ColorValue = .direct(TW.Palette.black)
        var tableBorderStyle: TW.TableBorderStyle = .solid
        for cls in classes {
            if cls == "table-fixed" {
                mode = .fixed
            } else if cls == "table-auto" {
                mode = .auto
            } else if cls == "border-collapse" {
                borderModel = .collapse
            } else if cls == "border-separate" {
                borderModel = .separate
            } else if cls.hasPrefix("border-spacing-x-") {
                let v = try parseUtilityLength(String(cls.dropFirst(17)), theme: theme)
                spacingX = resolvePoints(v, twTheme: twTheme) / TW.spacingUnit
            } else if cls.hasPrefix("border-spacing-y-") {
                let v = try parseUtilityLength(String(cls.dropFirst(17)), theme: theme)
                spacingY = resolvePoints(v, twTheme: twTheme) / TW.spacingUnit
            } else if cls.hasPrefix("border-spacing-") {
                let v = try parseUtilityLength(String(cls.dropFirst(15)), theme: theme)
                let u = resolvePoints(v, twTheme: twTheme) / TW.spacingUnit
                spacingX = u
                spacingY = u
            } else if let (edges, arg) = parseBorderEdges(cls), edges.count == 4 {
                if let s = parseTableBorderStyle(arg) {
                    tableBorderStyle = s
                } else if let w = parseLineWidth(arg, theme: theme, defaultVar: "--default-border-width") {
                    tableBorderWidth = w
                } else {
                    tableBorderColor = try parseColorToken(arg, namespace: "border-color", theme: theme)
                }
            }
        }
        let tableBorder: TW.TableBorder =
            tableBorderWidth.map {
                TW.TableBorder(
                    resolveDirectColor(tableBorderColor, twTheme: twTheme), width: $0, style: tableBorderStyle)
            } ?? .none

        let rowNodes = children.filter { $0.kind == "tr" }
        var occupied: [Int: Set<Int>] = [:]
        var maxCols = 0
        var cellNodes: [ElementNode] = []
        for (rowIdx, row) in rowNodes.enumerated() {
            var colIdx = 0
            for cell in row.elementChildren where cell.kind == "td" || cell.kind == "th" {
                while occupied[rowIdx]?.contains(colIdx) == true { colIdx += 1 }
                let rs = max(1, cell.rowSpan ?? 1)
                let cs = max(1, cell.colSpan ?? 1)
                for r in rowIdx..<(rowIdx + rs) {
                    for c in colIdx..<(colIdx + cs) {
                        occupied[r, default: []].insert(c)
                    }
                }
                colIdx += cs
                maxCols = max(maxCols, colIdx)
                cellNodes.append(cell)
            }
        }
        let tableLayout = TWTableLayout(
            columns: max(1, maxCols),
            mode: mode,
            borderModel: borderModel,
            borderSpacingX: spacingX,
            borderSpacingY: spacingY,
            tableBorder: tableBorder
        )
        let builtCells: [AnyView] = try cellNodes.map { cell in
            let (strippedCell, borders, alignment, cellWidth) = try extractTableCellProps(
                cell, theme: theme, twTheme: twTheme)
            let v = try buildNode(strippedCell, theme: theme, twTheme: twTheme, viewport: viewport)
                .tableCell(
                    rowSpan: cell.rowSpan ?? 1,
                    columnSpan: cell.colSpan ?? 1,
                    width: cellWidth,
                    borders: borders,
                    alignment: alignment
                )
            return AnyView(v)
        }
        let tableView = tableLayout {
            ForEach(Array(builtCells.enumerated()), id: \.offset) { _, cell in
                cell
            }
        }
        return applyOps(tableView, ops[...])
    } else if node.kind == "columns" {
        var count: Int? = nil
        var colWidth: CGFloat? = nil
        var columnGap: CGFloat = 16
        for cls in classes {
            if cls == "columns-auto" {
                if let themed = theme["--columns-auto"], let n = Int(themed.trimmingCharacters(in: .whitespaces)), n > 0
                {
                    count = n
                    colWidth = nil
                } else {
                    count = nil
                    colWidth = nil
                }
            } else if cls == "columns-3xs" {
                colWidth = CGFloat(TW.Container.xxxs.rawValue)
            } else if cls.hasPrefix("columns-"), let n = Int(cls.dropFirst(8)), n > 0 {
                count = n
            } else if cls.hasPrefix("gap-x-") {
                let v = try parseUtilityLength(String(cls.dropFirst(6)), theme: theme)
                columnGap = CGFloat(resolvePoints(v, twTheme: twTheme))
            } else if cls.hasPrefix("gap-") {
                let v = try parseUtilityLength(String(cls.dropFirst(4)), theme: theme)
                columnGap = CGFloat(resolvePoints(v, twTheme: twTheme))
            }
        }
        let builtChildren = try children.map { child -> AnyView in
            let v = try buildNode(child, theme: theme, twTheme: twTheme, viewport: viewport)
            if (child.classes ?? []).contains("[column-span:all]") {
                return AnyView(v.columnSpanAll())
            }
            return v
        }
        let colView = TW.columns(count: count, columnWidth: colWidth, columnGap: columnGap) {
            ForEach(Array(builtChildren.enumerated()), id: \.offset) { _, child in
                child
            }
        }
        return applyOps(colView, ops[...])
    } else if node.kind == "paragraph" {
        #if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
            var count: Int? = nil
            var colWidth: CGFloat? = nil
            var columnGap: CGFloat? = nil
            var indentUnits: Double? = nil
            var ws: TW.ParagraphWhitespace? = nil
            var tabSize: TW.TabSize? = nil

            for cls in classes {
                if cls == "columns-auto" {
                    if let themed = theme["--columns-auto"],
                        let n = Int(themed.trimmingCharacters(in: .whitespaces)), n > 0
                    {
                        count = n
                        colWidth = nil
                    } else {
                        count = nil
                        colWidth = nil
                    }
                } else if cls == "columns-3xs" {
                    colWidth = CGFloat(TW.Container.xxxs.rawValue)
                } else if cls.hasPrefix("columns-"), let n = Int(cls.dropFirst(8)), n > 0 {
                    count = n
                } else if cls.hasPrefix("gap-x-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(6)), theme: theme)
                    columnGap = CGFloat(resolvePoints(v, twTheme: twTheme))
                } else if cls.hasPrefix("gap-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(4)), theme: theme)
                    columnGap = CGFloat(resolvePoints(v, twTheme: twTheme))
                } else if cls.hasPrefix("indent-") {
                    let v = try parseUtilityLength(String(cls.dropFirst(7)), theme: theme)
                    indentUnits = resolvePoints(v, twTheme: twTheme) / TW.spacingUnit
                } else {
                    switch cls {
                    case "whitespace-normal": ws = .normal
                    case "whitespace-pre-line": ws = .preLine
                    case "whitespace-pre": ws = .pre
                    case "whitespace-nowrap": ws = .nowrap
                    default:
                        if cls.hasPrefix("[tab-size:") && cls.hasSuffix("]"),
                            let n = Double(cls.dropFirst(10).dropLast())
                        {
                            tabSize = .spaces(CGFloat(n))
                        }
                    }
                }
            }

            let attributed = try buildParagraphAttributedString(
                from: rawChildren, parentClasses: classes, theme: theme, twTheme: twTheme)
            let floatElements = children.filter { $0.kind != "span" }
            let builtFloats: [AnyView] = try floatElements.map { child in
                var v = try buildNode(child, theme: theme, twTheme: twTheme, viewport: viewport)
                for cls in child.classes ?? [] {
                    switch cls {
                    case "float-left": v = AnyView(v.floatLeft())
                    case "float-right": v = AnyView(v.floatRight())
                    case "float-start": v = AnyView(v.floatStart())
                    case "float-end": v = AnyView(v.floatEnd())
                    case "float-none": v = AnyView(v.floatNone())
                    case "clear-left": v = AnyView(v.clearLeft())
                    case "clear-right": v = AnyView(v.clearRight())
                    case "clear-both": v = AnyView(v.clearBoth())
                    case "clear-start": v = AnyView(v.clearStart())
                    case "clear-end": v = AnyView(v.clearEnd())
                    case "clear-none": v = AnyView(v.clearNone())
                    default: break
                    }
                }
                return v
            }

            var paragraphView: AnyView
            if !builtFloats.isEmpty || node.fragmentation != nil {
                let frag = TW.ParagraphFragmentation(
                    avoidInside: node.fragmentation?.avoidInside ?? false,
                    widows: node.fragmentation?.widows ?? 2,
                    orphans: node.fragmentation?.orphans ?? 2
                )
                if count != nil || colWidth != nil || node.fragmentation != nil {
                    paragraphView = AnyView(
                        TW.float(
                            attributed,
                            count: count,
                            columnWidth: colWidth,
                            columnGap: columnGap ?? 16,
                            selectable: false,
                            fragmentation: frag
                        ) {
                            ForEach(Array(builtFloats.enumerated()), id: \.offset) { _, child in
                                child
                            }
                        }
                    )
                } else {
                    paragraphView = AnyView(
                        TW.float(attributed, selectable: false) {
                            ForEach(Array(builtFloats.enumerated()), id: \.offset) { _, child in
                                child
                            }
                        }
                    )
                }
            } else {
                paragraphView = AnyView(
                    TW.columns(
                        attributed,
                        count: count,
                        columnWidth: colWidth,
                        columnGap: columnGap ?? 16,
                        whitespace: ws,
                        tabSize: tabSize
                    )
                )
            }

            if let indentUnits {
                paragraphView = AnyView(paragraphView.indent(indentUnits))
            }
            paragraphView = applyTypographyFontModifiers(paragraphView, classes: classes)
            return applyOps(paragraphView, ops[...])
        #else
            return applyOps(AnyView(EmptyView()), ops[...])
        #endif
    } else if node.kind == "img" {
        var fit: TW.ObjectFit = .fill
        var position: TW.ObjectPosition? = nil
        for cls in classes {
            switch cls {
            case "object-contain": fit = .contain
            case "object-cover": fit = .cover
            case "object-fill": fit = .fill
            case "object-none": fit = .none
            case "object-scale-down": fit = .scaleDown
            case "object-center": position = .center
            case "object-top": position = .top
            case "object-bottom": position = .bottom
            case "object-left": position = .left
            case "object-right": position = .right
            case "object-top-left", "object-left-top": position = .topLeft
            case "object-top-right", "object-right-top": position = .topRight
            case "object-bottom-left", "object-left-bottom": position = .bottomLeft
            case "object-bottom-right", "object-right-bottom": position = .bottomRight
            default: break
            }
        }
        let img = try makeTestImage(node.image ?? "quadrant-2x1").objectFit(fit, position: position)
        return applyOps(img, ops[...])
    } else if node.kind == "svg" {
        var fillColor: Color? = nil
        var strokeColor: Color? = nil
        var strokeWidth: CGFloat = 1
        var isEvenOdd = false
        for cls in classes {
            if cls == "[fill-rule:evenodd]" {
                isEvenOdd = true
            } else if cls == "[fill-rule:nonzero]" {
                isEvenOdd = false
            } else if cls == "fill-none" {
                fillColor = nil
            } else if cls == "stroke-none" {
                strokeColor = nil
            } else if cls.hasPrefix("fill-") {
                let cv = try parseColorToken(String(cls.dropFirst(5)), namespace: "fill", theme: theme)
                fillColor = resolveDirectColor(cv, twTheme: twTheme)
            } else if cls.hasPrefix("stroke-") {
                let arg = String(cls.dropFirst(7))
                if let w = parseLineWidth(arg, theme: theme, defaultVar: "--default-stroke-width") {
                    strokeWidth = w
                } else {
                    let cv = try parseColorToken(arg, namespace: "stroke", theme: theme)
                    strokeColor = resolveDirectColor(cv, twTheme: twTheme)
                }
            }
        }
        let shape = VisualParityShape(kind: node.shape ?? "rect")
        let svgView = ZStack {
            if let fillColor {
                shape.fill(fillColor, evenOdd: isEvenOdd)
            }
            if let strokeColor {
                shape.stroke(strokeColor, width: strokeWidth)
            }
        }
        return applyOps(svgView, ops[...])
    } else if node.kind == "ol" || node.kind == "ul" {
        let isDecimal = classes.contains("list-decimal") || (node.kind == "ol" && !classes.contains("list-disc"))
        let items = children.filter { $0.kind == "li" }
        var listView: AnyView = AnyView(
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                    Text(plainText(of: item))
                        .listOutside {
                            if isDecimal {
                                TW.listDecimal(idx + 1)
                            } else {
                                TW.listDisc()
                            }
                        }
                }
            }
        )
        listView = applyTypographyFontModifiers(listView, classes: classes)
        for cls in classes {
            switch cls {
            case "leading-none": listView = AnyView(listView.leading(.none))
            case "leading-tight": listView = AnyView(listView.leading(.tight))
            case "leading-snug": listView = AnyView(listView.leading(.snug))
            case "leading-normal": listView = AnyView(listView.leading(.normal))
            case "leading-relaxed": listView = AnyView(listView.leading(.relaxed))
            case "leading-loose": listView = AnyView(listView.leading(.loose))
            default:
                if cls.hasPrefix("leading-"), let n = Double(cls.dropFirst(8)) {
                    listView = AnyView(listView.leading(n))
                }
            }
        }
        return applyOps(listView, ops[...])
    } else if node.kind == "text" || node.kind == "span" {
        let textStr = plainText(of: node)
        let hasSpanChildren = children.contains(where: { $0.kind == "span" })
        let hasWMin = classes.contains("w-min")
        var overflowWrap: TW.OverflowWrap = .normal
        var parentFontSize: CGFloat = 16
        for cls in classes {
            switch cls {
            case "wrap-normal": overflowWrap = .normal
            case "wrap-anywhere": overflowWrap = .anywhere
            case "wrap-break-word": overflowWrap = .breakWord
            case "text-xs": parentFontSize = 12
            case "text-sm": parentFontSize = 14
            case "text-base": parentFontSize = 16
            case "text-lg": parentFontSize = 18
            case "text-xl": parentFontSize = 20
            case "text-2xl": parentFontSize = 24
            default: break
            }
        }
        var textView: AnyView
        if classes.contains("bg-clip-text") {
            var textGradSpec = GradientSpec()
            var solidBgColor: Color? = nil
            let resolveColorClosure: (String, String?) throws -> Color = { raw, ns in
                let cv = try parseColorToken(raw, namespace: ns ?? "color", theme: theme)
                return resolveDirectColor(cv, twTheme: twTheme)
            }
            for cls in classes {
                if try parseGradientClass(cls, spec: &textGradSpec, resolveColor: resolveColorClosure) {
                    continue
                }
                if cls.hasPrefix("bg-") && !cls.hasPrefix("bg-clip-") && !cls.hasPrefix("bg-origin-") {
                    let cv = try parseColorToken(
                        String(cls.dropFirst(3)), namespace: "background-color", theme: theme)
                    solidBgColor = resolveDirectColor(cv, twTheme: twTheme)
                }
            }
            if let kind = textGradSpec.kind {
                let stops = buildGradientStops(textGradSpec)
                switch kind {
                case .linear(let deg):
                    let rad = deg * .pi / 180.0
                    let dx = sin(rad) * 0.5
                    let dy = -cos(rad) * 0.5
                    let gradient = LinearGradient(
                        stops: stops,
                        startPoint: UnitPoint(x: 0.5 - dx, y: 0.5 - dy),
                        endPoint: UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
                    textView = AnyView(TW.bgClipText(textStr, background: gradient))
                case .radial(let center, _):
                    let gradient = EllipticalGradient(stops: stops, center: center)
                    textView = AnyView(TW.bgClipText(textStr, background: gradient))
                case .conic(let center, let deg):
                    let gradient = AngularGradient(stops: stops, center: center, angle: .degrees(deg - 90))
                    textView = AnyView(TW.bgClipText(textStr, background: gradient))
                }
            } else if let solidBgColor {
                textView = AnyView(TW.bgClipText(textStr, background: solidBgColor))
            } else {
                textView = AnyView(Text(textStr))
            }
        } else if hasSpanChildren {
            let parentFamily: String =
                classes.contains("font-serif")
                ? "Noto Serif"
                : classes.contains("font-mono") ? "Noto Sans Mono" : "Noto Sans"
            func buildInlineAttributed(isDark: Bool) throws -> AttributedString {
                var combined = AttributedString()
                for child in rawChildren {
                    switch child {
                    case .text(let s):
                        combined.append(AttributedString(s))
                    case .element(let span) where span.kind == "span":
                        var piece = AttributedString(plainText(of: span))
                        var spanSize: TW.TextSize? = nil
                        var spanWeight: TW.Weight? = nil
                        var spanColor: Color? = nil
                        var darkSpanColor: Color? = nil
                        for scls in span.classes ?? [] {
                            switch scls {
                            case "align-sub": piece = piece.alignSub(parentFontSize: parentFontSize)
                            case "align-super": piece = piece.alignSuper(parentFontSize: parentFontSize)
                            case "align-baseline": piece = piece.alignBaseline()
                            case "underline": piece = piece.underlineText()
                            case "line-through": piece = piece.lineThrough()
                            case "no-underline": piece = piece.noUnderline()
                            case "text-xs": spanSize = .xs
                            case "text-sm": spanSize = .sm
                            case "text-base": spanSize = .base
                            case "text-lg": spanSize = .lg
                            case "text-xl": spanSize = .xl
                            case "text-2xl": spanSize = .xxl
                            case "font-light": spanWeight = .light
                            case "font-medium": spanWeight = .medium
                            case "font-semibold": spanWeight = .semibold
                            case "font-bold": spanWeight = .bold
                            default:
                                if scls.hasPrefix("dark:text-") {
                                    let cv = try parseColorToken(
                                        String(scls.dropFirst(10)), namespace: "color", theme: theme)
                                    darkSpanColor = resolveDirectColor(cv, twTheme: twTheme)
                                } else if scls.hasPrefix("text-")
                                    && !["text-left", "text-center", "text-right", "text-start", "text-end"]
                                        .contains(scls)
                                {
                                    let cv = try parseColorToken(
                                        String(scls.dropFirst(5)), namespace: "color", theme: theme)
                                    spanColor = resolveDirectColor(cv, twTheme: twTheme)
                                } else {
                                    throw VisualRenderError(message: "Unsupported inline span class: \(scls)")
                                }
                            }
                        }
                        if spanSize != nil || spanWeight != nil {
                            var font = Font.custom(parentFamily, size: spanSize?.rawValue ?? parentFontSize)
                            if let spanWeight { font = font.weight(spanWeight.native) }
                            piece.font = font
                        }
                        if let spanColor { piece.foregroundColor = spanColor }
                        if let darkSpanColor {
                            piece = piece.variant(isDark) { attr, active in
                                var copy = attr
                                if active { copy.foregroundColor = darkSpanColor }
                                return copy
                            }
                        }
                        combined.append(piece)
                    case .element(let el):
                        combined.append(AttributedString(plainText(of: el)))
                    }
                }
                return combined
            }
            let lightAttr = try buildInlineAttributed(isDark: false)
            let darkAttr = try buildInlineAttributed(isDark: true)
            textView = AnyView(
                Color.clear.dark { _, isDark in
                    Text(isDark ? darkAttr : lightAttr)
                })
        } else if classes.contains("capitalize") {
            textView = AnyView(TW.capitalize(textStr))
        } else {
            textView =
                hasWMin
                ? AnyView(Text(textStr).wMin(AttributedString(textStr), overflowWrap: overflowWrap))
                : AnyView(Text(textStr))
        }
        // FontFeatures and FontStretch read @Environment(\.font), so they must be
        // applied inside (before) .text(...) / .font(...).
        for cls in classes {
            switch cls {
            case "tabular-nums": textView = AnyView(textView.tabularNums())
            case "slashed-zero": textView = AnyView(textView.slashedZero())
            case "oldstyle-nums": textView = AnyView(textView.oldstyleNums())
            case "diagonal-fractions": textView = AnyView(textView.diagonalFractions())
            case "font-stretch-condensed": textView = AnyView(textView.fontStretch(.condensed))
            case "font-stretch-normal": textView = AnyView(textView.fontStretch(.normal))
            case "font-stretch-expanded": textView = AnyView(textView.fontStretch(.expanded))
            default: break
            }
        }
        textView = applyTypographyFontModifiers(textView, classes: classes)
        for cls in classes {
            switch cls {
            case "leading-none": textView = AnyView(textView.leading(.none))
            case "leading-tight": textView = AnyView(textView.leading(.tight))
            case "leading-snug": textView = AnyView(textView.leading(.snug))
            case "leading-normal": textView = AnyView(textView.leading(.normal))
            case "leading-relaxed": textView = AnyView(textView.leading(.relaxed))
            case "leading-loose": textView = AnyView(textView.leading(.loose))
            case "underline": textView = AnyView(textView.underlineText())
            case "line-through": textView = AnyView(textView.lineThrough())
            case "uppercase": textView = AnyView(textView.uppercase())
            case "lowercase": textView = AnyView(textView.lowercase())
            case "normal-case": textView = AnyView(textView.normalCase())
            case "truncate": textView = AnyView(textView.truncate())
            case "text-shadow-none": textView = AnyView(textView.textShadowNone())
            case "text-shadow-2xs":
                textView = AnyView(
                    textView.textShadow([
                        TW.TextShadow(color: .black.opacity(0.15), blur: 0, x: 0, y: 1)
                    ]))
            case "text-shadow-xs":
                textView = AnyView(
                    textView.textShadow([
                        TW.TextShadow(color: .black.opacity(0.2), blur: 1, x: 0, y: 1)
                    ]))
            case "text-shadow-sm":
                textView = AnyView(
                    textView.textShadow([
                        TW.TextShadow(color: .black.opacity(0.075), blur: 0, x: 0, y: 1),
                        TW.TextShadow(color: .black.opacity(0.075), blur: 1, x: 0, y: 1),
                        TW.TextShadow(color: .black.opacity(0.075), blur: 2, x: 0, y: 2),
                    ]))
            case "text-shadow-md":
                textView = AnyView(
                    textView.textShadow([
                        TW.TextShadow(color: .black.opacity(0.1), blur: 1, x: 0, y: 1),
                        TW.TextShadow(color: .black.opacity(0.1), blur: 2, x: 0, y: 2),
                        TW.TextShadow(color: .black.opacity(0.1), blur: 4, x: 0, y: 4),
                    ]))
            case "text-shadow-lg":
                textView = AnyView(
                    textView.textShadow([
                        TW.TextShadow(color: .black.opacity(0.1), blur: 2, x: 0, y: 1),
                        TW.TextShadow(color: .black.opacity(0.1), blur: 2, x: 0, y: 3),
                        TW.TextShadow(color: .black.opacity(0.1), blur: 8, x: 0, y: 4),
                    ]))
            default:
                if cls.hasPrefix("line-clamp-"), let n = Int(cls.dropFirst(11)), n > 0 {
                    textView = AnyView(textView.lineClamp(n))
                } else if cls.hasPrefix("leading-"), let n = Double(cls.dropFirst(8)) {
                    textView = AnyView(textView.leading(n))
                }
            }
        }
        return applyOps(textView, ops[...])
    } else if let variantCls = classes.first(where: { $0.hasSuffix(":flex") }) {
        let builtChildren = try children.enumerated().map { idx, child in
            try buildNode(
                child, theme: theme, twTheme: twTheme, viewport: viewport,
                divide: childDivide.map { ($0, idx, children.count) },
                space: childSpace.map { ($0, idx, children.count) },
                parentPerspective: ownPerspective,
                siblingIndex: idx,
                siblingCount: children.count
            )
        }
        let wrapped = wrapVariantFlex(
            variantClass: variantCls, index: siblingIndex, count: siblingCount, theme: theme, children: builtChildren)
        return applyOps(wrapped, ops[...])
    } else if children.isEmpty {
        let hasBgCurrent = (node.classes ?? []).contains("bg-current")
        if hasBgCurrent {
            return applyOps(Rectangle().fill(.foreground), ops[...])
        }
        let hasAspect = ops.contains {
            if case .aspect = $0 { return true }
            return false
        }
        if hasAspect {
            return applyOps(Color.clear, ops[...])
        }
        return applyOps(Color.clear.frame(width: 0, height: 0), ops[...])
    } else {
        let fixedChildren = children.filter { ($0.classes ?? []).contains("fixed") }
        let flowChildren = children.filter { !($0.classes ?? []).contains("fixed") }
        let hasAbsoluteChild = flowChildren.contains { ($0.classes ?? []).contains("absolute") }
        var result: AnyView
        if flowChildren.isEmpty {
            result = applyOps(Color.clear.frame(width: 0, height: 0), ops[...])
        } else if hasAbsoluteChild {
            // TailwindSwiftUI's .absolute(...) communicates via TWAbsoluteKey (LayoutValueKey),
            // which is read by TWFlex and TWGridLayout (SwiftUI's built-in VStack ignores custom LayoutValueKeys).
            let builtChildren = try flowChildren.enumerated().map { idx, child in
                try buildNode(
                    child, theme: theme, twTheme: twTheme, viewport: viewport,
                    divide: childDivide.map { ($0, idx, flowChildren.count) },
                    space: childSpace.map { ($0, idx, flowChildren.count) },
                    parentPerspective: ownPerspective,
                    siblingIndex: idx,
                    siblingCount: flowChildren.count
                )
            }
            let flexContainer = TWFlex(direction: .column, items: .stretch) {
                ForEach(Array(builtChildren.enumerated()), id: \.offset) { _, child in
                    child
                }
            }
            result = applyOps(flexContainer, ops[...])
        } else if flowChildren.count == 1 {
            let child = try buildNode(
                flowChildren[0], theme: theme, twTheme: twTheme, viewport: viewport,
                divide: childDivide.map { ($0, 0, 1) },
                space: childSpace.map { ($0, 0, 1) },
                parentPerspective: ownPerspective,
                siblingIndex: 0,
                siblingCount: 1
            )
            result = applyOps(child, ops[...])
        } else {
            let builtChildren = try flowChildren.enumerated().map { idx, child in
                try buildNode(
                    child, theme: theme, twTheme: twTheme, viewport: viewport,
                    divide: childDivide.map { ($0, idx, flowChildren.count) },
                    space: childSpace.map { ($0, idx, flowChildren.count) },
                    parentPerspective: ownPerspective,
                    siblingIndex: idx,
                    siblingCount: flowChildren.count
                )
            }
            let stack = VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(builtChildren.enumerated()), id: \.offset) { _, child in
                    child
                }
            }
            result = applyOps(stack, ops[...])
        }
        for fixedChild in fixedChildren {
            var fPos = PositionSpec()
            for fCls in fixedChild.classes ?? [] {
                _ = try applyInsetClass(fCls, to: &fPos, theme: theme, twTheme: twTheme)
            }
            let fixedView = try buildNode(
                fixedChild, theme: theme, twTheme: twTheme, viewport: viewport, parentPerspective: ownPerspective)
            result = AnyView(
                result.fixed(
                    top: fPos.top, right: fPos.right, bottom: fPos.bottom, left: fPos.left, start: fPos.start,
                    end: fPos.end
                ) {
                    fixedView
                })
        }
        return result
    }
}

private struct VisualParityShape: Shape {
    let kind: String

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if kind == "circle" {
            let r = min(rect.width, rect.height) / 2 - 8
            path.addEllipse(in: CGRect(x: rect.midX - r, y: rect.midY - r, width: r * 2, height: r * 2))
        } else if kind == "even-odd-rings" {
            path.addRect(CGRect(x: 8, y: 8, width: rect.width - 16, height: rect.height - 16))
            path.addRect(CGRect(x: 20, y: 20, width: rect.width - 40, height: rect.height - 40))
        } else {
            path.addRect(CGRect(x: 8, y: 8, width: rect.width - 16, height: rect.height - 16))
        }
        return path
    }
}

private func isImageObjectClass(_ cls: String) -> Bool {
    switch cls {
    case "object-contain", "object-cover", "object-fill", "object-none", "object-scale-down",
        "object-center", "object-top", "object-bottom", "object-left", "object-right",
        "object-top-left", "object-top-right", "object-bottom-left", "object-bottom-right",
        "object-left-top", "object-right-top", "object-left-bottom", "object-right-bottom":
        return true
    default:
        return false
    }
}

private func makeTestImage(_ name: String) throws -> Image {
    guard name == "quadrant-2x1" else {
        throw VisualRenderError(message: "Unsupported test image: \(name)")
    }
    let width = 192
    let height = 96
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let (r, g, b): (UInt8, UInt8, UInt8)
            if y < 48 {
                (r, g, b) = x < 96 ? (0x4f, 0x46, 0xe5) : (0xf4, 0x3f, 0x5e)
            } else {
                (r, g, b) = x < 96 ? (0x10, 0xb9, 0x81) : (0xf5, 0x9e, 0x0b)
            }
            let idx = (y * width + x) * 4
            bytes[idx] = r
            bytes[idx + 1] = g
            bytes[idx + 2] = b
            bytes[idx + 3] = 255
        }
    }
    guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
        let provider = CGDataProvider(data: Data(bytes) as CFData),
        let cgImage = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: srgb,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    else {
        throw VisualRenderError(message: "Failed to build test CGImage: \(name)")
    }
    return Image(decorative: cgImage, scale: 1)
}

private enum ComparisonOutcome: Sendable {
    case pass
    case fail(String)
}

private struct ComparisonTaskResult: Sendable {
    let bytes: Int
    let outcome: ComparisonOutcome
}

private final class BrowserRefCache: @unchecked Sendable {
    private final class Node {
        let key: String
        let image: RGBAImage
        let bytes: Int
        var prev: Node?
        var next: Node?

        init(key: String, image: RGBAImage, bytes: Int) {
            self.key = key
            self.image = image
            self.bytes = bytes
        }
    }

    private let lock = NSLock()
    private var entries: [String: Node] = [:]
    private var head: Node?
    private var tail: Node?
    private var currentBytes = 0
    private let maxBytes = 32 * 1024 * 1024
    private let maxEntryBytes = 2 * 1024 * 1024

    private func moveToHead(_ node: Node) {
        guard head !== node else { return }
        removeNode(node)
        insertAtHead(node)
    }

    private func insertAtHead(_ node: Node) {
        node.prev = nil
        node.next = head
        head?.prev = node
        head = node
        if tail == nil { tail = node }
    }

    private func removeNode(_ node: Node) {
        let prev = node.prev
        let next = node.next
        if let prev { prev.next = next } else { head = next }
        if let next { next.prev = prev } else { tail = prev }
        node.prev = nil
        node.next = nil
    }

    func load(key: String, url: URL) throws -> RGBAImage {
        lock.lock()
        if let node = entries[key] {
            moveToHead(node)
            let image = node.image
            lock.unlock()
            return image
        }
        lock.unlock()

        let decoded = try loadPNGAsRGBA(url)
        let entryBytes = decoded.bytes.count
        guard entryBytes <= maxEntryBytes else {
            return decoded
        }

        lock.lock()
        if let existing = entries[key] {
            moveToHead(existing)
            let image = existing.image
            lock.unlock()
            return image
        }
        while currentBytes + entryBytes > maxBytes, let oldest = tail {
            removeNode(oldest)
            entries.removeValue(forKey: oldest.key)
            currentBytes -= oldest.bytes
        }
        let node = Node(key: key, image: decoded, bytes: entryBytes)
        insertAtHead(node)
        entries[key] = node
        currentBytes += entryBytes
        lock.unlock()
        return decoded
    }
}

private func compareCaseInBackground(
    caseId: String,
    refKey: String,
    browserPNG: URL,
    nativeRGBA: RGBAImage,
    isRTL: Bool,
    maxAeRatio: Double,
    rawDashRects: [[Int]]?,
    failureDir: URL,
    refCache: BrowserRefCache
) throws -> ComparisonOutcome {
    let browserRGBA = try refCache.load(key: refKey, url: browserPNG)
    let dashRects: [[Int]]? = rawDashRects.map { rects in
        if isRTL {
            let w = browserRGBA.width
            return rects.map { r in r.count == 4 ? [w - r[2], r[1], w - r[0], r[3]] : r }
        }
        return rects
    }
    switch compareRGBAImages(
        browser: browserRGBA,
        native: nativeRGBA,
        maxAeRatio: maxAeRatio,
        uaDashBandRects: dashRects
    ) {
    case .pass:
        return .pass
    case .fail(let reason):
        try? FileManager.default.createDirectory(at: failureDir, withIntermediateDirectories: true)
        writeRGBAPNG(nativeRGBA, to: failureDir.appendingPathComponent("\(caseId)-native.png"))
        try? writeDiffPNG(
            browser: browserRGBA, native: nativeRGBA,
            to: failureDir.appendingPathComponent("\(caseId)-diff.png"))
        return .fail("MISMATCH \(caseId): \(reason) (artifacts in \(failureDir.path))")
    }
}
