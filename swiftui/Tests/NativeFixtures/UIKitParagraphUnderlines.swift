// Link against the actual UIKit build of the swiftui module.
import UIKit
import SwiftUI
import Synchronization
import Darwin
@testable import swiftui

private func check(_ value: Bool, _ message: String) {
    if !value { print("FAIL", message); exit(1) }
}

private final class BodyLayoutManager: NSLayoutManager {
    var callbacks: [String] = []

    override func drawUnderline(forGlyphRange glyphs: NSRange, underlineType type: NSUnderlineStyle,
        baselineOffset: CGFloat, lineFragmentRect rect: CGRect, lineFragmentGlyphRange line: NSRange,
        containerOrigin origin: CGPoint) {
        callbacks.append("glyphs=\(glyphs) type=\(type.rawValue) baseline=\(baselineOffset) rect=\(rect) row=\(line) origin=\(origin)")
    }
}

private final class Provider: NSTextAttachmentViewProvider {
    static let count = Mutex(0)
    override init(textAttachment: NSTextAttachment, parentView: UIView?, textLayoutManager: NSTextLayoutManager?,
        location: any NSTextLocation) {
        Self.count.withLock { $0 += 1 }
        super.init(textAttachment: textAttachment, parentView: parentView, textLayoutManager: textLayoutManager, location: location)
    }
}

@MainActor private func pixels(_ draw: () -> Void) -> [UInt8] {
    let width = 420, height = 420
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(UIColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.translateBy(x: 24, y: CGFloat(height) - 24)
    context.scaleBy(x: 1, y: -1)
    UIGraphicsPushContext(context)
    draw()
    UIGraphicsPopContext()
    return Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
}

@MainActor private func nativeView(_ source: NSAttributedString) -> TWNativeParagraphUIKitView {
    let plan = twNativeParagraphPlan(source, proposal: ProposedViewSize(width: 240, height: nil), count: 1,
        preferredWidth: nil, gap: 0, fill: .auto)
    let view = TWNativeParagraphUIKitView(frame: CGRect(x: 0, y: 0, width: 240, height: 360))
    view.update(source: source, plan: plan, gap: 0, rightToLeft: false, displayScale: 1)
    check(view.containers.count == 1, "production view has its original column")
    view.selectedTextRange = view.textRange(from: view.endOfDocument, to: view.endOfDocument)
    return view
}

@MainActor private func oracle(_ source: NSAttributedString, origin: CGPoint) -> [UInt8] {
    let view = UITextView(usingTextLayoutManager: true)
    view.frame = CGRect(x: 0, y: 0, width: 240, height: 360)
    view.textContainerInset = .zero
    view.textContainer.widthTracksTextView = false
    view.textContainer.heightTracksTextView = false
    view.textContainer.lineFragmentPadding = 0
    view.textContainer.size = CGSize(width: 240, height: CGFloat.greatestFiniteMagnitude)
    view.font = source.attribute(.font, at: source.length - 1, effectiveRange: nil) as? UIFont
    view.attributedText = source
    view.typingAttributes = source.attributes(at: source.length - 1, effectiveRange: nil)
    view.layoutIfNeeded()
    let manager = view.textLayoutManager!, content = manager.textContentManager!
    manager.ensureLayout(for: content.documentRange)
    let bitmap = pixels {
        let context = UIGraphicsGetCurrentContext()!
        context.translateBy(x: origin.x, y: origin.y)
        manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
            check(fragment.textAttachmentViewProviders.isEmpty, "independent decoration has no live providers")
            fragment.draw(at: fragment.layoutFragmentFrame.origin, in: context)
            return true
        }
    }
    return withExtendedLifetime(view) { bitmap }
}

