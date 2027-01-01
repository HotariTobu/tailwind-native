import Combine
import SwiftUI

#if os(iOS) || os(visionOS)
    import UIKit
#endif

#if os(macOS)
    import AppKit

    // The layout reads an immutable attributed-string copy, never the live text view or
    // its TextKit network. Each proposal creates a separate native layout network.
    struct TWNativeFieldContentSnapshot: @unchecked Sendable {
        let source: NSAttributedString
        let lineFragmentPadding: CGFloat
        let textInsets: CGSize
        let chromeInsets: CGSize
        let usesFontLeading: Bool
        let usesHyphenation: Bool
        let maximumNumberOfLines: Int
        let lineBreakMode: NSLineBreakMode
        let emptyLineHeight: CGFloat

        @MainActor init?(editor: NSTextView) {
            guard !editor.isFieldEditor,
                let manager = editor.textLayoutManager,
                manager.twCanMeasureCopy(linksMayBeDetected: editor.isAutomaticLinkDetectionEnabled),
                let container = manager.textContainer,
                container.isSimpleRectangularTextContainer,
                container.exclusionPaths.isEmpty,
                let storage = editor.textStorage
            else { return nil }
            let copied = NSMutableAttributedString(attributedString: storage)
            let full = NSRange(location: 0, length: copied.length)
            var hasAttachment = false
            copied.enumerateAttributes(in: full) { attributes, range, _ in
                if attributes[.attachment] != nil { hasAttachment = true }
                for (key, value) in attributes {
                    if let value = value as? NSCopying {
                        copied.addAttribute(key, value: value.copy(with: nil), range: range)
                    }
                }
            }
            guard !hasAttachment else { return nil }
            if let font = editor.typingAttributes[.font] ?? editor.font {
                copied.enumerateAttribute(.font, in: full) { value, range, _ in
                    if value == nil { copied.addAttribute(.font, value: font, range: range) }
                }
            }
            source = NSAttributedString(attributedString: copied)
            lineFragmentPadding = container.lineFragmentPadding
            textInsets = editor.textContainerInset
            if let scroll = editor.enclosingScrollView {
                chromeInsets = CGSize(
                    width: max(0, scroll.bounds.width - scroll.contentSize.width),
                    height: max(0, scroll.bounds.height - scroll.contentSize.height))
            } else {
                chromeInsets = .zero
            }
            usesFontLeading = manager.usesFontLeading
            usesHyphenation = manager.usesHyphenation
            maximumNumberOfLines = container.maximumNumberOfLines
            lineBreakMode = container.lineBreakMode
            if let document = manager.textContentManager?.documentRange {
                manager.ensureLayout(for: document)
                manager.enumerateTextLayoutFragments(
                    from: document.location,
                    options: [.ensuresLayout, .ensuresExtraLineFragment]
                ) { _ in true }
            }
            emptyLineHeight = manager.usageBoundsForTextContainer.height
        }

        func matches(_ other: Self) -> Bool {
            source.isEqual(to: other.source) && lineFragmentPadding == other.lineFragmentPadding
                && textInsets == other.textInsets && chromeInsets == other.chromeInsets
                && usesFontLeading == other.usesFontLeading && usesHyphenation == other.usesHyphenation
                && maximumNumberOfLines == other.maximumNumberOfLines && lineBreakMode == other.lineBreakMode
                && emptyLineHeight == other.emptyLineHeight
        }

        var minimumWidth: CGFloat {
            let wrapping: TW.TextIntrinsicWrap = lineBreakMode == .byWordWrapping ? .normal : .nowrap
            let text =
                twTextIntrinsicMetrics(source, locale: .current, wrapping: wrapping, hyphens: .manual)?.minimum ?? 0
            return ceil(max(0, text + lineFragmentPadding * 2 + textInsets.width * 2 + chromeInsets.width))
        }

        func size(width: CGFloat?) -> CGSize {
            let storage = NSTextContentStorage()
            let manager = NSTextLayoutManager()
            let outerWidth = textInsets.width * 2 + chromeInsets.width
            let container = NSTextContainer(
                size: CGSize(
                    width: width.map { max(0, $0 - outerWidth) } ?? .greatestFiniteMagnitude,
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
            let contentHeight = source.length == 0 ? emptyLineHeight : used.maxY
            return CGSize(
                width: ceil(max(0, used.maxX + lineFragmentPadding + outerWidth)),
                height: ceil(max(0, contentHeight + textInsets.height * 2 + chromeInsets.height)))
        }
    }
#endif

extension TW {
    public enum FieldSizing: Sendable { case fixed, content }
}

private struct TWFieldSizingOwnerKey: EnvironmentKey {
    static let defaultValue: TWFieldSizingOwner? = nil
}
extension EnvironmentValues {
    fileprivate var twFieldSizingOwner: TWFieldSizingOwner? {
        get { self[TWFieldSizingOwnerKey.self] }
        set { self[TWFieldSizingOwnerKey.self] = newValue }
    }
}

@MainActor private final class TWFieldSizingOwner: ObservableObject {
    let sizing = TWPreferredSizeContext()
    #if os(macOS) || os(iOS) || os(visionOS)
        @Published private(set) var snapshot: TWNativeFieldContentSnapshot?
        @Published private(set) var hasNativeEditor = false
        private weak var editor: TWNativeTextEditorPlatformTextView?
        private var observation: NSKeyValueObservation?
        private var fontObservation: NSKeyValueObservation?
        private var delegateObservation: NSKeyValueObservation?
        private var edits: AnyCancellable?
        private var scheduled = false
        func attach(_ editor: TWNativeTextEditorPlatformTextView?) {
            guard self.editor !== editor else { return }
            observation?.invalidate()
            fontObservation?.invalidate()
            delegateObservation?.invalidate()
            edits?.cancel()
            self.editor = editor
            if let editor {
                observation = editor.textLayoutManager?.observe(\.usageBoundsForTextContainer, options: [.new]) {
                    [weak self] _, _ in
                    Task { @MainActor in self?.schedule() }
                }
                delegateObservation = editor.textLayoutManager?.observe(\.delegate, options: [.new]) {
                    [weak self] _, _ in
                    Task { @MainActor in self?.schedule() }
                }
                fontObservation = editor.observe(\.font, options: [.new]) { [weak self] _, _ in
                    Task { @MainActor in self?.schedule() }
                }
                edits = NotificationCenter.default.publisher(
                    for: NSTextStorage.didProcessEditingNotification, object: editor.textStorage
                )
                .sink { [weak self] _ in Task { @MainActor in self?.schedule() } }
            }
            schedule()
        }
        func schedule() {
            guard !scheduled else { return }
            scheduled = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.scheduled = false
                let editor = self.editor
                let next = editor.flatMap(TWNativeFieldContentSnapshot.init)
                guard self.editor === editor else { return }
                if self.hasNativeEditor != (editor != nil) { self.hasNativeEditor = editor != nil }
                if let current = self.snapshot, let next, current.matches(next) { return }
                if self.snapshot == nil && next == nil { return }
                self.snapshot = next
            }
        }
    #endif
}

private struct TWFieldSizingView<Content: View>: View, TWSizingSource, TWTextIntrinsicSource {
    var content: Content
    let mode: TW.FieldSizing
    let active: Bool
    var declared: TWResolvedSizeOptions? = nil
    var suppliedContext: TWPreferredSizeContext? = nil
    var nativeSizing: TWFieldSizingNativeOptions? = nil
    var elementBounds: TWElementSizingDeclaration? = nil
    @StateObject private var own = TWFieldSizingOwner()
    @Environment(\.twFieldSizingOwner) private var inherited
    var twSizeOptions: TWSizeOptions { (content as? any TWSizingSource)?.twSizeOptions ?? TWSizeOptions() }
    var twNativeSizingInsets: TWNativeSizingInsets {
        (content as? any TWSizingSource)?.twNativeSizingInsets ?? TWNativeSizingInsets()
    }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        AnyView(
            TWFieldSizingView(
                content: content, mode: mode, active: active,
                declared: elementBounds?.applying(to: metadata) ?? metadata, suppliedContext: context,
                nativeSizing: TWFieldSizingNativeOptions(options: options, metadata: metadata, theme: theme),
                elementBounds: elementBounds))
    }
    @ViewBuilder var body: some View {
        Group(subviews: content) { subviews in
            if !subviews.isEmpty {
                if nativeSizing == nil { TWNativeSizingRoot(source: self) } else { rendered }
            }
        }
    }
    private var rendered: some View {
        let owner = inherited ?? own
        let context = suppliedContext ?? owner.sizing
        return scoped(owner: owner, context: context)
            .environment(\.twFieldSizingOwner, active ? owner : inherited)
            .layoutValue(key: TWFractionContextKey.self, value: context)
            .layoutValue(key: TWTextIntrinsicContextKey.self, value: context)
            .containerValue(\.twNativeSizingContext, context)
    }
    @ViewBuilder private func scoped(owner: TWFieldSizingOwner, context: TWPreferredSizeContext) -> some View {
        #if os(macOS) || os(iOS) || os(visionOS)
            TWNativeTextEditorContextScope {
                TWFieldSizingConsumer(
                    content: measuredContent(owner: owner, context: context), owner: owner, context: context,
                    controls: inherited == nil, mode: mode, active: active, declared: declared)
            }
        #else
            TWFieldSizingConsumer(
                content: measuredContent(owner: owner, context: context), owner: owner, context: context,
                controls: inherited == nil, mode: mode, active: active, declared: declared)
        #endif
    }
    @ViewBuilder private func measuredContent(owner: TWFieldSizingOwner, context: TWPreferredSizeContext) -> some View {
        if let nativeSizing {
            TWFieldSizingNativeContent(
                content: content, owner: owner, sizing: nativeSizing, context: context,
                usesContent: inherited == nil && active && mode == .content)
        } else {
            content
        }
    }

}

