#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
    import SwiftUI

    /// One owned, ordinary modern text view. Caller's floating controls never enter this object.
    @MainActor final class TWUIKitFloatParagraphState: NSObject, UITextViewDelegate {
        let view = UITextView(usingTextLayoutManager: true)
        var openURL: ((URL) -> Void)?
        var onDismantle: (() -> Void)?
        private var originalSource: NSAttributedString?
        private var ownedPaths: [UIBezierPath] = []
        private var installedRects: [CGRect] = []
        private var installedWidth: CGFloat = -1

        override init() {
            super.init()
            #if !os(tvOS)
                view.isEditable = false
            #endif
            view.isSelectable = true
            view.isScrollEnabled = false
            view.backgroundColor = .clear
            view.isOpaque = false
            view.textContainerInset = .zero
            view.contentInset = .zero
            view.contentInsetAdjustmentBehavior = .never
            view.textContainer.lineFragmentPadding = 0
            view.textContainer.widthTracksTextView = false
            view.textContainer.heightTracksTextView = false
            #if !os(tvOS)
                view.dataDetectorTypes = []
            #endif
            view.delegate = self
        }

        func update(source: NSAttributedString, width: CGFloat, exclusionRects: [CGRect], selectable: Bool) {
            precondition(width.isFinite && width >= 0)
            var layoutChanged = false
            if originalSource?.isEqual(to: source) != true {
                layoutChanged = true
                let selection = originalSource == nil ? nil : view.selectedRange
                view.attributedText = source
                originalSource = NSAttributedString(attributedString: source)
                if let selection {
                    let start = min(selection.location, source.length)
                    view.selectedRange = NSRange(location: start, length: min(selection.length, source.length - start))
                }
            }
            view.isSelectable = selectable
            let size = CGSize(width: max(1, width), height: CGFloat.greatestFiniteMagnitude)
            if view.textContainer.size != size {
                view.textContainer.size = size
                layoutChanged = true
            }
            if installedWidth != width || installedRects != exclusionRects {
                layoutChanged = true
                let foreign = view.textContainer.exclusionPaths.filter { path in !ownedPaths.contains { $0 === path } }
                let logical = CGRect(origin: .zero, size: size)
                let paths = exclusionRects.compactMap { rect -> UIBezierPath? in
                    let clipped = rect.intersection(logical)
                    return clipped.isEmpty ? nil : UIBezierPath(rect: clipped)
                }
                view.textContainer.exclusionPaths = foreign + paths
                ownedPaths = Array(view.textContainer.exclusionPaths.suffix(paths.count))
                installedWidth = width
                installedRects = exclusionRects
            }
            if layoutChanged {
                view.setNeedsLayout()
                if view.window != nil {
                    view.textLayoutManager?.textViewportLayoutController.layoutViewport()
                }
            }
        }

        #if !os(tvOS)
            func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction)
                -> UIAction?
            {
                guard case .link(let url) = textItem.content else { return defaultAction }
                // UIKit's default action identifier is reserved for its own interaction.
                // The replacement needs its own identifier for UIKit to invoke this handler.
                return UIAction(
                    title: defaultAction.title, image: defaultAction.image,
                    discoverabilityTitle: defaultAction.discoverabilityTitle,
                    attributes: defaultAction.attributes, state: defaultAction.state
                ) { [weak self] _ in
                    self?.openURL?(url)
                }
            }
        #endif
    }

    /// Measure the same immutable source in the same native engine/configuration as the display.
    /// This object owns only paragraph data; it never receives an original editor or input binding.
    @MainActor final class TWUIKitFloatMeasurer {
        private let paragraph = TWUIKitFloatParagraphState()

        func size(source: NSAttributedString, width proposedWidth: CGFloat?, exclusionRects: [CGRect]) -> CGSize {
            let width: CGFloat
            if let proposedWidth, proposedWidth.isFinite {
                width = max(0, proposedWidth)
            } else {
                width = max(
                    0,
                    source.boundingRect(
                        with: CGSize(
                            width: CGFloat.greatestFiniteMagnitude,
                            height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil
                    ).width)
            }
            guard source.length > 0 else { return CGSize(width: width, height: 0) }
            paragraph.update(source: source, width: width, exclusionRects: exclusionRects, selectable: true)
            paragraph.view.layoutIfNeeded()
            let fitting = paragraph.view.sizeThatFits(
                CGSize(width: max(1, width), height: CGFloat.greatestFiniteMagnitude))
            return CGSize(width: width, height: fitting.height)
        }
    }
#endif
