#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
    import SwiftUI
    import Synchronization
    import UniformTypeIdentifiers

    @MainActor private final class TWParagraphPosition: UITextPosition {
        let index: Int
        init(_ index: Int) { self.index = index }
    }
    @MainActor private final class TWParagraphRange: UITextRange {
        let range: NSRange
        init(_ range: NSRange) { self.range = range }
        override var start: UITextPosition { TWParagraphPosition(range.location) }
        override var end: UITextPosition { TWParagraphPosition(NSMaxRange(range)) }
        override var isEmpty: Bool { range.length == 0 }
    }
    @MainActor private final class TWParagraphSelectionRect: UITextSelectionRect {
        let nativeRect: CGRect
        let direction: NSWritingDirection
        let starts: Bool
        let ends: Bool
        init(_ rect: CGRect, direction: NSWritingDirection, starts: Bool, ends: Bool) {
            nativeRect = rect
            self.direction = direction
            self.starts = starts
            self.ends = ends
        }
        override var rect: CGRect { nativeRect }
        override var writingDirection: NSWritingDirection { direction }
        override var containsStart: Bool { starts }
        override var containsEnd: Bool { ends }
        override var isVertical: Bool { false }
    }

    @MainActor private final class TWParagraphNavigationMeasurer: UITextView {
        override var canBecomeFirstResponder: Bool { false }
    }

    @MainActor private final class TWParagraphTextContainer: TWUIKitParagraphTextContainer {
        private nonisolated let directions = Mutex<[Int: NSWritingDirection]>([:])
        func resetDirections() { directions.withLock { $0.removeAll() } }
        func direction(at index: Int) -> NSWritingDirection {
            directions.withLock {
                $0.filter { $0.key <= index }.max(by: { $0.key < $1.key })?.value ?? .natural
            }
        }
        override func lineFragmentRect(
            forProposedRect proposedRect: CGRect, at characterIndex: Int,
            writingDirection baseWritingDirection: NSWritingDirection,
            remaining remainingRect: UnsafeMutablePointer<CGRect>?
        ) -> CGRect {
            directions.withLock { $0[characterIndex] = baseWritingDirection }
            return super.lineFragmentRect(
                forProposedRect: proposedRect, at: characterIndex,
                writingDirection: baseWritingDirection, remaining: remainingRect)
        }
    }

    @MainActor final class TWNativeParagraphUIKitView: UIView, UITextInput {
        private(set) var originalSource: NSAttributedString
        let storage: NSTextStorage
        let manager = TWUIKitParagraphLayoutManager()
        private var lineGeometry: TWUIKitParagraphLineGeometry?
        private(set) var containers: [NSTextContainer]
        private(set) var origins: [CGPoint]
        private(set) var plan: TWNativeParagraphPlan
        private(set) var rightToLeft: Bool
        #if !os(tvOS)
            private(set) var interaction: UITextInteraction!
        #endif
        private var selectable = true
        var openURL: ((URL) -> Void)?
        var textInputView: UIView {
            return self
        }
        weak var inputDelegate: (any UITextInputDelegate)?
        lazy var tokenizer: any UITextInputTokenizer = TWParagraphTokenizer(input: self)
        var markedTextStyle: [NSAttributedString.Key: Any]?
        var markedTextRange: UITextRange? { nil }
        private var selection: TWParagraphRange?
        private var nativeNavigation: TWParagraphNavigationMeasurer?
        private weak var nativeNavigationDelegate: (any NSLayoutManagerDelegate)?
        private var navigationTabLayout: TWParagraphWhitespaceLayout?
        private lazy var nativeCaretGeometry = TWUIKitParagraphCaretGeometry()
        private var navigationSource: NSAttributedString?
        private var navigationWidth: CGFloat?
        private var navigationExclusionPaths: [UIBezierPath] = []
        private var preparedNavigationPaths: [UIBezierPath] = []
        private var reservationPaths: [ObjectIdentifier: [UIBezierPath]] = [:]
        var selectedTextRange: UITextRange? {
            get { selection }
            set {
                guard newValue == nil || validRange(newValue) != nil else { return }
                inputDelegate?.selectionWillChange(self)
                selection = (newValue as? TWParagraphRange).map { TWParagraphRange($0.range) }
                inputDelegate?.selectionDidChange(self)
            }
        }
        override init(frame: CGRect) {
            originalSource = NSAttributedString(string: "")
            storage = NSTextStorage()
            containers = []
            origins = []
            plan = TWNativeParagraphPlan(
                size: .zero, columnWidth: 0, geometryCount: 0, columnHeights: [], usedRects: [])
            rightToLeft = false
            super.init(frame: frame)
            storage.addLayoutManager(manager)
            #if !os(tvOS)
                accessibilityTextInputResponder = self
                interaction = UITextInteraction(for: .nonEditable)
                interaction.textInput = self
                addInteraction(interaction)
            #endif
            isAccessibilityElement = true
            accessibilityTraits = .staticText
            backgroundColor = .clear
            isOpaque = false
        }
        required init?(coder: NSCoder) { nil }
        func setSelectable(_ enabled: Bool) {
            guard enabled != selectable else { return }
            selectable = enabled
            if enabled {
                #if !os(tvOS)
                    accessibilityTextInputResponder = self
                    interaction.textInput = self
                    addInteraction(interaction)
                #endif
            } else {
                if isFirstResponder { resignFirstResponder() }
                selectedTextRange = nil
                #if !os(tvOS)
                    accessibilityTextInputResponder = nil
                    removeInteraction(interaction)
                #endif
            }
        }
        private var whitespaceMapping: TWParagraphWhitespaceMapping?
        private var whitespaceLayout: TWParagraphWhitespaceLayout?
        private var tabSelectionBounds: TWParagraphWhitespaceBounds?
        func update(
            source: NSAttributedString, whitespaceMapping mapping: TWParagraphWhitespaceMapping? = nil,
            plan newPlan: TWNativeParagraphPlan, gap: CGFloat,
            rightToLeft: Bool, displayScale: CGFloat
        ) {
            let sourceChanged = !originalSource.isEqual(to: source)
            let physical = newPlan.physicalBounds(gap: gap, rightToLeft: rightToLeft, displayScale: displayScale)
            if sourceChanged { inputDelegate?.textWillChange(self) }
            inputDelegate?.selectionWillChange(self)
            let width = max(1, newPlan.columnWidth)
            if lineGeometry?.matches(source, width: width) != true {
                lineGeometry = TWUIKitParagraphLineGeometry(source: source, width: width)
            }
            manager.nativeLineGeometry = lineGeometry
            whitespaceLayout?.lineGeometry = lineGeometry
            manager.delegate = whitespaceLayout ?? lineGeometry
            if sourceChanged {
                originalSource = NSAttributedString(attributedString: source)
                storage.beginEditing()
                storage.setAttributedString(source)
                storage.endEditing()
                if let selected = selection?.range {
                    let mapped =
                        whitespaceMapping.flatMap { old in mapping.flatMap { old.remap(selected, to: $0) } } ?? selected
                    let start = min(mapped.location, source.length)
                    selection = TWParagraphRange(
                        NSRange(location: start, length: min(mapped.length, source.length - start)))
                }
            }
            if (sourceChanged || mapping?.mode != whitespaceMapping?.mode)
                && (mapping?.mode == .pre || whitespaceLayout != nil)
            {
                whitespaceLayout = mapping?.mode == .pre ? TWParagraphWhitespaceLayout(source: source) : nil
                tabSelectionBounds = nil
                manager.invalidateGlyphs(
                    forCharacterRange: NSRange(location: 0, length: storage.length), changeInLength: 0,
                    actualCharacterRange: nil)
            }
            whitespaceLayout?.lineGeometry = lineGeometry
            manager.delegate = whitespaceLayout ?? lineGeometry
            whitespaceMapping = mapping
            while containers.count > newPlan.columnCount {
                reservationPaths.removeValue(forKey: ObjectIdentifier(containers.last!))
                manager.removeTextContainer(at: containers.count - 1)
                containers.removeLast()
            }
            while containers.count < newPlan.columnCount {
                let container = TWParagraphTextContainer(size: .zero)
                container.lineFragmentPadding = 0
                container.configure(
                    width: width, height: newPlan.columnHeights[containers.count], geometry: lineGeometry)
                containers.append(container)
                manager.addTextContainer(container)
            }
            plan = newPlan
            self.rightToLeft = rightToLeft
            origins = newPlan.columnHeights.indices.map {
                let frame = newPlan.columnFrame($0, gap: gap, rightToLeft: rightToLeft)
                let region = newPlan.columnRegion($0)
                return CGPoint(x: frame.minX - region.minX - physical.minX, y: frame.minY - region.minY - physical.minY)
            }
            for (index, container) in containers.enumerated() {
                (container as? TWParagraphTextContainer)?.resetDirections()
                (container as? TWParagraphTextContainer)?.configure(
                    width: width,
                    height: newPlan.columnHeights[index], geometry: lineGeometry)
                let key = ObjectIdentifier(container)
                let previous = reservationPaths[key] ?? []
                let foreign = container.exclusionPaths.filter { path in !previous.contains { $0 === path } }
                let logical = CGRect(x: 0, y: 0, width: width, height: newPlan.columnHeights[index])
                var paths = (newPlan.floatColumnExclusions?[index] ?? []).compactMap { rect -> UIBezierPath? in
                    let clipped = rect.intersection(logical)
                    return clipped.isEmpty ? nil : UIBezierPath(rect: clipped)
                }
                if newPlan.reservedColumns.contains(index) { paths.append(UIBezierPath(rect: logical)) }
                container.exclusionPaths = foreign + paths
                let installed = Array(container.exclusionPaths.suffix(paths.count))
                if installed.isEmpty {
                    reservationPaths.removeValue(forKey: key)
                } else {
                    reservationPaths[key] = installed
                }
            }
            manager.invalidateLayout(
                forCharacterRange: NSRange(location: 0, length: storage.length), actualCharacterRange: nil)
            for container in containers { manager.ensureLayout(for: container) }
            if newPlan.floatColumnExclusions != nil || !newPlan.reservedColumns.isEmpty {
                navigationExclusionPaths =
                    twUIKitPrepareFloatContinuation(
                        source: source, manager: manager,
                        width: width, baseline: lineGeometry, whitespaceLayout: whitespaceLayout
                    ).paths
            } else {
                navigationExclusionPaths = []
            }
            for container in containers { _ = twNativeParagraphInkBounds(manager: manager, container: container) }
            refreshNativeNavigation()
            if sourceChanged { inputDelegate?.textDidChange(self) }
            inputDelegate?.selectionDidChange(self)
            setNeedsDisplay()
        }
        override var canBecomeFirstResponder: Bool { selectable }
        var hasText: Bool { storage.length > 0 }
        #if !os(tvOS)
            var isEditable: Bool { false }
        #endif
        func insertText(_ text: String) {}  // Read-only surface rejects all mutations.
        func deleteBackward() {}
        func replace(_ range: UITextRange, withText text: String) {}
        func setMarkedText(_ markedText: String?, selectedRange: NSRange) {}
        func unmarkText() {}
        func shouldChangeText(in range: UITextRange, replacementText text: String) -> Bool { false }
        var beginningOfDocument: UITextPosition { TWParagraphPosition(0) }
        var endOfDocument: UITextPosition { TWParagraphPosition(storage.length) }
        fileprivate func index(_ position: UITextPosition) -> Int? {
            guard let p = position as? TWParagraphPosition, (0...storage.length).contains(p.index) else { return nil }
            return p.index
        }
        private func validRange(_ value: UITextRange?) -> NSRange? {
            guard let range = (value as? TWParagraphRange)?.range, range.location >= 0,
                range.location <= storage.length, range.length <= storage.length - range.location
            else { return nil }
            return range
        }
        func text(in range: UITextRange) -> String? {
            validRange(range).map { (storage.string as NSString).substring(with: $0) }
        }
        func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
            guard let a = index(fromPosition), let b = index(toPosition) else { return nil }
            return TWParagraphRange(NSRange(location: min(a, b), length: abs(a - b)))
        }
        func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
            guard let i = index(position), offset >= -i, offset <= storage.length - i else { return nil }
            return TWParagraphPosition(i + offset)
        }
        func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult {
            guard let a = index(position), let b = index(other) else { return .orderedSame }
            return a == b ? .orderedSame : a < b ? .orderedAscending : .orderedDescending
        }
        func offset(from: UITextPosition, to: UITextPosition) -> Int { (index(to) ?? 0) - (index(from) ?? 0) }
        fileprivate struct Line {
            var rect: CGRect
            var range: NSRange
            var container: NSTextContainer
            var origin: CGPoint
        }
        fileprivate func lines() -> [Line] {
            var result: [Line] = []
            for (container, origin) in zip(containers, origins) {
                manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: container)) {
                    rect, _, _, glyphs, _ in
                    result.append(
                        Line(
                            rect: rect.offsetBy(dx: origin.x, dy: origin.y),
                            range: self.manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil),
                            container: container, origin: origin))
                }
            }
            if let container = manager.extraLineFragmentTextContainer,
                let index = containers.firstIndex(where: { $0 === container })
            {
                let origin = origins[index]
                result.append(
                    Line(
                        rect: manager.extraLineFragmentRect.offsetBy(dx: origin.x, dy: origin.y),
                        range: NSRange(location: storage.length, length: 0), container: container, origin: origin))
            }
            return result
        }
        private func line(for i: Int) -> Line? {
            let all = lines()
            return all.first { NSLocationInRange(i, $0.range) } ?? (i == storage.length ? all.last : nil)
        }
        fileprivate func insertionPoints(_ line: Line) -> [(Int, CGFloat)] {
            if line.range.length == 0 {
                return [(storage.length, manager.extraLineFragmentUsedRect.minX + line.origin.x)]
            }
            let count = manager.getLineFragmentInsertionPoints(
                forCharacterAt: line.range.location, alternatePositions: false,
                inDisplayOrder: true, positions: nil, characterIndexes: nil)
            var xs = Array(repeating: CGFloat.zero, count: count)
            var indices = Array(repeating: 0, count: count)
            let used = manager.getLineFragmentInsertionPoints(
                forCharacterAt: line.range.location, alternatePositions: false,
                inDisplayOrder: true, positions: &xs, characterIndexes: &indices)
            return (0..<used).map { (indices[$0], xs[$0] + line.rect.minX) }
        }
        fileprivate func resolvedDirection(_ line: Line) -> NSWritingDirection {
            guard let container = line.container as? TWParagraphTextContainer else { return .natural }
            return container.direction(at: line.range.location)
        }
        private func glyphDirection(at index: Int) -> NSWritingDirection {
            guard storage.length > 0 else { return .natural }
            let glyph = manager.glyphIndexForCharacter(at: min(index, storage.length - 1))
            var level: UInt8 = 0
            manager.getGlyphs(
                in: NSRange(location: glyph, length: 1), glyphs: nil, properties: nil,
                characterIndexes: nil, bidiLevels: &level)
            return level.isMultiple(of: 2) ? .leftToRight : .rightToLeft
        }
        func caretRect(for position: UITextPosition) -> CGRect {
            guard let i = index(position), let line = line(for: i) else { return .zero }
            let tabX = whitespaceLayout?.hasCustomTabSize == true ? insertionPoints(line).first { $0.0 == i }?.1 : nil
            func project(_ rect: CGRect) -> CGRect {
                guard let tabX else { return rect }
                return CGRect(x: tabX, y: rect.minY, width: rect.width, height: rect.height)
            }
            if manager.nativeLineGeometry?.lines.first(where: { $0.characters == line.range })?.modern == true {
                guard
                    let rect = nativeCaretGeometry.rect(
                        at: i, source: originalSource, width: max(1, plan.columnWidth),
                        row: line.range, columnOrigin: line.origin, rowY: line.rect.minY,
                        exclusionPaths: navigationExclusionPaths)
                else { return .zero }
                return project(rect)
            }
            let native = nativeNavigationView()
            guard let position = native.position(from: native.beginningOfDocument, offset: i) else { return .zero }
            let manager = native.layoutManager
            var rowY: CGFloat?
            if line.range.length == 0, manager.extraLineFragmentTextContainer != nil {
                rowY = manager.extraLineFragmentRect.minY
            } else {
                manager.enumerateLineFragments(forGlyphRange: manager.glyphRange(for: native.textContainer)) {
                    rect, _, _, glyphs, stop in
                    if manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil) == line.range {
                        rowY = rect.minY
                        stop.pointee = true
                    }
                }
            }
            guard let rowY else { return .zero }
            let caret =
                navigationExclusionPaths.isEmpty
                ? native.caretRect(for: position)
                : twUIKitFloatCaretInReference(native, position: position)
            return project(caret.offsetBy(dx: line.origin.x, dy: line.rect.minY - rowY))
        }
        func firstRect(for range: UITextRange) -> CGRect {
            let result = selectionRects(for: range).first?.rect ?? caretRect(for: range.start)
            return result
        }
        func selectionRects(for range: UITextRange) -> [UITextSelectionRect] {
            guard let characters = validRange(range), characters.length > 0 else { return [] }
            let glyphs = manager.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
            let start = caretRect(for: range.start)
            let end = caretRect(for: range.end)
            let usesCustomTabs = whitespaceLayout?.hasCustomTabSize == true
            if usesCustomTabs && tabSelectionBounds == nil {
                tabSelectionBounds = TWParagraphWhitespaceBounds(source: originalSource, mode: .pre)
            }
            var result: [UITextSelectionRect] = []
            for (container, origin) in zip(containers, origins) {
                let part = NSIntersectionRange(glyphs, manager.glyphRange(for: container))
                guard part.length > 0 else { continue }
                func appendNative(_ selected: NSRange) {
                    manager.enumerateEnclosingRects(
                        forGlyphRange: selected, withinSelectedGlyphRange: glyphs, in: container
                    ) {
                        rect, _ in
                        let frame = rect.offsetBy(dx: origin.x, dy: origin.y)
                        let character = self.manager.characterIndex(
                            for: CGPoint(x: rect.midX, y: rect.midY),
                            in: container, fractionOfDistanceBetweenInsertionPoints: nil)
                        result.append(
                            TWParagraphSelectionRect(
                                frame, direction: self.glyphDirection(at: character),
                                starts: frame.minY == start.minY && start.minX >= frame.minX
                                    && start.minX <= frame.maxX,
                                ends: frame.minY == end.minY && end.minX >= frame.minX && end.minX <= frame.maxX))
                    }
                }
                guard let tabSelectionBounds, usesCustomTabs else {
                    appendNative(part)
                    continue
                }
                var selectedRows:
                    [(row: NSRange, selected: NSRange, projected: [TWParagraphWhitespaceBounds.SelectionSegment]?)] = []
                manager.enumerateLineFragments(forGlyphRange: part) { line, _, _, row, _ in
                    let selected = NSIntersectionRange(part, row)
                    let projected = tabSelectionBounds.overflowSelection(
                        for: selected, in: self.manager, line: line, logicalContainer: container)
                    selectedRows.append((row, selected, projected))
                }
                guard selectedRows.contains(where: { $0.projected != nil }) else {
                    appendNative(part)
                    continue
                }
                for (row, selected, projected) in selectedRows {
                    guard let projected else {
                        appendNative(selected)
                        continue
                    }
                    let startsOnRow = NSLocationInRange(glyphs.location, row)
                    let endsOnRow = NSLocationInRange(NSMaxRange(glyphs) - 1, row)
                    for segment in projected {
                        let frame = segment.rect.offsetBy(dx: origin.x, dy: origin.y)
                        result.append(
                            TWParagraphSelectionRect(
                                frame, direction: self.glyphDirection(at: segment.character),
                                starts: startsOnRow && segment.containsFirstGlyph,
                                ends: endsOnRow && segment.containsLastGlyph))
                    }
                }
            }
            return result
        }
        func closestPosition(to point: CGPoint) -> UITextPosition? {
            guard let nearest = lines().min(by: { distance(point, $0.rect) < distance(point, $1.rect) }) else {
                return nil
            }
            var fraction: CGFloat = 0
            let i = manager.characterIndex(
                for: CGPoint(x: point.x - nearest.origin.x, y: point.y - nearest.origin.y),
                in: nearest.container, fractionOfDistanceBetweenInsertionPoints: &fraction)
            let candidates = insertionPoints(nearest)
            guard let closest = candidates.min(by: { abs($0.1 - point.x) < abs($1.1 - point.x) }) else {
                return TWParagraphPosition(i)
            }
            return TWParagraphPosition(closest.0)
        }
        private func distance(_ p: CGPoint, _ r: CGRect) -> CGFloat {
            let dx = max(r.minX - p.x, 0, p.x - r.maxX)
            let dy = max(r.minY - p.y, 0, p.y - r.maxY)
            return dx * dx + dy * dy
        }
        func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? {
            guard let r = validRange(range), let p = closestPosition(to: point), let i = index(p) else { return nil }
            return TWParagraphPosition(min(NSMaxRange(r), max(r.location, i)))
        }
        func characterRange(at point: CGPoint) -> UITextRange? {
            guard let p = closestPosition(to: point), let i = index(p), storage.length > 0 else { return nil }
            return TWParagraphRange(
                (storage.string as NSString).rangeOfComposedCharacterSequence(at: min(i, storage.length - 1)))
        }
        private func refreshNativeNavigation() {
            guard let nativeNavigation else { return }
            let source = originalSource
            let width = max(1, plan.columnWidth)
            guard
                navigationSource !== source || navigationWidth != width
                    || !twUIKitSameFloatPaths(preparedNavigationPaths, navigationExclusionPaths)
            else { return }
            // The unattached scrolling view has an unbounded text container.
            // It measures UIKit navigation; it never renders or receives input.
            nativeNavigation.frame = CGRect(x: 0, y: 0, width: width, height: 1)
            if !preparedNavigationPaths.isEmpty || !navigationExclusionPaths.isEmpty {
                let box = nativeNavigation.textContainer
                box.widthTracksTextView = navigationExclusionPaths.isEmpty
                box.heightTracksTextView = false
                box.size = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
                box.exclusionPaths = navigationExclusionPaths
                if navigationExclusionPaths.isEmpty {
                    nativeNavigation.isScrollEnabled = true
                    nativeNavigation.contentInsetAdjustmentBehavior = .automatic
                }
            }
            let customTabs = whitespaceLayout?.hasCustomTabSize == true
            if customTabs || navigationTabLayout != nil {
                navigationTabLayout = customTabs ? TWParagraphWhitespaceLayout(source: source) : nil
                nativeNavigation.layoutManager.delegate = navigationTabLayout ?? nativeNavigationDelegate
            }
            nativeNavigation.attributedText = source
            nativeNavigation.typingAttributes =
                source.length > 0
                ? source.attributes(at: source.length - 1, effectiveRange: nil) : [:]
            nativeNavigation.layoutManager.invalidateLayout(
                forCharacterRange: NSRange(location: 0, length: source.length), actualCharacterRange: nil)
            nativeNavigation.layoutIfNeeded()
            nativeNavigation.layoutManager.ensureLayout(for: nativeNavigation.textContainer)
            if !navigationExclusionPaths.isEmpty {
                let manager = nativeNavigation.layoutManager
                let box = nativeNavigation.textContainer
                let extra = manager.extraLineFragmentTextContainer === box ? manager.extraLineFragmentRect.maxY : 0
                twUIKitFitFloatReferenceViewport(nativeNavigation, extent: max(manager.usedRect(for: box).maxY, extra))
            }
            navigationSource = source
            navigationWidth = width
            preparedNavigationPaths = navigationExclusionPaths
        }
        private func nativeNavigationView() -> TWParagraphNavigationMeasurer {
            if nativeNavigation == nil {
                let view = TWParagraphNavigationMeasurer(usingTextLayoutManager: false)
                view.textContainerInset = .zero
                view.textContainer.lineFragmentPadding = 0
                #if !os(tvOS)
                    view.isEditable = false
                #endif
                view.isSelectable = true
                view.isUserInteractionEnabled = false
                view.isAccessibilityElement = false
                view.accessibilityElementsHidden = true
                nativeNavigationDelegate = view.layoutManager.delegate
                nativeNavigation = view
            }
            refreshNativeNavigation()
            return nativeNavigation!
        }
        func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int)
            -> UITextPosition?
        {
            guard let i = index(position) else { return nil }
            guard offset > 0, storage.length > 0 else { return TWParagraphPosition(i) }
            guard !containers.isEmpty else { return nil }
            _ = nativeNavigationView()
            guard let nativeNavigation, navigationSource === originalSource,
                navigationWidth == max(1, plan.columnWidth),
                let start = nativeNavigation.position(from: nativeNavigation.beginningOfDocument, offset: i),
                let result = nativeNavigation.position(from: start, in: direction, offset: offset)
            else { return nil }
            return TWParagraphPosition(nativeNavigation.offset(from: nativeNavigation.beginningOfDocument, to: result))
        }
        func position(within range: UITextRange, farthestIn direction: UITextLayoutDirection) -> UITextPosition? {
            guard let r = validRange(range) else { return nil }
            let candidates = lines().flatMap { line in
                insertionPoints(line).filter { $0.0 >= r.location && $0.0 <= NSMaxRange(r) }.map {
                    (i: $0.0, x: $0.1, y: line.rect.midY)
                }
            }
            let chosen = candidates.min { a, b in
                switch direction {
                case .left: a.x < b.x
                case .right: a.x > b.x
                case .up: a.y < b.y
                case .down: a.y > b.y
                @unknown default: a.i < b.i
                }
            }
            return chosen.map { TWParagraphPosition($0.i) }
        }
        func characterRange(byExtending position: UITextPosition, in direction: UITextLayoutDirection) -> UITextRange? {
            guard let next = self.position(from: position, in: direction, offset: 1) else { return nil }
            return textRange(from: position, to: next)
        }
        func baseWritingDirection(for position: UITextPosition, in direction: UITextStorageDirection)
            -> NSWritingDirection
        {
            guard let i = index(position), storage.length > 0 else { return .natural }
            let target = min(storage.length - 1, direction == .backward && i > 0 ? i - 1 : i)
            return (originalSource.attribute(.paragraphStyle, at: target, effectiveRange: nil) as? NSParagraphStyle)?
                .baseWritingDirection ?? .natural
        }
        func setBaseWritingDirection(_ writingDirection: NSWritingDirection, for range: UITextRange) {}
        func textStyling(at position: UITextPosition, in direction: UITextStorageDirection) -> [NSAttributedString.Key:
            Any]?
        {
            guard let i = index(position), storage.length > 0 else { return nil }
            let offset = direction == .backward && i > 0 ? i - 1 : min(i, storage.length - 1)
            let attributes = originalSource.attributes(at: offset, effectiveRange: nil)
            return attributes
        }
        override func draw(_ rect: CGRect) {
            for (container, origin) in zip(containers, origins) {
                let glyphs = manager.glyphRange(for: container)
                manager.drawBackground(forGlyphRange: glyphs, at: origin)
                manager.drawParagraphGlyphs(glyphs, at: origin, selection: selection?.range)
            }
        }
        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
            switch action {
            case #selector(copy(_:)): return (selection?.range.length ?? 0) > 0
            case #selector(selectAll(_:)): return hasText
            case #selector(select(_:)): return hasText && (selection?.isEmpty ?? true)
            case #selector(cut(_:)), #selector(paste(_:)), #selector(pasteAndMatchStyle(_:)),
                #selector(pasteAndGo(_:)), #selector(pasteAndSearch(_:)), #selector(delete(_:)),
                #selector(makeTextWritingDirectionLeftToRight(_:)), #selector(makeTextWritingDirectionRightToLeft(_:)),
                #selector(toggleBoldface(_:)), #selector(toggleItalics(_:)), #selector(toggleUnderline(_:)),
                #selector(increaseSize(_:)), #selector(decreaseSize(_:)), #selector(alignLeft(_:)),
                #selector(alignCenter(_:)), #selector(alignJustified(_:)), #selector(alignRight(_:)),
                #selector(findAndReplace(_:)), #selector(updateTextAttributes(conversionHandler:)):
                return false
            default: return super.canPerformAction(action, withSender: sender)
            }
        }
        #if !os(tvOS)
            override func copy(_ sender: Any?) {
                guard let range = selection?.range, range.length > 0 else { return }
                let selected = originalSource.attributedSubstring(from: range)
                var item: [String: Any] = [UTType.utf8PlainText.identifier: selected.string]
                if let rtf = try? selected.data(
                    from: NSRange(location: 0, length: selected.length),
                    documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
                {
                    item[UTType.rtf.identifier] = rtf
                }
                UIPasteboard.general.items = [item]
            }
        #endif
        override func select(_ sender: Any?) {
            guard let caret = selection?.start,
                let word = tokenizer.rangeEnclosingPosition(
                    caret, with: .word,
                    inDirection: UITextDirection(rawValue: UITextStorageDirection.forward.rawValue))
            else { return }
            selectedTextRange = word
        }
        override func selectAll(_ sender: Any?) {
            selectedTextRange = TWParagraphRange(NSRange(location: 0, length: storage.length))
        }
        func attributedText(in range: UITextRange) -> NSAttributedString {
            guard let range = validRange(range) else { return NSAttributedString(string: "") }
            return originalSource.attributedSubstring(from: range)
        }
        func editMenu(for range: UITextRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard let selected = validRange(range), selected.length > 0, selected.location < originalSource.length
            else { return nil }
            var linkRange = NSRange()
            let value = originalSource.attribute(
                .link, at: selected.location, longestEffectiveRange: &linkRange,
                in: NSRange(location: 0, length: originalSource.length))
            guard NSIntersectionRange(selected, linkRange) == selected,
                let url = value as? URL ?? (value as? String).flatMap(URL.init(string:))
            else { return nil }
            let open = UIAction(
                title: "Open Link", image: UIImage(systemName: "arrow.up.right"),
                identifier: UIAction.Identifier("io.github.hotaritobu.tailwind.swiftui.open-link")
            ) { [weak self] _ in self?.openURL?(url) }
            return UIMenu(children: suggestedActions + [open])
        }
    }

    @MainActor private final class TWParagraphTokenizer: UITextInputStringTokenizer {
        weak var owner: TWNativeParagraphUIKitView?
        init(input: TWNativeParagraphUIKitView) {
            owner = input
            super.init(textInput: input)
        }
        private func forward(_ direction: UITextDirection, line: TWNativeParagraphUIKitView.Line) -> Bool {
            if direction.rawValue == UITextLayoutDirection.left.rawValue {
                return owner?.resolvedDirection(line) == .rightToLeft
            }
            if direction.rawValue == UITextLayoutDirection.right.rawValue {
                return owner?.resolvedDirection(line) != .rightToLeft
            }
            return direction.rawValue == UITextStorageDirection.forward.rawValue
                || direction.rawValue == UITextLayoutDirection.down.rawValue
        }
        private func line(_ position: UITextPosition, direction: UITextDirection) -> TWNativeParagraphUIKitView.Line? {
            guard let owner, let i = owner.index(position) else { return nil }
            let lines = owner.lines()
            return lines.first { line in
                forward(direction, line: line)
                    ? (i >= line.range.location && i < NSMaxRange(line.range))
                    : (i > line.range.location && i <= NSMaxRange(line.range))
            }
        }
        private func edge(_ line: TWNativeParagraphUIKitView.Line, direction: UITextDirection) -> Int {
            guard let owner else { return line.range.location }
            if direction.rawValue == UITextLayoutDirection.left.rawValue {
                return owner.insertionPoints(line).min(by: { $0.1 < $1.1 })?.0 ?? line.range.location
            }
            if direction.rawValue == UITextLayoutDirection.right.rawValue {
                return owner.insertionPoints(line).max(by: { $0.1 < $1.1 })?.0 ?? NSMaxRange(line.range)
            }
            return forward(direction, line: line) ? NSMaxRange(line.range) : line.range.location
        }
        override func rangeEnclosingPosition(
            _ position: UITextPosition, with granularity: UITextGranularity, inDirection direction: UITextDirection
        ) -> UITextRange? {
            guard granularity == .line else {
                return super.rangeEnclosingPosition(position, with: granularity, inDirection: direction)
            }
            return line(position, direction: direction).map { TWParagraphRange($0.range) }
        }
        override func isPosition(
            _ position: UITextPosition, atBoundary granularity: UITextGranularity,
            inDirection direction: UITextDirection
        ) -> Bool {
            guard granularity == .line else {
                return super.isPosition(position, atBoundary: granularity, inDirection: direction)
            }
            guard let owner, let i = owner.index(position) else { return false }
            return owner.lines().contains { edge($0, direction: direction) == i }
        }
        override func position(
            from position: UITextPosition, toBoundary granularity: UITextGranularity,
            inDirection direction: UITextDirection
        ) -> UITextPosition? {
            guard granularity == .line else {
                return super.position(from: position, toBoundary: granularity, inDirection: direction)
            }
            return line(position, direction: direction).map { TWParagraphPosition(edge($0, direction: direction)) }
        }
        override func isPosition(
            _ position: UITextPosition, withinTextUnit granularity: UITextGranularity,
            inDirection direction: UITextDirection
        ) -> Bool {
            guard granularity == .line else {
                return super.isPosition(position, withinTextUnit: granularity, inDirection: direction)
            }
            return line(position, direction: direction) != nil
        }
    }

    private struct TWUIKitParagraphAdapter: UIViewRepresentable {
        let source: NSAttributedString
        let whitespaceMapping: TWParagraphWhitespaceMapping
        let openURL: OpenURLAction
        let gap: CGFloat
        let rightToLeft: Bool
        let plan: TWNativeParagraphPlan
        let displayScale: CGFloat

        func makeUIView(context: Context) -> TWNativeParagraphUIKitView { .init(frame: .zero) }
        func updateUIView(_ view: TWNativeParagraphUIKitView, context: Context) {
            view.openURL = { [openURL] url in openURL(url) }
            view.update(
                source: source, whitespaceMapping: whitespaceMapping, plan: plan, gap: gap, rightToLeft: rightToLeft,
                displayScale: displayScale)
        }
        func sizeThatFits(_ proposal: ProposedViewSize, uiView: TWNativeParagraphUIKitView, context: Context) -> CGSize?
        {
            CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
        }
    }

    private struct TWUIKitParagraphMeasurer: UIViewRepresentable {
        let source: NSAttributedString
        let count: Int?
        let preferredWidth: CGFloat?
        let gap: CGFloat
        let fill: TW.ColumnFill
        var whitespace: TW.ParagraphWhitespace? = nil

        func makeUIView(context: Context) -> UIView {
            let view = UIView(frame: .zero)
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            view.accessibilityElementsHidden = true
            view.isOpaque = false
            return view
        }
        func updateUIView(_ view: UIView, context: Context) {}
        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIView, context: Context) -> CGSize? {
            twNativeParagraphPlan(
                source, proposal: proposal, count: count, preferredWidth: preferredWidth, gap: gap, fill: fill,
                whitespace: whitespace
            ).size
        }
    }

    public struct TWParagraphColumns: View {
        @Environment(\.multilineTextAlignment) private var alignment
        @Environment(\.lineHeight) private var lineHeight
        @Environment(\.twLineHeightSpec) private var lineHeightSpec
        @StateObject private var defaults = TWNativeParagraphDefaults()
        @Environment(\.font) private var font
        @Environment(\.twParagraphFormatting) private var formatting
        @Environment(\.fontResolutionContext) private var fontContext
        @Environment(\.layoutDirection) private var direction
        @Environment(\.self) private var environment
        @Environment(\.openURL) private var openURL
        @Environment(\.twTextColor) private var textColor
        @Environment(\.displayScale) private var displayScale
        @State private var logicalSize: CGSize?
        var source: NSAttributedString
        let count: Int?
        let preferredWidth: CGFloat?
        let gap: CGFloat?
        let fill: TW.ColumnFill
        var whitespace: TW.ParagraphWhitespace? = nil
        var tabSize: TW.TabSize? = nil

        /// Applies link styles in the source's UTF-16 range. Omitting the range styles every link.
        public func linkStyles(_ styles: TW.LinkStyles, in range: NSRange? = nil) -> Self {
            var copy = self
            copy.source = source.linkStyles(styles, in: range)
            return copy
        }

        public var body: some View {
            let resolved = (font ?? .body).resolve(in: fontContext)
            let nativeFont = resolved.ctFont as UIFont
            let foreground = UIColor(cgColor: (textColor ?? Color.primary).resolve(in: environment).cgColor)
            let paragraph = defaults.resolve(
                font: nativeFont, height: lineHeight, alignment: alignment, direction: direction,
                fallbackHeight: lineHeightSpec)
            let declarations = twNativeParagraphLinkDeclarations(source)
            let styled = twNativeParagraphStyledLinks(
                source, declarations: declarations,
                focused: nil, hovered: nil, pressed: nil)
            let formatted = twFormatParagraphs(
                twNativeParagraphSource(
                    styled, font: nativeFont,
                    foreground: foreground, paragraph: paragraph, modernLineHeight: lineHeight != nil), formatting)
            let attributed = twParagraphWhitespace(
                formatted, mode: whitespace,
                tabSize: tabSize, font: nativeFont)
            let columnGap = gap ?? resolved.pointSize
            let rightToLeft = direction == .rightToLeft
            let plan =
                logicalSize.map {
                    twNativeParagraphPlan(
                        attributed, proposal: ProposedViewSize($0), count: count,
                        preferredWidth: preferredWidth, gap: columnGap, fill: fill, whitespace: whitespace)
                }
                ?? TWNativeParagraphPlan(
                    size: .zero, columnWidth: 0, geometryCount: 0, columnHeights: [], usedRects: [])
            let physical = plan.physicalBounds(gap: columnGap, rightToLeft: rightToLeft, displayScale: displayScale)
            TWUIKitParagraphMeasurer(
                source: attributed, count: count, preferredWidth: preferredWidth, gap: columnGap, fill: fill,
                whitespace: whitespace
            )
            .allowsHitTesting(false)
            .overlay(alignment: rightToLeft ? .topTrailing : .topLeading) {
                TWUIKitParagraphAdapter(
                    source: attributed,
                    whitespaceMapping: TWParagraphWhitespaceMapping(source: source, mode: whitespace), openURL: openURL,
                    gap: columnGap,
                    rightToLeft: rightToLeft, plan: plan, displayScale: displayScale
                )
                .frame(width: physical.width, height: physical.height)
                .offset(x: rightToLeft ? -physical.minX : physical.minX, y: physical.minY)
            }
            .onGeometryChange(
                for: CGSize.self, of: { $0.size },
                action: { size in
                    if logicalSize != size { logicalSize = size }
                })
        }
    }
#endif