private struct TWFieldSizingNativeOptions {
    let options: TWResolvedSizeOptions
    let metadata: TWResolvedSizeOptions
    let theme: TW.Theme
}

private struct TWFieldSizingNativeContent<Content: View>: View {
    let content: Content
    @ObservedObject var owner: TWFieldSizingOwner
    let sizing: TWFieldSizingNativeOptions
    let context: TWPreferredSizeContext
    let usesContent: Bool
    var body: some View {
        var nativeContent = content
        var options = sizing.options
        #if os(macOS) || os(iOS) || os(visionOS)
            // A native TextEditor reports zero for an unspecified width. Its actual
            // TextKit preference supplies this query without changing the declaration.
            if usesContent && options.widthMaxContent, let snapshot = owner.snapshot {
                let width = snapshot.size(width: nil).width
                options.width = width
                nativeContent = twElementAppending(content, [.nativeFieldMaxContentWidth(width)])
            }
        #endif
        return TWPreferredSize(content: nativeContent, options: TWSizeOptions())
            .twSizedContent(options, metadata: sizing.metadata, context: context, theme: sizing.theme)
    }
}

private struct TWFieldSizingConsumer<Content: View>: View {
    let content: Content
    @ObservedObject var owner: TWFieldSizingOwner
    let context: TWPreferredSizeContext
    let controls: Bool
    let mode: TW.FieldSizing
    let active: Bool
    let declared: TWResolvedSizeOptions?
    #if os(macOS) || os(iOS) || os(visionOS)
        @Environment(\.twNativeTextEditorContext) private var editorContext
    #endif
    var body: some View {
        #if os(macOS) || os(iOS) || os(visionOS)
            layout.onReceive(editorContext?.$revision.eraseToAnyPublisher() ?? Just(0).eraseToAnyPublisher()) { _ in
                if controls { owner.attach(editorContext?.editor) }
            }.onAppear { if controls { owner.attach(editorContext?.editor) } }
                .onDisappear { if controls { owner.attach(nil) } }
        #else
            layout
        #endif
    }
    private var layout: some View {
        var enabled = controls && active && mode == .content
        #if os(macOS) || os(iOS) || os(visionOS)
            if owner.hasNativeEditor && owner.snapshot == nil { enabled = false }
        #endif
        var layout = TWFieldSizingLayout(enabled: enabled, declared: declared, context: context)
        #if os(macOS) || os(iOS) || os(visionOS)
            layout.snapshot = owner.snapshot
        #endif
        return layout { content }
    }
}

