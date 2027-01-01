import SwiftUI
import Synchronization

struct TWSizingTraits: Equatable, Sendable {
    var grow: Double? = nil
    var shrink: Double? = nil
    var basis: TW.FlexBasis? = nil
    var order: Int? = nil
    var displayNone: Bool? = nil
    var alignment: TW.Align? = nil
    var alignmentSafe: Bool? = nil
    var minWidth: CGFloat? = nil
    var maxWidth: CGFloat? = nil
    var minHeight: CGFloat? = nil
    var maxHeight: CGFloat? = nil
    var widthFraction: Double? = nil
    var heightFraction: Double? = nil
    var width: CGFloat? = nil
    var intrinsicSource: TWResolvedTextIntrinsicSource? = nil
    var projectsIntrinsicWidth = false
    var intrinsicMinimum: CGFloat? = nil
    var intrinsicEnvelopeMinimum: CGFloat? = nil
    var intrinsicContentMinimum: CGFloat? = nil
    var hasWidth = false
    var hasHeight = false
    var overflowHidden = false
    var absolutePosition: TWAbsolutePosition? = nil
    var autoMargins: Set<TW.Edge>? = nil
    var gridCell: TWGridCell? = nil
    var subgridRows: TWSubgridTracksContext? = nil
    var subgridColumns: TWSubgridTracksContext? = nil

    init() {}
    init(_ child: LayoutSubview) {
        let values = child.containerValues
        let current = child.twFractionContext?.traits ?? TWSizingTraits()
        let inherited = child[TWForEachSizingTraitsKey.self]?.inheritingContexts(from: current) ?? current
        let preferredWidth = child.twPreferredWidthContext
        let preferredHeight = child.twPreferredHeightContext
        width = preferredWidth?.traits.width ?? inherited.width
        intrinsicSource = inherited.intrinsicSource
        projectsIntrinsicWidth = inherited.projectsIntrinsicWidth
        intrinsicMinimum = inherited.intrinsicMinimum
        intrinsicEnvelopeMinimum = inherited.intrinsicEnvelopeMinimum
        intrinsicContentMinimum = inherited.intrinsicContentMinimum
        grow = child[TWGrowKey.self] ?? inherited.grow
        shrink = child[TWShrinkKey.self] ?? inherited.shrink
        basis = child[TWBasisKey.self] ?? inherited.basis
        order = child[TWOrderKey.self] ?? inherited.order
        displayNone = twOwnDisplayNone(child) ?? inherited.displayNone
        alignment = child[TWAlignKey.self] ?? inherited.alignment
        alignmentSafe = child[TWAlignSafeKey.self] ?? inherited.alignmentSafe
        minWidth = child[TWMinWidthKey.self] ?? inherited.minWidth
        maxWidth = child[TWMaxWidthKey.self] ?? inherited.maxWidth
        minHeight = child[TWMinHeightKey.self] ?? inherited.minHeight
        maxHeight = child[TWMaxHeightKey.self] ?? inherited.maxHeight
        widthFraction = child[TWFractionWidthKey.self] ?? inherited.widthFraction
        heightFraction = child[TWFractionHeightKey.self] ?? inherited.heightFraction
        hasWidth = preferredWidth != nil || inherited.hasWidth
        hasHeight = preferredHeight != nil || inherited.hasHeight
        overflowHidden = inherited.overflowHidden
        absolutePosition = child[TWAbsoluteKey.self] ?? inherited.absolutePosition
        autoMargins = child[TWAutoMarginsKey.self] ?? inherited.autoMargins
        gridCell = child[TWGridCellKey.self] ?? values.twGridCell ?? inherited.gridCell
        subgridRows = child[TWSubgridRowsKey.self] ?? values.twSubgridRows ?? inherited.subgridRows
        subgridColumns = child[TWSubgridColumnsKey.self] ?? values.twSubgridColumns ?? inherited.subgridColumns
        if let authored = child.twElementSizingMetadata { self = authored.applying(to: self) }
        if let authored = child.twElementParentLayoutTraits { self = authored.applying(to: self) }
    }
}

struct TWPreferredWidthKey: LayoutValueKey {
    static var defaultValue: TWPreferredSizeContext? { nil }
}
struct TWPreferredHeightKey: LayoutValueKey {
    static var defaultValue: TWPreferredSizeContext? { nil }
}

struct TWProposalKey: Hashable, Sendable {
    let width: UInt?
    let height: UInt?
    init(_ proposal: ProposedViewSize) {
        self.width = proposal.width.map { ($0 == 0 ? 0 : $0).bitPattern }
        self.height = proposal.height.map { ($0 == 0 ? 0 : $0).bitPattern }
    }
}

enum TWContentAxisAlignment: Hashable, Sendable {
    case start, center, end
}

struct TWSizingConfiguration: Equatable, Hashable, Sendable {
    var axes: Axis.Set = []
    var width: CGFloat? = nil
    var height: CGFloat? = nil
    var allowsProposalFractionReference = true
    var clampsGridInlineAllocation = false
    var preservesIntrinsicTextBlockSize = false
    var alignsGridStretchAtStart = false
    var contentHorizontalAlignment: TWContentAxisAlignment = .start
    var contentVerticalAlignment: TWContentAxisAlignment = .start

    func hash(into hasher: inout Hasher) {
        hasher.combine(axes.rawValue)
        hasher.combine(width.map { ($0 == 0 ? 0 : $0).bitPattern })
        hasher.combine(height.map { ($0 == 0 ? 0 : $0).bitPattern })
        hasher.combine(allowsProposalFractionReference)
        hasher.combine(clampsGridInlineAllocation)
        hasher.combine(preservesIntrinsicTextBlockSize)
        hasher.combine(alignsGridStretchAtStart)
        hasher.combine(contentHorizontalAlignment)
        hasher.combine(contentVerticalAlignment)
    }

    func fractionReference(horizontal: Bool, proposal: CGFloat?) -> CGFloat? {
        (horizontal ? width : height) ?? (allowsProposalFractionReference ? proposal : nil)
    }
}

struct TWNativeSizingBounds: Equatable, Sendable {
    let minWidth: CGFloat?, maxWidth: CGFloat?, minHeight: CGFloat?, maxHeight: CGFloat?
    init(_ traits: TWSizingTraits) {
        minWidth = traits.minWidth
        maxWidth = traits.maxWidth
        minHeight = traits.minHeight
        maxHeight = traits.maxHeight
    }
}

/// Shared native layout inputs without mutating SwiftUI observation state during Layout passes.
final class TWPreferredSizeContext: Sendable, Equatable {
    static func == (lhs: TWPreferredSizeContext, rhs: TWPreferredSizeContext) -> Bool { lhs === rhs }
    private struct State: Sendable {
        var configuration = TWSizingConfiguration()
        var traits = TWSizingTraits()
        var localTraits: TWSizingTraits?
    }
    private let storage = Mutex(State())
    var configuration: TWSizingConfiguration {
        storage.withLock { $0.configuration }
    }
    var axes: Axis.Set { configuration.axes }
    var traits: TWSizingTraits {
        storage.withLock { $0.traits }
    }
    var localTraits: TWSizingTraits {
        storage.withLock { $0.localTraits ?? $0.traits }
    }
    var bounds: TWNativeSizingBounds {
        storage.withLock { TWNativeSizingBounds($0.traits) }
    }
    func configure(_ axes: Axis.Set, width: CGFloat?, height: CGFloat?) {
        configure(TWSizingConfiguration(axes: axes, width: width, height: height))
    }
    func configure(_ value: TWSizingConfiguration) {
        storage.withLock {
            if $0.configuration != value {
                $0.configuration = value
            }
        }
    }
    func inherit(_ traits: TWSizingTraits, localTraits: TWSizingTraits? = nil) {
        storage.withLock {
            if $0.traits != traits || $0.localTraits != localTraits {
                $0.traits = traits
                $0.localTraits = localTraits
            }
        }
    }
}

