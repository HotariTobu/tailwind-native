import SwiftUI
import Synchronization

struct TWBoxInsets: Equatable, Sendable {
    var top: CGFloat = 0, right: CGFloat = 0, bottom: CGFloat = 0, left: CGFloat = 0
    var horizontal: CGFloat { left + right }
    var vertical: CGFloat { top + bottom }
    subscript(side: TWPaddingSide) -> CGFloat {
        get {
            switch side {
            case .top: top
            case .right: right
            case .bottom: bottom
            case .left: left
            }
        }
        set {
            switch side {
            case .top: top = newValue
            case .right: right = newValue
            case .bottom: bottom = newValue
            case .left: left = newValue
            }
        }
    }
}

struct TWElementGeometry: Equatable, Sendable {
    let contentBox: CGRect
    let paddingBox: CGRect
    let borderBox: CGRect
}

/// Each mounted original leaf owns its geometry; reused view values share no registry.
final class TWElementGeometryContext: Sendable {
    private let storage = Mutex<TWElementGeometry?>(nil)
    var geometry: TWElementGeometry? {
        storage.withLock { $0 }
    }
    func update(_ value: TWElementGeometry) {
        storage.withLock { if $0 != value { $0 = value } }
    }
}

#if DEBUG
    /// Passive test diagnostics retain the actual mounted owners, not a second
    /// rendering of the original source. Geometry is read after public placement.
    struct TWElementGeometrySample: Equatable, Sendable {
        let geometry: TWElementGeometryContext
        let allocation: TWPreferredSizeContext
        let projectionToken: UUID?
        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.geometry === rhs.geometry && lhs.allocation === rhs.allocation
                && lhs.projectionToken == rhs.projectionToken
        }
    }
    struct TWElementGeometryPreference: PreferenceKey {
        static let defaultValue: [TWElementGeometrySample] = []
        static func reduce(value: inout [TWElementGeometrySample], nextValue: () -> [TWElementGeometrySample]) {
            value += nextValue()
        }
    }
#endif

private struct TWElementGeometryContextKey: ContainerValueKey {
    static let defaultValue: TWElementGeometryContext? = nil
}
extension ContainerValues {
    var twElementGeometryContext: TWElementGeometryContext? {
        get { self[TWElementGeometryContextKey.self] }
        set { self[TWElementGeometryContextKey.self] = newValue }
    }
}

enum TWResolvedElementRecord {
    case sizing(TWElementSizingDeclaration)
    case sizingTransport(TWElementSizingTransport)
    case authoredTextIntrinsic(TWResolvedTextIntrinsicSource)
    case nativeFieldMaxContentWidth(CGFloat)
    case padding([TWResolvedPadding])
    case boxSizing(TW.BoxSizing)
    case aspectRatio(CGFloat)
    case borderInsets(TWBoxInsets)
    case background(Color)
    case backgroundConsumer(UUID, Color)
    case backgroundRelay(UUID)
    case decoration(TWElementDecorationOperation)
    case layoutTrait(TWElementLayoutTraitOperation)
    case z(Int)
}

struct TWElementState {
    var sizing = TWResolvedSizeOptions()
    var sizingFields: TWElementSizeFields = []
    var preferredContext: TWPreferredSizeContext?
    var sizingTransport: TWElementSizingTransport?
    var projectionToken: UUID?
    var intrinsicText = false
    var nativeFieldMaxContentWidth: CGFloat?
    let originalNativeTextDeclaration: Bool
    var padding = TWBoxInsets()
    var scopedPaddingEdges: Set<TWPaddingSide> = []
    var border = TWBoxInsets()
    var boxSizing = TW.BoxSizing.border
    var aspectRatio: CGFloat? = nil
    var background: Color?
    var decoration = TWElementDecorationState()
    var backgroundRelays: [UUID] = []
    var parentLayoutTraits = TWElementParentLayoutTraits()
    var ownZ: Int?
    var runtimeResize: TWRuntimeResizeSize {
        guard let sizingTransport, !sizingTransport.crossesNativeSizeBoundary else { return TWRuntimeResizeSize() }
        return sizingTransport.runtimeResize
    }
    var outerNativePadding: CGSize {
        guard let sizingTransport, !sizingTransport.crossesNativeSizeBoundary else { return .zero }
        return sizingTransport.outerNativePadding
    }

    init(
        _ records: [TWResolvedElementRecord], originalGridText: Bool = false,
        originalNativeTextDeclaration: Bool = false
    ) {
        self.originalNativeTextDeclaration = originalNativeTextDeclaration
        for record in records {
            switch record {
            case .sizing(let next):
                sizing = next.applying(to: sizing)
                sizingFields.formUnion(next.fields)
                if preferredContext == nil { preferredContext = next.context }
                if projectionToken == nil { projectionToken = next.projectionToken }
                intrinsicText = intrinsicText || next.intrinsicText
            case .sizingTransport(let value):
                if value.context != nil || sizingTransport == nil { sizingTransport = value }
                sizing.capturesIntrinsicText = sizing.capturesIntrinsicText || value.capturesIntrinsicText
                if sizing.intrinsicSourceOverride == nil { sizing.intrinsicSourceOverride = value.intrinsicSource }
                if projectionToken == nil { projectionToken = value.projectionToken }
            case .authoredTextIntrinsic(let source):
                sizing.intrinsicSourceOverride = source
                sizing.capturesIntrinsicText = true
                intrinsicText = true
            case .nativeFieldMaxContentWidth(let width):
                nativeFieldMaxContentWidth = width
            case .padding(let values):
                for value in values {
                    padding[value.side] = value.value
                    if value.selectedByTransition {
                        scopedPaddingEdges.insert(value.side)
                    } else {
                        scopedPaddingEdges.remove(value.side)
                    }
                }
            case .boxSizing(let value): boxSizing = value
            case .aspectRatio(let value): aspectRatio = value
            case .borderInsets(let value): border = value
            case .background(let value): background = value
            case .backgroundConsumer(_, let color): decoration.apply(.background(color))
            case .backgroundRelay(let scope): backgroundRelays.append(scope)
            case .z(let value): ownZ = value
            case .layoutTrait(let operation): parentLayoutTraits.apply(operation)
            case .decoration(let operation):
                decoration.apply(operation)
                if case .border = operation { border = decoration.effectiveBorderWidths }
            }
        }
        if originalGridText && parentLayoutTraits.gridCell != nil { intrinsicText = true }
    }
}

private struct TWInheritedElementRecordsKey: EnvironmentKey {
    static var defaultValue: [TWResolvedElementRecord] { [] }
}
extension EnvironmentValues {
    var twInheritedElementRecords: [TWResolvedElementRecord] {
        get { self[TWInheritedElementRecordsKey.self] }
        set { self[TWInheritedElementRecordsKey.self] = newValue }
    }
}

