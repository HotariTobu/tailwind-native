#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit

    /// UIKit owns caret sizing and pixel alignment; only the column origin is projected.
    @MainActor
    final class TWUIKitParagraphCaretGeometry {
        private final class Measurer: UITextView {
            override var canBecomeFirstResponder: Bool { false }
        }
        private struct Row {
            var characters: NSRange
            var y: CGFloat
        }
        private let view: UITextView
        private var source: NSAttributedString?
        private var width: CGFloat?
        private var exclusions: [UIBezierPath] = []
        private var rows: [Row] = []

        init() {
            let view = Measurer(usingTextLayoutManager: true)
            view.textContainerInset = .zero
            view.textContainer.lineFragmentPadding = 0
            #if !os(tvOS)
                view.isEditable = false
            #endif
            view.isSelectable = true
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            view.accessibilityElementsHidden = true
            self.view = view
        }

        func rect(
            at index: Int, source: NSAttributedString, width: CGFloat,
            row: NSRange, columnOrigin: CGPoint, rowY: CGFloat, exclusionPaths: [UIBezierPath] = []
        ) -> CGRect? {
            if self.source !== source || self.width != width || !twUIKitSameFloatPaths(exclusions, exclusionPaths) {
                view.frame = CGRect(x: 0, y: 0, width: width, height: 1)
                if !exclusions.isEmpty || !exclusionPaths.isEmpty {
                    let box = view.textContainer
                    box.widthTracksTextView = exclusionPaths.isEmpty
                    box.heightTracksTextView = false
                    box.size = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
                    box.exclusionPaths = exclusionPaths
                    if exclusionPaths.isEmpty {
                        view.isScrollEnabled = true
                        view.contentInsetAdjustmentBehavior = .automatic
                    }
                }
                view.attributedText = source
                view.typingAttributes =
                    source.length > 0
                    ? source.attributes(at: source.length - 1, effectiveRange: nil) : [:]
                guard let manager = view.textLayoutManager, let content = manager.textContentManager else { return nil }
                manager.ensureLayout(for: content.documentRange)
                if !exclusionPaths.isEmpty {
                    twUIKitFitFloatReferenceViewport(view, extent: manager.usageBoundsForTextContainer.maxY)
                    manager.textViewportLayoutController.layoutViewport()
                }
                var rows: [Row] = []
                manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout, .ensuresExtraLineFragment]) {
                    fragment in
                    guard let elementRange = fragment.textElement?.elementRange else { return false }
                    let offset = content.offset(from: content.documentRange.location, to: elementRange.location)
                    for line in fragment.textLineFragments {
                        rows.append(
                            Row(
                                characters: NSRange(
                                    location: offset + line.characterRange.location,
                                    length: line.characterRange.length),
                                y: fragment.layoutFragmentFrame.minY + line.typographicBounds.minY))
                    }
                    return true
                }
                self.rows = rows
                self.source = source
                self.width = width
                self.exclusions = exclusionPaths
            }
            guard let measuredRow = rows.first(where: { $0.characters == row }),
                let position = view.position(from: view.beginningOfDocument, offset: index)
            else { return nil }
            let caret =
                exclusionPaths.isEmpty
                ? view.caretRect(for: position)
                : twUIKitFloatCaretInReference(view, position: position)
            return caret.offsetBy(dx: columnOrigin.x, dy: rowY - measuredRow.y)
        }
    }
#endif
