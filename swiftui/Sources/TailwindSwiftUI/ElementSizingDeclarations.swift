import SwiftUI

/// Presence is independent of value: an authored auto/none resets a prior length.
struct TWElementSizeFields: OptionSet, Sendable {
    let rawValue: UInt8
    static let width = Self(rawValue: 1 << 0), height = Self(rawValue: 1 << 1)
    static let minWidth = Self(rawValue: 1 << 2), maxWidth = Self(rawValue: 1 << 3)
    static let minHeight = Self(rawValue: 1 << 4), maxHeight = Self(rawValue: 1 << 5)
    static func inferred(_ value: TWResolvedSizeOptions) -> Self {
        var fields: Self = []
        if value.width != nil || value.widthFraction != nil || value.widthMinContent || value.widthMaxContent {
            fields.insert(.width)
        }
        if value.height != nil || value.heightFraction != nil || value.heightMaxContent { fields.insert(.height) }
        if value.minWidth != nil { fields.insert(.minWidth) }
        if value.maxWidth != nil { fields.insert(.maxWidth) }
        if value.minHeight != nil { fields.insert(.minHeight) }
        if value.maxHeight != nil { fields.insert(.maxHeight) }
        return fields
    }
}
extension TWSizeOptions {
    var elementFields: TWElementSizeFields {
        var fields = elementPresence
        if width != nil || widthFraction != nil { fields.insert(.width) }
        if height != nil || heightFraction != nil { fields.insert(.height) }
        if minWidth != nil { fields.insert(.minWidth) }
        if maxWidth != nil { fields.insert(.maxWidth) }
        if minHeight != nil { fields.insert(.minHeight) }
        if maxHeight != nil { fields.insert(.maxHeight) }
        return fields
    }
}

struct TWElementSizingDeclaration: Sendable {
    let value: TWResolvedSizeOptions
    let fields: TWElementSizeFields
    let context: TWPreferredSizeContext?
    let projectionToken: UUID?
    let intrinsicText: Bool
    init(
        _ value: TWResolvedSizeOptions, fields: TWElementSizeFields? = nil, context: TWPreferredSizeContext? = nil,
        projectionToken: UUID? = nil, intrinsicText: Bool = false
    ) {
        self.value = value
        self.fields = fields ?? .inferred(value)
        self.context = context
        self.projectionToken = projectionToken
        self.intrinsicText = intrinsicText
    }
    func applying(to original: TWResolvedSizeOptions) -> TWResolvedSizeOptions {
        var result = original
        result.elementPresence.formUnion(fields)
        if fields.contains(.width) {
            result.width = value.width
            result.widthFraction = value.widthFraction
            result.widthMinContent = value.widthMinContent
            result.widthMaxContent = value.widthMaxContent
            result.widthMinContentMinimum = value.widthMinContentMinimum
            result.widthInset = value.widthInset
            result.widthFractionInset = value.widthFractionInset
        }
        if fields.contains(.height) {
            result.height = value.height
            result.heightFraction = value.heightFraction
            result.heightMaxContent = value.heightMaxContent
            result.heightInset = value.heightInset
            result.heightFractionInset = value.heightFractionInset
        }
        if fields.contains(.minWidth) { result.minWidth = value.minWidth }
        if fields.contains(.maxWidth) { result.maxWidth = value.maxWidth }
        if fields.contains(.minHeight) { result.minHeight = value.minHeight }
        if fields.contains(.maxHeight) { result.maxHeight = value.maxHeight }
        if result.intrinsicSourceOverride == nil { result.intrinsicSourceOverride = value.intrinsicSourceOverride }
        result.capturesIntrinsicText = result.capturesIntrinsicText || value.capturesIntrinsicText || intrinsicText
        return result
    }
}

/// A live native consumer may supply allocation transport, never authored CSS.
struct TWElementSizingTransport: Sendable {
    var context: TWPreferredSizeContext? = nil
    var capturesIntrinsicText = false
    var intrinsicSource: TWResolvedTextIntrinsicSource? = nil
    var projectionToken: UUID? = nil
    var crossesNativeSizeBoundary = false
    var outerNativePadding = CGSize.zero
    var runtimeResize = TWRuntimeResizeSize()
}

/// User-controlled dimensions are border-box sizes, separate from declarations.
struct TWRuntimeResizeSize: Sendable {
    var width: CGFloat? = nil
    var height: CGFloat? = nil
}

extension TWResolvedSizeOptions {
    var runtimeResize: TWRuntimeResizeSize {
        TWRuntimeResizeSize(
            width: resizeAxes?.contains(.horizontal) == true ? width : nil,
            height: resizeAxes?.contains(.vertical) == true ? height : nil)
    }

    /// The legacy typed native sizing route accumulates only actual wrapper
    /// insets between the parent metadata and the selected original leaf.
    func outerNativePadding(relativeTo metadata: Self) -> CGSize {
        CGSize(width: widthInset - metadata.widthInset, height: heightInset - metadata.heightInset)
    }

