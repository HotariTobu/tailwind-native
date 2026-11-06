#if os(macOS)
import AppKit

extension NSAttributedString.Key {
    static let twNativeModernLineHeight = NSAttributedString.Key("TailwindNativeModernLineHeight")
}

/// Read actual attributed-source metrics with the modern native engine while
/// retaining the linked TextKit 1 views used for native selection across columns.
final class TWNativeParagraphLineGeometry: NSObject, NSLayoutManagerDelegate {
    var linkSelection: TWNativeParagraphLinkSelection?
    func layoutManager(_ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any],
        forDrawingToScreen screen: Bool, atCharacterIndex character: Int,
        effectiveRange: NSRangePointer?) -> [NSAttributedString.Key: Any]? {
        twNativeParagraphLinkTemporaryAttributes(manager, attributes: attributes, drawingToScreen: screen,
                                                character: character, effectiveRange: effectiveRange, selection: linkSelection)
    }

    struct Line {
        let characters: NSRange
        let height: CGFloat
        let baseline: CGFloat
    }
    struct Mismatch {
        let linked: NSRange
        let modern: NSRange?
    }
    private var source: NSAttributedString?
    private var width: CGFloat = -1
    private struct PathElement: Equatable {
        let kind: UInt
        let points: [CGPoint]
    }
    private struct Exclusion: Equatable {
        let winding: Int
        let elements: [PathElement]
        init(_ path: NSBezierPath) {
            winding = Int(path.windingRule.rawValue)
            elements = (0..<path.elementCount).map { index in
                var points = [NSPoint](repeating: .zero, count: 3)
                let kind = points.withUnsafeMutableBufferPointer { path.element(at: index, associatedPoints: $0.baseAddress) }
                let count: Int
                switch kind {
                case .moveTo, .lineTo: count = 1
                case .cubicCurveTo: count = 3
                case .quadraticCurveTo: count = 2
                case .closePath: count = 0
                @unknown default: count = 3
                }
                return PathElement(kind: UInt(kind.rawValue), points: Array(points.prefix(count)))
            }
        }
    }
    private var exclusions: [Exclusion] = []
    private(set) var lines: [Int: Line] = [:]
    private(set) var unmatchedLineStarts: [Int] = []
    private(set) var unmatchedLines: [Mismatch] = []

    func line(at character: Int, manager: NSLayoutManager, container: NSTextContainer) -> Line? {
        guard let storage = manager.textStorage, container.size.width > 0, character < storage.length,
              storage.attribute(.twNativeModernLineHeight, at: character, effectiveRange: nil) as? Bool == true else { return nil }
        let shapes = container.exclusionPaths.map(Exclusion.init)
        let logicalWidth = (container as? TWParagraphWhitespaceContainer)?.logicalWidth ?? container.size.width
        if width != logicalWidth || source?.isEqual(to: storage) != true || exclusions != shapes {
            source = NSAttributedString(attributedString: storage)
            width = logicalWidth
            exclusions = shapes
            lines = [:]
            unmatchedLineStarts = []
            unmatchedLines = []
            let content = NSTextContentStorage()
            let modern = NSTextLayoutManager()
            content.addTextLayoutManager(modern)
            let box = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
            box.lineFragmentPadding = container.lineFragmentPadding
            box.exclusionPaths = container.exclusionPaths.map { $0.copy() as! NSBezierPath }
            modern.textContainer = box
            content.textStorage?.setAttributedString(storage)
            modern.ensureLayout(for: content.documentRange)
            modern.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
                guard let element = fragment.textElement, let range = element.elementRange else { return false }
                let start = content.offset(from: content.documentRange.location, to: range.location)
                for line in fragment.textLineFragments where line.characterRange.length > 0 {
                    let characters = NSRange(location: start + line.characterRange.location, length: line.characterRange.length)
                    self.lines[characters.location] = Line(characters: characters,
                        height: line.typographicBounds.height, baseline: line.glyphOrigin.y)
                }
                return true
            }
        }
        return lines[character]
    }

    func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in container: NSTextContainer, forGlyphRange glyphs: NSRange) -> Bool {
        let characters = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        guard let storage = manager.textStorage, characters.location < storage.length,
              storage.attribute(.twNativeModernLineHeight, at: characters.location, effectiveRange: nil) as? Bool == true else { return false }
        let modern = line(at: characters.location, manager: manager, container: container)
        guard let line = modern, line.characters == characters else {
            unmatchedLineStarts.append(characters.location)
            unmatchedLines.append(Mismatch(linked: characters, modern: lines[characters.location]?.characters))
            return false
        }
        rect.pointee.size.height = line.height
        used.pointee.size.height = line.height
        baselineOffset.pointee = line.baseline
        return true
    }
}
/// Supply modern row height before the native typesetter decides whether a row
/// fits the remaining column; the final delegate then sets its exact baseline.
final class TWNativeParagraphTypesetter: NSATSTypesetter {
    private let geometry: TWNativeParagraphLineGeometry
    init(geometry: TWNativeParagraphLineGeometry) {
        self.geometry = geometry
        super.init()
    }
    override func getLineFragmentRect(_ rect: NSRectPointer?, usedRect: NSRectPointer?, remaining: NSRectPointer?,
        forStartingGlyphAt glyph: Int, proposedRect: NSRect, lineSpacing: CGFloat,
        paragraphSpacingBefore: CGFloat, paragraphSpacingAfter: CGFloat) {
        var proposed = proposedRect
        var spacing = lineSpacing
        if let manager = layoutManager, let container = currentTextContainer,
           let line = geometry.line(at: manager.characterIndexForGlyph(at: glyph), manager: manager, container: container) {
            proposed.size.height = line.height
            spacing = 0
        }
        super.getLineFragmentRect(rect, usedRect: usedRect, remaining: remaining,
            forStartingGlyphAt: glyph, proposedRect: proposed, lineSpacing: spacing,
            paragraphSpacingBefore: paragraphSpacingBefore, paragraphSpacingAfter: paragraphSpacingAfter)
    }
}
#endif
