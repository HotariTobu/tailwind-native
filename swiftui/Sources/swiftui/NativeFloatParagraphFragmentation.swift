#if os(macOS)
import AppKit

@MainActor struct TWNativeFloatFragmentationDecision {
    var handled: Bool
    var respectsPolicy: Bool
    var referenceHeights: [NSRange: CGFloat]
}

/// Query continuation in another native container attached to the same full
/// storage. Narrow-column source ranges cannot predict the wider column's rows.
/// This path uses ordinary TextKit metrics; modern line-height transfer needs
/// a continuation-aware modern reference before it can use the same policy.
@MainActor func twNativeFloatFragmentationDecision(source: NSAttributedString,
    manager: NSLayoutManager, container: NSTextContainer, strict: Bool) -> TWNativeFloatFragmentationDecision {
    struct Row { var characters: NSRange; var rect: CGRect; var height: CGFloat }
    let originalHeight = container.size.height
    let text = source.string as NSString
    func rows(_ target: NSTextContainer) -> [Row] {
        let glyphs = manager.glyphRange(for: target)
        guard glyphs.length > 0 else { return [] }
        var result: [Row] = []
        manager.enumerateLineFragments(forGlyphRange: glyphs) { rect, used, _, glyphs, _ in
            let characters = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            if characters.length > 0 { result.append(Row(characters: characters, rect: rect, height: used.height)) }
        }
        return result
    }
    func reflow() {
        manager.textContainerChangedGeometry(container)
        for installed in manager.textContainers { manager.ensureLayout(for: installed) }
    }
    func height(_ value: CGFloat) { container.size.height = value; reflow() }

    // A native unbounded pass through this exact installed prefix measures the
    // actual character ranges without compressing its last line to a trial cap.
    height(.greatestFiniteMagnitude)
    let reference = Dictionary(rows(container).map { ($0.characters, $0.height) }, uniquingKeysWith: { _, next in next })
    height(originalHeight)
    let initial = rows(container)
    guard let last = initial.last else {
        return .init(handled: true, respectsPolicy: true, referenceHeights: reference)
    }
    let paragraph = text.paragraphRange(for: last.characters)
    guard NSMaxRange(last.characters) < NSMaxRange(paragraph) else {
        return .init(handled: true, respectsPolicy: true, referenceHeights: reference)
    }
    let policy = source.attribute(.twParagraphFragmentation, at: paragraph.location, effectiveRange: nil)
        as? TW.ParagraphFragmentation ?? .init()
    // Whole-column keep reservations are a distinct change: do not implement
    // them with a zero height (which native TextKit interprets as unbounded).
    guard !policy.avoidInside else {
        return .init(handled: false, respectsPolicy: true, referenceHeights: reference)
    }
    let first = initial.firstIndex { text.paragraphRange(for: $0.characters).location == paragraph.location }!
    let next = NSTextContainer(size: CGSize(width: container.size.width, height: CGFloat.greatestFiniteMagnitude))
    next.lineFragmentPadding = container.lineFragmentPadding
    manager.addTextContainer(next)
    var selectedHeight = originalHeight
    defer {
        container.size.height = selectedHeight
        manager.removeTextContainer(at: manager.textContainers.count - 1)
        reflow()
    }

    for count in stride(from: initial.count, to: first, by: -1) {
        let candidateHeight = count == initial.count ? originalHeight : initial[count - 1].rect.maxY
        height(candidateHeight)
        let current = rows(container).filter { text.paragraphRange(for: $0.characters).location == paragraph.location }
        let continuation = rows(next).filter { text.paragraphRange(for: $0.characters).location == paragraph.location }
        if let last = current.last, NSMaxRange(last.characters) == NSMaxRange(paragraph), continuation.isEmpty {
            selectedHeight = candidateHeight
            return .init(handled: true, respectsPolicy: true, referenceHeights: reference)
        }
        if current.count >= policy.orphans && continuation.count >= policy.widows {
            selectedHeight = candidateHeight
            return .init(handled: true, respectsPolicy: true, referenceHeights: reference)
        }
    }
    if first > 0 {
        selectedHeight = initial[first - 1].rect.maxY
        return .init(handled: true, respectsPolicy: true, referenceHeights: reference)
    }
    return .init(handled: true, respectsPolicy: !strict, referenceHeights: reference)
}
#endif