enum TWSizeLength: Sendable {
    case points(CGFloat)
    case theme(TW.ThemeLength)
    case maxContent
    case minContent(TWTextIntrinsicWidth)
    case viewport(fraction: Double, horizontal: Bool)
    indirect case offset(Self, CGFloat)
    func resolve(_ theme: TW.Theme, viewport: CGSize?) -> CGFloat? {
        switch self {
        case .points(let value): value
        case .theme(let token): CGFloat(theme.length(token))
        case .maxContent, .minContent: nil
        case .viewport(let fraction, let horizontal): viewport.map { (horizontal ? $0.width : $0.height) * fraction }
        case .offset(let source, let amount): source.resolve(theme, viewport: viewport).map { max(0, $0 + amount) }
        }
    }
    var isMaxContent: Bool {
        switch self {
        case .maxContent: true
        case .offset(let source, _): source.isMaxContent
        default: false
        }
    }
    var isMinContent: Bool {
        switch self {
        case .minContent: true
        case .offset(let source, _): source.isMinContent
        default: false
        }
    }
    @MainActor func minimumContentWidth(in environment: EnvironmentValues) -> CGFloat? {
        switch self {
        case .minContent(let source): source.minimum(in: environment)
        case .offset(let source, let amount): source.minimumContentWidth(in: environment).map { max(0, $0 + amount) }
        default: nil
        }
    }
    var usesViewport: Bool {
        switch self {
        case .viewport: true
        case .offset(let source, _): source.usesViewport
        default: false
        }
    }
    func offsetting(_ amount: CGFloat) -> Self { amount == 0 ? self : .offset(self, amount) }
    func applying(lengths: [String: Double], replace: Bool) -> Self {
        switch self {
        case .offset(let source, let amount):
            return source.applying(lengths: lengths, replace: replace).offsetting(amount)
        case .theme(let token):
            if let value = lengths[token.name] { return .points(CGFloat(value)) }
            return replace ? .points(CGFloat(token.fallback)) : self
        default: return self
        }
    }
}
struct TWSizeOptions: Sendable {
    var elementPresence: TWElementSizeFields = []
    var width: TWSizeLength? = nil
    var height: TWSizeLength? = nil
    var minWidth: TWSizeLength? = nil
    var maxWidth: TWSizeLength? = nil
    var minHeight: TWSizeLength? = nil
    var maxHeight: TWSizeLength? = nil
    var widthFraction: Double? = nil
    var heightFraction: Double? = nil
    var widthFractionInset: CGFloat = 0
    var heightFractionInset: CGFloat = 0
    var deferredPadding: [TWDeferredPaddingInset] = []
    var hasDeclarations: Bool {
        !elementPresence.isEmpty || width != nil || height != nil || minWidth != nil || maxWidth != nil
            || minHeight != nil || maxHeight != nil || widthFraction != nil || heightFraction != nil
    }
    var usesViewport: Bool {
        [width, height, minWidth, maxWidth, minHeight, maxHeight].contains { $0?.usesViewport == true }
    }
    func merged(_ outer: Self) -> Self {
        let fields = outer.elementFields
        return Self(
            elementPresence: elementFields.union(fields),
            width: fields.contains(.width) ? outer.width : width,
            height: fields.contains(.height) ? outer.height : height,
            minWidth: fields.contains(.minWidth) ? outer.minWidth : minWidth,
            maxWidth: fields.contains(.maxWidth) ? outer.maxWidth : maxWidth,
            minHeight: fields.contains(.minHeight) ? outer.minHeight : minHeight,
            maxHeight: fields.contains(.maxHeight) ? outer.maxHeight : maxHeight,
            widthFraction: fields.contains(.width) ? outer.widthFraction : widthFraction,
            heightFraction: fields.contains(.height) ? outer.heightFraction : heightFraction,
            widthFractionInset: fields.contains(.width) ? outer.widthFractionInset : widthFractionInset,
            heightFractionInset: fields.contains(.height) ? outer.heightFractionInset : heightFractionInset,
            deferredPadding: twMergingPaddingInsets(
                twClearingPaddingInsets(deferredPadding, fields: .declared(outer)), outer.deferredPadding))
    }
    func applying(lengths: [String: Double], replace: Bool) -> Self {
        var value = self
        value.width = width?.applying(lengths: lengths, replace: replace)
        value.height = height?.applying(lengths: lengths, replace: replace)
        value.minWidth = minWidth?.applying(lengths: lengths, replace: replace)
        value.maxWidth = maxWidth?.applying(lengths: lengths, replace: replace)
        value.minHeight = minHeight?.applying(lengths: lengths, replace: replace)
        value.maxHeight = maxHeight?.applying(lengths: lengths, replace: replace)
        return value
    }
    func offsetting(_ insets: TWNativeSizingInsets) -> Self {
        var value = self
        value.width = width?.offsetting(insets.width)
        value.height = height?.offsetting(insets.height)
        value.minWidth = minWidth?.offsetting(insets.minWidth)
        value.maxWidth = maxWidth?.offsetting(insets.maxWidth)
        value.minHeight = minHeight?.offsetting(insets.minHeight)
        value.maxHeight = maxHeight?.offsetting(insets.maxHeight)
        if widthFraction != nil { value.widthFractionInset += insets.width }
        if heightFraction != nil { value.heightFractionInset += insets.height }
        let fields = TWPaddingInsetFields.declared(self)
        let deferred = insets.deferredPadding.map {
            TWDeferredPaddingInset(id: $0.id, fields: $0.fields.intersection(fields))
        }
        value.deferredPadding = twMergingPaddingInsets(value.deferredPadding, deferred)
        return value
    }
    func resolved(_ theme: TW.Theme, viewport: CGSize? = nil, minimumContentWidth: CGFloat? = nil)
        -> TWResolvedSizeOptions
    {
        TWResolvedSizeOptions(
            width: width?.resolve(theme, viewport: viewport), height: height?.resolve(theme, viewport: viewport),
            minWidth: minWidth?.resolve(theme, viewport: viewport),
            maxWidth: maxWidth?.resolve(theme, viewport: viewport),
            minHeight: minHeight?.resolve(theme, viewport: viewport),
            maxHeight: maxHeight?.resolve(theme, viewport: viewport),
            widthFraction: widthFraction, heightFraction: heightFraction,
            widthMaxContent: width?.isMaxContent ?? false, heightMaxContent: height?.isMaxContent ?? false,
            widthMinContent: width?.isMinContent ?? false, widthMinContentMinimum: minimumContentWidth,
            widthInset: -widthFractionInset, heightInset: -heightFractionInset,
            widthFractionInset: widthFractionInset, heightFractionInset: heightFractionInset,
            deferredPadding: deferredPadding,
            elementPresence: elementFields)
    }
}
struct TWResolvedSizeOptions: Sendable {
    var width: CGFloat? = nil
    var height: CGFloat? = nil
    var minWidth: CGFloat? = nil
    var maxWidth: CGFloat? = nil
    var minHeight: CGFloat? = nil
    var maxHeight: CGFloat? = nil
    var widthFraction: Double? = nil
    var heightFraction: Double? = nil
    var widthMaxContent = false
    var heightMaxContent = false
    var widthMinContent = false
    var widthMinContentMinimum: CGFloat? = nil
    var widthInset: CGFloat = 0
    var heightInset: CGFloat = 0
    var widthFractionInset: CGFloat = 0
    var heightFractionInset: CGFloat = 0
    var intrinsicSourceOverride: TWResolvedTextIntrinsicSource? = nil
    var intrinsicContentPadding: CGFloat = 0
    var capturesIntrinsicText = false
    var deferredPadding: [TWDeferredPaddingInset] = []
    var elementPresence: TWElementSizeFields = []
    // An empty set still identifies the mounted Resize consumer before dragging.
    var resizeAxes: Axis.Set? = nil
}

