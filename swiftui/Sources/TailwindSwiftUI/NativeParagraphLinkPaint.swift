#if os(macOS)
    import AppKit

    @MainActor final class TWNativeParagraphLinkSelection {
        weak var manager: NSLayoutManager?
        init(_ manager: NSLayoutManager) { self.manager = manager }
        func keys(at character: Int) -> Set<NSAttributedString.Key> {
            var keys = Set<NSAttributedString.Key>()
            for view in manager?.textContainers.compactMap(\.textView) ?? [] {
                if view.selectedRanges.contains(where: { NSLocationInRange(character, $0.rangeValue) }) {
                    keys.formUnion(view.selectedTextAttributes.keys)
                }
            }
            return keys
        }
    }

    func twNativeParagraphLinkTemporaryAttributes(
        _ manager: NSLayoutManager,
        attributes: [NSAttributedString.Key: Any], drawingToScreen: Bool,
        character: Int, effectiveRange: UnsafeMutablePointer<NSRange>?,
        selection: TWNativeParagraphLinkSelection? = nil
    ) -> [NSAttributedString.Key: Any]? {
        // Match NSLayoutManager's documented default for offscreen/print drawing.
        guard drawingToScreen else { return nil }
        guard Thread.isMainThread else { return attributes }
        guard let source = manager.textStorage, character < source.length,
            source.attribute(.link, at: character, effectiveRange: nil) != nil
        else { return attributes }
        var paintRange = NSRange(location: 0, length: 0)
        guard
            let paint = source.attribute(
                twNativeParagraphLinkPaintKey, at: character,
                effectiveRange: &paintRange) as? TWNativeParagraphLinkPaintValue
        else { return attributes }
        if let effectiveRange { effectiveRange.pointee = NSIntersectionRange(effectiveRange.pointee, paintRange) }
        var result = attributes
        let selectionKeys = MainActor.assumeIsolated { selection?.keys(at: character) ?? [] }
        for (key, value) in paint.attributes where !selectionKeys.contains(key) {
            result[key] = value
        }
        return result
    }
#endif