private struct TWFieldSizingLayout: Layout {
    let enabled: Bool
    let declared: TWResolvedSizeOptions?
    let context: TWPreferredSizeContext
    #if os(macOS) || os(iOS) || os(visionOS)
        var snapshot: TWNativeFieldContentSnapshot?
    #endif
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let original = child.sizeThatFits(proposal)
        var traits = TWSizingTraits(child)
        let declaration = declared?.traits()
        traits.hasWidth = declaration?.hasWidth == true || traits.hasWidth
        traits.hasHeight = declaration?.hasHeight == true || traits.hasHeight
        traits.minWidth = declaration?.minWidth ?? traits.minWidth
        traits.maxWidth = declaration?.maxWidth ?? traits.maxWidth
        traits.minHeight = declaration?.minHeight ?? traits.minHeight
        traits.maxHeight = declaration?.maxHeight ?? traits.maxHeight
        context.inherit(traits)
        guard enabled else { return original }
        var ideal = child.sizeThatFits(.unspecified)
        #if os(macOS) || os(iOS) || os(visionOS)
            if let snapshot { ideal = snapshot.size(width: nil) }
        #endif
        var width = original.width
        if !traits.hasWidth && !context.configuration.axes.contains(.horizontal) {
            let low = traits.minWidth ?? 0
            let high = max(low, traits.maxWidth ?? .infinity)
            var preferred = ideal.width
            #if os(macOS) || os(iOS) || os(visionOS)
                if let snapshot, let available = proposal.width, available > 0, available.isFinite {
                    preferred = max(snapshot.minimumWidth, min(preferred, available))
                }
            #endif
            width = min(high, max(low, preferred))
        }
        width = child.sizeThatFits(ProposedViewSize(width: width, height: proposal.height)).width
        var height: CGFloat? = proposal.height
        #if os(macOS) || os(iOS) || os(visionOS)
            if let snapshot, !traits.hasHeight && !context.configuration.axes.contains(.vertical) {
                let low = traits.minHeight ?? 0
                let high = max(low, traits.maxHeight ?? .infinity)
                height = min(high, max(low, snapshot.size(width: width).height))
            }
        #endif
        return child.sizeThatFits(ProposedViewSize(width: width, height: height))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
    func spacing(subviews: Subviews, cache: inout ()) -> ViewSpacing { subviews.first?.spacing ?? ViewSpacing() }
    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        subviews.first?.dimensions(in: ProposedViewSize(bounds.size))[explicit: guide]
    }
    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
        cache: inout ()
    ) -> CGFloat? {
        subviews.first?.dimensions(in: ProposedViewSize(bounds.size))[explicit: guide]
    }
}