    /// Parent-facing fixed lengths include a caller's original outer padding.
    /// The selected box itself still uses its authored length.
    func enclosingNativePadding(_ padding: CGSize) -> Self {
        func expand(_ value: CGFloat?, by inset: CGFloat) -> CGFloat? { value.map { max(0, $0 + inset) } }
        var result = self
        result.width = expand(width, by: padding.width)
        result.height = expand(height, by: padding.height)
        result.minWidth = expand(minWidth, by: padding.width)
        result.maxWidth = expand(maxWidth, by: padding.width)
        result.minHeight = expand(minHeight, by: padding.height)
        result.maxHeight = expand(maxHeight, by: padding.height)
        return result
    }
}

struct TWElementSizingMetadata: Sendable {
    let value: TWResolvedSizeOptions
    let fields: TWElementSizeFields
    init(_ value: TWResolvedSizeOptions) {
        self.value = value
        fields = value.elementPresence.union(.inferred(value))
    }
    func applying(to original: TWSizingTraits) -> TWSizingTraits {
        var result = original
        let declared = value.traits()
        if fields.contains(.width) {
            result.width = declared.width
            result.widthFraction = declared.widthFraction
            result.hasWidth = declared.hasWidth
            result.projectsIntrinsicWidth = value.widthFraction != nil
        }
        if fields.contains(.height) {
            result.heightFraction = declared.heightFraction
            result.hasHeight = declared.hasHeight
        }
        if fields.contains(.minWidth) { result.minWidth = declared.minWidth }
        if fields.contains(.maxWidth) { result.maxWidth = declared.maxWidth }
        if fields.contains(.minHeight) { result.minHeight = declared.minHeight }
        if fields.contains(.maxHeight) { result.maxHeight = declared.maxHeight }
        return result
    }
}
struct TWElementSizingMetadataKey: LayoutValueKey {
    static let defaultValue: TWElementSizingMetadata? = nil
}
extension TWElementState {
    var borderSizing: TWResolvedSizeOptions {
        var result = sizing
        func selected(_ value: CGFloat?, horizontal: Bool) -> CGFloat? {
            value.map {
                TWBoxAxis.resolve(
                    declared: $0, intrinsicContent: 0,
                    padding: horizontal ? padding.horizontal : padding.vertical,
                    border: horizontal ? border.horizontal : border.vertical, sizing: boxSizing
                ).borderBox
            }
        }
        result.width = selected(sizing.width, horizontal: true)
        result.height = selected(sizing.height, horizontal: false)
        result.minWidth = selected(sizing.minWidth, horizontal: true)
        result.maxWidth = selected(sizing.maxWidth, horizontal: true)
        result.minHeight = selected(sizing.minHeight, horizontal: false)
        result.maxHeight = selected(sizing.maxHeight, horizontal: false)
        if let width = runtimeResize.width {
            result.width = min(
                max(width, result.minWidth ?? 0), max(result.minWidth ?? 0, result.maxWidth ?? .infinity))
            result.widthFraction = nil
            result.widthMinContent = false
            result.widthMaxContent = false
        }
        if let height = runtimeResize.height {
            result.height = min(
                max(height, result.minHeight ?? 0), max(result.minHeight ?? 0, result.maxHeight ?? .infinity))
            result.heightFraction = nil
            result.heightMaxContent = false
        }
        return result
    }
}

extension TWPreferredSize: TWElementDeclarationSource, TWStaticElementDeclarationSource {
    static var twStaticallyHasElementScope: Bool {
        (Content.self as? any TWStaticElementDeclarationSource.Type)?.twStaticallyHasElementScope == true
    }
    var twHasElementScope: Bool {
        ownsElementDeclaration || (content as? any TWElementDeclarationSource)?.twHasElementScope == true
    }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        if !ownsElementDeclaration {
            copy.content = twElementAppending(content, records)
        } else {
            copy.laterElementRecords += records
        }
        return copy
    }
}
extension TWPadding: TWElementDeclarationSource, TWStaticElementDeclarationSource {
    static var twStaticallyHasElementScope: Bool { true }
    var twHasElementScope: Bool { true }
    func twAppendingElementRecords(_ records: [TWResolvedElementRecord]) -> Self {
        var copy = self
        copy.laterElementRecords += records
        return copy
    }
}

extension View {
    public func wAuto() -> some View { TWPreferredSize(content: self, options: TWSizeOptions(), elementFields: .width) }
    public func hAuto() -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(), elementFields: .height)
    }
    public func maxWNone() -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(), elementFields: .maxWidth)
    }
    public func maxHNone() -> some View {
        TWPreferredSize(content: self, options: TWSizeOptions(), elementFields: .maxHeight)
    }
}
