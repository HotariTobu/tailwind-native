import Foundation

#if os(macOS)
    import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
#endif

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    private func twCanCopyTextLayout(
        _ delegate: (any NSTextLayoutManagerDelegate)?,
        source: NSAttributedString?, linksMayBeDetected: Bool
    ) -> Bool {
        guard let delegate else { return true }
        if delegate.responds(
            to: #selector(NSTextLayoutManagerDelegate.textLayoutManager(_:shouldBreakLineBefore:hyphenating:)))
            || delegate.responds(
                to: #selector(NSTextLayoutManagerDelegate.textLayoutManager(_:textLayoutFragmentFor:in:)))
        {
            return false
        }
        guard
            delegate.responds(
                to: #selector(
                    NSTextLayoutManagerDelegate.textLayoutManager(_:renderingAttributesForLink:at:defaultAttributes:)))
        else {
            return true
        }
        // Link rendering callbacks can change native glyph metrics. Never replay an
        // application callback on the measurement network, including pending links.
        guard !linksMayBeDetected, let source else { return false }
        var hasLink = false
        source.enumerateAttribute(.link, in: NSRange(location: 0, length: source.length)) { value, _, stop in
            if value != nil {
                hasLink = true
                stop.pointee = true
            }
        }
        return !hasLink
    }

    extension NSTextLayoutManager {
        @MainActor func twCanMeasureCopy(linksMayBeDetected: Bool) -> Bool {
            let source = (textContentManager as? NSTextContentStorage)?.textStorage
            return twCanCopyTextLayout(delegate, source: source, linksMayBeDetected: linksMayBeDetected)
        }
    }
#endif
