import SwiftUI

struct TWLayoutSizingContent<Content: View>: View {
    let content: Content
    @ViewBuilder var body: some View {
        if content is any TWSizingSource || (content as? any TWElementDeclarationSource)?.twHasElementScope == true {
            // Native observers can hide layout values. Keep their authored position
            // while publishing the mounted receiver at this child boundary. Own
            // sources forward this receiver as non-style transport to their scope.
            TWPreferredSize(content: content, options: TWSizeOptions())
        } else if let collection = content as? any TWForEachSizingSource {
            collection.twProjectedForEachSizing()
        } else {
            content
        }
    }
}

protocol TWForEachSizingRoot: View {
    static var twCanProjectForEachSizing: Bool { get }
    func twProjectForEachSizing(_ token: UUID) -> Self
}

extension ModifiedContent: TWForEachSizingRoot where Content: TWForEachSizingRoot, Modifier: ViewModifier {
    static var twCanProjectForEachSizing: Bool {
        Content.twCanProjectForEachSizing && Modifier.Body.self == Never.self && Modifier.self != _FrameLayout.self
            && Modifier.self != _FlexFrameLayout.self && Modifier.self != _PaddingLayout.self
    }
    func twProjectForEachSizing(_ token: UUID) -> Self {
        var copy = self
        copy.content = content.twProjectForEachSizing(token)
        return copy
    }
}

protocol TWForEachSizingSource: View {
    func twProjectedForEachSizing() -> AnyView
}

extension ForEach: TWForEachSizingSource where Content: View {
    func twProjectedForEachSizing() -> AnyView { AnyView(TWForEachSizingProjection(original: self)) }
}

struct TWForEachSizingValue: Equatable, Sendable {
    let token: UUID
    let context: TWPreferredSizeContext
    let options: TWResolvedSizeOptions
    let intrinsicText: Bool

    static func == (lhs: Self, rhs: Self) -> Bool {
        let a = lhs.options
        let b = rhs.options
        return lhs.token == rhs.token && lhs.context == rhs.context && lhs.intrinsicText == rhs.intrinsicText
            && a.width == b.width && a.height == b.height && a.minWidth == b.minWidth && a.maxWidth == b.maxWidth
            && a.minHeight == b.minHeight && a.maxHeight == b.maxHeight && a.widthFraction == b.widthFraction
            && a.heightFraction == b.heightFraction && a.widthMaxContent == b.widthMaxContent
            && a.heightMaxContent == b.heightMaxContent && a.widthMinContent == b.widthMinContent
            && a.widthMinContentMinimum == b.widthMinContentMinimum && a.widthInset == b.widthInset
            && a.heightInset == b.heightInset && a.widthFractionInset == b.widthFractionInset
            && a.heightFractionInset == b.heightFractionInset
    }

    var traits: TWSizingTraits {
        var value = context.traits
        let declared = options.traits()
        value.width =
            declared.width
            ?? (options.widthFraction != nil || options.widthMaxContent || options.widthMinContent ? nil : value.width)
        value.minWidth = declared.minWidth ?? value.minWidth
        value.maxWidth = declared.maxWidth ?? value.maxWidth
        value.minHeight = declared.minHeight ?? value.minHeight
        value.maxHeight = declared.maxHeight ?? value.maxHeight
        value.widthFraction =
            declared.widthFraction
            ?? (options.width != nil || options.widthMaxContent || options.widthMinContent ? nil : value.widthFraction)
        value.heightFraction =
            declared.heightFraction ?? (options.height != nil || options.heightMaxContent ? nil : value.heightFraction)
        value.hasWidth = declared.hasWidth || value.hasWidth
        value.hasHeight = declared.hasHeight || value.hasHeight
        return value
    }
}

struct TWForEachSizingPreference: PreferenceKey {
    static var defaultValue: [TWForEachSizingValue] { [] }
    static func reduce(value: inout [TWForEachSizingValue], nextValue: () -> [TWForEachSizingValue]) {
        value += nextValue()
    }
}