extension View {
    /// Changes native field size preferences while preserving its original editor.
    public func fieldSizing(_ mode: TW.FieldSizing, _ active: Bool = true) -> some View {
        TWFieldSizingView(content: self, mode: mode, active: active).twAdmittingElementScope()
    }
    public func fieldSizingContent(_ active: Bool = true) -> some View { fieldSizing(.content, active) }
    public func fieldSizingFixed(_ active: Bool = true) -> some View { fieldSizing(.fixed, active) }
}

// Forward declarations only through the original foreground value. Native
// ownership, projection tokens and state wrappers remain in this same value.
extension TWFieldSizingView: TWPaddingSource where Content: TWPaddingSource {
    var twHasPadding: Bool { content.twHasPadding }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = content.twAppendingPadding(values)
        return copy
    }
}
extension TWFieldSizingView: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension TWFieldSizingView: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension TWFieldSizingView: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}

extension TWFieldSizingView: TWElementDeclarationSource {
    var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.content = twElementAppending(content, records)
        return copy
    }
}

extension TWFieldSizingView: TWElementLeafProjectionSource where Content: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> TWFieldSizingView<Content.ElementLeaf> {
        var copy = TWFieldSizingView<Content.ElementLeaf>(
            content: content.twElementLeaf(corners), mode: mode, active: active,
            declared: declared, suppliedContext: suppliedContext, nativeSizing: nativeSizing,
            elementBounds: elementBounds)
        copy._own = _own
        copy._inherited = _inherited
        return copy
    }
}

@MainActor private protocol TWElementFieldBoundsConsumer: View {
    func twApplyingFieldBounds(_ declaration: TWElementSizingDeclaration) -> Self
}

extension TWFieldSizingView: TWElementFieldBoundsConsumer {
    fileprivate func twApplyingFieldBounds(_ declaration: TWElementSizingDeclaration) -> Self {
        var copy = self
        copy.elementBounds = declaration
        return copy
    }
}

@MainActor func twFieldSizingElementForeground<Content: View>(_ content: Content, state: TWElementState) -> Content {
    guard let field = content as? any TWElementFieldBoundsConsumer else { return content }
    var fields = state.sizingFields
    // The original editor still supplies the intrinsic keywords. Only
    // definite bounds are constraints on its measurement.
    if state.sizing.widthMinContent || state.sizing.widthMaxContent { fields.remove(.width) }
    if state.sizing.heightMaxContent { fields.remove(.height) }
    guard !fields.isEmpty else { return content }
    let contentBounds = state.borderSizing.insetting(
        width: state.padding.horizontal + state.border.horizontal,
        height: state.padding.vertical + state.border.vertical)
    return field.twApplyingFieldBounds(TWElementSizingDeclaration(contentBounds, fields: fields)) as! Content
}
