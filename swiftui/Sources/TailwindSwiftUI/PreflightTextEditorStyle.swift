#if os(macOS)
    import AppKit
    import Combine
    import SwiftUI

    @MainActor private func twEditorDescendants(_ view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap(twEditorDescendants)
    }
    @MainActor private func twEditorParagraph(_ resolved: NSParagraphStyle, preserving original: NSParagraphStyle)
        -> NSParagraphStyle
    {
        // Start with the framework’s exact rule, then preserve only public paragraph
        // properties. Avoid no-op setters: they can change explicit/default semantics.
        let value = resolved.mutableCopy() as! NSMutableParagraphStyle
        if value.alignment != original.alignment { value.alignment = original.alignment }
        if value.baseWritingDirection != original.baseWritingDirection {
            value.baseWritingDirection = original.baseWritingDirection
        }
        if value.firstLineHeadIndent != original.firstLineHeadIndent {
            value.firstLineHeadIndent = original.firstLineHeadIndent
        }
        if value.headIndent != original.headIndent { value.headIndent = original.headIndent }
        if value.tailIndent != original.tailIndent { value.tailIndent = original.tailIndent }
        if value.tabStops != original.tabStops { value.tabStops = original.tabStops }
        if value.defaultTabInterval != original.defaultTabInterval {
            value.defaultTabInterval = original.defaultTabInterval
        }
        if value.lineSpacing != original.lineSpacing { value.lineSpacing = original.lineSpacing }
        if value.paragraphSpacing != original.paragraphSpacing { value.paragraphSpacing = original.paragraphSpacing }
        if value.paragraphSpacingBefore != original.paragraphSpacingBefore {
            value.paragraphSpacingBefore = original.paragraphSpacingBefore
        }
        if value.minimumLineHeight != original.minimumLineHeight {
            value.minimumLineHeight = original.minimumLineHeight
        }
        if value.maximumLineHeight != original.maximumLineHeight {
            value.maximumLineHeight = original.maximumLineHeight
        }
        if value.lineHeightMultiple != original.lineHeightMultiple {
            value.lineHeightMultiple = original.lineHeightMultiple
        }
        if value.hyphenationFactor != original.hyphenationFactor {
            value.hyphenationFactor = original.hyphenationFactor
        }
        if value.usesDefaultHyphenation != original.usesDefaultHyphenation {
            value.usesDefaultHyphenation = original.usesDefaultHyphenation
        }
        if value.lineBreakMode != original.lineBreakMode { value.lineBreakMode = original.lineBreakMode }
        if value.lineBreakStrategy != original.lineBreakStrategy {
            value.lineBreakStrategy = original.lineBreakStrategy
        }
        if value.tighteningFactorForTruncation != original.tighteningFactorForTruncation {
            value.tighteningFactorForTruncation = original.tighteningFactorForTruncation
        }
        if value.allowsDefaultTighteningForTruncation != original.allowsDefaultTighteningForTruncation {
            value.allowsDefaultTighteningForTruncation = original.allowsDefaultTighteningForTruncation
        }
        if value.headerLevel != original.headerLevel { value.headerLevel = original.headerLevel }
        if value.textLists != original.textLists { value.textLists = original.textLists }
        if value.textBlocks != original.textBlocks { value.textBlocks = original.textBlocks }
        return value.copy() as! NSParagraphStyle
    }
    // PlainTextEditorStyle delegates the original String editor. SwiftUI bypasses this
    // hook for attributed editors, whose native run and composition behavior stays intact.
    struct TWPreflightTextEditorStyle: TextEditorStyle {
        func makeBody(configuration: Configuration) -> some View {
            TWNativeTextEditorContextScope {
                TWEditorParameters(content: PlainTextEditorStyle().makeBody(configuration: configuration))
            }
        }
    }
    private struct TWEditorEnvironmentScene: View {
        let environment: EnvironmentValues
        var body: some View {
            TextEditor(text: .constant("x")).textEditorStyle(.plain)
                .environment(\.self, environment).frame(width: 260, height: 140)
        }
    }
    @MainActor private final class TWEditorEnvironmentResolver: ObservableObject {
        let host = NSHostingView(rootView: TWEditorEnvironmentScene(environment: EnvironmentValues()))
        init() { host.frame = CGRect(x: 0, y: 0, width: 260, height: 140) }
        func foreground(in environment: EnvironmentValues) -> (native: NSColor, snapshot: NSColor)? {
            host.rootView = TWEditorEnvironmentScene(environment: environment)
            host.needsLayout = true
            host.layoutSubtreeIfNeeded()
            let editors = twEditorDescendants(host).compactMap { $0 as? NSTextView }
            guard editors.count == 1, let editor = editors.first, let native = editor.textColor?.copy() as? NSColor
            else { return nil }
            var snapshot: NSColor?
            editor.effectiveAppearance.performAsCurrentDrawingAppearance {
                snapshot = native.usingColorSpace(.extendedSRGB)
            }
            guard let snapshot else { return nil }
            return (native, snapshot)
        }
    }
    private struct TWEditorParameters<Content: View>: View {
        let content: Content
        @Environment(\.font) private var font
        @Environment(\.lineHeight) private var height
        @Environment(\.fontResolutionContext) private var fontContext
        @Environment(\.dynamicTypeSize) private var dynamicType
        @Environment(\.self) private var environment
        @StateObject private var environmentResolver = TWEditorEnvironmentResolver()
        var body: some View {
            let source = font ?? .body
            let resolved = source.resolve(in: fontContext).ctFont as AnyObject
            let native = (resolved as? NSObject).flatMap { $0.isKind(of: NSFont.self) ? $0 as? NSFont : nil }
            let foreground = environmentResolver.foreground(in: environment)
            TWEditorFrozenStyle(
                content: content, source: source, native: native,
                color: foreground.map { Color(nsColor: $0.snapshot) } ?? .primary, nativeColor: foreground?.native,
                height: height, dynamicType: dynamicType)
        }
    }
    private struct TWEditorFrozenStyle<Content: View>: View {
        let content: Content
        let native: NSFont?
        let nativeColor: NSColor?
        let source: Font
        let color: Color
        let dynamicType: DynamicTypeSize
        let height: AttributedString.LineHeight?
        @State private var initialFont: Font
        @State private var initialColor: Color
        @State private var initialHeight: AttributedString.LineHeight?
        @State private var initialDynamicType: DynamicTypeSize
        init(
            content: Content, source: Font, native: NSFont?, color: Color, nativeColor: NSColor?,
            height: AttributedString.LineHeight?, dynamicType: DynamicTypeSize
        ) {
            self.content = content
            self.native = native
            self.nativeColor = nativeColor
            self.height = height
            self.source = source
            self.color = color
            self.dynamicType = dynamicType
            _initialFont = State(initialValue: source)
            _initialColor = State(initialValue: color)
            _initialHeight = State(initialValue: height)
            _initialDynamicType = State(initialValue: dynamicType)
        }
        var body: some View {
            // Keep the original control graph stable while native setters receive changes.
            let resolved = native != nil && nativeColor != nil
            content.font(resolved ? initialFont : source)
                .foregroundStyle(resolved ? AnyShapeStyle(initialColor) : AnyShapeStyle(.foreground))
                .lineHeight(resolved ? initialHeight : height)
                .environment(\.dynamicTypeSize, resolved ? initialDynamicType : dynamicType)
                .background(TWEditorNativeParameters(font: native, color: nativeColor, height: height))
        }
    }
    private struct TWEditorNativeParameters: NSViewRepresentable {
        let font: NSFont?
        let color: NSColor?
        let height: AttributedString.LineHeight?
        @Environment(\.twNativeTextEditorContext) private var editorContext
        func makeNSView(context: Context) -> NSView { NSView() }
        func makeCoordinator() -> Coordinator { Coordinator() }
        func updateNSView(_ view: NSView, context: Context) {
            context.coordinator.configure(context: editorContext, font: font, color: color, height: height)
        }
        static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.stop() }
        @MainActor final class Coordinator {
            struct RuleKey: Hashable {
                let font: NSFont
                let height: AttributedString.LineHeight?
            }
            weak var context: TWNativeTextEditorContext?
            weak var editor: NSTextView?
            var observation: AnyCancellable?
            var storageObservation: NSObjectProtocol?
            let resolver = TWEditorParagraphResolver()
            var rules: [RuleKey: NSParagraphStyle] = [:]
            var frozenRule: NSParagraphStyle?
            var frozenFont: NSFont?
            var frozenColor: NSColor?
            var font: NSFont?
            var color: NSColor?
            var height: AttributedString.LineHeight?
            var generation = 0
            var pendingFullUpdate = false
            var applying = false
            func configure(
                context: TWNativeTextEditorContext?, font: NSFont?, color: NSColor?,
                height: AttributedString.LineHeight?
            ) {
                self.font = font
                self.color = color
                self.height = height
                if self.context !== context {
                    observation?.cancel()
                    self.context = context
                    observation = context?.$revision.sink { [weak self] _ in self?.schedule() }
                }
                schedule()
            }
            func schedule(repairOnly: Bool = false) {
                pendingFullUpdate = pendingFullUpdate || !repairOnly
                generation += 1
                let current = generation
                Task { @MainActor [weak self] in
                    guard let self, self.generation == current else { return }
                    let full = self.pendingFullUpdate
                    self.pendingFullUpdate = false
                    self.apply(full: full)
                }
            }
            func rule(_ height: AttributedString.LineHeight?, font: NSFont, seed: NSParagraphStyle) -> NSParagraphStyle?
            {
                let key = RuleKey(font: font, height: height)
                if let cached = rules[key] { return cached }
                guard let value = resolver.resolve(seed, font: font, height: height) else { return nil }
                rules[key] = value
                return value
            }
            func stop() {
                generation += 1
                pendingFullUpdate = false
                observation?.cancel()
                observation = nil
                context = nil
                editor = nil
                disconnectStorage()
            }
            func disconnectStorage() {
                if let storageObservation { NotificationCenter.default.removeObserver(storageObservation) }
                storageObservation = nil
            }
            func apply(full: Bool) {
                guard let font, let color, let target = context?.editor, !target.isRichText,
                    let storage = target.textStorage
                else {
                    disconnectStorage()
                    return
                }
                if target !== editor {
                    disconnectStorage()
                    editor = target
                    rules = [:]
                    frozenRule = nil
                    frozenFont = target.font
                    frozenColor = target.textColor
                    storageObservation = NotificationCenter.default.addObserver(
                        forName: NSTextStorage.didProcessEditingNotification, object: storage, queue: .main
                    ) { [weak self] _ in
                        MainActor.assumeIsolated {
                            guard let self, !self.applying else { return }
                            self.schedule(repairOnly: true)
                        }
                    }
                }
                var paragraphUpdates: [(NSRange, NSParagraphStyle)] = []
                var defaultUpdate: NSParagraphStyle?
                var typingUpdate: NSParagraphStyle?
                paragraphResolution: do {
                    let original =
                        (storage.length > 0
                            ? storage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle : nil)
                        ?? (target.typingAttributes[.paragraphStyle] as? NSParagraphStyle) ?? target
                        .defaultParagraphStyle ?? NSParagraphStyle.default
                    if frozenRule == nil { frozenRule = original.copy() as? NSParagraphStyle }
                    guard let desired = rule(height, font: font, seed: original) else { break paragraphResolution }
                    guard let baseline = frozenRule else { break paragraphResolution }
                    let update: (NSParagraphStyle) -> NSParagraphStyle? = { original in
                        let desiredStyle = twEditorParagraph(desired, preserving: original)
                        if desiredStyle.isEqual(original) { return nil }
                        // Repair only our frozen/prior rule; do not seize an externally
                        // supplied opaque paragraph rule. Public fields stay per-range.
                        guard
                            twEditorParagraph(baseline, preserving: original).isEqual(original)
                                || (full
                                    && self.rules.values.contains {
                                        twEditorParagraph($0, preserving: original).isEqual(original)
                                    })
                        else {
                            return nil
                        }
                        return desiredStyle
                    }
                    let collect: (NSParagraphStyle, NSRange) -> Void = { original, range in
                        if let style = update(original) { paragraphUpdates.append((range, style)) }
                    }
                    let defaultStyle = target.defaultParagraphStyle ?? original
                    defaultUpdate = update(defaultStyle)
                    typingUpdate = update(
                        (target.typingAttributes[.paragraphStyle] as? NSParagraphStyle) ?? defaultStyle)
                    if storage.length == 0 {
                        collect(original, NSRange(location: 0, length: 0))
                    } else {
                        storage.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: storage.length)) {
                            value, range, _ in
                            if let style = value as? NSParagraphStyle { collect(style, range) }
                        }
                    }
                }
                applying = true
                defer { applying = false }
                // Native String binding commits can reassert the shielded initial style.
                // Repair that owned value, while leaving independently changed values alone.
                if full || target.font == frozenFont, target.font != font { target.font = font }
                if full || target.textColor == frozenColor, target.textColor != color { target.textColor = color }
                if let defaultUpdate { target.defaultParagraphStyle = defaultUpdate }
                if let typingUpdate {
                    var typing = target.typingAttributes
                    typing[.paragraphStyle] = typingUpdate
                    target.typingAttributes = typing
                }
                if !paragraphUpdates.isEmpty {
                    storage.beginEditing()
                    for (range, style) in paragraphUpdates where range.length > 0 {
                        storage.addAttribute(.paragraphStyle, value: style, range: range)
                    }
                    storage.endEditing()
                }
            }
        }
    }
#endif