/// Only known single-foreground carriers adopt this protocol. No body is read.
protocol TWElementDeclarationSource: View {
    var twHasElementScope: Bool { get }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self
}

/// Views that statically guarantee an active element scope without inspecting runtime state.
@MainActor protocol TWStaticElementDeclarationSource: View {
    static var twStaticallyHasElementScope: Bool { get }
}

/// Views containing a conditional branch whose arms all guarantee an element scope,
/// allowing later element records to be forwarded via environment without leaking to descendants.
@MainActor protocol TWElementConditionalRelaySource: View {
    var twHasConditionalElementScope: Bool { get }
}

@MainActor func twElementAppending<V: View>(_ content: V, _ records: [TWResolvedElementRecord]) -> V {
    guard let source = content as? any TWElementDeclarationSource, source.twHasElementScope else { return content }
    return source.twAppendingElementRecords(records) as! V
}

@MainActor @ViewBuilder func twElementForward<Content: View>(
    content: Content,
    records: [TWResolvedElementRecord]
) -> some View {
    if (content as? any TWElementDeclarationSource)?.twHasElementScope == true {
        twElementAppending(content, records)
            .environment(\.twInheritedElementRecords, [])
    } else if (content as? any TWElementConditionalRelaySource)?.twHasConditionalElementScope == true {
        content
            .environment(\.twInheritedElementRecords, records)
    } else {
        TWElementScope(content: content, records: records)
            .environment(\.twInheritedElementRecords, [])
    }
}

extension _ConditionalContent: TWStaticElementDeclarationSource, TWElementConditionalRelaySource
where TrueContent: View, FalseContent: View {
    static var twStaticallyHasElementScope: Bool {
        (TrueContent.self as? any TWStaticElementDeclarationSource.Type)?.twStaticallyHasElementScope == true
            && (FalseContent.self as? any TWStaticElementDeclarationSource.Type)?.twStaticallyHasElementScope == true
    }
    var twHasConditionalElementScope: Bool { Self.twStaticallyHasElementScope }
}

extension ModifiedContent: TWStaticElementDeclarationSource, TWElementConditionalRelaySource
where Content: View, Modifier: ViewModifier {
    static var twStaticallyHasElementScope: Bool {
        !(Modifier.self is any TWSizeBoundaryModifier.Type)
            && !(Modifier.self is any TWExplicitPaddingGeometryModifier.Type)
            && !twIsNativeFrameOrPaddingModifier(Modifier.self)
            && (Content.self as? any TWStaticElementDeclarationSource.Type)?.twStaticallyHasElementScope == true
    }
    var twHasConditionalElementScope: Bool {
        !twIsNativeSizeBoundary(modifier)
            && twExplicitNativePaddingGeometry(modifier)?.changesGeometry != true
            && (content as? any TWElementConditionalRelaySource)?.twHasConditionalElementScope == true
    }
}

extension ModifiedContent: TWElementDeclarationSource where Content: View, Modifier: ViewModifier {
    var twHasElementScope: Bool {
        !twIsNativeSizeBoundary(modifier)
            && (content as? any TWElementDeclarationSource)?.twHasElementScope == true
    }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        let boundary = twIsNativeSizeBoundary(modifier)
        let padding = twExplicitNativePaddingGeometry(modifier)
        var passed =
            boundary || padding != nil
            ? twElementRecordsAcrossNativeGeometry(
                records, sizeBoundary: boundary, padding: padding?.extent,
                separatesPaint: boundary || padding?.changesGeometry == true)
            : records
        if let padding, (content as? any TWSizingSource)?.twSizeOptions.width?.isMinContent == true {
            passed = passed.map { record in
                guard case .sizing(let declaration) = record, declaration.fields.contains(.width),
                    let width = declaration.value.width
                else { return record }
                var inner = declaration.value
                inner.width = max(0, width - padding.extent.width)
                return .sizing(
                    TWElementSizingDeclaration(
                        inner, fields: declaration.fields,
                        context: declaration.context, projectionToken: declaration.projectionToken,
                        intrinsicText: declaration.intrinsicText))
            }
        }
        copy.content = twElementAppending(content, passed)
        return copy
    }
}

/// These native collections expose their original elements directly. An
/// opaque View or a layout container does not adopt this capability.
private protocol TWElementTransparentCollectionLeaves {}
extension Group: TWElementTransparentCollectionLeaves where Content: View {}
extension ForEach: TWElementTransparentCollectionLeaves where Content: View {}

struct TWElementScope<Content: View>: View, TWElementDeclarationSource, TWStaticElementDeclarationSource {
    @Environment(\.twInheritedElementRecords) private var inherited
    let content: Content
    var records: [TWResolvedElementRecord]
    static var twStaticallyHasElementScope: Bool { true }
    var twHasElementScope: Bool { true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.records += records
        return copy
    }
    var body: some View {
        // A Text-specific gridItem captures its immutable native source before
        // later sizing erases the wrapper type. Recover from that original
        // typed leaf, not from a descendant or its rendered body.
        let intrinsicDeclaration = content as? any TWNativeTextIntrinsicDeclaration
        let directText = intrinsicDeclaration?.twIsDirectNativeText == true
        let state = TWElementState(
            records + inherited, originalGridText: content is any TWTextIntrinsicSource,
            originalNativeTextDeclaration: directText)
        // Only Grid's direct Text entry point independently captures an
        // automatic source. A disabled declaration on a wrapped Grid child
        // suppresses that capture only on the typed native Text path. An
        // opaque foreground keeps its existing mounted view in either state.
        let wrappedInactiveGridText =
            state.parentLayoutTraits.gridCell != nil && !directText
            && intrinsicDeclaration?.twCanMeasureNativeText == true
            && intrinsicDeclaration?.twHasAuthoredTextIntrinsic == false
        let intrinsic =
            state.sizing.intrinsicSourceOverride
            ?? (wrappedInactiveGridText ? TWResolvedTextIntrinsicSource(packet: nil) : nil)
        let nativeSpacer = content is any TWNativeSpacerSource
        let sharesLeafRoles = content is any TWElementTransparentCollectionLeaves
        // A transparent Group gives each original native leaf a separate element.
        // Containers remain one leaf; their descendants are never inspected.
        let original = twFieldSizingElementForeground(content, state: state)
        twElementOriginalLeaves(
            content: twElementOriginalForeground(
                original, decoration: state.decoration,
                intrinsic: intrinsic)
        ) { child, nativeZ, count in
            // Read the library's container values while the original mounted
            // Grid modifier is still this leaf, before inserting our Layout.
            let values = child.containerValues
            let mountedRoles = sharesLeafRoles ? values.twElementParentLayoutTraits : nil
            let roles = state.parentLayoutTraits.inheritingCollectionRoles(from: mountedRoles)
            let parentRoles = roles.publication(
                mounted: roles.gridCell != nil ? values.twGridCell : nil,
                rows: roles.subgridRows == true ? values.twSubgridRows : nil,
                columns: roles.subgridColumns == true ? values.twSubgridColumns : nil)
            let tableAllocation = values.twTableAllocation
            let flexAllocation = values.twFlexAllocation
            TWElementNativeBox(
                content: child, state: state, capturedNativeZ: nativeZ, nativeSpacer: nativeSpacer,
                isTextContent: content is any TWTextIntrinsicSource,
                childTextAlignment: values.twTextAlignment,
                parentRoles: parentRoles, acceptsProjectedRow: count == 1,
                initialPreferredContext: count == 1 ? state.sizingTransport?.context : nil,
                tableAllocation: tableAllocation, flexAllocation: flexAllocation
            )
            .twPublishingDisplay(values.twDisplayNone)
            .containerValue(\.twTableCell, values.twTableCell)
            .containerValue(\.twTableAllocation, tableAllocation)
            .containerValue(\.twFlexAllocation, flexAllocation)
        }.transformPreference(TWElementBackgroundScopePreference.self) { scopes in
            for scope in state.backgroundRelays { scopes[scope] = state.decoration.corners }
        }
    }
}