/// Native padding outside each authored size declaration, without allocation state.
struct TWNativeSizingInsets: Sendable {
    var width: CGFloat = 0, height: CGFloat = 0
    var minWidth: CGFloat = 0, maxWidth: CGFloat = 0
    var minHeight: CGFloat = 0, maxHeight: CGFloat = 0
    var deferredPadding: [TWDeferredPaddingInset] = []
    func padding(_ size: CGSize) -> Self {
        Self(
            width: width + size.width, height: height + size.height,
            minWidth: minWidth + size.width, maxWidth: maxWidth + size.width,
            minHeight: minHeight + size.height, maxHeight: maxHeight + size.height, deferredPadding: deferredPadding)
    }
    func resetting(_ options: TWSizeOptions) -> Self {
        var value = self
        if options.width != nil || options.widthFraction != nil { value.width = 0 }
        if options.height != nil || options.heightFraction != nil { value.height = 0 }
        if options.minWidth != nil { value.minWidth = 0 }
        if options.maxWidth != nil { value.maxWidth = 0 }
        if options.minHeight != nil { value.minHeight = 0 }
        if options.maxHeight != nil { value.maxHeight = 0 }
        value.deferredPadding = twClearingPaddingInsets(deferredPadding, fields: .declared(options))
        return value
    }
}
protocol TWNativeSpacerSource: View {}
extension Spacer: TWNativeSpacerSource {}
extension ModifiedContent: TWNativeSpacerSource where Content: TWNativeSpacerSource, Modifier: ViewModifier {}

protocol TWSizingSource: View {
    var twNativeSizingInsets: TWNativeSizingInsets { get }
    var twSizeOptions: TWSizeOptions { get }
    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView
}
extension TWSizingSource {
    var twNativeSizingInsets: TWNativeSizingInsets { TWNativeSizingInsets() }
    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView {
        twNativeTextIntrinsicContent(self, source: source)
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        twGridItemNativeContent(
            twSizedContent(options, metadata: metadata, context: context, theme: theme),
            cell: cell, sourceAware: self is any TWTextIntrinsicSource)
    }
}
@MainActor protocol TWSizeThemeOverride {
    func applySizingTheme(_ options: TWSizeOptions) -> TWSizeOptions
    func applySizingEnvironment(_ theme: TW.Theme) -> TW.Theme
}
private protocol TWNativeModifierType {
    static var twNativeModifierType: ObjectIdentifier { get }
}
extension ModifiedContent: TWNativeModifierType {
    fileprivate static var twNativeModifierType: ObjectIdentifier { ObjectIdentifier(Modifier.self) }
}

func twNativeModifierType(of sample: Any) -> ObjectIdentifier? {
    (type(of: sample) as? any TWNativeModifierType.Type)?.twNativeModifierType
}

@MainActor private let twNativeFixedFrameModifierType: ObjectIdentifier? =
    twNativeModifierType(of: Color.clear.frame(width: 0))
@MainActor private let twNativeFlexFrameModifierType: ObjectIdentifier? =
    twNativeModifierType(of: Color.clear.frame(minWidth: 0))
@MainActor private let twNativePaddingModifierType: ObjectIdentifier? =
    twNativeModifierType(of: Color.clear.padding(0))

@MainActor func twIsNativeFixedFrameModifier(_ type: Any.Type) -> Bool {
    twNativeFixedFrameModifierType == ObjectIdentifier(type)
}

@MainActor func twIsNativeFrameModifier(_ type: Any.Type) -> Bool {
    let id = ObjectIdentifier(type)
    return id == twNativeFixedFrameModifierType || id == twNativeFlexFrameModifierType
}

@MainActor func twIsNativePaddingModifier(_ type: Any.Type) -> Bool {
    twNativePaddingModifierType == ObjectIdentifier(type)
}

@MainActor func twIsNativeFrameOrPaddingModifier(_ type: Any.Type) -> Bool {
    twIsNativeFrameModifier(type) || twIsNativePaddingModifier(type)
}

protocol TWSizeBoundaryModifier {}

protocol TWExplicitPaddingGeometryModifier {
    var twExplicitPaddingGeometry: (extent: CGSize, changesGeometry: Bool) { get }
}

struct TWExplicitPaddingModifier: ViewModifier, TWExplicitPaddingGeometryModifier {
    let insets: EdgeInsets
    nonisolated var twExplicitPaddingGeometry: (extent: CGSize, changesGeometry: Bool) {
        let width = insets.leading + insets.trailing
        let height = insets.top + insets.bottom
        return (
            CGSize(width: width, height: height),
            insets.top != 0 || insets.leading != 0 || insets.bottom != 0 || insets.trailing != 0
        )
    }
    func body(content: Content) -> some View {
        if insets == EdgeInsets() {
            content
        } else {
            content.padding(insets)
        }
    }
}

@MainActor func twIsNativeSizeBoundary<Modifier>(_ modifier: Modifier) -> Bool {
    modifier is any TWSizeBoundaryModifier || twIsNativeFrameOrPaddingModifier(Modifier.self)
}

func twExplicitNativePaddingGeometry<Modifier>(_ modifier: Modifier) -> (
    extent: CGSize, changesGeometry: Bool
)? {
    (modifier as? any TWExplicitPaddingGeometryModifier)?.twExplicitPaddingGeometry
}

func twExplicitNativePaddingInsets<Modifier>(_ modifier: Modifier) -> CGSize? {
    twExplicitNativePaddingGeometry(modifier)?.extent
}

