import Foundation

#if os(macOS)
import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
import UIKit
#endif

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
import ObjectiveC

@MainActor private var twManualHyphenationKey: UInt8 = 0

struct TWNativeManualHyphenationSnapshot: Equatable, Sendable {
    let enabled: Bool

    func makeDelegate() -> (any NSTextLayoutManagerDelegate)? {
        enabled ? TWManualHyphenationDelegate(previous: nil, originalUsesHyphenation: false) : nil
    }
}

private func twCanCopyTextLayout(_ delegate: (any NSTextLayoutManagerDelegate)?,
                                 source: NSAttributedString?, linksMayBeDetected: Bool) -> Bool {
    guard let delegate else { return true }
    if delegate.responds(to: #selector(NSTextLayoutManagerDelegate.textLayoutManager(_:shouldBreakLineBefore:hyphenating:))) ||
       delegate.responds(to: #selector(NSTextLayoutManagerDelegate.textLayoutManager(_:textLayoutFragmentFor:in:))) {
        return false
    }
    guard delegate.responds(to: #selector(NSTextLayoutManagerDelegate.textLayoutManager(_:renderingAttributesForLink:at:defaultAttributes:))) else {
        return true
    }
    // Link rendering callbacks can change native glyph metrics. Never replay an
    // application callback on the measurement network, including pending links.
    guard !linksMayBeDetected, let source else { return false }
    var hasLink = false
    source.enumerateAttribute(.link, in: NSRange(location: 0, length: source.length)) { value, _, stop in
        if value != nil { hasLink = true; stop.pointee = true }
    }
    return !hasLink
}

extension NSTextLayoutManager {
    @MainActor func twNativeManualHyphenationSnapshot(linksMayBeDetected: Bool = false) -> TWNativeManualHyphenationSnapshot? {
        let source = (textContentManager as? NSTextContentStorage)?.textStorage
        if let installed = objc_getAssociatedObject(self, &twManualHyphenationKey) as? TWManualHyphenationDelegate,
           delegate === installed {
            guard twCanCopyTextLayout(installed.previous, source: source, linksMayBeDetected: linksMayBeDetected) else { return nil }
            return TWNativeManualHyphenationSnapshot(enabled: true)
        }
        guard twCanCopyTextLayout(delegate, source: source, linksMayBeDetected: linksMayBeDetected) else { return nil }
        return TWNativeManualHyphenationSnapshot(enabled: false)
    }
}

private final class TWManualHyphenationDelegate: NSObject, NSTextLayoutManagerDelegate {
    weak var previous: (any NSTextLayoutManagerDelegate)?
    let originalUsesHyphenation: Bool

    init(previous: (any NSTextLayoutManagerDelegate)?, originalUsesHyphenation: Bool) {
        self.previous = previous
        self.originalUsesHyphenation = originalUsesHyphenation
    }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || previous?.responds(to: selector) == true
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        if previous?.responds(to: selector) == true { return previous }
        return super.forwardingTarget(for: selector)
    }

    func textLayoutManager(_ manager: NSTextLayoutManager, shouldBreakLineBefore location: any NSTextLocation,
                           hyphenating: Bool) -> Bool {
        let permitted = previous?.textLayoutManager?(manager, shouldBreakLineBefore: location, hyphenating: hyphenating) ?? true
        guard permitted, hyphenating else { return permitted }
        guard let content = manager.textContentManager as? NSTextContentStorage,
              let storage = content.textStorage else { return false }
        let offset = content.offset(from: content.documentRange.location, to: location)
        let text = storage.string as NSString
        return offset > 0 && offset <= text.length && text.character(at: offset - 1) == 0x00ad
    }
}

public extension NSTextLayoutManager {
    /// Permit explicit soft hyphens while rejecting dictionary-generated hyphens.
    /// Retains the native text, editor, and previous delegate's decisions.
    @MainActor @discardableResult
    func hyphensManual(_ active: Bool = true) -> Self {
        let installed = objc_getAssociatedObject(self, &twManualHyphenationKey) as? TWManualHyphenationDelegate
        if active {
            if let installed, delegate === installed { return self }
            let proxy = TWManualHyphenationDelegate(previous: delegate, originalUsesHyphenation: usesHyphenation)
            objc_setAssociatedObject(self, &twManualHyphenationKey, proxy, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            usesHyphenation = true
            delegate = proxy
        } else {
            guard let installed else { return self }
            if delegate === installed {
                delegate = installed.previous
                usesHyphenation = installed.originalUsesHyphenation
            }
            objc_setAssociatedObject(self, &twManualHyphenationKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        if let content = textContentManager { invalidateLayout(for: content.documentRange) }
        return self
    }
}
#endif