private struct TWElementNativeBox<Content: View>: View {
    let content: Content
    let state: TWElementState
    let capturedNativeZ: Double
    let nativeSpacer: Bool
    let isTextContent: Bool
    let childTextAlignment: TextAlignment?
    let parentRoles: TWElementParentLayoutTraits?
    let acceptsProjectedRow: Bool
    let tableAllocation: TWTableAllocationContext?
    let flexAllocation: TWFlexAllocationContext?
    @State private var context = TWElementGeometryContext()
    @State private var preferredContext: TWPreferredSizeContext
    @State private var nativeBoundaryContext = TWPreferredSizeContext()
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.twElementSizingReceiver) private var sizingReceiver
    @Environment(\.twTextAlignment) private var inheritedTWTextAlignment
    @Environment(\.multilineTextAlignment) private var inheritedMultilineTextAlignment
    init(
        content: Content, state: TWElementState, capturedNativeZ: Double, nativeSpacer: Bool, isTextContent: Bool,
        childTextAlignment: TextAlignment? = nil,
        parentRoles: TWElementParentLayoutTraits?, acceptsProjectedRow: Bool,
        initialPreferredContext: TWPreferredSizeContext?,
        tableAllocation: TWTableAllocationContext? = nil, flexAllocation: TWFlexAllocationContext? = nil
    ) {
        self.content = content
        self.state = state
        self.capturedNativeZ = capturedNativeZ
        self.nativeSpacer = nativeSpacer
        self.isTextContent = isTextContent
        self.childTextAlignment = childTextAlignment
        self.parentRoles = parentRoles
        self.acceptsProjectedRow = acceptsProjectedRow
        self.tableAllocation = tableAllocation
        self.flexAllocation = flexAllocation
        // A declaration's stored view value can be reused at two mounts. Only
        // a mounted native consumer's explicit transport can supply this owner;
        // otherwise create a fresh owner at this original leaf's first mount.
        // A Group changing its
        // number of children must not switch an existing leaf's allocation owner.
        _preferredContext = State(initialValue: initialPreferredContext ?? TWPreferredSizeContext())
    }
    var body: some View {
        let crossesBoundary = state.sizingTransport?.crossesNativeSizeBoundary == true
        let preferred = crossesBoundary ? nativeBoundaryContext : preferredContext
        let receiver = sizingReceiver.flatMap { candidate in
            // A native observer can cover several actual leaves. Its one
            // row allocation is valid only for the single projected root.
            candidate.projectionToken == nil
                || (acceptsProjectedRow && candidate.projectionToken == state.projectionToken)
                ? candidate : nil
        }
        let liveRowReceiver = !crossesBoundary ? receiver : nil
        let _ = crossesBoundary ? preferred.configure(TWSizingConfiguration()) : ()
        let layoutState = TWElementLayoutState(state)
        let original = clippedForeground(
            originalForeground(layoutState, preferred: preferred, liveRowReceiver: liveRowReceiver)
        )
        .containerValue(\.twElementGeometryContext, context)
        let painted = twElementPaint(
            content: original, state: state, geometryContext: context,
            fallbackBackground: state.background)
        let resolvedZ = state.ownZ.map(Double.init) ?? capturedNativeZ
        let sized = twElementPreferredSizeValues(
            painted, options: layoutState.parentSizing, context: preferred,
            intrinsicText: state.intrinsicText, projectionToken: state.projectionToken,
            publishSizing: !crossesBoundary
        )
        .layoutValue(key: TWElementParentLayoutTraitsKey.self, value: parentRoles)
        .containerValue(\.twElementParentLayoutTraits, parentRoles)
        // Keep one native modifier in a fixed position for record insertion
        // and removal. Absence restores the original leaf's native trait;
        // explicit own auto is the separate numeric zero declaration.
        .zIndex(resolvedZ)
        .containerValue(\.twZIndex, resolvedZ)
        #if DEBUG
            let sample = TWElementGeometrySample(
                geometry: context, allocation: preferred,
                projectionToken: state.projectionToken)
            // Keep observations from independent scopes inside an opaque original
            // component; writing a new value here would hide those descendants.
            sized.transformPreference(TWElementGeometryPreference.self) { $0.append(sample) }
        #else
            sized
        #endif
    }

    @ViewBuilder private func clippedForeground<Foreground: View>(_ foreground: Foreground) -> some View {
        if state.decoration.overflowHidden {
            foreground.clipShape(
                TWElementOverflowShape(
                    corners: state.decoration.corners, border: state.decoration.effectiveBorderWidths
                ))
        } else {
            foreground
        }
    }

    @ViewBuilder private func originalForeground(
        _ layoutState: TWElementLayoutState,
        preferred: TWPreferredSizeContext, liveRowReceiver: TWElementSizingReceiver?
    ) -> some View {
        // The receiver targets this logical element, never the contents of an
        // opaque original component.
        let foreground =
            content
            .environment(\.twElementSizingReceiver, nil)
            .environment(\.twInheritedElementRecords, [])
        if nativeSpacer && layoutState.sizing.usesNativeScalarSpacerFrame {
            let padding = layoutState.padding
            let border = layoutState.border
            let left = padding.left + border.left
            let right = padding.right + border.right
            let rtl = layoutDirection == .rightToLeft
            let insets = EdgeInsets(
                top: padding.top + border.top, leading: rtl ? right : left,
                bottom: padding.bottom + border.bottom, trailing: rtl ? left : right)
            let options = layoutState.borderSizing.insetting(
                width: left + right,
                height: padding.vertical + border.vertical)
            let geometryContext = context
            let _ = layoutState.publish(layoutState.borderSizing.traits(), to: preferred)
            twNativeScalarSpacerFrame(
                foreground, options: options, configuration: liveRowReceiver?.configuration ?? preferred.configuration
            )
            .padding(insets)
            .onGeometryChange(
                for: CGSize.self, of: { $0.size },
                action: { size in
                    geometryContext.update(layoutState.geometry(size: size))
                })
        } else {
            let inheritedTextAlignment: TextAlignment? =
                isTextContent
                ? (inheritedTWTextAlignment
                    ?? (inheritedMultilineTextAlignment != .leading ? inheritedMultilineTextAlignment : nil))
                : nil
            TWElementLayout(
                state: layoutState, context: context, preferredContext: preferred,
                parentRoles: parentRoles, layoutDirection: layoutDirection, liveRowReceiver: liveRowReceiver,
                scopedPaddingEdges: state.scopedPaddingEdges, presentedPadding: layoutState.padding,
                tableAllocation: tableAllocation, flexAllocation: flexAllocation,
                childTextAlignment: childTextAlignment,
                inheritedTextAlignment: inheritedTextAlignment
            ) { foreground }
        }
    }
}