extension ModifiedContent: TWSizingSource where Content: TWSizingSource, Modifier: ViewModifier {
    @MainActor private var sizeBoundary: Bool {
        twIsNativeSizeBoundary(modifier)
    }
    private var nativePaddingInsets: CGSize? {
        twExplicitNativePaddingInsets(modifier)
    }
    var twNativeSizingInsets: TWNativeSizingInsets {
        guard !sizeBoundary else { return TWNativeSizingInsets() }
        let inherited = content.twNativeSizingInsets
        return nativePaddingInsets.map { inherited.padding($0) } ?? inherited
    }
    var twSizeOptions: TWSizeOptions {
        if sizeBoundary { return TWSizeOptions() }
        let options = content.twSizeOptions
        return (modifier as? any TWSizeThemeOverride)?.applySizingTheme(options) ?? options
    }
    func twNativeIntrinsicContent(_ source: TWResolvedTextIntrinsicSource?) -> AnyView {
        let child = content.twNativeIntrinsicContent(source)
        if twIsNativeFrameOrPaddingModifier(Modifier.self) {
            return AnyView(TWNativeFrameIntrinsicEnvelope(content: child, modifier: modifier))
        }
        return AnyView(child.modifier(modifier))
    }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        // A native-only modifier chain belongs inside the authored utility
        // frame. Source consumers explicitly opt into leaf capture below it.
        if !content.twSizeOptions.hasDeclarations {
            let native =
                options.capturesIntrinsicText || options.intrinsicSourceOverride != nil
                ? twNativeIntrinsicContent(options.intrinsicSourceOverride) : AnyView(self)
            return AnyView(
                TWNativeSize(
                    content: native, options: options, metadata: metadata, context: context,
                    spacer: self is any TWNativeSpacerSource, resetInheritedSizing: false))
        }
        if sizeBoundary {
            return twNativeSizeBoundaryContent(self, options: options, metadata: metadata, context: context)
        }
        var inner = options
        if let padding = nativePaddingInsets {
            inner = options.insetting(width: padding.width, height: padding.height)
        }
        let inherited = (modifier as? any TWSizeThemeOverride)?.applySizingEnvironment(theme) ?? theme
        return AnyView(
            content.twSizedContent(inner, metadata: metadata, context: context, theme: inherited).modifier(modifier))
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        if !content.twSizeOptions.hasDeclarations {
            let native = twNativeIntrinsicContent(cell.intrinsicSource ?? options.intrinsicSourceOverride)
            var outer = cell
            outer.intrinsicSource = nil
            return AnyView(
                TWNativeSize(
                    content: twGridItemNativeContent(native, cell: outer, sourceAware: true), options: options,
                    metadata: metadata, context: context, spacer: self is any TWNativeSpacerSource,
                    resetInheritedSizing: false))
        }
        if sizeBoundary {
            if twIsNativeFrameOrPaddingModifier(Modifier.self) {
                let inner = TWPreferredSize(
                    content: TWNativeSizingRoot(source: content, capturesIntrinsicText: true), options: TWSizeOptions(),
                    intrinsicSource: cell.intrinsicSource)
                let envelope = TWNativeFrameIntrinsicEnvelope(content: inner, modifier: modifier)
                var outer = cell
                outer.intrinsicSource = nil
                return AnyView(
                    TWNativeSize(
                        content: twGridItemNativeContent(envelope, cell: outer, sourceAware: true), options: options,
                        metadata: metadata, context: context, spacer: self is any TWNativeSpacerSource,
                        resetInheritedSizing: true))
            }
            return AnyView(
                TWNativeSize(
                    content: twGridItemNativeContent(self, cell: cell), options: options,
                    metadata: metadata, context: context, spacer: self is any TWNativeSpacerSource,
                    resetInheritedSizing: true))
        }
        let inner = nativePaddingInsets.map { options.insetting(width: $0.width, height: $0.height) } ?? options
        let inherited = (modifier as? any TWSizeThemeOverride)?.applySizingEnvironment(theme) ?? theme
        return AnyView(
            content.twSizedGridContent(inner, metadata: metadata, context: context, theme: inherited, cell: cell)
                .modifier(modifier))
    }

}

extension Text: TWSizingSource, TWTextIntrinsicSource {
    var twSizeOptions: TWSizeOptions { TWSizeOptions() }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        AnyView(
            TWNativeSize(
                content: self, options: options,
                metadata: metadata, context: context, spacer: false, resetInheritedSizing: false))
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        var resolved = cell
        if resolved.intrinsicSource == nil { resolved.intrinsicSource = options.intrinsicSourceOverride }
        return AnyView(
            TWNativeSize(
                content: twGridItemNativeContent(self, cell: resolved), options: options,
                metadata: metadata, context: context, spacer: false, resetInheritedSizing: false))
    }
}

protocol TWTransitionScalarSizingSource: View {
    func twTransferringTransitionScalarSize() -> (Self, TWResolvedSizeOptions)?
}