struct TWForEachSizingSnapshot: Equatable, Sendable {
    private var declarations: TWSizingTraits
    init(_ traits: TWSizingTraits) {
        declarations = traits
        declarations.gridCell?.stretchContext = nil
        declarations.gridCell?.ownedInlineStretchContext = nil
        declarations.subgridRows = nil
        declarations.subgridColumns = nil
    }
    func inheritingContexts(from current: TWSizingTraits) -> TWSizingTraits {
        var value = declarations
        value.gridCell?.stretchContext = current.gridCell?.stretchContext
        value.gridCell?.ownedInlineStretchContext = current.gridCell?.ownedInlineStretchContext
        value.subgridRows = current.subgridRows
        value.subgridColumns = current.subgridColumns
        value.intrinsicSource = current.intrinsicSource
        value.intrinsicMinimum = current.intrinsicMinimum
        value.intrinsicEnvelopeMinimum = current.intrinsicEnvelopeMinimum
        value.intrinsicContentMinimum = current.intrinsicContentMinimum
        return value
    }
}

struct TWForEachSizingTraitsKey: LayoutValueKey {
    static var defaultValue: TWForEachSizingSnapshot? { nil }
}

private struct TWForEachSizingProjection<Data: RandomAccessCollection, ID: Hashable, Content: View>: View {
    let original: ForEach<Data, ID, Content>
    @State private var token = UUID()

    private func tokenized() -> ForEach<Data, ID, Content> {
        let makeContent = original.content
        var copy = original
        copy.content = { element in
            let row = makeContent(element)
            guard let root = row as? any TWForEachSizingRoot else { return row }
            return (root.twProjectForEachSizing(token) as? Content) ?? row
        }
        return copy
    }

    @ViewBuilder var body: some View {
        if (Content.self as? any TWForEachSizingRoot.Type)?.twCanProjectForEachSizing == true {
            Group(subviews: tokenized()) { subviews in
                ForEach(subviews) { TWForEachSizingLeaf(content: $0, token: token) }
            }
        } else {
            original
        }
    }
}

private struct TWForEachSizingLeaf: View {
    let content: Subview
    let token: UUID
    @State private var selected: TWForEachSizingValue?
    @State private var registered = TWPreferredSizeContext()
    @State private var priorConfiguration: TWSizingConfiguration?

    var body: some View {
        let context = selected?.context ?? registered
        let traits = selected?.traits
        // The same mounted row already has a parent receiver before its first
        // preference arrives. The token prevents unrelated nested scopes from
        // treating that receiver as their own.
        content.environment(
            \.twElementSizingReceiver, TWElementSizingReceiver(context: context, projectionToken: token)
        )
        .onPreferenceChange(TWForEachSizingPreference.self) { values in
            let matches = values.filter { $0.token == token }
            let next = matches.count == 1 ? matches.first : nil
            if selected?.context !== next?.context {
                if let previous = selected?.context, let original = priorConfiguration {
                    previous.configure(original)
                }
                priorConfiguration = next?.context.configuration
                let configuration = registered.configuration
                next?.context.configure(configuration)
            }
            registered.inherit(next?.traits ?? TWSizingTraits())
            if next != selected { selected = next }
        }
        .layoutValue(key: TWFractionContextKey.self, value: context)
        .layoutValue(key: TWPreferredWidthKey.self, value: traits?.hasWidth == true ? context : nil)
        .layoutValue(key: TWPreferredHeightKey.self, value: traits?.hasHeight == true ? context : nil)
        .layoutValue(key: TWTextIntrinsicContextKey.self, value: selected?.intrinsicText == true ? context : nil)
        // An immutable value also invalidates native parent caches when a ratio or bound changes.
        .layoutValue(key: TWForEachSizingTraitsKey.self, value: traits.map(TWForEachSizingSnapshot.init))
        .containerValue(\.twNativeSizingContext, context)
    }
}