/// A declaration carrier resolves at its original mounted environment, then
/// copies records into an earlier owner without moving any native modifier.
struct TWElementDeclaration<Content: View>: View, TWElementDeclarationSource, TWStaticElementDeclarationSource {
    @Environment(\.twInheritedElementRecords) private var inherited
    var content: Content
    let own: [TWResolvedElementRecord]
    var later: [TWResolvedElementRecord] = []
    static var twStaticallyHasElementScope: Bool { true }
    var twHasElementScope: Bool { true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.later += records
        return copy
    }
    @ViewBuilder var body: some View {
        twElementForward(content: content, records: own + later + inherited)
    }
}

/// Only immutable sizing data crosses into Layout. Native images, paint
/// environment, trait state, and renderer payloads remain in the view owner.
private struct TWElementLayoutState: Sendable {
    let sizing: TWResolvedSizeOptions
    let borderSizing: TWResolvedSizeOptions
    let sizingFields: TWElementSizeFields
    let padding, border: TWBoxInsets
    let boxSizing: TW.BoxSizing
    let aspectRatio: CGFloat?
    let runtimeResize: TWRuntimeResizeSize
    let intrinsicText: Bool
    let originalNativeTextDeclaration: Bool
    let usesNativeTextBlockSize: Bool
    let nativeFieldMaxContentWidth: CGFloat?
    let outerNativePadding: CGSize
    let overflowHidden: Bool
    var parentSizing: TWResolvedSizeOptions { borderSizing.enclosingNativePadding(outerNativePadding) }
    #if DEBUG
        let declarationContextID: ObjectIdentifier?
    #endif

    init(_ state: TWElementState) {
        let runtimeResize = state.runtimeResize
        self.runtimeResize = runtimeResize
        sizing = state.sizing
        borderSizing = state.borderSizing
        var fields = state.sizingFields
        if runtimeResize.width != nil { fields.insert(.width) }
        if runtimeResize.height != nil { fields.insert(.height) }
        sizingFields = fields
        padding = state.padding
        border = state.border
        boxSizing = state.boxSizing
        aspectRatio = state.aspectRatio
        intrinsicText = state.intrinsicText
        originalNativeTextDeclaration = state.originalNativeTextDeclaration
        usesNativeTextBlockSize =
            originalNativeTextDeclaration
            && state.padding.vertical == 0 && state.border.vertical == 0
            && state.sizingFields.intersection([.height, .minHeight, .maxHeight]).isEmpty
        nativeFieldMaxContentWidth = state.sizing.widthMaxContent ? state.nativeFieldMaxContentWidth : nil
        outerNativePadding = state.outerNativePadding
        overflowHidden = state.decoration.overflowHidden
        #if DEBUG
            declarationContextID = state.preferredContext.map(ObjectIdentifier.init)
        #endif
    }

    func publish(_ local: TWSizingTraits, to context: TWPreferredSizeContext) {
        guard outerNativePadding != .zero else {
            context.inherit(local)
            return
        }
        var outer = TWElementSizingMetadata(parentSizing).applying(to: local)
        func enclose(_ value: CGFloat?) -> CGFloat? { value.map { max(0, $0 + outerNativePadding.width) } }
        outer.intrinsicMinimum = enclose(local.intrinsicMinimum)
        outer.intrinsicEnvelopeMinimum = enclose(local.intrinsicEnvelopeMinimum)
        outer.intrinsicContentMinimum = enclose(local.intrinsicContentMinimum)
        context.inherit(outer, localTraits: local)
    }

    func geometry(size: CGSize, padding presentedPadding: TWBoxInsets? = nil) -> TWElementGeometry {
        let padding = presentedPadding ?? self.padding
        let borderBox = CGRect(origin: .zero, size: size)
        let paddingBox = CGRect(
            x: border.left, y: border.top,
            width: max(0, size.width - border.horizontal), height: max(0, size.height - border.vertical))
        let contentBox = CGRect(
            x: border.left + padding.left, y: border.top + padding.top,
            width: max(0, paddingBox.width - padding.horizontal), height: max(0, paddingBox.height - padding.vertical))
        return TWElementGeometry(contentBox: contentBox, paddingBox: paddingBox, borderBox: borderBox)
    }
}

