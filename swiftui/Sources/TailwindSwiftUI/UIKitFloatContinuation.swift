#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit

    struct TWUIKitFloatContinuation {
        var matches: Bool
        var paths: [UIBezierPath]
    }

    @MainActor func twUIKitSameFloatPaths(_ first: [UIBezierPath], _ second: [UIBezierPath]) -> Bool {
        first.count == second.count
            && zip(first, second).allSatisfy {
                $0.0.usesEvenOddFillRule == $0.1.usesEvenOddFillRule && $0.0.cgPath == $0.1.cgPath
            }
    }

    /// A detached one-point viewport returns a provisional caret when a full
    /// exclusion moves all text below it. Materialize the actual native extent
    /// before asking UIKit for a caret, without attaching a second input owner.
    @MainActor func twUIKitFitFloatReferenceViewport(_ view: UITextView, extent: CGFloat) {
        guard extent.isFinite, extent >= 0 else { return }
        view.isScrollEnabled = false
        view.contentInsetAdjustmentBehavior = .never
        if extent > view.frame.height { view.frame.size.height = extent }
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    @MainActor func twUIKitFloatCaretInReference(_ view: UITextView, position: UITextPosition) -> CGRect {
        let inputView = (view as any UITextInput).textInputView ?? view
        return inputView.convert(view.caretRect(for: position), to: view)
    }

    /// Use the logical caps, not UIKit's unbounded provisional container size.
    /// One full-source reference sees the exact exclusions and native row gaps of
    /// the linked chain. Only the graph's geometry is transferred to the owner.
    @MainActor func twUIKitPrepareFloatContinuation(
        source: NSAttributedString,
        manager: TWUIKitParagraphLayoutManager, width: CGFloat, baseline: TWUIKitParagraphLineGeometry?,
        whitespaceLayout: TWParagraphWhitespaceLayout?
    ) -> TWUIKitFloatContinuation {
        struct Row: Equatable {
            let column: Int
            let characters: NSRange
            let rect: CGRect
            let baseline: CGFloat
        }
        let boxes = manager.textContainers.compactMap { $0 as? TWUIKitParagraphTextContainer }
        guard boxes.count == manager.textContainers.count else { return .init(matches: false, paths: []) }
        func install(_ geometry: TWUIKitParagraphLineGeometry?) {
            manager.nativeLineGeometry = geometry
            whitespaceLayout?.lineGeometry = geometry
            manager.delegate = whitespaceLayout ?? geometry
            for box in boxes { box.configure(width: width, height: box.logicalHeight, geometry: geometry) }
            manager.invalidateLayout(
                forCharacterRange: NSRange(location: 0, length: source.length), actualCharacterRange: nil)
        }
        guard boxes.contains(where: { !$0.exclusionPaths.isEmpty }) else {
            if manager.nativeLineGeometry !== baseline { install(baseline) }
            return .init(matches: true, paths: [])
        }
        func rows() -> [Row] {
            var result: [Row] = []
            for (column, box) in boxes.enumerated() {
                manager.ensureLayout(for: box)
                let glyphs = manager.glyphRange(for: box)
                guard glyphs.length > 0 else { continue }
                manager.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, row, _ in
                    result.append(
                        Row(
                            column: column,
                            characters: manager.characterRange(forGlyphRange: row, actualGlyphRange: nil),
                            rect: rect, baseline: manager.location(forGlyphAt: row.location).y))
                }
            }
            return result
        }
        func paths(for rows: [Row]) -> [UIBezierPath]? {
            var result: [UIBezierPath] = []
            var origin: CGFloat = 0
            for (index, box) in boxes.enumerated() {
                let height = box.logicalHeight
                let bounds = CGRect(x: 0, y: 0, width: width, height: height)
                for original in box.exclusionPaths {
                    let clipped =
                        bounds.contains(original.bounds)
                        ? original.cgPath
                        : original.cgPath.intersection(
                            CGPath(rect: bounds, transform: nil),
                            using: original.usesEvenOddFillRule ? .evenOdd : .winding)
                    let path = UIBezierPath(cgPath: clipped)
                    path.usesEvenOddFillRule = original.usesEvenOddFillRule
                    path.apply(CGAffineTransform(translationX: 0, y: origin))
                    result.append(path)
                }
                guard index < boxes.count - 1 else { break }
                guard height < CGFloat.greatestFiniteMagnitude,
                    origin <= CGFloat.greatestFiniteMagnitude - height
                else { return nil }
                let end = rows.filter { $0.column == index }.map(\.rect.maxY).max() ?? 0
                if end < height {
                    result.append(UIBezierPath(rect: CGRect(x: 0, y: origin + end, width: width, height: height - end)))
                }
                origin += height
            }
            return result
        }
        var current = rows()
        var seen: [[Row]] = []
        while !seen.contains(current) {
            seen.append(current)
            guard let graph = paths(for: current) else { return .init(matches: false, paths: []) }
            guard baseline != nil else { return .init(matches: true, paths: graph) }
            guard let reference = TWUIKitParagraphLineGeometry(source: source, width: width, exclusionPaths: graph)
            else {
                return .init(matches: false, paths: graph)
            }
            install(reference)
            let next = rows()
            if next == current {
                let matches = next.allSatisfy { row in
                    guard row.characters.location < source.length,
                        source.attribute(
                            .twNativeModernLineHeight, at: row.characters.location,
                            effectiveRange: nil) as? Bool == true
                    else { return true }
                    return reference.lines.contains {
                        $0.modern && $0.characters == row.characters && $0.height == row.rect.height
                            && $0.baseline == row.baseline
                    }
                }
                return .init(matches: matches, paths: graph)
            }
            current = next
        }
        return .init(matches: false, paths: [])
    }
#endif