/// Retain an admitted native sizing receiver before a metadata modifier is
/// erased. Opaque native containers keep their original rendering path.
struct TWLayoutSourceRoot<Content: View>: View, TWForEachSizingRoot {
    var content: Content
    private var token: UUID? = nil
    private var hasMountedElementReceiver = false
    init(content: Content) { self.content = content }
    static var twCanProjectForEachSizing: Bool { Content.self is any TWSizingSource.Type }
    func twProjectForEachSizing(_ token: UUID) -> Self {
        var copy = self
        copy.token = token
        return copy
    }
    @ViewBuilder var body: some View {
        if hasMountedElementReceiver {
            content
        } else if let source = content as? any TWSizingSource {
            twLayoutSourceRootContent(source, token: token)
        } else if (content as? any TWElementDeclarationSource)?.twHasElementScope == true {
            let root = TWPreferredSize(content: content, options: TWSizeOptions())
            token.map { root.twProjectForEachSizing($0) } ?? root
        } else if let collection = content as? any TWForEachSizingSource {
            collection.twProjectedForEachSizing()
        } else {
            content
        }
    }
}
@MainActor private func twLayoutSourceRootContent<Source: TWSizingSource>(_ source: Source, token: UUID?) -> AnyView {
    let root = TWPreferredSize(
        content: TWNativeSizingRoot(source: source, capturesIntrinsicText: true), options: TWSizeOptions())
    return token.map { AnyView(root.twProjectForEachSizing($0)) } ?? AnyView(root)
}
extension TWLayoutSourceRoot: TWSizingSource where Content: TWSizingSource {
    // Flattening this boundary must retain the same capture and outer-coordinate
    // declarations as its body. The native root consumes known padding once.
    private var nativeRoot: TWNativeSizingRoot<Content> {
        TWNativeSizingRoot(source: content, capturesIntrinsicText: true)
    }
    var twNativeSizingInsets: TWNativeSizingInsets { nativeRoot.twNativeSizingInsets }
    var twSizeOptions: TWSizeOptions { nativeRoot.twSizeOptions }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        nativeRoot.twSizedContent(options, metadata: metadata, context: context, theme: theme)
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        nativeRoot.twSizedGridContent(options, metadata: metadata, context: context, theme: theme, cell: cell)
    }
}
extension TWLayoutSourceRoot: TWTextIntrinsicSource where Content: TWTextIntrinsicSource {}

// Forward declarations only through the original foreground value. Native
// ownership, projection tokens and state wrappers remain in this same value.
extension TWLayoutSourceRoot: TWPaddingSource where Content: TWPaddingSource {
    var twHasPadding: Bool { content.twHasPadding }
    func twAppendingPadding(_ values: [TWResolvedPadding]) -> Self {
        var copy = self
        copy.content = content.twAppendingPadding(values)
        return copy
    }
}
extension TWLayoutSourceRoot: TWOpacityDeclarationSource where Content: TWOpacityDeclarationSource {
    func twNeutralizingOpacityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingOpacityDeclaration()
        return copy
    }
}
extension TWLayoutSourceRoot: TWVisibilityDeclarationSource where Content: TWVisibilityDeclarationSource {
    func twNeutralizingVisibilityDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingVisibilityDeclaration()
        return copy
    }
}
extension TWLayoutSourceRoot: TWTextColorDeclarationSource where Content: TWTextColorDeclarationSource {
    func twNeutralizingTextColorDeclaration() -> Self {
        var copy = self
        copy.content = content.twNeutralizingTextColorDeclaration()
        return copy
    }
}

extension TWLayoutSourceRoot: TWElementDeclarationSource {
    var twHasElementScope: Bool { (content as? any TWElementDeclarationSource)?.twHasElementScope == true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        if records.contains(where: { record in
            if case .sizingTransport(let value) = record { return value.context != nil }
            return false
        }) {
            copy.hasMountedElementReceiver = true
        }
        copy.content = twElementAppending(content, records)
        return copy
    }
}

extension TWLayoutSourceRoot: TWElementLeafProjectionSource where Content: TWElementLeafProjectionSource {
    func twElementLeaf(_ corners: [TWCornerDeclaration]) -> TWLayoutSourceRoot<Content.ElementLeaf> {
        var copy = TWLayoutSourceRoot<Content.ElementLeaf>(content: content.twElementLeaf(corners))
        copy.token = token
        copy.hasMountedElementReceiver = hasMountedElementReceiver
        return copy
    }
}