private struct TWElementLayout: Layout {
    let state: TWElementLayoutState
    let context: TWElementGeometryContext
    let preferredContext: TWPreferredSizeContext
    let parentRoles: TWElementParentLayoutTraits?
    let layoutDirection: LayoutDirection
    let liveRowReceiver: TWElementSizingReceiver?
    let scopedPaddingEdges: Set<TWPaddingSide>
    var presentedPadding: TWBoxInsets
    let tableAllocation: TWTableAllocationContext?
    let flexAllocation: TWFlexAllocationContext?
    let childTextAlignment: TextAlignment?
    let inheritedTextAlignment: TextAlignment?
    // Only edges whose latest declaration came from the animation callback
    // contribute to this vector. Other edges and fixed sizes apply immediately.
    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            func selected(_ side: TWPaddingSide) -> CGFloat {
                scopedPaddingEdges.contains(side) ? presentedPadding[side] : 0
            }
            return AnimatablePair(
                AnimatablePair(selected(.top), selected(.right)),
                AnimatablePair(selected(.bottom), selected(.left)))
        }
        set {
            guard !scopedPaddingEdges.isEmpty else { return }
            presentedPadding = TWBoxInsets(
                top: max(0, newValue.first.first), right: max(0, newValue.first.second),
                bottom: max(0, newValue.second.first), left: max(0, newValue.second.second))
        }
    }
    private var padding: TWBoxInsets {
        var resolved = state.padding
        for side in scopedPaddingEdges { resolved[side] = presentedPadding[side] }
        return resolved
    }
    // Flex configures the mounted row before asking for its first size. Its
    // preference can arrive later than the original native placement.
    private var allocation: TWSizingConfiguration {
        var configuration = liveRowReceiver?.configuration ?? preferredContext.configuration
        if configuration.preservesIntrinsicTextBlockSize && state.usesNativeTextBlockSize {
            // An authored intrinsic Text source supplies inline metrics. Keep
            // the Flex proposal, while letting Text report its native height.
            configuration.axes.remove(.vertical)
        }
        return configuration
    }
    private var horizontal: CGFloat { padding.horizontal + state.border.horizontal }
    private var vertical: CGFloat { padding.vertical + state.border.vertical }

    private func axis(_ proposal: CGFloat?, horizontal: Bool, intrinsic: CGFloat, configuration: TWSizingConfiguration)
        -> TWBoxAxis
    {
        let options = state.sizing
        let resized = horizontal ? state.runtimeResize.width : state.runtimeResize.height
        let fixed = resized ?? (horizontal ? options.width : options.height)
        let fraction = horizontal ? options.widthFraction : options.heightFraction
        // A parent's intrinsic query can retain its allocation axes while
        // deliberately omitting this dimension. Only an actual finite offer
        // replaces the authored selected-box size.
        let allocated = configuration.axes.contains(horizontal ? .horizontal : .vertical) && finite(proposal) != nil
        let localGridBounds = allocated && horizontal && configuration.clampsGridInlineAllocation
        let reference = configuration.fractionReference(horizontal: horizontal, proposal: proposal)
        let declared =
            allocated ? proposal : fixed ?? fraction.flatMap { value in reference.map { $0 * CGFloat(value) } }
        let bounds = resized != nil ? state.borderSizing : options
        return TWBoxAxis.resolve(
            declared: declared,
            minimum: localGridBounds
                ? state.borderSizing.minWidth : allocated ? nil : horizontal ? bounds.minWidth : bounds.minHeight,
            maximum: localGridBounds
                ? state.borderSizing.maxWidth : allocated ? nil : horizontal ? bounds.maxWidth : bounds.maxHeight,
            intrinsicContent: finite(intrinsic) ?? 0,
            padding: horizontal ? padding.horizontal : padding.vertical,
            border: horizontal ? state.border.horizontal : state.border.vertical,
            sizing: allocated || resized != nil ? .border : state.boxSizing,
            intrinsicKeyword: !allocated && resized == nil
                && (horizontal ? options.widthMinContent || options.widthMaxContent : options.heightMaxContent))
    }
    private func finite(_ value: CGFloat?) -> CGFloat? { value.flatMap { $0.isFinite ? max(0, $0) : nil } }
    private func contentProposal(
        _ proposal: ProposedViewSize, resolved: ProposedViewSize,
        configuration: TWSizingConfiguration
    ) -> ProposedViewSize {
        // Feeding a native child's measured size back on an unowned axis can
        // apply a descendant's proposal-dependent sizing a second time or
        // squeeze equal-priority stack children with asymmetric insets.
        let width = finite(proposal.width)
        let height = finite(proposal.height)
        let options = state.sizing
        let ownsWidth =
            (configuration.axes.contains(.horizontal) && width != nil)
            || options.width != nil || state.runtimeResize.width != nil
            || (options.widthFraction != nil
                && configuration.fractionReference(horizontal: true, proposal: width) != nil)
            || options.widthMinContent || options.widthMaxContent
            || options.minWidth != nil || options.maxWidth != nil
            || state.aspectRatio != nil
        let ownsHeight =
            (configuration.axes.contains(.vertical) && height != nil)
            || options.height != nil || state.runtimeResize.height != nil
            || (options.heightFraction != nil
                && configuration.fractionReference(horizontal: false, proposal: height) != nil)
            || options.heightMaxContent
            || options.minHeight != nil || options.maxHeight != nil
            || state.aspectRatio != nil
        return ProposedViewSize(
            width: ownsWidth ? resolved.width : width.map { max(0, $0 - horizontal) },
            height: ownsHeight ? resolved.height : height.map { max(0, $0 - vertical) })
    }
    private func configureOriginal(allocation: TWSizingConfiguration, cache: Cache) {
        let gridAllocation = (cache.childGridCell ?? cache.childFractionContext?.traits.gridCell)?.stretchContext
        var originalAllocation = allocation
        originalAllocation.alignsGridStretchAtStart = false
        for inner in cache.childSizingContexts {
            guard inner !== preferredContext, inner !== gridAllocation else { continue }
            inner.configure(originalAllocation)
        }
    }

    struct Cache {
        struct MeasureKey: Hashable {
            let proposal: TWProposalKey
            let configuration: TWSizingConfiguration
        }
        struct MetadataKey: Hashable {
            let configuration: TWSizingConfiguration
            let minContentWidth: UInt?
        }
        struct MeasureValue {
            let size: CGSize
            let contentProposal: ProposedViewSize
            let metadataKey: MetadataKey
        }
        var padding: TWBoxInsets?
        var childSizingContexts: [TWPreferredSizeContext] = []
        var childFractionContext: TWPreferredSizeContext?
        var childGridCell: TWGridCell?
        var childTableAllocation: TWTableAllocationContext?
        var childFlexAllocation: TWFlexAllocationContext?
        var hasSubgridContext = false
        var measurements: [MeasureKey: MeasureValue] = [:]
        var publishedMetadata: [MetadataKey: TWSizingTraits] = [:]
        var nativeFloorByConfig: [TWSizingConfiguration: CGFloat] = [:]
        var recoveredByConfig: [TWSizingConfiguration: CGFloat?] = [:]
        var maxContentWidthByConfig: [TWSizingConfiguration: CGFloat] = [:]

        mutating func populateSubviewMetadata(from subviews: Subviews, parentRoles: TWElementParentLayoutTraits?) {
            guard let child = subviews.first else { return }
            let values = child.containerValues
            // A nested TWElementNativeBox owns its own sizing scope; do not forward
            // this outer element's parent allocation into a child element's context.
            if values.twElementSizingPublication == nil {
                let pw = child[TWPreferredWidthKey.self]
                let ph = child[TWPreferredHeightKey.self]
                let fc = child[TWFractionContextKey.self]
                childSizingContexts = [pw, ph, fc].compactMap { $0 }
                childFractionContext = fc
            } else {
                childSizingContexts = []
                childFractionContext = nil
            }
            childGridCell = child[TWGridCellKey.self] ?? values.twGridCell
            childTableAllocation = child[TWTableAllocationKey.self] ?? values.twTableAllocation
            childFlexAllocation = child[TWFlexAllocationKey.self] ?? values.twFlexAllocation
            hasSubgridContext =
                parentRoles?.subgridColumns != nil || parentRoles?.subgridRows != nil
                || child[TWSubgridColumnsKey.self] != nil || child[TWSubgridRowsKey.self] != nil
                || values.twSubgridColumns != nil || values.twSubgridRows != nil
        }

        mutating func clearMeasurements(padding: TWBoxInsets) {
            self.padding = padding
            measurements.removeAll(keepingCapacity: true)
            publishedMetadata.removeAll(keepingCapacity: true)
            nativeFloorByConfig.removeAll(keepingCapacity: true)
            recoveredByConfig.removeAll(keepingCapacity: true)
            maxContentWidthByConfig.removeAll(keepingCapacity: true)
        }
    }

    func makeCache(subviews: Subviews) -> Cache {
        var cache = Cache(padding: padding)
        cache.populateSubviewMetadata(from: subviews, parentRoles: parentRoles)
        return cache
    }
    func updateCache(_ cache: inout Cache, subviews: Subviews) {
        cache = Cache(padding: padding)
        cache.populateSubviewMetadata(from: subviews, parentRoles: parentRoles)
    }

    private func measured(_ proposal: ProposedViewSize, child: LayoutSubview, cache: inout Cache) -> (
        CGSize, ProposedViewSize
    ) {
        let currentPadding = padding
        if cache.padding != currentPadding {
            cache.clearMeasurements(padding: currentPadding)
        }
        let options = state.sizing
        let config = allocation
        #if DEBUG
            if ProcessInfo.processInfo.environment["TW_ELEMENT_DIAGNOSTIC"] == "1" {
                print(
                    "ELEMENT_ALLOCATION_DIAGNOSTIC", "mounted", ObjectIdentifier(preferredContext),
                    "declarationContext", state.declarationContextID as Any,
                    "proposal", proposal, "axes", config.axes, "reference", config.width as Any,
                    "rawFraction", options.widthFraction as Any)
            }
        #endif
        configureOriginal(allocation: config, cache: cache)
        let width = finite(proposal.width)
        let height = finite(proposal.height)
        let configuration = config
        let definiteX =
            (configuration.axes.contains(.horizontal) && width != nil) || options.width != nil
            || state.runtimeResize.width != nil
            || (options.widthFraction != nil
                && configuration.fractionReference(horizontal: true, proposal: width) != nil)
        let definiteY =
            (configuration.axes.contains(.vertical) && height != nil) || options.height != nil
            || state.runtimeResize.height != nil
            || (options.heightFraction != nil
                && configuration.fractionReference(horizontal: false, proposal: height) != nil)
        (tableAllocation ?? cache.childTableAllocation)?.setExpandsToProposal(definiteX)
        (flexAllocation ?? cache.childFlexAllocation)?.setExpandsHeightToProposal(definiteY)
        let canCache = !cache.hasSubgridContext
        let measureKey = Cache.MeasureKey(proposal: TWProposalKey(proposal), configuration: config)
        if canCache, let cached = cache.measurements[measureKey] {
            if let traits = cache.publishedMetadata[cached.metadataKey] {
                state.publish(traits, to: preferredContext)
            }
            return (cached.size, cached.contentProposal)
        }
        (child[TWSubgridRowsKey.self] ?? child.containerValues.twSubgridRows ?? parentRoles?.mountedSubgridRows)?
            .setInsets(
                start: padding.top + state.border.top,
                end: padding.bottom + state.border.bottom)
        (child[TWSubgridColumnsKey.self] ?? child.containerValues.twSubgridColumns ?? parentRoles?.mountedSubgridColumns)?
            .setInsets(
                start: layoutDirection == .rightToLeft
                    ? padding.right + state.border.right : padding.left + state.border.left,
                end: layoutDirection == .rightToLeft
                    ? padding.left + state.border.left : padding.right + state.border.right)
        let x = axis(width, horizontal: true, intrinsic: 0, configuration: config)
        let y = axis(height, horizontal: false, intrinsic: 0, configuration: config)
        let offered = ProposedViewSize(
            width: definiteX
                ? x.content
                : options.widthMaxContent
                    ? state.nativeFieldMaxContentWidth
                    : width.map { max(0, $0 - horizontal) },
            height: definiteY ? y.content : options.heightMaxContent ? nil : height.map { max(0, $0 - vertical) })
        let native = child.sizeThatFits(offered)
        let intrinsicX: CGFloat
        if options.widthMinContent && state.runtimeResize.width == nil {
            intrinsicX = twDeclaredNativeMinContentWidth(
                child, minimum: options.widthMinContentMinimum ?? 0,
                height: offered.height)
        } else {
            intrinsicX = state.nativeFieldMaxContentWidth ?? native.width
        }
        var finalX = axis(width, horizontal: true, intrinsic: intrinsicX, configuration: config)
        let finalProposal = contentProposal(
            proposal,
            resolved: ProposedViewSize(width: finalX.content, height: offered.height), configuration: config)
        let wrapped = finalProposal == offered ? native : child.sizeThatFits(finalProposal)
        var finalY = axis(height, horizontal: false, intrinsic: wrapped.height, configuration: config)
        if let ratio = state.aspectRatio {
            if definiteX && !definiteY {
                let derived = state.boxSizing == .border ? finalX.borderBox / ratio : finalX.content / ratio
                finalY = TWBoxAxis.resolve(
                    declared: derived,
                    minimum: options.minHeight,
                    maximum: options.maxHeight,
                    intrinsicContent: wrapped.height,
                    padding: padding.vertical,
                    border: state.border.vertical,
                    sizing: state.boxSizing,
                    intrinsicKeyword: false)
            } else if definiteY && !definiteX {
                let derived = state.boxSizing == .border ? finalY.borderBox * ratio : finalY.content * ratio
                finalX = TWBoxAxis.resolve(
                    declared: derived,
                    minimum: options.minWidth,
                    maximum: options.maxWidth,
                    intrinsicContent: intrinsicX,
                    padding: padding.horizontal,
                    border: state.border.horizontal,
                    sizing: state.boxSizing,
                    intrinsicKeyword: false)
            } else if !definiteX && !definiteY {
                if let w = width, height == nil {
                    finalX = TWBoxAxis.resolve(
                        declared: w, minimum: options.minWidth, maximum: options.maxWidth,
                        intrinsicContent: intrinsicX, padding: padding.horizontal, border: state.border.horizontal,
                        sizing: .border, intrinsicKeyword: false)
                    let derived = state.boxSizing == .border ? finalX.borderBox / ratio : finalX.content / ratio
                    finalY = TWBoxAxis.resolve(
                        declared: derived, minimum: options.minHeight, maximum: options.maxHeight,
                        intrinsicContent: wrapped.height, padding: padding.vertical, border: state.border.vertical,
                        sizing: state.boxSizing, intrinsicKeyword: false)
                } else if let h = height, width == nil {
                    finalY = TWBoxAxis.resolve(
                        declared: h, minimum: options.minHeight, maximum: options.maxHeight,
                        intrinsicContent: wrapped.height, padding: padding.vertical, border: state.border.vertical,
                        sizing: .border, intrinsicKeyword: false)
                    let derived = state.boxSizing == .border ? finalY.borderBox * ratio : finalY.content * ratio
                    finalX = TWBoxAxis.resolve(
                        declared: derived, minimum: options.minWidth, maximum: options.maxWidth,
                        intrinsicContent: intrinsicX, padding: padding.horizontal, border: state.border.horizontal,
                        sizing: state.boxSizing, intrinsicKeyword: false)
                } else if let w = width, let h = height {
                    let fitW = min(w, h * ratio)
                    let fitH = min(h, w / ratio)
                    finalX = TWBoxAxis.resolve(
                        declared: fitW, minimum: options.minWidth, maximum: options.maxWidth,
                        intrinsicContent: intrinsicX, padding: padding.horizontal, border: state.border.horizontal,
                        sizing: .border, intrinsicKeyword: false)
                    finalY = TWBoxAxis.resolve(
                        declared: fitH, minimum: options.minHeight, maximum: options.maxHeight,
                        intrinsicContent: wrapped.height, padding: padding.vertical, border: state.border.vertical,
                        sizing: .border, intrinsicKeyword: false)
                }
            }
        }
        let metadataKey = publishMetadata(
            child, minContentWidth: options.widthMinContent ? intrinsicX : nil,
            configuration: config, offered: offered, native: native, canCache: canCache, cache: &cache)
        let resultSize = CGSize(width: finalX.borderBox, height: finalY.borderBox)
        let resultProposal = contentProposal(
            proposal, resolved: ProposedViewSize(width: finalX.content, height: finalY.content), configuration: config)
        if canCache {
            cache.measurements[measureKey] = Cache.MeasureValue(
                size: resultSize, contentProposal: resultProposal, metadataKey: metadataKey)
        }
        return (resultSize, resultProposal)
    }

    private func publishMetadata(
        _ child: LayoutSubview, minContentWidth: CGFloat?,
        configuration: TWSizingConfiguration, offered: ProposedViewSize, native: CGSize,
        canCache: Bool, cache: inout Cache
    ) -> Cache.MetadataKey {
        let metadataKey = Cache.MetadataKey(
            configuration: configuration,
            minContentWidth: minContentWidth.map { ($0 == 0 ? 0 : $0).bitPattern }
        )
        if canCache, let cached = cache.publishedMetadata[metadataKey] {
            state.publish(cached, to: preferredContext)
            return metadataKey
        }
        // Read after native measurement: the original text source can publish its
        // immutable intrinsic packet during that measurement.
        let options = state.sizing
        // A nested TWElementNativeBox is an independent child element; do not
        // inherit its declared sizing traits as this outer element's own traits.
        var inherited =
            child.containerValues.twElementSizingPublication != nil ? TWSizingTraits() : TWSizingTraits(child)
        let recoverSource =
            state.intrinsicText || options.capturesIntrinsicText || options.intrinsicSourceOverride != nil
        let recovered: CGFloat?
        if recoverSource && inherited.intrinsicEnvelopeMinimum == nil && inherited.intrinsicMinimum == nil {
            if canCache, let cached = cache.recoveredByConfig[configuration] {
                recovered = cached
            } else {
                let value = twTextIntrinsicMinimum(child, includeAutomatic: true)
                if canCache { cache.recoveredByConfig[configuration] = value }
                recovered = value
            }
        } else {
            recovered = nil
        }
        let contentMinimum =
            inherited.intrinsicContentMinimum ?? inherited.intrinsicEnvelopeMinimum ?? inherited.intrinsicMinimum
            ?? recovered
        let borderSizing = state.borderSizing
        let own = borderSizing.traits()
        if state.sizingFields.contains(.width) {
            inherited.hasWidth = own.hasWidth
            inherited.width = own.width
            inherited.widthFraction = own.widthFraction
            inherited.projectsIntrinsicWidth = borderSizing.widthFraction != nil
        }
        if state.sizingFields.contains(.height) {
            inherited.hasHeight = own.hasHeight
            inherited.heightFraction = own.heightFraction
        }
        if state.sizingFields.contains(.minWidth) { inherited.minWidth = own.minWidth }
        if state.sizingFields.contains(.maxWidth) { inherited.maxWidth = own.maxWidth }
        if state.sizingFields.contains(.minHeight) { inherited.minHeight = own.minHeight }
        if state.sizingFields.contains(.maxHeight) { inherited.maxHeight = own.maxHeight }
        let preferred: CGFloat
        if let fixed = borderSizing.width {
            preferred = fixed
        } else if options.widthMaxContent {
            let maxWidth: CGFloat
            if let fixedMax = state.nativeFieldMaxContentWidth {
                maxWidth = fixedMax
            } else if canCache, let cached = cache.maxContentWidthByConfig[configuration] {
                maxWidth = cached
            } else if offered == .unspecified {
                maxWidth = native.width
                if canCache { cache.maxContentWidthByConfig[configuration] = maxWidth }
            } else {
                maxWidth = child.sizeThatFits(.unspecified).width
                if canCache { cache.maxContentWidthByConfig[configuration] = maxWidth }
            }
            preferred = maxWidth + horizontal
        } else if let minContentWidth {
            preferred = minContentWidth + horizontal
        } else if let knownMinimum = inherited.intrinsicEnvelopeMinimum ?? inherited.intrinsicMinimum ?? recovered {
            preferred = knownMinimum + horizontal
        } else {
            let nativeFloor: CGFloat
            if canCache, let cached = cache.nativeFloorByConfig[configuration] {
                nativeFloor = cached
            } else if offered == ProposedViewSize(width: 0, height: nil) {
                nativeFloor = native.width
                if canCache { cache.nativeFloorByConfig[configuration] = nativeFloor }
            } else {
                nativeFloor = child.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
                if canCache { cache.nativeFloorByConfig[configuration] = nativeFloor }
            }
            preferred = nativeFloor + horizontal
        }
        let low = borderSizing.minWidth ?? horizontal
        let high = max(low, borderSizing.maxWidth ?? .infinity)
        let minimum = min(high, max(low, preferred))
        inherited.intrinsicMinimum = minimum > 0 ? minimum : nil
        inherited.intrinsicEnvelopeMinimum = minimum > 0 ? minimum : nil
        inherited.intrinsicContentMinimum = contentMinimum.flatMap { $0 > 0 ? $0 + horizontal : nil }
        inherited.overflowHidden = state.overflowHidden
        // A caller-native observer can erase LayoutValue visibility while
        // preserving this mounted controller. The measured result carries
        // the same owned roles as the direct first-measurement snapshot.
        let published = parentRoles?.applying(to: inherited) ?? inherited
        if canCache { cache.publishedMetadata[metadataKey] = published }
        state.publish(published, to: preferredContext)
        return metadataKey
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard let child = subviews.first else { return .zero }
        return measured(proposal, child: child, cache: &cache).0
    }
    func spacing(subviews: Subviews, cache: inout Cache) -> ViewSpacing {
        subviews.first?.spacing ?? ViewSpacing()
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        guard let child = subviews.first else { return }
        // Native placement supplies the actual owned box. Repeating an
        // intrinsic query here can probe the original at zero after it has
        // already been measured for its assigned position.
        let config = allocation
        configureOriginal(allocation: config, cache: cache)
        let width = finite(proposal.width)
        let height = finite(proposal.height)
        let definiteX =
            (config.axes.contains(.horizontal) && width != nil) || state.sizing.width != nil
            || state.runtimeResize.width != nil
            || (state.sizing.widthFraction != nil && config.fractionReference(horizontal: true, proposal: width) != nil)
        let definiteY =
            (config.axes.contains(.vertical) && height != nil) || state.sizing.height != nil
            || state.runtimeResize.height != nil
            || (state.sizing.heightFraction != nil
                && config.fractionReference(horizontal: false, proposal: height) != nil)
        (tableAllocation ?? cache.childTableAllocation)?.setExpandsToProposal(definiteX)
        (flexAllocation ?? cache.childFlexAllocation)?.setExpandsHeightToProposal(
            definiteY || state.sizingFields.contains(.minHeight))
        let actual = state.geometry(size: bounds.size, padding: padding)
        let offer = contentProposal(proposal, resolved: ProposedViewSize(actual.contentBox.size), configuration: config)
        context.update(actual)
        let offset = nativePlacementOffset(
            in: bounds, dimensions: child.dimensions(in: offer), proposal: proposal,
            childTextAlignment: childTextAlignment ?? child[TWTextAlignmentKey.self]
                ?? child.containerValues.twTextAlignment)
        child.place(
            at: CGPoint(x: bounds.minX + offset.x, y: bounds.minY + offset.y),
            anchor: .topLeading, proposal: offer)
    }

    private func nativePlacementOffset(
        in bounds: CGRect, dimensions: ViewDimensions, proposal: ProposedViewSize,
        childTextAlignment: TextAlignment? = nil
    ) -> CGPoint {
        let config = allocation
        let contentWidth = max(0, bounds.width - horizontal)
        let inlineFree = contentWidth - dimensions.width
        let horizontalAlignment: TWContentAxisAlignment
        if let textAlignment = childTextAlignment {
            switch textAlignment {
            case .leading: horizontalAlignment = .start
            case .center: horizontalAlignment = .center
            case .trailing: horizontalAlignment = .end
            }
        } else if config.contentHorizontalAlignment != .start {
            horizontalAlignment = config.contentHorizontalAlignment
        } else if let textAlignment = inheritedTextAlignment {
            switch textAlignment {
            case .leading: horizontalAlignment = .start
            case .center: horizontalAlignment = .center
            case .trailing: horizontalAlignment = .end
            }
        } else {
            horizontalAlignment = config.contentHorizontalAlignment
        }
        let inlineOffset: CGFloat
        switch horizontalAlignment {
        case .start: inlineOffset = layoutDirection == .rightToLeft ? inlineFree : 0
        case .center: inlineOffset = inlineFree / 2
        case .end: inlineOffset = layoutDirection == .rightToLeft ? 0 : inlineFree
        }
        let physicalLeft = state.border.left + padding.left + inlineOffset
        let contentHeight = max(0, bounds.height - vertical)
        let blockFree = contentHeight - dimensions.height
        let blockOffset: CGFloat
        switch config.contentVerticalAlignment {
        case .start: blockOffset = 0
        case .center: blockOffset = blockFree / 2
        case .end: blockOffset = blockFree
        }
        let top = state.border.top + padding.top + blockOffset
        // SwiftUI mirrors custom Layout placement in RTL. The ledger and paint
        // rectangles remain physical; convert only this native placement input.
        let x = layoutDirection == .rightToLeft ? bounds.width - physicalLeft - dimensions.width : physicalLeft
        return CGPoint(x: x, y: top)
    }

    func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout Cache
    ) -> CGFloat? {
        guard let child = subviews.first else { return nil }
        let plan = measured(proposal, child: child, cache: &cache)
        if twIsTextContentGuide(guide), let minimum = preferredContext.localTraits.intrinsicContentMinimum {
            return guide == twTextContentStart ? 0 : minimum
        }
        if state.borderSizing.widthFraction != nil, let minimum = preferredContext.localTraits.intrinsicMinimum {
            if guide == twProjectedTextStart { return 0 }
            if guide == twProjectedTextAvailable { return proposal.width }
            if guide == twProjectedTextMinimum { return minimum }
        }
        let dimensions = child.dimensions(in: plan.1)
        // Grid needs the resolved owned box contribution before allocating a
        // track. A capped Text can draw less than that box at the same offer.
        if parentRoles?.gridCell != nil, state.originalNativeTextDeclaration,
            let maximum = state.borderSizing.maxWidth,
            let minimum = preferredContext.localTraits.intrinsicEnvelopeMinimum
        {
            let floor = state.borderSizing.minWidth ?? horizontal
            let upper = max(floor, maximum)
            let available = min(upper, max(floor, finite(proposal.width) ?? plan.0.width))
            if let value = twAuthoredTextIntrinsicAlignment(
                guide, available: available, minimum: minimum, maximum: upper),
                twAuthoredTextIntrinsicRequirement(dimensions) != nil
            {
                return value
            }
        }
        return dimensions[explicit: guide].map {
            $0
                + nativePlacementOffset(
                    in: bounds, dimensions: dimensions, proposal: proposal,
                    childTextAlignment: childTextAlignment ?? child[TWTextAlignmentKey.self]
                ).x
        }
    }

    func explicitAlignment(
        of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
        subviews: Subviews, cache: inout Cache
    ) -> CGFloat? {
        guard let child = subviews.first else { return nil }
        let dimensions = child.dimensions(in: measured(proposal, child: child, cache: &cache).1)
        return dimensions[explicit: guide].map {
            $0 + nativePlacementOffset(in: bounds, dimensions: dimensions, proposal: proposal).y
        }
    }
}

extension View {
    public func boxSizing(_ value: TW.BoxSizing) -> some View {
        TWElementDeclaration(content: self, own: [.boxSizing(value)])
    }
    public func boxBorder() -> some View { boxSizing(.border) }
    public func boxContent() -> some View { boxSizing(.content) }
}
extension View {
    func twAdmittingElementScope() -> some View { TWElementDeclaration(content: self, own: []) }
}