struct TWPreferredSize<Content: View>: View, TWSizingSource, TWForEachSizingRoot, TWTransitionScalarSizingSource {
    var content: Content
    var laterElementRecords: [TWResolvedElementRecord] = []
    private var explicitElementFields: TWElementSizeFields = []
    private var admitsElementScope = false
    private var transferredTransitionSize = false
    private let own: TWSizeOptions
    private var forEachProjectionToken: UUID? = nil
    private var intrinsicSourceOverride: TWResolvedTextIntrinsicSource? = nil
    @State private var context = TWPreferredSizeContext()
    @State private var windowSize: CGSize?
    @Environment(\.twTheme) private var theme
    @Environment(\.self) private var environment
    @Environment(\.twViewportSize) private var viewport
    @Environment(\.twHasViewport) private var hasViewport
    init(
        content: Content, width: CGFloat? = nil, height: CGFloat? = nil,
        minWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, maxHeight: CGFloat? = nil,
        widthFraction: Double? = nil, heightFraction: Double? = nil
    ) {
        self.content = content
        own = TWSizeOptions(
            width: width.map(TWSizeLength.points), height: height.map(TWSizeLength.points),
            minWidth: minWidth.map(TWSizeLength.points), maxWidth: maxWidth.map(TWSizeLength.points),
            minHeight: minHeight.map(TWSizeLength.points), maxHeight: maxHeight.map(TWSizeLength.points),
            widthFraction: widthFraction, heightFraction: heightFraction)
    }
    init(
        content: Content, options: TWSizeOptions, intrinsicSource: TWResolvedTextIntrinsicSource? = nil,
        elementFields: TWElementSizeFields = [], admitElementScope: Bool = false
    ) {
        self.content = content
        var declared = options
        declared.elementPresence.formUnion(elementFields)
        own = declared
        intrinsicSourceOverride = intrinsicSource
        explicitElementFields = elementFields
        admitsElementScope = admitElementScope
    }
    func twRebindingCornerContent<New: View>(_ content: New) -> TWPreferredSize<New> {
        var copy = TWPreferredSize<New>(content: content, options: own, intrinsicSource: intrinsicSourceOverride)
        copy.forEachProjectionToken = forEachProjectionToken
        copy._context = _context
        copy._windowSize = _windowSize
        copy._theme = _theme
        copy._environment = _environment
        copy._viewport = _viewport
        copy._hasViewport = _hasViewport
        copy.explicitElementFields = explicitElementFields
        copy.laterElementRecords = laterElementRecords
        copy.admitsElementScope = admitsElementScope
        copy.transferredTransitionSize = transferredTransitionSize
        return copy
    }
    func twTransferringTransitionScalarSize() -> (Self, TWResolvedSizeOptions)? {
        let fields = ownElementFields
        guard !fields.isEmpty, fields.subtracting([.width, .height]).isEmpty,
            laterElementRecords.isEmpty
        else { return nil }
        var copy = self
        var size = TWResolvedSizeOptions()
        if let source = content as? any TWTransitionScalarSizingSource {
            guard let (projected, inherited) = source.twTransferringTransitionScalarSize(),
                let inner = projected as? Content
            else { return nil }
            copy.content = inner
            size = inherited
        } else if (content as? any TWElementDeclarationSource)?.twHasElementScope == true {
            return nil
        }
        if fields.contains(.width) {
            guard case .points(let value)? = own.width else { return nil }
            size.width = value
        }
        if fields.contains(.height) {
            guard case .points(let value)? = own.height else { return nil }
            size.height = value
        }
        size.elementPresence.formUnion(fields)
        copy.transferredTransitionSize = true
        return (copy, size)
    }
    static var twCanProjectForEachSizing: Bool { true }
    func twProjectForEachSizing(_ token: UUID) -> Self {
        var copy = self
        copy.forEachProjectionToken = token
        // A reused view value must not share its reference-type initial seed across native rows.
        copy._context = State(initialValue: TWPreferredSizeContext())
        return copy
    }
    var twNativeSizingInsets: TWNativeSizingInsets {
        // Its body emits the merged declarations together at this sizing layer.
        ((content as? any TWSizingSource)?.twNativeSizingInsets ?? TWNativeSizingInsets()).resetting(twSizeOptions)
    }
    var twSizeOptions: TWSizeOptions { (content as? any TWSizingSource)?.twSizeOptions.merged(own) ?? own }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        if ownsElementDeclaration {
            return AnyView(
                twElementAppending(
                    self,
                    [
                        .sizingTransport(
                            TWElementSizingTransport(
                                context: context,
                                capturesIntrinsicText: options.capturesIntrinsicText,
                                intrinsicSource: options.intrinsicSourceOverride,
                                outerNativePadding: options.outerNativePadding(relativeTo: metadata),
                                runtimeResize: options.runtimeResize))
                    ]))
        }
        if let inner = content as? any TWSizingSource {
            return inner.twSizedContent(options, metadata: metadata, context: context, theme: theme)
        }
        if (content as? any TWElementDeclarationSource)?.twHasElementScope == true {
            // Neutral declaration carriers still have an actual owned element.
            // Export this mounted receiver without inventing any cold styles.
            return AnyView(
                twElementAppending(
                    content,
                    [
                        .sizingTransport(
                            TWElementSizingTransport(
                                context: context, capturesIntrinsicText: true,
                                intrinsicSource: options.intrinsicSourceOverride,
                                projectionToken: forEachProjectionToken,
                                outerNativePadding: options.outerNativePadding(relativeTo: metadata),
                                runtimeResize: options.runtimeResize))
                    ]))
        }
        return AnyView(
            TWNativeSize(
                content: content, options: options, metadata: metadata, context: context,
                spacer: content is any TWNativeSpacerSource, resetInheritedSizing: false))
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        if ownsElementDeclaration {
            var cell = cell
            if cell.stretchWidth, metadata.maxWidth != nil, content is any TWTextIntrinsicSource {
                // The earlier owned box can cap its own inline allocation.
                // Keep the native caller wrappers outside that allocation.
                cell.ownedInlineStretchContext = context
            }
            return twGridItemNativeContent(
                twElementAppending(
                    self,
                    [
                        .sizingTransport(
                            TWElementSizingTransport(
                                context: context,
                                capturesIntrinsicText: options.capturesIntrinsicText,
                                intrinsicSource: cell.intrinsicSource ?? options.intrinsicSourceOverride,
                                outerNativePadding: options.outerNativePadding(relativeTo: metadata)))
                    ]), cell: cell)
        }
        if let inner = content as? any TWSizingSource {
            return inner.twSizedGridContent(options, metadata: metadata, context: context, theme: theme, cell: cell)
        }
        return AnyView(
            TWNativeSize(
                content: twGridItemNativeContent(content, cell: cell), options: options,
                metadata: metadata, context: context, spacer: content is any TWNativeSpacerSource,
                resetInheritedSizing: false))
    }

    var ownElementFields: TWElementSizeFields { own.elementFields.union(explicitElementFields) }
    var ownsElementDeclaration: Bool { admitsElementScope || !ownElementFields.isEmpty }
    private var elementSizingRecord: TWElementSizingDeclaration {
        var value = own.resolved(
            theme, viewport: hasViewport ? viewport : windowSize,
            minimumContentWidth: own.width?.minimumContentWidth(in: environment))
        if intrinsicSourceOverride != nil { value.intrinsicSourceOverride = intrinsicSourceOverride }
        return TWElementSizingDeclaration(
            value, fields: ownElementFields, context: context,
            projectionToken: forEachProjectionToken, intrinsicText: content is any TWTextIntrinsicSource)
    }
    @ViewBuilder var body: some View {
        if transferredTransitionSize {
            content
        } else if ownsElementDeclaration {
            let record = TWResolvedElementRecord.sizing(elementSizingRecord)
            Group {
                if case .points? = own.width, twNativeFrameSeparatesAuthoredTextMinimum(content) {
                    TWElementScope(content: content, records: [record] + laterElementRecords)
                } else {
                    TWElementDeclaration(content: content, own: [record], later: laterElementRecords)
                }
            }
            .background {
                #if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
                    if own.usesViewport && !hasViewport {
                        TWWindowViewportReader { size in
                            if windowSize != size { windowSize = size }
                        }.accessibilityHidden(true)
                    }
                #endif
            }
        } else {
            nativeBody
        }
    }
    private var nativeBody: some View {
        let declared = twSizeOptions
        let hasElement = (content as? any TWElementDeclarationSource)?.twHasElementScope == true
        let needsNeutralReceiver = hasElement && !(content is any TWSizingSource)
        var options = declared.resolved(
            theme, viewport: hasViewport ? viewport : windowSize,
            minimumContentWidth: declared.width?.minimumContentWidth(in: environment))
        if intrinsicSourceOverride != nil { options.intrinsicSourceOverride = intrinsicSourceOverride }
        let rendered = twSizedContent(options, metadata: options, context: context, theme: theme)
            .background {
                #if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
                    if declared.usesViewport && !hasViewport {
                        TWWindowViewportReader { size in
                            if windowSize != size { windowSize = size }
                        }.accessibilityHidden(true)
                    }
                #endif
            }
        return Group(subviews: rendered) { subviews in
            ForEach(subviews) { subview in
                // Keep the native projection path stable when siblings appear or disappear.
                let mounted =
                    needsNeutralReceiver ? context : (subview.containerValues.twNativeSizingContext ?? context)
                let receiver = hasElement ? TWElementSizingReceiver(context: mounted) : nil
                TWPreferredSizeValues(
                    content: subview.environment(\.twElementSizingReceiver, receiver), options: options,
                    context: mounted,
                    intrinsicText: content is any TWTextIntrinsicSource, projectionToken: forEachProjectionToken)
            }
        }
    }
}
extension TWPreferredSize: TWNativeSpacerSource where Content: TWNativeSpacerSource {}

private struct TWPreferredSizeValues<Content: View>: View {
    let content: Content
    let options: TWResolvedSizeOptions
    let context: TWPreferredSizeContext
    var intrinsicText = false
    var projectionToken: UUID? = nil
    var publishSizing = true
    var body: some View {
        let publishedContext = publishSizing ? context : nil
        content
            .layoutValue(
                key: TWElementSizingMetadataKey.self, value: publishSizing ? TWElementSizingMetadata(options) : nil
            )
            .layoutValue(key: TWFractionContextKey.self, value: publishedContext)
            .layoutValue(key: TWTextIntrinsicContextKey.self, value: intrinsicText ? publishedContext : nil)
            .layoutValue(
                key: TWPreferredWidthKey.self,
                value: options.width != nil || options.widthFraction != nil || options.widthMaxContent
                    || options.widthMinContent ? publishedContext : nil
            )
            .layoutValue(
                key: TWPreferredHeightKey.self,
                value: options.height != nil || options.heightFraction != nil || options.heightMaxContent
                    ? publishedContext : nil
            )
            .preference(
                key: TWForEachSizingPreference.self,
                value: (publishSizing ? projectionToken : nil).map {
                    [TWForEachSizingValue(token: $0, context: context, options: options, intrinsicText: intrinsicText)]
                } ?? [])
    }
}
@MainActor func twElementPreferredSizeValues<V: View>(
    _ content: V, options: TWResolvedSizeOptions,
    context: TWPreferredSizeContext, intrinsicText: Bool = false, projectionToken: UUID? = nil,
    publishSizing: Bool = true
) -> some View {
    // A crossed native frame owns the parent's layout item. Its inner box
    // still resolves sizing locally, but must not export its fraction or
    // allocation context through the frame's outer projected subview.
    TWPreferredSizeValues(
        content: content, options: options, context: context, intrinsicText: intrinsicText,
        projectionToken: projectionToken, publishSizing: publishSizing
    )
    .containerValue(\.twNativeSizingContext, publishSizing ? context : nil)
    .containerValue(
        \.twElementSizingPublication,
        publishSizing
            ? TWElementSizingPublication(
                options: options,
                context: context, intrinsicText: intrinsicText, projectionToken: projectionToken) : nil)
}

