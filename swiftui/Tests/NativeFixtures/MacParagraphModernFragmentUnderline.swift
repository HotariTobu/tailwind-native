// Standalone native NoWindow fixture. Link against the actual built swiftui module.
import AppKit
import SwiftUI
import Darwin
import Synchronization
@testable import swiftui

@MainActor private func pixels(_ draw: () -> Void) -> [UInt8] {
    let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600, pixelsHigh: 600,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 2400, bitsPerPixel: 32)!
    let backing = NSGraphicsContext(bitmapImageRep: image)!
    let context = NSGraphicsContext(cgContext: backing.cgContext, flipped: true)
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = context
    NSColor.white.setFill(); CGRect(x: 0, y: 0, width: 600, height: 600).fill()
    context.cgContext.translateBy(x: 40, y: 560); context.cgContext.scaleBy(x: 1, y: -1)
    draw(); context.flushGraphics(); NSGraphicsContext.restoreGraphicsState()
    return Array(UnsafeBufferPointer(start: image.bitmapData!, count: 1_440_000))
}
private func require(_ value: Bool, _ message: String) {
    if !value { print("FAIL", message); exit(1) }
}

private struct EffectiveSourceSnapshot {
    let text: String
    let attributes: [NSDictionary]
    let attachments: [ObjectIdentifier?]

    init(_ source: NSAttributedString) {
        text = source.string
        attributes = (0..<source.length).map { index in
            var values: [String: Any] = [:]
            for (key, value) in source.attributes(at: index, effectiveRange: nil) where key != .attachment {
                guard let copyable = value as? NSCopying else { fatalError("uncopyable fixture attribute \(key.rawValue)") }
                values[key.rawValue] = copyable.copy(with: nil)
            }
            return NSDictionary(dictionary: values)
        }
        attachments = (0..<source.length).map { index in
            (source.attribute(.attachment, at: index, effectiveRange: nil) as? NSTextAttachment).map(ObjectIdentifier.init)
        }
    }

    func differences(from other: Self, ignoringFontIn range: NSRange? = nil) -> [String] {
        guard text == other.text, attributes.count == other.attributes.count else { return ["text or length differs"] }
        return attributes.indices.flatMap { index -> [String] in
            let left = attributes[index], right = other.attributes[index]
            let keys = Set(left.allKeys.compactMap { $0 as? String }).union(right.allKeys.compactMap { $0 as? String })
            return keys.sorted().compactMap { key in
                if key == NSAttributedString.Key.font.rawValue, let range, NSLocationInRange(index, range) { return nil }
                let lhs = left[key], rhs = right[key]
                if let object = lhs as? NSObject, object.isEqual(rhs) { return nil }
                if lhs == nil && rhs == nil { return nil }
                return "\(index):\(key):\(String(describing: lhs)) → \(String(describing: rhs))"
            }
        }
    }
}

private final class Provider: NSTextAttachmentViewProvider {
    static let count = Mutex(0)
    override init(textAttachment: NSTextAttachment, parentView: NSView?, textLayoutManager: NSTextLayoutManager?, location: any NSTextLocation) {
        Self.count.withLock { $0 += 1 }
        super.init(textAttachment: textAttachment, parentView: parentView, textLayoutManager: textLayoutManager, location: location)
    }
}
private final class BodyReferenceLayoutManager: TWNativeParagraphLayoutManager {
    override func drawUnderline(forGlyphRange glyphs: NSRange, underlineType type: NSUnderlineStyle,
        baselineOffset: CGFloat, lineFragmentRect rect: NSRect, lineFragmentGlyphRange line: NSRange,
        containerOrigin origin: NSPoint) {}
}

@MainActor private final class LinkedText {
    let manager: TWNativeParagraphLayoutManager
    let storage = NSTextStorage()
    let box = NSTextContainer(size: CGSize(width: 240, height: 1000))
    let geometry = TWNativeParagraphLineGeometry()
    let owner: NSTextView
    let glyphs: NSRange