@MainActor private func bodyReference(_ original: TWNativeParagraphUIKitView) -> (pixels: [UInt8], rows: [String], callbacks: [String]) {
    let storage = NSTextStorage(attributedString: original.storage), manager = BodyLayoutManager()
    let container = TWUIKitParagraphTextContainer(size: .zero)
    let geometry = original.manager.nativeLineGeometry!
    container.lineFragmentPadding = 0
    container.configure(width: original.plan.columnWidth, height: original.plan.columnHeights[0], geometry: geometry)
    storage.addLayoutManager(manager); manager.addTextContainer(container); manager.delegate = geometry
    manager.ensureLayout(for: container)
    _ = twNativeParagraphInkBounds(manager: manager, container: container)
    check(storage.isEqual(to: original.storage), "body reference starts with identical native attributes")
    let glyphs = manager.glyphRange(for: container), origin = original.origins[0]
    let bitmap = pixels {
        manager.drawBackground(forGlyphRange: glyphs, at: origin)
        manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }
    return (bitmap, rowDescription(manager, container: container), manager.callbacks)
}

@MainActor private func rowDescription(_ manager: NSLayoutManager, container: NSTextContainer) -> [String] {
    var rows: [String] = []
    manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) { rect, used, _, glyphs, _ in
        let characters = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let positions = (glyphs.location..<NSMaxRange(glyphs)).map { manager.location(forGlyphAt: $0) }
        rows.append("glyphs=\(glyphs) characters=\(characters) rect=\(rect) used=\(used) positions=\(positions)")
    }
    return rows
}

private func describePixels(_ lhs: [UInt8], _ rhs: [UInt8], label: String, outside mask: [UInt8]? = nil) {
    let offsets = stride(from: 0, to: lhs.count, by: 4).filter { offset in
        let p = offset..<(offset + 4)
        return (mask?[p].allSatisfy { $0 == 255 } ?? true) && !lhs[p].elementsEqual(rhs[p])
    }
    let xs = offsets.map { $0 / 4 % 420 }, ys = offsets.map { $0 / 4 / 420 }
    print("UIKIT_PIXEL_DIFF", label, "pixels", offsets.count, "bounds", xs.min() as Any, ys.min() as Any, xs.max() as Any, ys.max() as Any)
    for offset in offsets.prefix(12) {
        let p = offset..<(offset + 4)
        print("UIKIT_PIXEL_SAMPLE", label, offset / 4 % 420, offset / 4 / 420, Array(lhs[p]), Array(rhs[p]))
    }
}

@MainActor private func diagnose(_ original: TWNativeParagraphUIKitView, decoration: TWNativeParagraphUIKitView,
    actual: [UInt8], expected: [UInt8], actualBody: [UInt8], body: (pixels: [UInt8], rows: [String], callbacks: [String])) {
    let container = decoration.containers[0], manager = decoration.manager, origin = decoration.origins[0]
    let glyphs = manager.glyphRange(for: container)
    let legacy = pixels {
        manager.drawBackground(forGlyphRange: glyphs, at: origin)
        manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }
    let rawBody = pixels {
        let manager = original.manager, origin = original.origins[0]
        let glyphs = manager.glyphRange(for: original.containers[0])
        manager.drawBackground(forGlyphRange: glyphs, at: origin)
        manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }
    print("UIKIT_LEGACY_PARITY", "isolatedEqualsActual", legacy == actual, "bodyEqualsActual", rawBody == actualBody,
        "origin", origin, "size", container.size, "padding", container.lineFragmentPadding,
        "exclusions", container.exclusionPaths.count, "glyphs", glyphs)
    print("UIKIT_NATIVE_ROWS", rowDescription(original.manager, container: original.containers[0]))
    print("UIKIT_REFERENCE_ROWS", body.rows)
    print("UIKIT_REFERENCE_CALLBACKS", body.callbacks)
    print("UIKIT_MEASURED_ROWS", manager.nativeLineGeometry?.lines.map { "\($0.characters)/\($0.height)/\($0.baseline)/\($0.modern)" } as Any)
    decoration.storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: decoration.storage.length)) { value, range, _ in
        guard let attachment = value as? NSTextAttachment else { return }
        print("UIKIT_ATTACHMENT", range, "class", type(of: attachment), "standardClass", type(of: NSTextAttachment()),
            "allowsView", attachment.allowsTextAttachmentView, "usesView", attachment.usesTextAttachmentView,
            "bounds", attachment.bounds, "imageSize", attachment.image?.size as Any,
            "type", attachment.fileType as Any, "contents", attachment.contents?.count as Any)
    }
    let helper = TWUIKitParagraphUnderlines()
    let direct = pixels {
        helper.begin(manager: manager, glyphs: glyphs, selection: nil)
        defer { helper.end() }
        manager.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, line, _ in
            let row = manager.characterRange(forGlyphRange: line, actualGlyphRange: nil)
            let result = helper.draw(glyphs: NSRange(location: line.location, length: 1), line: line, rect: rect, origin: origin)
            print("UIKIT_DIRECT_ROW", row, "handled", result)
        }
    }
    describePixels(actual, expected, label: "product-to-oracle")
    describePixels(actual, legacy, label: "product-to-legacy")
    describePixels(direct, expected, label: "helper-to-oracle")
    describePixels(actualBody, body.pixels, label: "product-body", outside: expected)
    describePixels(rawBody, body.pixels, label: "legacy-body", outside: legacy)
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("tw-uikit-underline-first-failure", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for (name, rgba) in [("actual", actual), ("expected", expected), ("legacy", legacy), ("helper", direct),
                         ("actual-body", actualBody), ("native-body", body.pixels), ("legacy-body", rawBody)] {
        try? Data(rgba).write(to: directory.appendingPathComponent("\(name).rgba"), options: .atomic)
    }
    print("UIKIT_PIXEL_ARTIFACTS", directory.path)
}