/// Immutable authored metadata and its mounted allocation receiver travel
/// together through native observer boundaries. This packet never measures or
/// rewrites the original foreground.
struct TWElementSizingPublication: Sendable {
    let options: TWResolvedSizeOptions
    let context: TWPreferredSizeContext
    let intrinsicText: Bool
    let projectionToken: UUID?
}
private struct TWElementSizingPublicationKey: ContainerValueKey {
    static let defaultValue: TWElementSizingPublication? = nil
}
extension ContainerValues {
    var twElementSizingPublication: TWElementSizingPublication? {
        get { self[TWElementSizingPublicationKey.self] }
        set { self[TWElementSizingPublicationKey.self] = newValue }
    }
}

/// Layout values must be on the parent's actual projected child, rather than
/// only below an original observer or the element's transparent collection.
struct TWElementParentSizingContent<Content: View>: View {
    let content: Content
    var body: some View {
        Group(subviews: content) { children in
            ForEach(children) { child in
                TWElementParentSizingLeaf(
                    content: child,
                    publication: child.containerValues.twElementSizingPublication)
            }
        }
    }
}
private struct TWElementParentSizingLeaf<Content: View>: View {
    let content: Content
    let publication: TWElementSizingPublication?
    var body: some View {
        let options = publication?.options
        let context = publication?.context
        content
            .layoutValue(key: TWElementSizingMetadataKey.self, value: options.map(TWElementSizingMetadata.init))
            .layoutValue(key: TWFractionContextKey.self, value: context)
            .layoutValue(key: TWTextIntrinsicContextKey.self, value: publication?.intrinsicText == true ? context : nil)
            .layoutValue(
                key: TWPreferredWidthKey.self,
                value: options.map {
                    $0.width != nil || $0.widthFraction != nil || $0.widthMaxContent || $0.widthMinContent
                } == true ? context : nil
            )
            .layoutValue(
                key: TWPreferredHeightKey.self,
                value: options.map {
                    $0.height != nil || $0.heightFraction != nil || $0.heightMaxContent
                } == true ? context : nil
            )
            .preference(
                key: TWForEachSizingPreference.self,
                value: publication.flatMap { packet in
                    packet.projectionToken.map {
                        [
                            TWForEachSizingValue(
                                token: $0, context: packet.context,
                                options: packet.options, intrinsicText: packet.intrinsicText)
                        ]
                    }
                } ?? [])
    }
}

private struct TWNativeSizeLeaf: View {
    let content: Subview
    let options: TWResolvedSizeOptions
    let metadata: TWResolvedSizeOptions
    let resetInheritedSizing: Bool
    let sharedContext: TWPreferredSizeContext
    let single: Bool
    let isTextContent: Bool
    @State private var independentContext = TWPreferredSizeContext()
    @Environment(\.twElementSizingReceiver) private var inheritedReceiver
    @Environment(\.twTextAlignment) private var inheritedTWTextAlignment
    @Environment(\.multilineTextAlignment) private var inheritedMultilineTextAlignment
    var body: some View {
        // Declarations can cover a native collection; allocation belongs to each leaf.
        let context = single ? sharedContext : independentContext
        let receiver =
            resetInheritedSizing ? TWElementSizingReceiver(context: context, nativeBoundary: true) : inheritedReceiver
        let inheritedTextAlignment: TextAlignment? =
            isTextContent
            ? (inheritedTWTextAlignment
                ?? (inheritedMultilineTextAlignment != .leading ? inheritedMultilineTextAlignment : .leading))
            : nil
        TWPreferredSizeValues(
            content: TWUnifiedSizeLayout(
                options: options, metadata: metadata,
                context: context, resetInheritedSizing: resetInheritedSizing,
                childTextAlignment: content.containerValues.twTextAlignment,
                inheritedTextAlignment: inheritedTextAlignment
            ) {
                content.environment(\.twElementSizingReceiver, receiver)
            },
            options: options, context: context
        )
        .containerValue(\.twNativeSizingContext, context)
    }
}

private struct TWNativeSizingContextKey: ContainerValueKey {
    static let defaultValue: TWPreferredSizeContext? = nil
}
extension ContainerValues {
    var twNativeSizingContext: TWPreferredSizeContext? {
        get { self[TWNativeSizingContextKey.self] }
        set { self[TWNativeSizingContextKey.self] = newValue }
    }
}

// Transparent sources keep raw declarations during sizing negotiation. Apply
// native author-position offsets only when the source renders its root.
struct TWNativeSizingRoot<Source: TWSizingSource>: View, TWSizingSource {
    var source: Source
    var capturesIntrinsicText = false
    var twSizeOptions: TWSizeOptions { source.twSizeOptions.offsetting(source.twNativeSizingInsets) }
    func twSizedContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme
    ) -> AnyView {
        var resolved = options
        resolved.capturesIntrinsicText = resolved.capturesIntrinsicText || capturesIntrinsicText
        return source.twSizedContent(resolved, metadata: metadata, context: context, theme: theme)
    }
    func twSizedGridContent(
        _ options: TWResolvedSizeOptions, metadata: TWResolvedSizeOptions,
        context: TWPreferredSizeContext, theme: TW.Theme, cell: TWGridCell
    ) -> AnyView {
        source.twSizedGridContent(options, metadata: metadata, context: context, theme: theme, cell: cell)
    }

    var body: some View { TWPreferredSize(content: self, options: TWSizeOptions()) }
}

@MainActor func twNativeSizeBoundaryContent<Content: View>(
    _ content: Content, options: TWResolvedSizeOptions,
    metadata: TWResolvedSizeOptions, context: TWPreferredSizeContext
) -> AnyView {
    AnyView(
        TWNativeSize(
            content: content, options: options, metadata: metadata, context: context,
            spacer: content is any TWNativeSpacerSource, resetInheritedSizing: true))
}

private struct TWNativeSize<Content: View>: View {
    let content: Content
    let options: TWResolvedSizeOptions
    let metadata: TWResolvedSizeOptions
    let context: TWPreferredSizeContext
    let spacer: Bool
    let resetInheritedSizing: Bool
    @ViewBuilder var body: some View {
        let isTextContent = content is any TWTextIntrinsicSource
        if spacer && options.usesNativeScalarSpacerFrame {
            let configuration = context.configuration
            let _ = context.inherit(metadata.traits())
            twNativeScalarSpacerFrame(content, options: options, configuration: configuration)
        } else {
            Group(subviews: twNativeTextIntrinsicContent(content, source: options.intrinsicSourceOverride)) {
                subviews in
                ForEach(subviews) { subview in
                    TWNativeSizeLeaf(
                        content: subview, options: options, metadata: metadata,
                        resetInheritedSizing: resetInheritedSizing, sharedContext: context,
                        single: subviews.count == 1, isTextContent: isTextContent)
                }
            }
        }
    }
}

extension TWResolvedSizeOptions {
    var usesNativeScalarSpacerFrame: Bool {
        widthFraction == nil && heightFraction == nil && !widthMaxContent && !widthMinContent && !heightMaxContent
    }
}

/// Keep the native Spacer connected to its actual stack axis instead of
/// inserting an axis-neutral custom Layout between the two.
@MainActor func twNativeScalarSpacerFrame<Content: View>(
    _ content: Content,
    options: TWResolvedSizeOptions, configuration: TWSizingConfiguration
) -> some View {
    func dimension(_ fixed: CGFloat?, minimum: CGFloat?, maximum: CGFloat?, allocated: Bool) -> (
        minimum: CGFloat?, ideal: CGFloat?, maximum: CGFloat?
    ) {
        let high = maximum.map { max(minimum ?? 0, $0) }
        guard let fixed else { return (minimum, high, high) }
        let preferred = min(high ?? .infinity, max(minimum ?? 0, fixed))
        return allocated ? (0, preferred, .infinity) : (preferred, preferred, preferred)
    }
    let horizontal = dimension(
        options.width, minimum: options.minWidth, maximum: options.maxWidth,
        allocated: configuration.axes.contains(.horizontal))
    let vertical = dimension(
        options.height, minimum: options.minHeight, maximum: options.maxHeight,
        allocated: configuration.axes.contains(.vertical))
    return content.frame(
        minWidth: horizontal.minimum, idealWidth: horizontal.ideal, maxWidth: horizontal.maximum,
        minHeight: vertical.minimum, idealHeight: vertical.ideal, maxHeight: vertical.maximum)
}

