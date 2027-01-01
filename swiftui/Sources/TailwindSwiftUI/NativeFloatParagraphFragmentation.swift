#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    #if os(macOS)
        import AppKit
        private typealias TWNativeFloatReservationPath = NSBezierPath
    #else
        import UIKit
        private typealias TWNativeFloatReservationPath = UIBezierPath
    #endif

    @MainActor struct TWNativeFloatFragmentationDecision {
        var handled: Bool
        var respectsPolicy: Bool
        var referenceHeights: [NSRange: CGFloat]
        var reservedColumn = false
        var allowsEmptyColumn = false
    }

    /// Query continuation in another native container attached to the same full
    /// storage. Narrow-column source ranges cannot predict the wider column's rows.
    /// Modern callers refresh their full-source native graph after every capacity
    /// change, including temporary continuation probes and restored reservations.
    @MainActor func twNativeFloatFragmentationDecision(
        source: NSAttributedString,
        manager: NSLayoutManager, container: NSTextContainer, strict: Bool,
        prepareGeometry: (@MainActor () -> Bool)? = nil
    ) -> TWNativeFloatFragmentationDecision {
        struct Row {
            var characters: NSRange
            var rect: CGRect
            var height: CGFloat
        }
        #if os(macOS)
            let originalHeight = container.size.height
        #else
            let originalHeight = (container as? TWUIKitParagraphTextContainer)?.logicalHeight ?? container.size.height
            let uikitManager = manager as? TWUIKitParagraphLayoutManager
        #endif
        let text = source.string as NSString
        var validGeometry = true
        func decision(
            respectsPolicy: Bool, referenceHeights: [NSRange: CGFloat],
            reservedColumn: Bool = false, allowsEmptyColumn: Bool = false
        ) -> TWNativeFloatFragmentationDecision {
            .init(
                handled: true, respectsPolicy: respectsPolicy && validGeometry,
                referenceHeights: referenceHeights, reservedColumn: reservedColumn, allowsEmptyColumn: allowsEmptyColumn
            )
        }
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
            if let prepareGeometry { validGeometry = prepareGeometry() && validGeometry }
            for installed in manager.textContainers { manager.ensureLayout(for: installed) }
        }
        func setHeight(_ value: CGFloat) {
            #if os(macOS)
                container.size.height = value
            #else
                if let box = container as? TWUIKitParagraphTextContainer {
                    box.configure(
                        width: container.size.width, height: value, geometry: uikitManager?.nativeLineGeometry)
                } else {
                    container.size.height = value
                }
            #endif
        }
        func height(_ value: CGFloat) {
            setHeight(value)
            reflow()
        }

        // A native unbounded pass through this exact installed prefix measures the
        // actual character ranges without compressing its last line to a trial cap.
        height(.greatestFiniteMagnitude)
        let reference = Dictionary(
            rows(container).map { ($0.characters, $0.height) }, uniquingKeysWith: { _, next in next })
        height(originalHeight)
        let initial = rows(container)
        guard let last = initial.last else {
            return decision(
                respectsPolicy: true, referenceHeights: reference,
                allowsEmptyColumn: !container.exclusionPaths.isEmpty)
        }
        let paragraph = text.paragraphRange(for: last.characters)
        guard NSMaxRange(last.characters) < NSMaxRange(paragraph) else {
            return decision(respectsPolicy: true, referenceHeights: reference)
        }
        let policy =
            source.attribute(.twParagraphFragmentation, at: paragraph.location, effectiveRange: nil)
            as? TW.ParagraphFragmentation ?? .init()
        let first = initial.firstIndex { text.paragraphRange(for: $0.characters).location == paragraph.location }!
        #if os(macOS)
            let next = NSTextContainer(
                size: CGSize(width: container.size.width, height: CGFloat.greatestFiniteMagnitude))
        #else
            let next = TWUIKitParagraphTextContainer(size: .zero)
            next.configure(
                width: container.size.width, height: .greatestFiniteMagnitude,
                geometry: uikitManager?.nativeLineGeometry)
        #endif
        next.lineFragmentPadding = container.lineFragmentPadding
        manager.addTextContainer(next)
        var selectedHeight = originalHeight
        var reserveColumn = false
        let originalPaths = container.exclusionPaths
        let reservation = TWNativeFloatReservationPath(
            rect: CGRect(x: 0, y: 0, width: container.size.width, height: originalHeight))
        defer {
            container.exclusionPaths = originalPaths + (reserveColumn ? [reservation] : [])
            setHeight(selectedHeight)
            manager.removeTextContainer(at: manager.textContainers.count - 1)
            reflow()
        }

        // Probe the whole paragraph at the wider continuation without extracting
        // any source substring. A full-width native path represents an empty
        // first column; native height zero is an unbounded-height sentinel.
        var wholeFitsNext = false
        if initial[first].characters.location == paragraph.location && (first > 0 || !originalPaths.isEmpty) {
            if first > 0 {
                height(initial[first - 1].rect.maxY)
            } else {
                container.exclusionPaths = originalPaths + [reservation]
                height(originalHeight)
            }
            let whole = rows(next).filter { text.paragraphRange(for: $0.characters).location == paragraph.location }
            wholeFitsNext =
                whole.first?.characters.location == paragraph.location
                && whole.last.map {
                    NSMaxRange($0.characters) == NSMaxRange(paragraph) && $0.rect.maxY <= originalHeight
                } == true
            container.exclusionPaths = originalPaths
            height(originalHeight)
        }
        func moveWholeParagraph() -> TWNativeFloatFragmentationDecision {
            reserveColumn = first == 0
            selectedHeight = first > 0 ? initial[first - 1].rect.maxY : originalHeight
            return decision(
                respectsPolicy: true, referenceHeights: reference,
                reservedColumn: reserveColumn, allowsEmptyColumn: reserveColumn)
        }
        if policy.avoidInside {
            if wholeFitsNext { return moveWholeParagraph() }
            if strict { return decision(respectsPolicy: false, referenceHeights: reference) }
        }

        for count in stride(from: initial.count, to: first, by: -1) {
            let candidateHeight = count == initial.count ? originalHeight : initial[count - 1].rect.maxY
            height(candidateHeight)
            let current = rows(container).filter {
                text.paragraphRange(for: $0.characters).location == paragraph.location
            }
            let continuation = rows(next).filter {
                text.paragraphRange(for: $0.characters).location == paragraph.location
            }
            if let last = current.last, NSMaxRange(last.characters) == NSMaxRange(paragraph), continuation.isEmpty {
                selectedHeight = candidateHeight
                return decision(respectsPolicy: true, referenceHeights: reference)
            }
            if current.count >= policy.orphans && continuation.count >= policy.widows {
                selectedHeight = candidateHeight
                return decision(respectsPolicy: true, referenceHeights: reference)
            }
        }
        if first > 0 {
            selectedHeight = initial[first - 1].rect.maxY
            return decision(respectsPolicy: true, referenceHeights: reference)
        }
        if wholeFitsNext { return moveWholeParagraph() }
        return decision(respectsPolicy: !strict, referenceHeights: reference)
    }
#endif