    init(_ source: NSAttributedString, manager: TWNativeParagraphLayoutManager = TWNativeParagraphLayoutManager(),
        linkTextAttributes: [NSAttributedString.Key: Any]? = nil) {
        self.manager = manager
        storage.addLayoutManager(manager); manager.addTextContainer(box)
        owner = NSTextView(frame: CGRect(x: 0, y: 0, width: 240, height: 400), textContainer: box)
        owner.textContainerInset = .zero; owner.isEditable = false
        if let linkTextAttributes { owner.linkTextAttributes = linkTextAttributes }
        box.widthTracksTextView = false; box.heightTracksTextView = false
        box.size = CGSize(width: 240, height: 1000); box.lineFragmentPadding = 0
        storage.setAttributedString(source)
        owner.setSelectedRange(NSRange(location: source.length, length: 0))
        geometry.prepare(source: storage, storage: storage, width: 240, padding: 0)
        manager.nativeLineGeometry = geometry; manager.delegate = geometry
        manager.typesetter = TWNativeParagraphTypesetter(geometry: geometry)
        manager.ensureLayout(for: box)
        glyphs = manager.glyphRange(for: box)
        require(glyphs.length > 0 && geometry.unmatchedLines.isEmpty, "original canonical native rows")
        for glyph in glyphs.location..<NSMaxRange(glyphs) {
            manager.setDrawsOutsideLineFragment(true, forGlyphAt: glyph)
        }
    }

    func raster() -> [UInt8] {
        pixels { manager.drawGlyphs(forGlyphRange: glyphs, at: .zero) }
    }
}