extension TWResolvedSizeOptions {
    func insetting(width: CGFloat, height: CGFloat) -> Self {
        Self(
            width: self.width.map { max(0, $0 - width) }, height: self.height.map { max(0, $0 - height) },
            minWidth: minWidth.map { max(0, $0 - width) }, maxWidth: maxWidth.map { max(0, $0 - width) },
            minHeight: minHeight.map { max(0, $0 - height) }, maxHeight: maxHeight.map { max(0, $0 - height) },
            widthFraction: widthFraction, heightFraction: heightFraction,
            widthMaxContent: widthMaxContent, heightMaxContent: heightMaxContent,
            widthMinContent: widthMinContent, widthMinContentMinimum: widthMinContentMinimum.map { max(0, $0 - width) },
            widthInset: widthInset + width, heightInset: heightInset + height,
            widthFractionInset: widthFractionInset, heightFractionInset: heightFractionInset,
            intrinsicSourceOverride: intrinsicSourceOverride, intrinsicContentPadding: intrinsicContentPadding + width,
            capturesIntrinsicText: capturesIntrinsicText, deferredPadding: deferredPadding,
            elementPresence: elementPresence, resizeAxes: resizeAxes)
    }
    func traits() -> TWSizingTraits {
        var traits = TWSizingTraits()
        let pending = pendingPaddingFields
        traits.minWidth = pending.contains(.minWidth) ? nil : minWidth
        traits.maxWidth = pending.contains(.maxWidth) ? nil : maxWidth
        traits.minHeight = pending.contains(.minHeight) ? nil : minHeight
        traits.maxHeight = pending.contains(.maxHeight) ? nil : maxHeight
        traits.width = pending.contains(.width) ? nil : width
        traits.widthFraction = pending.contains(.width) ? nil : widthFraction
        traits.heightFraction = pending.contains(.height) ? nil : heightFraction
        traits.hasWidth = width != nil || widthFraction != nil || widthMaxContent || widthMinContent
        traits.hasHeight = height != nil || heightFraction != nil || heightMaxContent
        return traits
    }
}

/// Measure a declared minimum against the original native child's actual
/// zero proposal. A descendant's intrinsic packet is not this element's
/// declared minimum, and must not replace a precise authored scalar.
func twDeclaredNativeMinContentWidth(_ child: LayoutSubview, minimum: CGFloat, height: CGFloat?) -> CGFloat {
    let nativeMinimum = child.sizeThatFits(ProposedViewSize(width: 0, height: height)).width
    let requested = max(minimum, nativeMinimum)
    let measured = child.sizeThatFits(ProposedViewSize(width: requested, height: height)).width
    return max(requested, measured)
}

private struct TWUnifiedSizeLayout: Layout {
    let options: TWResolvedSizeOptions
    let metadata: TWResolvedSizeOptions
    let context: TWPreferredSizeContext
    let resetInheritedSizing: Bool
    let childTextAlignment: TextAlignment?
    let inheritedTextAlignment: TextAlignment?

