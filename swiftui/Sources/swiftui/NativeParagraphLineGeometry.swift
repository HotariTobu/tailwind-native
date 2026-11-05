#if os(macOS)
import AppKit

extension NSAttributedString.Key {
    static let twNativeModernLineHeight = NSAttributedString.Key("TailwindNativeModernLineHeight")
}

/// Read actual attributed-source metrics with the modern native engine while
/// retaining the linked TextKit 1 views used for native selection across columns.
final class TWNativeParagraphLineGeometry: NSObject, NSLayoutManagerDelegate {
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
    private(set) var lines: [Int: Line] = [:]
    private(set) var unmatchedLineStarts: [Int] = []
    private(set) var unmatchedLines: [Mismatch] = []

    func layoutManager(_ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
        lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
        in container: NSTextContainer, forGlyphRange glyphs: NSRange) -> Bool {
        guard let storage = manager.textStorage, container.size.width > 0 else { return false }
        let characters = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        guard characters.location < storage.length,
              storage.attribute(.twNativeModernLineHeight, at: characters.location, effectiveRange: nil) as? Bool == true else { return false }
        if width != container.size.width || source?.isEqual(to: storage) != true {
            source = NSAttributedString(attributedString: storage)
            width = container.size.width
            lines = [:]
            unmatchedLineStarts = []
            unmatchedLines = []
            let content = NSTextContentStorage()
            let modern = NSTextLayoutManager()
            content.addTextLayoutManager(modern)
            let box = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
            box.lineFragmentPadding = container.lineFragmentPadding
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
        guard let line = lines[characters.location], line.characters == characters else {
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
#endif
