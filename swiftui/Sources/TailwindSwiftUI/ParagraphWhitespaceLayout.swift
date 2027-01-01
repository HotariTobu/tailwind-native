#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    import Foundation
    import CoreText
    import Synchronization
    #if os(macOS)
        import AppKit
        typealias TWWhitespaceFont = NSFont
    #else
        import UIKit
        typealias TWWhitespaceFont = UIFont
    #endif

    /// Keep native line layout in the logical column while allowing its native
    /// text view to paint glyphs that extend beyond that column.
    @MainActor
    final class TWParagraphWhitespaceContainer: NSTextContainer {
        private nonisolated let widths = Mutex<CGFloat?>(nil)
        nonisolated var logicalWidth: CGFloat? { widths.withLock { $0 } }
        func setLogicalWidth(_ width: CGFloat?) {
            let changed = widths.withLock { value in
                guard value != width else { return false }
                value = width
                return true
            }
            if changed, let manager = layoutManager, let source = manager.textStorage {
                manager.invalidateLayout(
                    forCharacterRange: NSRange(location: 0, length: source.length), actualCharacterRange: nil)
            }
        }
        override func lineFragmentRect(
            forProposedRect proposedRect: CGRect, at characterIndex: Int,
            writingDirection baseWritingDirection: NSWritingDirection,
            remaining remainingRect: UnsafeMutablePointer<CGRect>?
        ) -> CGRect {
            var rect = super.lineFragmentRect(
                forProposedRect: proposedRect, at: characterIndex,
                writingDirection: baseWritingDirection, remaining: remainingRect)
            if let width = widths.withLock({ $0 }) { rect.size.width = min(rect.width, width) }
            return rect
        }
    }

    private final class TWParagraphTabReferenceContainer: NSTextContainer {
        private let directions = Mutex<[Int: NSWritingDirection]>([:])

        override func lineFragmentRect(
            forProposedRect rect: CGRect, at character: Int,
            writingDirection direction: NSWritingDirection, remaining: UnsafeMutablePointer<CGRect>?
        ) -> CGRect {
            directions.withLock { $0[character] = direction }
            return super.lineFragmentRect(
                forProposedRect: rect, at: character, writingDirection: direction, remaining: remaining)
        }

        func leadingPosition(_ x: CGFloat, at character: Int) -> CGFloat {
            let direction = directions.withLock { $0.filter { $0.key <= character }.max { $0.key < $1.key }?.value }
            return direction == .rightToLeft ? size.width - x : x
        }
    }

    /// Native glyph formatting only: source characters, fonts and glyph IDs stay intact.
    final class TWParagraphWhitespaceLayout: NSObject, NSLayoutManagerDelegate {
        #if os(macOS)
            var lineGeometry: TWNativeParagraphLineGeometry?
            func layoutManager(
                _ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any],
                forDrawingToScreen screen: Bool, atCharacterIndex character: Int,
                effectiveRange: NSRangePointer?
            ) -> [NSAttributedString.Key: Any]? {
                lineGeometry?.layoutManager(
                    manager, shouldUseTemporaryAttributes: attributes, forDrawingToScreen: screen,
                    atCharacterIndex: character, effectiveRange: effectiveRange) ?? (screen ? attributes : nil)
            }
            func layoutManager(
                _ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
                lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
                in container: NSTextContainer, forGlyphRange glyphs: NSRange
            ) -> Bool {
                lineGeometry?.layoutManager(
                    manager, shouldSetLineFragmentRect: rect, lineFragmentUsedRect: used,
                    baselineOffset: baselineOffset, in: container, forGlyphRange: glyphs) ?? false
            }
        #elseif os(iOS) || os(tvOS) || os(visionOS)
            var lineGeometry: TWUIKitParagraphLineGeometry?
            func layoutManager(
                _ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<CGRect>,
                lineFragmentUsedRect used: UnsafeMutablePointer<CGRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
                in container: NSTextContainer, forGlyphRange glyphs: NSRange
            ) -> Bool {
                lineGeometry?.layoutManager(
                    manager, shouldSetLineFragmentRect: rect, lineFragmentUsedRect: used,
                    baselineOffset: baselineOffset, in: container, forGlyphRange: glyphs) ?? false
            }
        #endif
        private let tabGrid: TWParagraphTabGrid?
        private let tabs: Set<Int>
        private var tabWidths: [Int: CGFloat]?
        var hasCustomTabSize: Bool { tabGrid != nil }

        init(source: NSAttributedString) {
            let text = source.string as NSString
            tabs = Set((0..<text.length).filter { text.character(at: $0) == 9 })
            tabGrid =
                source.length == 0
                ? nil : source.attribute(TWParagraphTabGrid.key, at: 0, effectiveRange: nil) as? TWParagraphTabGrid
            super.init()
            guard !tabs.isEmpty else { return }
            let reference = NSMutableAttributedString(attributedString: source)
            var lastStop: CGFloat = 0
            var interval: CGFloat = 0
            source.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: source.length)) {
                value, range, _ in
                let paragraph = NSMutableParagraphStyle()
                paragraph.setParagraphStyle(value as? NSParagraphStyle ?? .default)
                lastStop = max(lastStop, paragraph.tabStops.map(\.location).filter(\.isFinite).max() ?? 0)
                interval = max(interval, paragraph.defaultTabInterval)
                // Whole-line alignment does not change tab advances. Keep native
                // reference coordinates finite even for right-aligned paragraphs.
                paragraph.alignment = .left
                reference.addAttribute(.paragraphStyle, value: paragraph, range: range)
            }
            let unbounded = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            #if os(macOS)
                let natural = reference.boundingRect(with: unbounded, options: [.usesLineFragmentOrigin]).width
            #else
                let natural = reference.boundingRect(with: unbounded, options: [.usesLineFragmentOrigin], context: nil)
                    .width
            #endif
            let storage = NSTextStorage(attributedString: reference)
            let manager = NSLayoutManager()
            storage.addLayoutManager(manager)
            #if os(macOS)
                manager.backgroundLayoutEnabled = false
            #endif
            let additional = tabGrid.map { CGFloat(tabs.count + 1) * $0.interval } ?? interval
            let width = max(1, max(natural, lastStop)) + max(1, additional)
            precondition(width.isFinite, "Tab layout exceeds the native numeric range")
            let size = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
            let container = tabGrid == nil ? NSTextContainer(size: size) : TWParagraphTabReferenceContainer(size: size)
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            // During this reference pass only space elasticity is changed. Native
            // horizontal-tab layout supplies the caller's actual tab-stop advances.
            manager.delegate = self
            manager.ensureLayout(for: container)
            var widths: [Int: CGFloat] = [:]
            for index in tabs {
                if tabGrid?.interval == 0 {
                    widths[index] = 0
                    continue
                }
                let glyphs = manager.glyphRange(
                    forCharacterRange: NSRange(location: index, length: 1), actualCharacterRange: nil)
                widths[index] = manager.boundingRect(forGlyphRange: glyphs, in: container).width
            }
            tabWidths = widths
        }

        func layoutManager(
            _ manager: NSLayoutManager, shouldGenerateGlyphs glyphs: UnsafePointer<CGGlyph>,
            properties: UnsafePointer<NSLayoutManager.GlyphProperty>, characterIndexes: UnsafePointer<Int>,
            font: TWWhitespaceFont, forGlyphRange range: NSRange
        ) -> Int {
            guard let storage = manager.textStorage else { return 0 }
            let text = storage.string as NSString
            var values = Array(UnsafeBufferPointer(start: properties, count: range.length))
            var changed = false
            for offset in values.indices {
                let index = characterIndexes[offset]
                guard index >= 0, index < text.length,
                    let scalar = UnicodeScalar(text.character(at: index)),
                    scalar.properties.generalCategory == .spaceSeparator,
                    values[offset].contains(.elastic)
                else { continue }
                values[offset].remove(.elastic)
                changed = true
            }
            guard changed else { return 0 }
            values.withUnsafeBufferPointer {
                manager.setGlyphs(
                    glyphs, properties: $0.baseAddress!, characterIndexes: characterIndexes, font: font,
                    forGlyphRange: range)
            }
            return range.length
        }

        func layoutManager(
            _ manager: NSLayoutManager, shouldUse action: NSLayoutManager.ControlCharacterAction,
            forControlCharacterAt index: Int
        ) -> NSLayoutManager.ControlCharacterAction {
            if let width = tabWidths?[index] {
                return width == 0 && tabGrid != nil ? .zeroAdvancement : .whitespace
            }
            guard let tabGrid, tabs.contains(index) else { return action }
            return tabGrid.interval == 0 ? .zeroAdvancement : .whitespace
        }

        func layoutManager(
            _ manager: NSLayoutManager, boundingBoxForControlGlyphAt index: Int,
            for container: NSTextContainer, proposedLineFragment: CGRect, glyphPosition: CGPoint, characterIndex: Int
        ) -> CGRect {
            if let width = tabWidths?[characterIndex] { return CGRect(x: 0, y: 0, width: width, height: 0) }
            guard let tabGrid, tabGrid.interval > 0, let reference = container as? TWParagraphTabReferenceContainer,
                tabs.contains(characterIndex)
            else { return .zero }
            let x = reference.leadingPosition(glyphPosition.x, at: characterIndex)
            let next = max(0, (floor(x / tabGrid.interval) + 1) * tabGrid.interval)
            let distance = next - x
            let width = distance + (distance < tabGrid.minimum ? tabGrid.interval : 0)
            return CGRect(x: 0, y: 0, width: width, height: 0)
        }
    }

    /// Measure overflow without the narrow layout manager's final-glyph clipping.
    /// Only the owned measurement copy changes alignment; native glyph positions
    /// from each live logical line place its measured bounds back into that line.
    final class TWParagraphWhitespaceBounds {
        private let storage: NSTextStorage
        private let manager = NSLayoutManager()
        private let container = NSTextContainer(
            size: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
        private let glyphLayout: TWParagraphWhitespaceLayout?
        #if os(macOS)
            private let lineGeometry = TWNativeParagraphLineGeometry()
        #endif

        #if os(macOS)
            @MainActor
        #endif
        init(source: NSAttributedString, mode: TW.ParagraphWhitespace) {
            let copy = NSMutableAttributedString(attributedString: source)
            copy.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: copy.length)) { value, range, _ in
                let paragraph = (value as? NSParagraphStyle ?? .default).mutableCopy() as! NSMutableParagraphStyle
                paragraph.alignment = .left
                copy.addAttribute(.paragraphStyle, value: paragraph, range: range)
            }
            storage = NSTextStorage(attributedString: copy)
            glyphLayout = mode == .pre ? TWParagraphWhitespaceLayout(source: copy) : nil
            #if os(macOS)
                manager.backgroundLayoutEnabled = false
            #endif
            storage.addLayoutManager(manager)
            container.lineFragmentPadding = 0
            manager.addTextContainer(container)
            #if os(macOS)
                lineGeometry.prepare(
                    source: storage, storage: storage, width: container.size.width,
                    padding: container.lineFragmentPadding)
                manager.typesetter = TWNativeParagraphTypesetter(geometry: lineGeometry)
                glyphLayout?.lineGeometry = lineGeometry
                manager.delegate = glyphLayout ?? lineGeometry
            #else
                manager.delegate = glyphLayout
            #endif
            manager.ensureLayout(for: container)
        }

        func bounds(in logical: NSLayoutManager, container logicalContainer: NSTextContainer) -> CGRect {
            var bounds = logical.usedRect(for: logicalContainer)
            let glyphs = logical.glyphRange(for: logicalContainer)
            logical.enumerateLineFragments(forGlyphRange: glyphs) { line, _, _, range, _ in
                guard range.length > 0 else { return }
                bounds = bounds.union(self.projectedBounds(for: range, in: logical))
                // Native range boxes can also omit a font's italic overhang.
                for index in range.location..<NSMaxRange(range) {
                    let properties = logical.propertyForGlyph(at: index)
                    let character = logical.characterIndexForGlyph(at: index)
                    guard !properties.contains(.controlCharacter), !properties.contains(.null),
                        logical.textStorage?.attribute(.attachment, at: character, effectiveRange: nil) == nil,
                        let font = logical.textStorage?.attribute(.font, at: character, effectiveRange: nil)
                            as? TWWhitespaceFont
                    else { continue }
                    var glyph = CGGlyph(logical.glyph(at: index))
                    var ink = CGRect.zero
                    CTFontGetBoundingRectsForGlyphs(font as CTFont, .default, &glyph, &ink, 1)
                    guard !ink.isEmpty else { continue }
                    let origin = logical.location(forGlyphAt: index)
                    bounds = bounds.union(
                        CGRect(
                            x: line.minX + origin.x + ink.minX,
                            y: line.minY + origin.y - ink.maxY, width: ink.width, height: ink.height))
                }
            }
            return bounds
        }

        func characterIndex(
            for point: CGPoint, in logical: NSLayoutManager, container logicalContainer: NSTextContainer,
            fraction: UnsafeMutablePointer<CGFloat>?
        ) -> Int? {
            let range = logical.glyphRange(for: logicalContainer)
            guard range.length > 0 else { return nil }
            var first: Int?
            var distance = CGFloat.infinity
            logical.enumerateLineFragments(forGlyphRange: range) { rect, _, _, glyphs, _ in
                let vertical = max(rect.minY - point.y, 0, point.y - rect.maxY)
                if glyphs.length > 0 && vertical < distance {
                    first = glyphs.location
                    distance = vertical
                }
            }
            guard let glyph = first else { return nil }
            let character = logical.characterIndexForGlyph(at: glyph)
            guard character < storage.length else { return nil }
            let reference = manager.glyphIndexForCharacter(at: character)
            let line = logical.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            let origin = logical.location(forGlyphAt: glyph)
            let referenceLine = manager.lineFragmentRect(forGlyphAt: reference, effectiveRange: nil)
            let referenceOrigin = manager.location(forGlyphAt: reference)
            let value = manager.characterIndex(
                for: CGPoint(
                    x: point.x + referenceLine.minX + referenceOrigin.x - line.minX - origin.x,
                    y: point.y + referenceLine.minY + referenceOrigin.y - line.minY - origin.y),
                in: container, fractionOfDistanceBetweenInsertionPoints: fraction)
            let visible = logical.characterRange(forGlyphRange: range, actualGlyphRange: nil)
            if value < visible.location {
                fraction?.pointee = 0
                return visible.location
            }
            if value >= NSMaxRange(visible) {
                fraction?.pointee = 1
                return NSMaxRange(visible) - 1
            }
            return value
        }

        func rangeBounds(
            _ characters: NSRange, in logical: NSLayoutManager, container logicalContainer: NSTextContainer
        ) -> CGRect? {
            guard characters.location != NSNotFound, characters.location >= 0, characters.length > 0,
                characters.location <= storage.length, characters.length <= storage.length - characters.location
            else { return nil }
            let requested = logical.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
            let selected = NSIntersectionRange(requested, logical.glyphRange(for: logicalContainer))
            guard selected.length > 0 else { return nil }
            var bounds = CGRect.null
            logical.enumerateLineFragments(forGlyphRange: selected) { _, _, _, line, _ in
                let range = NSIntersectionRange(selected, line)
                guard range.length > 0 else { return }
                bounds = bounds.union(self.projectedBounds(for: range, in: logical))
                // A newline selects the logical line ending, not the unbounded
                // measurement container. Its native control geometry stays local.
                for index in range.location..<NSMaxRange(range) where self.isNewline(index, in: logical) {
                    bounds = bounds.union(
                        logical.boundingRect(forGlyphRange: NSRange(location: index, length: 1), in: logicalContainer))
                }
            }
            return bounds.isNull ? nil : bounds
        }

        #if os(iOS) || os(tvOS) || os(visionOS)
            struct SelectionSegment {
                var rect: CGRect
                var character: Int
                var containsFirstGlyph = false
                var containsLastGlyph = false
            }

            func overflowSelection(
                for selected: NSRange, in logical: NSLayoutManager, line: CGRect,
                logicalContainer: NSTextContainer
            ) -> [SelectionSegment]? {
                let characters = logical.characterRange(forGlyphRange: selected, actualGlyphRange: nil)
                var reference = manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
                var text = selected
                while reference.length > 0 && isNewline(NSMaxRange(reference) - 1, in: manager) {
                    reference.length -= 1
                }
                while text.length > 0 && isNewline(NSMaxRange(text) - 1, in: logical) { text.length -= 1 }
                guard reference.length > 0, text.length > 0 else { return nil }

                let referenceLine = manager.lineFragmentRect(forGlyphAt: reference.location, effectiveRange: nil)
                let dx =
                    line.minX + logical.location(forGlyphAt: text.location).x
                    - referenceLine.minX - manager.location(forGlyphAt: reference.location).x
                var result: [SelectionSegment] = []
                manager.enumerateEnclosingRects(
                    forGlyphRange: reference, withinSelectedGlyphRange: reference, in: container
                ) { rect, _ in
                    let character = self.manager.characterIndex(
                        for: CGPoint(x: rect.midX, y: rect.midY), in: self.container,
                        fractionOfDistanceBetweenInsertionPoints: nil)
                    result.append(
                        SelectionSegment(
                            rect: rect.offsetBy(dx: dx, dy: line.minY - referenceLine.minY),
                            character: character))
                }
                guard result.contains(where: { $0.rect.minX < 0 || $0.rect.maxX > logicalContainer.size.width }) else {
                    return nil
                }

                func segment(containing glyph: Int) -> Int? {
                    let x =
                        manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).midX
                        + dx
                    return result.indices.first { result[$0].rect.minX <= x && x <= result[$0].rect.maxX }
                }
                if let first = segment(containing: reference.location) { result[first].containsFirstGlyph = true }
                let newline = NSRange(location: NSMaxRange(text), length: NSMaxRange(selected) - NSMaxRange(text))
                if newline.length == 0 {
                    if let last = segment(containing: NSMaxRange(reference) - 1) {
                        result[last].containsLastGlyph = true
                    }
                } else {
                    logical.enumerateEnclosingRects(
                        forGlyphRange: newline, withinSelectedGlyphRange: selected, in: logicalContainer
                    ) { rect, _ in
                        result.append(
                            SelectionSegment(
                                rect: rect, character: logical.characterIndexForGlyph(at: newline.location)))
                    }
                    result[result.count - 1].containsLastGlyph = true
                }
                return result
            }
        #endif

        private func isNewline(_ glyph: Int, in manager: NSLayoutManager) -> Bool {
            guard manager.propertyForGlyph(at: glyph).contains(.controlCharacter), let source = manager.textStorage
            else { return false }
            let scalar = (source.string as NSString).character(at: manager.characterIndexForGlyph(at: glyph))
            return [UInt16(10), 13, 0x2028, 0x2029].contains(scalar)
        }

        private func projectedBounds(for range: NSRange, in logical: NSLayoutManager) -> CGRect {
            let characters = logical.characterRange(forGlyphRange: range, actualGlyphRange: nil)
            var measured = manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
            guard measured.length > 0 else { return .null }
            let point = logical.location(forGlyphAt: range.location)
            let line = logical.lineFragmentRect(forGlyphAt: range.location, effectiveRange: nil)
            let referencePoint = manager.location(forGlyphAt: measured.location)
            let referenceLine = manager.lineFragmentRect(forGlyphAt: measured.location, effectiveRange: nil)
            // Native newline control boxes can span the unbounded container.
            // They paint no glyph; keep TAB, SHY and space geometry intact.
            while measured.length > 0 && isNewline(NSMaxRange(measured) - 1, in: manager) { measured.length -= 1 }
            guard measured.length > 0 else { return .null }
            return manager.boundingRect(forGlyphRange: measured, in: container).offsetBy(
                dx: line.minX + point.x - referenceLine.minX - referencePoint.x,
                dy: line.minY + point.y - referenceLine.minY - referencePoint.y)
        }

    }
#endif