@main @MainActor private struct NativeUnderlineFixture {
    static func main() {
        setbuf(stdout, nil)
        let app = NSApplication.shared; _ = app.setActivationPolicy(.prohibited)
        let positive = providerPositive()
        let providerCount = Provider.count.withLock { $0 }
        var cases = 0
        for size: CGFloat in [24, 60] {
            let font = NSFont.systemFont(ofSize: size)
            for height: AttributedString.LineHeight in [.exact(points: 0), .multiple(factor: 0.5)] {
                let paragraph = TWEditorParagraphResolver().resolve(.default, font: font, height: height)!
                let image = NSImage(size: CGSize(width: 19, height: 17), flipped: false) { rect in
                    NSColor.magenta.setFill(); rect.fill(); return true
                }
                let attachment = NSTextAttachment(), cell = NSTextAttachmentCell(imageCell: image)
                attachment.attachmentCell = cell
                for imageSize in [CGSize(width: 19, height: 17), CGSize(width: 37, height: 29)] {
                    image.size = imageSize
                    for style: NSUnderlineStyle in [.single, .double, .thick, [.single, .patternDash], [.single, .byWord]] {
                        let declared = NSMutableAttributedString(string: "one two\nthird\nfour 😀 ")
                        declared.append(NSAttributedString(attachment: attachment))
                        let whole = NSRange(location: 0, length: declared.length)
                        declared.addAttributes([.underlineStyle: style.rawValue, .underlineColor: NSColor.red], range: whole)
                        declared.addAttribute(.link, value: "https://example.invalid", range: NSRange(location: 0, length: 3))
                        let source = twNativeParagraphSource(declared, font: font, foreground: .blue,
                            paragraph: paragraph, modernLineHeight: true)
                        let declaredSnapshot = EffectiveSourceSnapshot(source)
                        let original = LinkedText(source)
                        let fixed = EffectiveSourceSnapshot(original.storage)
                        let selection = original.owner.selectedRanges

                        // The independent body reference keeps the original attributes and
                        // suppresses only the native underline paint callback.
                        let body = LinkedText(source, manager: BodyReferenceLayoutManager())
                        let reference = EffectiveSourceSnapshot(body.storage)
                        require(fixed.differences(from: reference).isEmpty && fixed.attachments == reference.attachments,
                            "independent body reference has the same fixed source and original attachment")
                        let bodyPixels = body.raster()
                        let actualBody = original.raster()
                        require(body.raster() == bodyPixels, "independent glyph body stable before and after production paint")

                        // Isolate decoration through the same production glyph draw.
                        // An ordinary transparent image preserves the attachment's size.
                        let isolated = NSMutableAttributedString(attributedString: source)
                        isolated.addAttribute(.foregroundColor, value: NSColor.clear, range: whole)
                        let blank = NSTextAttachment()
                        blank.attachmentCell = NSTextAttachmentCell(imageCell: NSImage(size: imageSize,
                            flipped: false, drawingHandler: { _ in true }))
                        isolated.addAttribute(.attachment, value: blank, range: NSRange(location: source.length - 1, length: 1))
                        let decoration = LinkedText(isolated, linkTextAttributes: [.foregroundColor: NSColor.clear])
                        let actual = decoration.raster()

                        let oracleSource = NSMutableAttributedString(attributedString: isolated)
                        oracleSource.removeAttribute(.link, range: whole)
                        let oracle = NSTextView(usingTextLayoutManager: true)
                        oracle.font = font; oracle.defaultParagraphStyle = paragraph; oracle.textContainerInset = .zero
                        oracle.textContainer?.widthTracksTextView = false; oracle.textContainer?.heightTracksTextView = false
                        oracle.textContainer?.lineFragmentPadding = 0; oracle.textContainer?.size = CGSize(width: 240, height: 1000)
                        oracle.textStorage?.setAttributedString(oracleSource)
                        oracle.typingAttributes = oracleSource.attributes(at: source.length - 1, effectiveRange: nil)
                        let modern = oracle.textLayoutManager!, content = modern.textContentManager!
                        modern.ensureLayout(for: content.documentRange)
                        let expected = pixels {
                            modern.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
                                fragment.draw(at: fragment.layoutFragmentFrame.origin, in: NSGraphicsContext.current!.cgContext)
                                return true
                            }
                        }
                        let difference = zip(actual, expected).filter { $0 != $1 }.count
                        let red = stride(from: 0, to: expected.count, by: 4).filter { offset in
                            expected[offset] > 180 && expected[offset + 1] < 180 && expected[offset + 2] < 180
                        }.count
                        let bodyMismatches = stride(from: 0, to: expected.count, by: 4).filter { offset in
                            let pixel = offset..<(offset + 4)
                            return expected[pixel].allSatisfy { $0 == 255 } && !actualBody[pixel].elementsEqual(bodyPixels[pixel])
                        }
                        let bodyMatches = bodyMismatches.isEmpty
                        if !bodyMatches {
                            let coordinates = bodyMismatches.map { ($0 / 4 % 600, $0 / 4 / 600) }
                            print("BODY_DIFF_BOUNDS", coordinates.map { $0.0 }.min()!, coordinates.map { $0.1 }.min()!,
                                coordinates.map { $0.0 }.max()!, coordinates.map { $0.1 }.max()!, "pixels", bodyMismatches.count)
                            for offset in bodyMismatches.prefix(16) {
                                let pixel = offset..<(offset + 4)
                                print("BODY_DIFF_PIXEL", offset / 4 % 600, offset / 4 / 600,
                                    "reference", Array(bodyPixels[pixel]), "actual", Array(actualBody[pixel]),
                                    "oracleDecoration", Array(expected[pixel]))
                            }
                        }
                        print("ACTUAL_MODULE_UNDERLINE", cases, size, height, imageSize, style.rawValue,
                            "red", red, "differentChannels", difference, "originalGlyphs", bodyMatches)
                        require(red > 0 && difference == 0 && bodyMatches && bodyPixels != actualBody,
                            "production native glyph pass matches independent modern underline pixels")
                        let painted = EffectiveSourceSnapshot(original.storage)
                        require(fixed.differences(from: painted).isEmpty && fixed.attachments == painted.attachments
                            && original.owner.textStorage === original.storage && original.owner.layoutManager === original.manager
                            && original.owner.selectedRanges == selection && attachment.attachmentCell === cell
                            && cell.image === image && image.size == imageSize, "original source, selection and attachment preserved")
                        let emoji = (source.string as NSString).range(of: "😀")
                        require(declaredSnapshot.differences(from: fixed, ignoringFontIn: emoji).isEmpty
                            && declaredSnapshot.differences(from: EffectiveSourceSnapshot(source)).isEmpty,
                            "declared attributes unchanged and native emoji fallback retained")
                        require(Provider.count.withLock { $0 } == providerCount, "production underline paint does not create native providers")
                        cases += 1
                    }
                }
            }
        }
        runOriginalControlComposition()
        withExtendedLifetime(positive) {}
        require(!app.isActive && app.windows.allSatisfy { !$0.isVisible && !$0.isKeyWindow && !$0.isMainWindow }, "native fixture remains offscreen")
        print("ACTUAL_MODULE_MODERN_UNDERLINE_PASS", cases)
    }

    static func providerPositive() -> (NSTextView, NSTextAttachmentViewProvider) {
        NSTextAttachment.registerViewProviderClass(Provider.self, forFileType: "public.png")
        let image = NSImage(size: CGSize(width: 19, height: 17), flipped: false) { rect in
            NSColor.magenta.setFill(); rect.fill(); return true
        }
        let png = NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!
        let attachment = NSTextAttachment(data: png, ofType: "public.png")
        let owner = NSTextView(usingTextLayoutManager: true)
        owner.textStorage!.setAttributedString(NSAttributedString(attachment: attachment))
        let manager = owner.textLayoutManager!, content = manager.textContentManager!
        let before = Provider.count.withLock { $0 }
        manager.ensureLayout(for: content.documentRange)
        let provider = attachment.viewProvider(for: owner, location: content.documentRange.location, textContainer: owner.textContainer)
        require(provider != nil && Provider.count.withLock { $0 } > before, "independent native provider callback positive")
        return (owner, provider!)
    }
    static func runOriginalControlComposition() {
        let font = NSFont.systemFont(ofSize: 24)
        let paragraph = TWEditorParagraphResolver().resolve(.default, font: font, height: .exact(points: 0))!
        let source = twNativeParagraphSource(NSAttributedString(string: "before 日本語 after", attributes: [
            .underlineStyle: NSUnderlineStyle.single.rawValue, .underlineColor: NSColor.red]),
            font: font, foreground: .blue, paragraph: paragraph, modernLineHeight: true)
        let storage = NSTextStorage(attributedString: source), manager = TWNativeParagraphLayoutManager()
        let box = NSTextContainer(size: CGSize(width: 240, height: 1000))
        storage.addLayoutManager(manager); manager.addTextContainer(box)
        let owner = NSTextView(frame: CGRect(x: 0, y: 0, width: 240, height: 300), textContainer: box)
        owner.isEditable = true; owner.isSelectable = true; owner.textContainerInset = .zero
        box.widthTracksTextView = false; box.heightTracksTextView = false; box.lineFragmentPadding = 0
        box.size = CGSize(width: 240, height: 1000)
        let window = NSWindow(contentRect: owner.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = owner
        defer { window.close() }
        precondition(window.makeFirstResponder(owner), "original native responder positive")
        let baseline = NSTextView(usingTextLayoutManager: false)
        baseline.textStorage!.setAttributedString(source); baseline.isEditable = true
        let geometry = TWNativeParagraphLineGeometry()
        manager.nativeLineGeometry = geometry; manager.delegate = geometry
        manager.typesetter = TWNativeParagraphTypesetter(geometry: geometry)
        let replacing = NSRange(location: 7, length: 3)
        owner.setSelectedRange(replacing); baseline.setSelectedRange(replacing)
        owner.setMarkedText("仮入力", selectedRange: NSRange(location: 3, length: 0), replacementRange: replacing)
        baseline.setMarkedText("仮入力", selectedRange: NSRange(location: 3, length: 0), replacementRange: replacing)
        precondition(owner.hasMarkedText() && baseline.hasMarkedText(), "native marked input positive")
        precondition(owner.string == baseline.string && owner.markedRange() == baseline.markedRange()
            && owner.selectedRange() == baseline.selectedRange(), "native initial input parity")
        geometry.prepare(source: storage, storage: storage, width: 240, padding: 0)
        manager.ensureLayout(for: box)
        let snapshot = NSAttributedString(attributedString: storage)
        let marked = owner.markedRange(), selected = owner.selectedRanges
        _ = pixels { manager.drawGlyphs(forGlyphRange: manager.glyphRange(for: box), at: .zero) }
        precondition(storage.isEqual(to: snapshot) && owner.hasMarkedText() && owner.markedRange() == marked
            && owner.selectedRanges == selected && window.firstResponder === owner && owner.textStorage === storage
            && owner.layoutManager === manager, "native input/source/selection changed during product paint")
        for index in 0..<storage.length {
            precondition(storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont
                == snapshot.attribute(.font, at: index, effectiveRange: nil) as? NSFont, "native font changed")
        }
        owner.insertText("確定", replacementRange: NSRange(location: NSNotFound, length: 0))
        baseline.insertText("確定", replacementRange: NSRange(location: NSNotFound, length: 0))
        precondition(!owner.hasMarkedText() && !baseline.hasMarkedText() && owner.string == baseline.string
            && owner.selectedRange() == baseline.selectedRange() && window.firstResponder === owner, "native CJK commit parity")
        print("ACTUAL_MODULE_ORIGINAL_CONTROL_CJK_PASS",
            "marked", marked, "selection", selected, "committed", owner.string)
        withExtendedLifetime((baseline, geometry)) {}
    }

}
