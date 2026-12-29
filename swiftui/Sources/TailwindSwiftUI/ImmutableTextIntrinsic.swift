import SwiftUI

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif

    /// Resolves an immutable Text value in an owned, windowless native source host.
    /// The displayed view, its callbacks, and any editor are never hosted here.
    @MainActor final class TWImmutableTextSource {
        #if os(macOS)
            private var host: NSHostingView<AnyView>?

            func attributedString(for text: Text, environment: EnvironmentValues) -> NSAttributedString? {
                guard environment.minimumScaleFactor == 1 else {
                    host = nil
                    return nil
                }
                let root = AnyView(text.textSelection(.enabled).environment(\.self, environment))
                if let host { host.rootView = root } else { host = NSHostingView(rootView: root) }
                guard let host else { return nil }
                host.setFrameSize(host.fittingSize)
                host.needsLayout = true
                host.layoutSubtreeIfNeeded()
                func fields(in view: NSView) -> [NSTextField] {
                    if let field = view as? NSTextField { return [field] }
                    return view.subviews.flatMap { fields(in: $0) }
                }
                let candidates = fields(in: host)
                guard host.window == nil, candidates.count == 1, let field = candidates.first,
                    !field.isEditable, field.isSelectable
                else { return nil }
                let source = NSAttributedString(attributedString: field.attributedStringValue)
                guard !source.containsAttachments(in: NSRange(location: 0, length: source.length)) else { return nil }
                return source
            }
        #else
            private var host: UIHostingController<AnyView>?

            func attributedString(for text: Text, environment: EnvironmentValues) -> NSAttributedString? {
                guard environment.minimumScaleFactor == 1 else {
                    host = nil
                    return nil
                }
                let root = AnyView(text.environment(\.self, environment))
                if let host { host.rootView = root } else { host = UIHostingController(rootView: root) }
                guard let host, let rootView = host.view else { return nil }
                let size = host.sizeThatFits(
                    in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
                rootView.bounds = CGRect(origin: .zero, size: size)
                rootView.setNeedsLayout()
                rootView.layoutIfNeeded()
                func labels(in view: UIView) -> [NSAttributedString] {
                    if let label = view as? UILabel, let attr = label.attributedText { return [attr] }
                    #if os(tvOS)
                        if let textView = view as? UITextView, let attr = textView.attributedText { return [attr] }
                    #else
                        if let textView = view as? UITextView, !textView.isEditable, let attr = textView.attributedText
                        {
                            return [attr]
                        }
                    #endif
                    return view.subviews.flatMap { labels(in: $0) }
                }
                let candidates = labels(in: rootView)
                guard rootView.window == nil, candidates.count == 1, let extracted = candidates.first else {
                    return nil
                }
                let source = NSAttributedString(attributedString: extracted)
                guard !source.containsAttachments(in: NSRange(location: 0, length: source.length)) else { return nil }
                return source
            }
        #endif

        isolated deinit {}
    }

    @MainActor private final class TWImmutableTextIntrinsicOwner: ObservableObject {
        let source = TWImmutableTextSource()
        let context = TWPreferredSizeContext()
    }

    /// Holds only a Text measurement source; content is still the original displayed view.
    struct TWImmutableTextIntrinsicView<Content: View>: View, TWTextIntrinsicSource {
        let content: Content
        let text: Text
        let sourceOverride: TWResolvedTextIntrinsicSource?
        init(content: Content, text: Text, sourceOverride: TWResolvedTextIntrinsicSource? = nil) {
            self.content = content
            self.text = text
            self.sourceOverride = sourceOverride
        }
        @Environment(\.self) private var environment
        @StateObject private var owner = TWImmutableTextIntrinsicOwner()

        var body: some View {
            let metrics: TWTextIntrinsicMetrics?
            if let sourceOverride {
                metrics = sourceOverride.packet?.metrics
            } else {
                metrics = owner.source.attributedString(for: text, environment: environment).flatMap {
                    twTextIntrinsicMetrics($0, locale: environment.locale, wrapping: .normal, hyphens: .manual)
                }
            }
            return twTextIntrinsicContent(
                content, metrics: metrics, context: owner.context,
                automatic: sourceOverride == nil || sourceOverride?.packet?.provenance == .automatic)
        }
    }
#endif