@main @MainActor private final class UnderlineApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        setbuf(stdout, nil)
        DispatchQueue.global().asyncAfter(deadline: .now() + 120) { print("FAIL watchdog"); exit(2) }
        Task { @MainActor in self.run() }
        return true
    }

    func run() {
        let controller = UIViewController(); controller.loadViewIfNeeded()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        self.window = window; window.rootViewController = controller
        let editor = UITextView(usingTextLayoutManager: true)
        editor.frame = CGRect(x: 0, y: 0, width: 240, height: 160)
        editor.text = "original"; controller.view.addSubview(editor); window.makeKeyAndVisible()
        check(editor.becomeFirstResponder(), "original native editor focus positive")
        editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0))
        let editorLayout = editor.textLayoutManager, editorText = editor.attributedText.copy() as! NSAttributedString
        let editorSelection = editor.selectedRange
        func marked() -> NSRange? {
            editor.markedTextRange.map { NSRange(location: editor.offset(from: editor.beginningOfDocument, to: $0.start),
                length: editor.offset(from: $0.start, to: $0.end)) }
        }
        let editorMarked = marked()
        check(editorLayout != nil && editorMarked != nil, "original native marked input positive")
        let provider = providerPositive()
        let providerCount = Provider.count.withLock { $0 }
        let resolver = TWEditorParagraphResolver()
        var cases = 0
        for pointSize: CGFloat in [24, 60] {
            let font = UIFont.systemFont(ofSize: pointSize)
            for height: AttributedString.LineHeight in [.exact(points: 0), .multiple(factor: 0.5)] {
                let paragraph = resolver.resolve(.default, font: font, height: height)!
                for size in [CGSize(width: 19, height: 17), CGSize(width: 37, height: 29)] {
                    for style: NSUnderlineStyle in [.single, .double, .thick, [.single, .patternDash], [.single, .byWord]] {
                        let attachment = NSTextAttachment(), image = makeImage(size, color: .magenta)
                        attachment.image = image
                        let declared = NSMutableAttributedString(string: "one two\nthird\nfour 😀 ")
                        declared.append(NSAttributedString(attachment: attachment))
                        let whole = NSRange(location: 0, length: declared.length)
                        declared.addAttributes([.underlineStyle: style.rawValue, .underlineColor: UIColor.red], range: whole)
                        declared.addAttribute(.link, value: "https://example.invalid", range: NSRange(location: 0, length: 3))
                        let source = twNativeParagraphSource(declared, font: font, foreground: .blue,
                            paragraph: paragraph, modernLineHeight: true)
                        let original = nativeView(source)
                        let fixed = NSAttributedString(attributedString: original.storage)
                        let selection = original.selectedTextRange
                        let nativeBody = bodyReference(original)
                        let actualBody = pixels { original.draw(original.bounds) }

                        let isolated = NSMutableAttributedString(attributedString: source)
                        isolated.addAttribute(.foregroundColor, value: UIColor.clear, range: whole)
                        let blank = NSTextAttachment()
                        blank.image = makeImage(size, color: .clear)
                        isolated.addAttribute(.attachment, value: blank, range: NSRange(location: source.length - 1, length: 1))
                        let decoration = nativeView(isolated)
                        let actual = pixels { decoration.draw(decoration.bounds) }
                        let reference = NSMutableAttributedString(attributedString: isolated)
                        reference.removeAttribute(.link, range: whole)
                        let expected = oracle(reference, origin: decoration.origins[0])
                        let difference = zip(actual, expected).filter { $0 != $1 }.count
                        let red = stride(from: 0, to: expected.count, by: 4).filter { index in
                            expected[index] > 180 && expected[index + 1] < 180 && expected[index + 2] < 180
                        }.count
                        let sameBody = stride(from: 0, to: expected.count, by: 4).allSatisfy { offset in
                            let pixel = offset..<(offset + 4)
                            return expected[pixel].contains { $0 != 255 } || actualBody[pixel].elementsEqual(nativeBody.pixels[pixel])
                        }
                        print("UIKIT_UNDERLINE", cases, pointSize, height, size, style.rawValue,
                            "red", red, "differentChannels", difference, "sameBody", sameBody)
                        if difference != 0 || !sameBody {
                            diagnose(original, decoration: decoration, actual: actual, expected: expected,
                                actualBody: actualBody, body: nativeBody)
                        }
                        check(red > 0 && difference == 0 && sameBody && actualBody != nativeBody.pixels,
                            "production UIView draw matches modern underline and original native body")
                        check(original.storage.isEqual(to: fixed) && original.manager.textStorage === original.storage
                            && original.selectedTextRange === selection && attachment.image === image,
                            "original source, selection and attachment stay intact")
                        check(Provider.count.withLock { $0 } == providerCount, "no provider replay in decoration")
                        cases += 1
                    }
                }
            }
        }
        check(window.isKeyWindow && editor.isFirstResponder && editor.textLayoutManager === editorLayout
            && editor.attributedText.isEqual(to: editorText) && editor.selectedRange == editorSelection
            && marked() == editorMarked, "original native editor preserves engine and marked input")
        withExtendedLifetime(provider) {}
        print("UIKIT_UNDERLINE_PASS", cases)
        window.isHidden = true; self.window = nil; exit(0)
    }

    func makeImage(_ size: CGSize, color: UIColor) -> UIImage {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.setFillColor(color.cgColor)
            context.cgContext.fill(CGRect(origin: .zero, size: size))
        }
    }

    func providerPositive() -> (UITextView, NSTextAttachmentViewProvider) {
        NSTextAttachment.registerViewProviderClass(Provider.self, forFileType: "public.png")
        let data = makeImage(CGSize(width: 19, height: 17), color: .magenta).pngData()!
        let attachment = NSTextAttachment(data: data, ofType: "public.png")
        let owner = UITextView(usingTextLayoutManager: true)
        owner.attributedText = NSAttributedString(attachment: attachment)
        let manager = owner.textLayoutManager!, content = manager.textContentManager!
        let before = Provider.count.withLock { $0 }
        manager.ensureLayout(for: content.documentRange)
        let provider = attachment.viewProvider(for: owner, location: content.documentRange.location, textContainer: owner.textContainer)
        check(provider != nil && Provider.count.withLock { $0 } > before, "native provider callback positive")
        return (owner, provider!)
    }
}