    private func prepare(_ proposal: ProposedViewSize, _ subviews: Subviews) -> TWResolvedSizeOptions {
        let child = subviews[0]
        let config = context.configuration
        let gridAllocation = TWSizingTraits(child).gridCell?.stretchContext
        for inner in child.twSizingContexts {
            // The enclosing Grid owns its cell allocation independently of utility bounds.
            guard inner !== gridAllocation, inner !== context else { continue }
            // A caller-authored native size boundary receives the parent's
            // allocation itself. Its original child receives the proposal made
            // by that native boundary, rather than inheriting allocation axes
            // (or a containing width) from outside it.
            if resetInheritedSizing {
                inner.configure([], width: nil, height: nil)
            } else {
                inner.configure(config)
            }
        }
        let combined = options
        let definiteX = config.axes.contains(.horizontal) || combined.width != nil || combined.widthFraction != nil
        let definiteY = config.axes.contains(.vertical) || combined.height != nil || combined.heightFraction != nil
        child.twTableAllocation?.setExpandsToProposal(definiteX)
        child.twFlexAllocation?.setExpandsHeightToProposal(definiteY)
        var traits = TWSizingTraits(child)
        let declared = metadata.traits()
        traits.minWidth = declared.minWidth ?? (resetInheritedSizing ? nil : traits.minWidth)
        traits.maxWidth = declared.maxWidth ?? (resetInheritedSizing ? nil : traits.maxWidth)
        traits.minHeight = declared.minHeight ?? (resetInheritedSizing ? nil : traits.minHeight)
        traits.maxHeight = declared.maxHeight ?? (resetInheritedSizing ? nil : traits.maxHeight)
        traits.width =
            declared.width
            ?? (metadata.widthFraction != nil || metadata.widthMaxContent || metadata.widthMinContent
                || resetInheritedSizing ? nil : traits.width)
        if metadata.widthFraction != nil {
            traits.projectsIntrinsicWidth = true
        } else if declared.hasWidth {
            traits.projectsIntrinsicWidth = false
        }
        traits.widthFraction =
            declared.widthFraction
            ?? (metadata.width != nil || metadata.widthMaxContent || metadata.widthMinContent || resetInheritedSizing
                ? nil : traits.widthFraction)
        traits.heightFraction =
            declared.heightFraction
            ?? (metadata.height != nil || metadata.heightMaxContent || resetInheritedSizing
                ? nil : traits.heightFraction)
        traits.hasWidth = declared.hasWidth || (!resetInheritedSizing && traits.hasWidth)
        traits.hasHeight = declared.hasHeight || (!resetInheritedSizing && traits.hasHeight)
        context.inherit(traits)
        return combined
    }
    private func childProposal(
        _ proposal: ProposedViewSize, options: TWResolvedSizeOptions, minimumContentWidth: CGFloat?
    ) -> ProposedViewSize {
        let config = context.configuration
        func dimension(
            _ proposed: CGFloat?, fixed: CGFloat?, fraction: Double?, maxContent: Bool, minimum: CGFloat?,
            maximum: CGFloat?, reference: CGFloat?, inset: CGFloat, axis: Axis.Set
        ) -> CGFloat? {
            if config.axes.contains(axis), let proposed, proposed.isFinite { return max(0, proposed) }
            let low = minimum ?? 0
            let high = max(low, maximum ?? .infinity)
            let value: CGFloat?
            if let fixed {
                value = fixed
            } else if let fraction {
                if !config.axes.isEmpty && reference == nil {
                    value = nil
                } else {
                    let available = reference ?? proposed.flatMap { $0.isFinite ? $0 + inset : nil }
                    value = available.map { max(0, $0 * fraction - inset) }
                }
            } else {
                value = maxContent ? nil : proposed
            }
            return value.map { min(high, max(low, $0)) }
        }
        return ProposedViewSize(
            width: dimension(
                proposal.width, fixed: options.width ?? minimumContentWidth, fraction: options.widthFraction,
                maxContent: options.widthMaxContent,
                minimum: options.minWidth, maximum: options.maxWidth, reference: config.width,
                inset: options.widthInset, axis: .horizontal),
            height: dimension(
                proposal.height, fixed: options.height, fraction: options.heightFraction,
                maxContent: options.heightMaxContent,
                minimum: options.minHeight, maximum: options.maxHeight, reference: config.height,
                inset: options.heightInset, axis: .vertical))
    }
    private func plan(_ proposal: ProposedViewSize, _ subviews: Subviews) -> (size: CGSize, child: ProposedViewSize) {
        let combined = prepare(proposal, subviews)
        let minimumContentWidth: CGFloat?
        if combined.widthMinContent, let minimum = combined.widthMinContentMinimum {
            minimumContentWidth = twDeclaredNativeMinContentWidth(
                subviews[0], minimum: minimum, height: proposal.height)
        } else {
            minimumContentWidth = nil
        }
        var child = childProposal(proposal, options: combined, minimumContentWidth: minimumContentWidth)
        var size = subviews[0].sizeThatFits(child)
        func dimension(_ measured: CGFloat, target: CGFloat?, fixed: Bool, minimum: CGFloat?, maximum: CGFloat?)
            -> CGFloat
        {
            let result = fixed ? target ?? measured : measured
            return min(max(minimum ?? 0, maximum ?? .infinity), max(minimum ?? 0, result))
        }
        func result(_ measured: CGSize) -> CGSize {
            CGSize(
                width: dimension(
                    measured.width, target: child.width,
                    fixed: combined.width != nil || combined.widthFraction != nil || combined.widthMaxContent
                        || minimumContentWidth != nil,
                    minimum: combined.minWidth, maximum: combined.maxWidth),
                height: dimension(
                    measured.height, target: child.height,
                    fixed: combined.height != nil || combined.heightFraction != nil || combined.heightMaxContent,
                    minimum: combined.minHeight, maximum: combined.maxHeight))
        }
        let first = result(size)
        let reflowWidth = child.width == nil && first.width != size.width
        let reflowHeight = child.height == nil && first.height != size.height
        if reflowWidth || reflowHeight {
            if reflowWidth { child.width = first.width }
            if reflowHeight { child.height = first.height }
            size = subviews[0].sizeThatFits(child)
        }
        var final = result(size)
        if reflowWidth { final.width = first.width }
        if reflowHeight { final.height = first.height }
        // Source metadata can first appear while the native child is measured.
        // Publish that completed metadata without changing the native plan.
        _ = prepare(proposal, subviews)
        let source = TWSizingTraits(subviews[0])
        let nativeFloor = subviews[0].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
        // Native observers can erase layout values while retaining the source's
        // alignment coordinates. Recover only a verified native contribution.
        let recoverSource = options.capturesIntrinsicText || options.intrinsicSourceOverride != nil
        let measuredMinimum =
            recoverSource && source.intrinsicEnvelopeMinimum == nil && source.intrinsicMinimum == nil
            ? twTextIntrinsicMinimum(subviews[0], includeAutomatic: true) : nil
        let baseMinimum = source.intrinsicEnvelopeMinimum ?? source.intrinsicMinimum ?? measuredMinimum ?? nativeFloor
        let contentMinimum =
            source.intrinsicContentMinimum ?? source.intrinsicEnvelopeMinimum ?? source.intrinsicMinimum
            ?? measuredMinimum
        let preferredMinimum: CGFloat
        if let width = combined.width {
            preferredMinimum = width
        } else if combined.widthMaxContent {
            preferredMinimum = subviews[0].sizeThatFits(.unspecified).width
        } else if let source = minimumContentWidth {
            preferredMinimum = source
        } else {
            preferredMinimum = baseMinimum
        }
        let minimum = min(
            max(combined.minWidth ?? 0, combined.maxWidth ?? .infinity), max(combined.minWidth ?? 0, preferredMinimum))
        var completed = context.traits
        completed.intrinsicMinimum = minimum > 0 ? minimum : nil
        completed.intrinsicEnvelopeMinimum = minimum > 0 ? minimum + options.intrinsicContentPadding : nil
        completed.intrinsicContentMinimum = contentMinimum.flatMap {
            $0 > 0 ? $0 + options.intrinsicContentPadding : nil
        }
        context.inherit(completed)
        return (final, child)
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        return plan(proposal, subviews).size
    }
    private func resolvedTextAlignment(for child: LayoutSubview) -> TextAlignment? {
        childTextAlignment ?? child[TWTextAlignmentKey.self] ?? child.containerValues.twTextAlignment
            ?? inheritedTextAlignment
    }
    private func horizontalPlacement(
        for child: LayoutSubview, rtl: Bool
    ) -> (anchor: UnitPoint, isCenter: Bool, isRight: Bool) {
        switch resolvedTextAlignment(for: child) {
        case .center:
            return (.top, true, false)
        case .trailing:
            return rtl ? (.topLeading, false, false) : (.topTrailing, false, true)
        case .leading:
            return rtl ? (.topTrailing, false, true) : (.topLeading, false, false)
        case nil:
            return (.topLeading, false, false)
        }
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        var child = plan(proposal, subviews).child
        // A native frame can replace an axis proposal with this layout's measured size.
        // Placement uses that resolved size rather than applying the percentage again.
        if options.widthFraction != nil { child.width = bounds.width }
        if options.heightFraction != nil { child.height = bounds.height }
        let placement = horizontalPlacement(for: subviews[0], rtl: subviews.layoutDirection == .rightToLeft)
        let x: CGFloat =
            placement.isCenter
            ? bounds.midX
            : (placement.isRight ? bounds.maxX : bounds.minX)
        subviews[0].place(at: CGPoint(x: x, y: bounds.minY), anchor: placement.anchor, proposal: child)
    }

    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout ()
    ) -> CGFloat? {
        guard !subviews.isEmpty else { return nil }
        let child = subviews[0]
        let planned = plan(proposal, subviews)
        if twIsTextContentGuide(guide), let minimum = context.traits.intrinsicContentMinimum {
            return guide == twTextContentStart ? 0 : minimum
        }
        if options.widthFraction != nil, let required = context.traits.intrinsicMinimum {
            if guide == twProjectedTextStart { return 0 }
            if guide == twProjectedTextAvailable { return proposal.width }
            if guide == twProjectedTextMinimum { return required }
        }
        let dimensions = child.dimensions(in: planned.child)
        let placement = horizontalPlacement(for: child, rtl: subviews.layoutDirection == .rightToLeft)
        let offsetX: CGFloat =
            placement.isCenter
            ? (bounds.width - dimensions.width) / 2
            : (placement.isRight ? bounds.width - dimensions.width : 0)
        return dimensions[explicit: guide].map { $0 + offsetX }
    }

}

// Native horizontal text flow uses width for the inline axis and height for the block axis.
extension View {
    public func inlineSize(_ value: Double) -> some View { w(value) }
    public func blockSize(_ value: Double) -> some View { h(value) }
    public func minInlineSize(_ value: Double) -> some View { minW(value) }
    public func maxInlineSize(_ value: Double) -> some View { maxW(value) }
    public func minBlockSize(_ value: Double) -> some View { minH(value) }
    public func maxBlockSize(_ value: Double) -> some View { maxH(value) }
    public func inlineFraction(_ fraction: Double) -> some View { wFraction(fraction) }
    public func blockFraction(_ fraction: Double) -> some View { hFraction(fraction) }
    public func inlineFull() -> some View { wFull() }
    public func blockFull() -> some View { hFull() }
    public func inlineSize(_ token: TW.ThemeLength) -> some View { w(token) }
    public func blockSize(_ token: TW.ThemeLength) -> some View { h(token) }
    public func minInlineSize(_ token: TW.ThemeLength) -> some View { minW(token) }
    public func maxInlineSize(_ token: TW.ThemeLength) -> some View { maxW(token) }
    public func minBlockSize(_ token: TW.ThemeLength) -> some View { minH(token) }
    public func maxBlockSize(_ token: TW.ThemeLength) -> some View { maxH(token) }
}
