#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif
    import SwiftUI

    struct TWNativeParagraphPlan: Equatable, Sendable {
        var size: CGSize
        var columnWidth: CGFloat
        var geometryCount: Int
        var columnHeights: [CGFloat]
        var usedRects: [CGRect]
        var inkRects: [CGRect] = []
        /// Native full-width exclusion reservations used to keep text out of a column.
        /// The container retains its real height; zero means unbounded in TextKit.
        var reservedColumns: Set<Int> = []
        var floatColumnExclusions: [Int: [CGRect]]? = nil
        var floatPlacements: [TWFloatColumnPlacement] = []
        var columnCount: Int { columnHeights.count }
        func columnRegion(_ index: Int) -> CGRect {
            let logical = CGRect(x: 0, y: 0, width: max(1, columnWidth), height: columnHeights[index]).union(
                usedRects[index])
            return inkRects.indices.contains(index) ? logical.union(inkRects[index]) : logical
        }
        func columnX(_ index: Int, gap: CGFloat, rightToLeft: Bool) -> CGFloat {
            // Anchor the final resolved column exactly: repeated fractional spacing
            // must not create a one-ULP overflow outside the logical content box.
            let atLogicalEdge = index == geometryCount - 1 && size.width >= gap * CGFloat(geometryCount - 1)
            let leading = atLogicalEdge ? size.width - columnWidth : CGFloat(index) * (columnWidth + gap)
            return rightToLeft ? (atLogicalEdge ? 0 : size.width - columnWidth - leading) : leading
        }
        func columnFrame(_ index: Int, gap: CGFloat, rightToLeft: Bool) -> CGRect {
            columnRegion(index).offsetBy(dx: columnX(index, gap: gap, rightToLeft: rightToLeft), dy: 0)
        }
        static func enclosingPixels(_ raw: CGRect, displayScale: CGFloat) -> CGRect {
            let minX = floor(raw.minX * displayScale) / displayScale
            let minY = floor(raw.minY * displayScale) / displayScale
            let maxX = ceil(raw.maxX * displayScale) / displayScale
            let maxY = ceil(raw.maxY * displayScale) / displayScale
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }
        func pixelColumnFrame(_ index: Int, gap: CGFloat, rightToLeft: Bool, displayScale: CGFloat) -> CGRect {
            Self.enclosingPixels(columnFrame(index, gap: gap, rightToLeft: rightToLeft), displayScale: displayScale)
        }
        func physicalBounds(gap: CGFloat, rightToLeft: Bool, displayScale: CGFloat = 1) -> CGRect {
            let raw = columnHeights.indices.reduce(CGRect(origin: .zero, size: size)) {
                $0.union(columnFrame($1, gap: gap, rightToLeft: rightToLeft))
            }
            return Self.enclosingPixels(raw, displayScale: displayScale)
        }
    }

    /// Native glyph drawing may extend beyond an inherited modern line fragment.
    /// Keep that physical ink separate from the logical line and column budgets.
    @MainActor
    func twNativeParagraphInkBounds(manager: NSLayoutManager, container: NSTextContainer) -> CGRect {
        guard let storage = manager.textStorage else { return .null }
        let glyphs = manager.glyphRange(for: container)
        guard glyphs.length > 0 else { return .null }
        let characters = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        var modern = false
        storage.enumerateAttribute(.twNativeModernLineHeight, in: characters) { marker, range, _ in
            guard marker as? Bool == true else { return }
            modern = true
            let marked = NSIntersectionRange(
                glyphs, manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil))
            for glyph in marked.location..<NSMaxRange(marked) {
                if !manager.drawsOutsideLineFragment(forGlyphAt: glyph) {
                    manager.setDrawsOutsideLineFragment(true, forGlyphAt: glyph)
                }
            }
        }
        return modern ? manager.boundingRect(forGlyphRange: glyphs, in: container) : .null
    }

    @MainActor
    func twNativeParagraphPlan(
        _ source: NSAttributedString, proposal: ProposedViewSize,
        count: Int?, preferredWidth: CGFloat?, gap: CGFloat, fill: TW.ColumnFill,
        whitespace: TW.ParagraphWhitespace? = nil, exclusionRects: [CGRect] = [],
        floatChildren: [TWFloatColumnChild]? = nil, direction: LayoutDirection = .leftToRight
    ) -> TWNativeParagraphPlan {
        let whitespaceLayout = whitespace == .pre ? TWParagraphWhitespaceLayout(source: source) : nil
        let whitespaceBounds = whitespace.flatMap {
            $0.wraps ? nil : TWParagraphWhitespaceBounds(source: source, mode: $0)
        }
        defer { withExtendedLifetime(whitespaceLayout) {} }
        var requiresExtraLine = false
        var intrinsicLineHeights: [NSRange: CGFloat] = [:]
        var intrinsicExtraLineHeight: CGFloat = 0
        var intrinsicLines: [(range: NSRange, height: CGFloat)] = []
        let nativeString = source.string as NSString
        var modernMetrics = false
        source.enumerateAttribute(.twNativeModernLineHeight, in: NSRange(location: 0, length: source.length)) {
            marker, _, _ in
            if marker as? Bool == true { modernMetrics = true }
        }
        #if os(macOS)
            let cachedLineGeometry = TWNativeParagraphLineGeometry()
        #else
            var cachedLineGeometry: TWUIKitParagraphLineGeometry?
            var cachedLineWidth: CGFloat?
        #endif
        func layout(width: CGFloat, height: CGFloat, limit: Int?, strict: Bool = false) -> (
            fits: Bool, heights: [CGFloat], height: CGFloat, lineHeight: CGFloat, extraLine: Bool, usedRects: [CGRect],
            lineHeights: [NSRange: CGFloat], extraLineHeight: CGFloat, inkRects: [CGRect], reservedColumns: Set<Int>,
            children: TWFloatColumnChildren
        ) {
            let children = twFloatColumnChildren(
                floatChildren ?? [], width: width, height: max(1, height), direction: direction)
            var exclusions = children.exclusions
            if !exclusionRects.isEmpty { exclusions[0, default: []].append(contentsOf: exclusionRects) }
            if source.length == 0 {
                return (
                    children.count <= (limit ?? children.count) && children.height <= height,
                    [], children.height, 0, false, [], [:], 0, [], [], children
                )
            }
            let variableNativeMetrics = !exclusions.isEmpty
            let storage = NSTextStorage(attributedString: source)
            #if os(macOS)
                let manager = TWNativeParagraphLayoutManager()
                if let whitespaceLayout { manager.delegate = whitespaceLayout }
                manager.backgroundLayoutEnabled = false
                let lineGeometry = cachedLineGeometry
                lineGeometry.prepare(source: source, storage: storage, width: max(1, width), padding: 0)
                manager.typesetter = TWNativeParagraphTypesetter(geometry: lineGeometry)
                manager.nativeLineGeometry = lineGeometry
                whitespaceLayout?.lineGeometry = lineGeometry
                manager.delegate = whitespaceLayout ?? lineGeometry
                defer { withExtendedLifetime(lineGeometry) {} }
            #else
                let manager = TWUIKitParagraphLayoutManager()
                let nativeWidth = max(1, width)
                if cachedLineWidth != nativeWidth {
                    cachedLineGeometry = TWUIKitParagraphLineGeometry(source: source, width: nativeWidth)
                    cachedLineWidth = nativeWidth
                }
                let lineGeometry = cachedLineGeometry
                manager.nativeLineGeometry = lineGeometry
                whitespaceLayout?.lineGeometry = lineGeometry
                manager.delegate = whitespaceLayout ?? lineGeometry
                defer { withExtendedLifetime(lineGeometry) {} }
            #endif
            storage.addLayoutManager(manager)
            func prepareNativeGeometry() -> Bool {
                #if os(macOS)
                    guard modernMetrics else {
                        if let last = manager.textContainers.last { manager.ensureLayout(for: last) }
                        return true
                    }
                    lineGeometry.prepare(
                        source: source, storage: storage, width: max(1, width), padding: 0,
                        exclusionPaths: manager.textContainers.map(\.exclusionPaths))
                #endif
                manager.invalidateLayout(
                    forCharacterRange: NSRange(location: 0, length: storage.length), actualCharacterRange: nil)
                for installed in manager.textContainers { manager.ensureLayout(for: installed) }
                #if os(macOS)
                    return lineGeometry.prepareContinuation(source: source, storage: storage, manager: manager)
                #else
                    guard modernMetrics && variableNativeMetrics else { return true }
                    return twUIKitPrepareFloatContinuation(
                        source: source, manager: manager,
                        width: max(1, width), baseline: lineGeometry, whitespaceLayout: whitespaceLayout
                    ).matches
                #endif
            }
            var heights: [CGFloat] = []
            var usedRects: [CGRect] = []
            var inkRects: [CGRect] = []
            var usedHeight: CGFloat = 0
            var lineHeight: CGFloat = 0
            var lineHeights: [NSRange: CGFloat] = [:]
            var preservesLineHeights = true
            var respectsFragmentation = true
            var reservedColumns: Set<Int> = []
            var floatReferenceHeights: [NSRange: CGFloat] = [:]
            var end = 0
            let bounds = CGRect(x: 0, y: 0, width: max(1, width), height: max(1, height))
            let emptyFloatColumnAllowance = exclusions.values.filter { paths in
                paths.contains { !$0.intersection(bounds).isEmpty }
            }.count
            // Character-backed columns advance at least one UTF-16 unit. In
            // addition to the native trailing row, a column with a real float
            // exclusion may be empty. All remaining containers must advance.
            let progressBound = source.length + 1 + emptyFloatColumnAllowance
            for _ in 0..<max(1, min(limit ?? progressBound, progressBound)) {
                #if os(macOS)
                    let container = NSTextContainer(size: CGSize(width: max(1, width), height: max(1, height)))
                #else
                    let container = TWUIKitParagraphTextContainer(size: .zero)
                    container.configure(width: max(1, width), height: max(0, height), geometry: lineGeometry)
                #endif
                container.lineFragmentPadding = 0
                if let paths = exclusions[manager.textContainers.count] {
                    let logical = CGRect(x: 0, y: 0, width: max(1, width), height: max(1, height))
                    #if os(macOS)
                        container.exclusionPaths = paths.compactMap { rect in
                            let clipped = rect.intersection(logical)
                            return clipped.isEmpty ? nil : NSBezierPath(rect: clipped)
                        }
                    #else
                        container.exclusionPaths = paths.compactMap { rect in
                            let clipped = rect.intersection(logical)
                            return clipped.isEmpty ? nil : UIBezierPath(rect: clipped)
                        }
                    #endif
                }
                manager.addTextContainer(container)
                preservesLineHeights = prepareNativeGeometry() && preservesLineHeights
                // Choose only existing native line boundaries. Reducing the linked
                // container's capacity lets TextKit perform the actual continuation;
                // the source, glyph generator, selection and accessibility remain native.
                var handledNativeFloat = false
                var allowsEmptyFloatColumn = false
                if variableNativeMetrics && height != CGFloat.greatestFiniteMagnitude {
                    let refreshGeometry: (@MainActor () -> Bool)?
                    if modernMetrics { refreshGeometry = { prepareNativeGeometry() } } else { refreshGeometry = nil }
                    let decision = twNativeFloatFragmentationDecision(
                        source: source, manager: manager,
                        container: container, strict: strict,
                        prepareGeometry: refreshGeometry)
                    if modernMetrics { preservesLineHeights = prepareNativeGeometry() && preservesLineHeights }
                    floatReferenceHeights.merge(decision.referenceHeights) { _, next in next }
                    respectsFragmentation = respectsFragmentation && decision.respectsPolicy
                    handledNativeFloat = decision.handled
                    allowsEmptyFloatColumn = decision.allowsEmptyColumn
                    if decision.reservedColumn { reservedColumns.insert(manager.textContainers.count - 1) }
                }
                if !handledNativeFloat && !intrinsicLines.isEmpty {
                    var fragments: [(NSRange, CGRect)] = []
                    manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) {
                        rect, _, _, glyphs, _ in
                        fragments.append((manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil), rect))
                    }
                    if let first = fragments.first,
                        let start = intrinsicLines.firstIndex(where: { $0.range.location == first.0.location })
                    {
                        let end = min(intrinsicLines.count, start + fragments.count)
                        let paragraphs = intrinsicLines.map { nativeString.paragraphRange(for: $0.range).location }
                        let paragraphStart = paragraphs[min(end, paragraphs.count - 1)]
                        let fragmentation =
                            source.attribute(.twParagraphFragmentation, at: paragraphStart, effectiveRange: nil)
                            as? TW.ParagraphFragmentation ?? .init()
                        let boundary = twParagraphFragmentEnd(
                            start: start, end: end, paragraphs: paragraphs,
                            heights: intrinsicLines.map(\.height), limit: height, policy: fragmentation, strict: strict)
                        if boundary == start { respectsFragmentation = false }
                        if boundary > start && boundary < end {
                            let capacity = fragments[boundary - start - 1].1.maxY
                            #if os(macOS)
                                container.size.height = capacity
                            #else
                                container.configure(width: max(1, width), height: capacity, geometry: lineGeometry)
                            #endif
                            manager.invalidateLayout(
                                forCharacterRange: NSRange(location: 0, length: storage.length),
                                actualCharacterRange: nil)
                            for installed in manager.textContainers { manager.ensureLayout(for: installed) }
                        }
                    }
                }
                func characters() -> NSRange {
                    manager.ensureLayout(for: container)
                    let glyphs = manager.glyphRange(for: container)
                    return glyphs.length > 0
                        ? manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                        : NSRange(location: end, length: 0)
                }
                let range = characters()
                let extraHere = manager.extraLineFragmentTextContainer === container
                guard range.length > 0 || extraHere || allowsEmptyFloatColumn else {
                    manager.removeTextContainer(at: manager.textContainers.count - 1)
                    break
                }
                end = NSMaxRange(range)
                if end == source.length && (!requiresExtraLine || manager.extraLineFragmentTextContainer != nil) {
                    break
                }
            }
            for container in manager.textContainers {
                #if os(macOS)
                    heights.append(container.size.height)
                #else
                    heights.append(
                        (container as? TWUIKitParagraphTextContainer)?.logicalHeight ?? container.size.height)
                #endif
                var usedRect = manager.usedRect(for: container)
                if let whitespaceBounds {
                    usedRect = usedRect.union(whitespaceBounds.bounds(in: manager, container: container))
                }
                let extraHere = manager.extraLineFragmentTextContainer === container
                if extraHere { usedRect = usedRect.union(manager.extraLineFragmentRect) }
                usedRects.append(usedRect)
                usedHeight = max(usedHeight, manager.usedRect(for: container).maxY)
                manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) {
                    rect, used, _, glyphs, _ in
                    let range = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                    if height == CGFloat.greatestFiniteMagnitude { intrinsicLines.append((range, rect.height)) }
                    lineHeights[range] = used.height
                    if !intrinsicLineHeights.isEmpty {
                        let expected =
                            variableNativeMetrics
                            ? (floatReferenceHeights[range] ?? intrinsicLineHeights[range])
                            : intrinsicLineHeights[range]
                        preservesLineHeights =
                            preservesLineHeights
                            && expected.map { used.height >= $0 } == true
                    }
                    lineHeight = max(lineHeight, used.height)
                }
                if extraHere {
                    usedHeight = max(usedHeight, manager.extraLineFragmentRect.maxY)
                    lineHeight = max(lineHeight, manager.extraLineFragmentRect.height)
                }
                inkRects.append(twNativeParagraphInkBounds(manager: manager, container: container))
            }
            let extra = manager.extraLineFragmentTextContainer != nil
            let extraLineHeight = extra ? manager.extraLineFragmentRect.height : 0
            usedHeight = max(usedHeight, children.height)
            return (
                end == source.length && preservesLineHeights && respectsFragmentation
                    && children.count <= (limit ?? children.count)
                    && (!requiresExtraLine || (extra && extraLineHeight >= intrinsicExtraLineHeight))
                    && usedHeight <= height,
                heights, usedHeight, lineHeight, extra, usedRects, lineHeights, extraLineHeight, inkRects,
                reservedColumns, children
            )
        }
        let idealCount = count ?? 1
        let proposedWidth = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        let ideal: CGFloat
        if proposedWidth == nil && preferredWidth == nil {
            let unbounded = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            #if os(macOS)
                ideal = source.boundingRect(with: unbounded, options: [.usesLineFragmentOrigin]).width
            #else
                ideal = source.boundingRect(with: unbounded, options: [.usesLineFragmentOrigin], context: nil).width
            #endif
        } else {
            ideal = 0
        }
        let width = max(
            0,
            proposedWidth
                ?? ((preferredWidth ?? ideal) * CGFloat(idealCount) + gap * CGFloat(idealCount - 1)))
        let geometry = twColumnGeometry(width: width, count: count, preferredWidth: preferredWidth, gap: gap)
        guard source.length > 0 || floatChildren?.isEmpty == false else {
            return .init(
                size: CGSize(width: width, height: 0), columnWidth: geometry.width, geometryCount: geometry.count,
                columnHeights: [], usedRects: [])
        }
        let full = layout(width: geometry.width, height: CGFloat.greatestFiniteMagnitude, limit: 1)
        requiresExtraLine = full.extraLine
        intrinsicLineHeights = full.lineHeights
        intrinsicExtraLineHeight = full.extraLineHeight
        let maximum = fill == .auto ? proposal.height.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } : nil
        var height = max(0, full.height)
        if fill == .balance {
            var low = max(full.lineHeight, floatChildren?.map(\.size.height).max() ?? 0)
            var high = max(height, low)
            for _ in 0..<24 {
                if ceil(low) >= ceil(high) { break }
                let middle = (low + high) / 2
                // A trial balance height cannot itself justify relaxing paragraph
                // constraints. Only the final externally constrained flow may do so.
                if layout(width: geometry.width, height: middle, limit: geometry.count, strict: true).fits {
                    high = middle
                } else {
                    low = middle
                }
            }
            height = ceil(high)
        }
        if let maximum { height = min(height, maximum) }
        let flow = layout(width: geometry.width, height: height, limit: nil)
        return .init(
            size: CGSize(width: width, height: max(height, flow.children.height)),
            columnWidth: geometry.width, geometryCount: geometry.count, columnHeights: flow.heights,
            usedRects: flow.usedRects, inkRects: flow.inkRects, reservedColumns: flow.reservedColumns,
            floatColumnExclusions: floatChildren == nil ? nil : flow.children.exclusions,
            floatPlacements: flow.children.placements)
    }

#endif
