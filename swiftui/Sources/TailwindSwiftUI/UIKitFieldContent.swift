#if os(iOS) || os(visionOS)
    import SwiftUI
    import UIKit

    struct TWNativeFieldContentSnapshot: @unchecked Sendable {
        let source: NSAttributedString
        let textInsets: UIEdgeInsets
        let lineFragmentPadding: CGFloat
        let usesFontLeading: Bool
        let usesHyphenation: Bool
        let maximumNumberOfLines: Int
        let lineBreakMode: NSLineBreakMode
        let emptyContentSize: CGSize
        let pixelScale: CGFloat

        @MainActor init?(editor: UITextView) {
            guard let manager = editor.textLayoutManager,
                manager.twCanMeasureCopy(linksMayBeDetected: !editor.isEditable && !editor.dataDetectorTypes.isEmpty),
                let container = manager.textContainer,
                container.isSimpleRectangularTextContainer,
                container.exclusionPaths.isEmpty
            else { return nil }
            let copy = NSMutableAttributedString(attributedString: editor.textStorage)
            let range = NSRange(location: 0, length: copy.length)
            var hasAttachment = false
            copy.enumerateAttributes(in: range) { attributes, range, _ in
                if attributes[.attachment] != nil { hasAttachment = true }
                for (key, value) in attributes {
                    if let value = value as? NSCopying {
                        copy.addAttribute(key, value: value.copy(with: nil), range: range)
                    }
                }
            }
            guard !hasAttachment else { return nil }
            if let font = editor.typingAttributes[.font] ?? editor.font {
                copy.enumerateAttribute(.font, in: range) { value, range, _ in
                    if value == nil { copy.addAttribute(.font, value: font, range: range) }
                }
            }
            source = NSAttributedString(attributedString: copy)
            textInsets = editor.textContainerInset
            lineFragmentPadding = container.lineFragmentPadding
            usesFontLeading = manager.usesFontLeading
            usesHyphenation = manager.usesHyphenation
            maximumNumberOfLines = container.maximumNumberOfLines
            lineBreakMode = container.lineBreakMode
            pixelScale = editor.traitCollection.displayScale
            guard pixelScale > 0 && pixelScale.isFinite else { return nil }
            if source.length == 0 {
                // Resolve the original empty paragraph's typing attributes. A new
                // empty TextKit network has its own default font and line height.
                _ = editor.caretRect(for: editor.beginningOfDocument)
                if let range = manager.textContentManager?.documentRange {
                    manager.ensureLayout(for: range)
                    manager.enumerateTextLayoutFragments(
                        from: range.location,
                        options: [.ensuresLayout, .ensuresExtraLineFragment]
                    ) { _ in true }
                }
                emptyContentSize = manager.usageBoundsForTextContainer.size
            } else {
                emptyContentSize = .zero
            }
        }

        func matches(_ other: Self) -> Bool {
            source.isEqual(to: other.source) && textInsets == other.textInsets
                && lineFragmentPadding == other.lineFragmentPadding && usesFontLeading == other.usesFontLeading
                && usesHyphenation == other.usesHyphenation && maximumNumberOfLines == other.maximumNumberOfLines
                && lineBreakMode == other.lineBreakMode && emptyContentSize == other.emptyContentSize
                && pixelScale == other.pixelScale
        }

        var minimumWidth: CGFloat {
            let wrapping: TW.TextIntrinsicWrap = lineBreakMode == .byWordWrapping ? .normal : .nowrap
            let width =
                twTextIntrinsicMetrics(source, locale: .current, wrapping: wrapping, hyphens: .manual)?.minimum ?? 0
            return pixelCeiling(width + lineFragmentPadding * 2 + textInsets.left + textInsets.right)
        }

        func size(width: CGFloat?) -> CGSize {
            let content: CGSize
            if source.length == 0 {
                content = emptyContentSize
            } else {
                let storage = NSTextContentStorage()
                let manager = NSTextLayoutManager()
                let container = NSTextContainer(
                    size: CGSize(
                        width: width.map { max(0, $0 - textInsets.left - textInsets.right) }
                            ?? .greatestFiniteMagnitude,
                        height: .greatestFiniteMagnitude))
                container.lineFragmentPadding = lineFragmentPadding
                container.maximumNumberOfLines = maximumNumberOfLines
                container.lineBreakMode = lineBreakMode
                manager.usesFontLeading = usesFontLeading
                manager.usesHyphenation = usesHyphenation
                storage.addTextLayoutManager(manager)
                manager.textContainer = container
                storage.textStorage?.setAttributedString(source)
                manager.ensureLayout(for: storage.documentRange)
                manager.enumerateTextLayoutFragments(
                    from: storage.documentRange.location,
                    options: [.ensuresLayout, .ensuresExtraLineFragment]
                ) { _ in true }
                let used = manager.usageBoundsForTextContainer
                // UIKit's usage width already includes both line-fragment paddings.
                // Its origin may reflect center/right alignment at an unlimited width.
                content = CGSize(width: used.width, height: used.maxY)
            }
            return CGSize(
                width: pixelCeiling(content.width + textInsets.left + textInsets.right),
                height: pixelCeiling(content.height + textInsets.top + textInsets.bottom))
        }

        private func pixelCeiling(_ value: CGFloat) -> CGFloat { (value * pixelScale).rounded(.up) / pixelScale }
    }
#endif
