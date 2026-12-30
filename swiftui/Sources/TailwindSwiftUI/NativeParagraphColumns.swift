#if os(macOS)
    import AppKit
    import SwiftUI

    final class TWParagraphWhitespaceLayoutManager: TWNativeParagraphLayoutManager {
        var whitespaceBounds: TWParagraphWhitespaceBounds?
        override func characterIndex(
            for point: NSPoint, in container: NSTextContainer,
            fractionOfDistanceBetweenInsertionPoints fraction: UnsafeMutablePointer<CGFloat>?
        ) -> Int {
            whitespaceBounds?.characterIndex(for: point, in: self, container: container, fraction: fraction)
                ?? super.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: fraction)
        }
    }

    @MainActor
    final class TWNativeParagraphTextView: NSTextView {
        var linkAtPoint: ((NSPoint) -> TWNativeParagraphLinkKey?)?
        var linkPointerLocationChanged: ((NSPoint?) -> Void)?
        var linkHoverChanged: ((TWNativeParagraphLinkKey?) -> Void)?
        var linkPressChanged: ((TWNativeParagraphLinkKey?) -> Void)?
        var linkFocusMove: ((Bool) -> Bool)?
        var linkFocusActivate: (() -> Bool)?
        var linkKeyboardFocusPresent: (() -> Bool)?
        var linkFocusResigned: (() -> Void)?
        var linkKeyboardPressChanged: ((Bool) -> Void)?
        private var linkEnterDown = false
        override var accessibilityFocusedUIElement: Any? {
            twNativeParagraphFocusedElement(self) ?? super.accessibilityFocusedUIElement
        }
        override func keyDown(with event: NSEvent) {
            if event.modifierFlags.intersection([.command, .control, .option]).isEmpty {
                if event.keyCode == 48, linkFocusMove?(event.modifierFlags.contains(.shift)) == true { return }
                if event.keyCode == 36 || event.keyCode == 76, linkKeyboardFocusPresent?() == true {
                    if linkEnterDown || event.isARepeat { return }
                    linkKeyboardPressChanged?(true)
                    if linkFocusActivate?() == true {
                        linkEnterDown = true
                        return
                    }
                    linkKeyboardPressChanged?(false)
                }
            }
            super.keyDown(with: event)
        }
        override func keyUp(with event: NSEvent) {
            if event.keyCode == 36 || event.keyCode == 76, linkEnterDown {
                linkEnterDown = false
                linkKeyboardPressChanged?(false)
                return
            }
            super.keyUp(with: event)
        }
        override func resignFirstResponder() -> Bool {
            let resigned = super.resignFirstResponder()
            if resigned {
                linkEnterDown = false
                twNativeParagraphPublishFocusedElement(self, nil)
                linkFocusResigned?()
            }
            return resigned
        }
        private var linkTrackingArea: NSTrackingArea?
        private var linkTrackingGeneration = 0
        override func updateTrackingAreas() {
            if let linkTrackingArea { removeTrackingArea(linkTrackingArea) }
            let area = NSTrackingArea(
                rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                owner: self)
            addTrackingArea(area)
            linkTrackingArea = area
            super.updateTrackingAreas()
        }
        override func mouseMoved(with event: NSEvent) {
            linkPointerLocationChanged?(event.locationInWindow)
            linkHoverChanged?(linkAtPoint?(convert(event.locationInWindow, from: nil)))
            super.mouseMoved(with: event)
        }
        override func mouseEntered(with event: NSEvent) {
            linkPointerLocationChanged?(event.locationInWindow)
            linkHoverChanged?(linkAtPoint?(convert(event.locationInWindow, from: nil)))
            super.mouseEntered(with: event)
        }
        override func mouseExited(with event: NSEvent) {
            linkPointerLocationChanged?(nil)
            linkHoverChanged?(nil)
            super.mouseExited(with: event)
        }
        override func mouseDown(with event: NSEvent) {
            let key = linkAtPoint?(convert(event.locationInWindow, from: nil))
            // Preserve NSTextView's own tracking, selection and URL activation.
            // Apply font-changing state inside the native tracking run loop.
            linkTrackingGeneration += 1
            let generation = linkTrackingGeneration
            RunLoop.main.perform(inModes: [.eventTracking]) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.linkTrackingGeneration == generation else { return }
                    self.linkPressChanged?(key)
                }
            }
            defer {
                linkTrackingGeneration += 1
                linkPressChanged?(nil)
            }
            super.mouseDown(with: event)
        }
        var whitespaceBounds: TWParagraphWhitespaceBounds?
        var nativeInkBounds: CGRect = .null

        override func hitTest(_ point: NSPoint) -> NSView? {
            let local = convert(point, from: superview)
            let inContainer = CGPoint(x: local.x - textContainerOrigin.x, y: local.y - textContainerOrigin.y)
            // The physical view includes shadow paint. Keep the native paragraph's
            // horizontal input region at its logical container width.
            if !nativeInkBounds.isNull, let container = textContainer,
                inContainer.x < 0 || inContainer.x >= container.size.width
            {
                return nil
            }
            if let native = super.hitTest(point) { return native }
            guard isSelectable || isEditable, !isHiddenOrHasHiddenAncestor,
                let container = textContainer, !nativeInkBounds.isNull
            else { return nil }
            guard bounds.contains(local), nativeInkBounds.contains(inContainer),
                !CGRect(origin: .zero, size: container.size).contains(inContainer)
            else { return nil }
            return self
        }

        private func drawNative(_ dirtyRect: NSRect) { super.draw(dirtyRect) }

        override func draw(_ dirtyRect: NSRect) {
            guard let manager = layoutManager as? TWNativeParagraphLayoutManager,
                let container = textContainer, let storage = manager.textStorage
            else {
                super.draw(dirtyRect)
                return
            }
            guard let context = NSGraphicsContext.current?.cgContext else {
                super.draw(dirtyRect)
                return
            }
            context.saveGState()
            let coverage = manager.recordingDraw(in: container) { drawNative(dirtyRect) }
            context.restoreGState()
            let glyphs = manager.glyphRange(for: container)
            var modernRows: [NSRange] = []
            manager.enumerateLineFragments(forGlyphRange: glyphs) { _, _, _, row, _ in
                let characters = manager.characterRange(forGlyphRange: row, actualGlyphRange: nil)
                storage.enumerateAttribute(.twNativeModernLineHeight, in: characters) { marker, range, _ in
                    guard marker as? Bool == true else { return }
                    let marked = NSIntersectionRange(
                        row, manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil))
                    if marked.length > 0 { modernRows.append(marked) }
                }
            }
            // Native NSTextView clips to its logical container even when a modern
            // paragraph draws beyond it. Preserve its native pass and paint only
            // the missing portions under the caller's original clipping path.
            func drawUncovered(_ range: NSRange, clips: [CGRect], background: Bool) {
                context.saveGState()
                defer { context.restoreGState() }
                // Preserve the caller's actual clipping path, including holes. Native
                // text-view paint adds its rectangular container clip inside that path.
                for clip in clips {
                    let incoming = context.boundingBoxOfClipPath
                    if clip.contains(incoming) { return }
                    context.beginPath()
                    context.addRect(incoming)
                    context.addRect(clip)
                    context.clip(using: .evenOdd)
                }
                if background {
                    manager.drawBackground(forGlyphRange: range, at: textContainerOrigin)
                } else {
                    manager.drawGlyphs(forGlyphRange: range, at: textContainerOrigin)
                }
            }
            for row in modernRows {
                for (range, clips) in coverage.segments(in: row, covered: coverage.backgrounds) {
                    drawUncovered(range, clips: clips, background: true)
                }
                for (range, clips) in coverage.segments(in: row, covered: coverage.glyphs) {
                    drawUncovered(range, clips: clips, background: false)
                }
            }
        }
        override func accessibilityFrame(for range: NSRange) -> NSRect {
            guard let manager = layoutManager, let container = textContainer, let window else {
                return super.accessibilityFrame(for: range)
            }
            let rect: CGRect
            if let projected = whitespaceBounds?.rangeBounds(range, in: manager, container: container) {
                rect = projected
            } else if let source = manager.textStorage, range.location != NSNotFound,
                range.length > 0, range.location <= source.length,
                range.length <= source.length - range.location
            {
                var modern = false
                source.enumerateAttribute(.twNativeModernLineHeight, in: range) { value, _, _ in
                    if value as? Bool == true { modern = true }
                }
                guard modern else { return super.accessibilityFrame(for: range) }
                let requested = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
                let glyphs = NSIntersectionRange(requested, manager.glyphRange(for: container))
                guard glyphs.length > 0 else { return super.accessibilityFrame(for: range) }
                // Selection geometry belongs to the native line boxes. Glyph drawing
                // bounds also include shadows and cannot describe an AX text range.
                var selection = CGRect.null
                func include(_ box: CGRect) {
                    // Keep the native terminal caret rectangle when every line has
                    // zero area; an empty union must not erase its text position.
                    selection = selection.isEmpty ? box : selection.union(box)
                }
                manager.enumerateLineFragments(forGlyphRange: glyphs) { line, _, _, row, _ in
                    var selected = NSIntersectionRange(row, glyphs)
                    guard selected.length > 0 else { return }
                    let start = selected.location
                    // A zero-height native line has no newline selection fill.
                    // Its range ends at the native insertion position instead.
                    while line.height == 0 && selected.length > 0 {
                        let glyph = NSMaxRange(selected) - 1
                        let character = manager.characterIndexForGlyph(at: glyph)
                        let unit = (source.string as NSString).character(at: character)
                        guard manager.propertyForGlyph(at: glyph).contains(.controlCharacter),
                            [UInt16(10), 13, 0x2028, 0x2029].contains(unit)
                        else { break }
                        selected.length -= 1
                    }
                    if selected.length == 0 {
                        let position = manager.location(forGlyphAt: start)
                        include(CGRect(x: line.minX + position.x, y: line.minY, width: 0, height: line.height))
                    } else {
                        manager.enumerateEnclosingRects(
                            forGlyphRange: selected,
                            withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container
                        ) { box, _ in
                            include(box)
                        }
                    }
                }
                guard !selection.isNull else { return super.accessibilityFrame(for: range) }
                rect = selection
            } else {
                return super.accessibilityFrame(for: range)
            }
            return window.convertToScreen(
                convert(rect.offsetBy(dx: textContainerOrigin.x, dy: textContainerOrigin.y), to: nil))
        }
        var columnOrigin: NSPoint? {
            didSet {
                if oldValue != columnOrigin {
                    invalidateTextContainerOrigin()
                    needsDisplay = true
                }
            }
        }
        override var textContainerOrigin: NSPoint {
            let native = super.textContainerOrigin
            return columnOrigin ?? native
        }
    }

    @MainActor
    final class TWNativeParagraphColumnsView: NSView {
        let storage = NSTextStorage()
        let manager = TWParagraphWhitespaceLayoutManager()
        private let lineGeometry = TWNativeParagraphLineGeometry()
        private(set) var textViews: [TWNativeParagraphTextView] = []
        private var containers: [NSTextContainer] = []
        var linkBindings: [(key: TWNativeParagraphLinkKey, range: NSRange)] = []
        var linkHoverChanged: ((TWNativeParagraphLinkKey?) -> Void)?
        var linkPressChanged: ((TWNativeParagraphLinkKey?) -> Void)?
        var linkFocusChanged: ((TWNativeParagraphLinkKey?) -> Void)?
        private var focusedLinkKey: TWNativeParagraphLinkKey?
        private var reportedFocusKey: TWNativeParagraphLinkKey?
        private var pointerPressedKey: TWNativeParagraphLinkKey?
        private var keyboardPressedKey: TWNativeParagraphLinkKey?
        private var reportedPressedKey: TWNativeParagraphLinkKey?
        private var focusTransferInProgress = false
        private var focusPublicationScheduled = false
        private var originalLinkSource: NSAttributedString?

        private var eligibleLinkBindings: [(key: TWNativeParagraphLinkKey, range: NSRange)] {
            linkBindings.filter {
                $0.range.length > 0 && $0.range.location < storage.length
                    && NSMaxRange($0.range) <= storage.length
                    && storage.attribute(.link, at: $0.range.location, effectiveRange: nil) != nil
            }
        }
        private func publishLinkFocusAndPress() {
            if reportedFocusKey != focusedLinkKey {
                reportedFocusKey = focusedLinkKey
                linkFocusChanged?(focusedLinkKey)
            }
            let pressed = pointerPressedKey ?? keyboardPressedKey
            if reportedPressedKey != pressed {
                reportedPressedKey = pressed
                linkPressChanged?(pressed)
            }
        }
        private func publishLinkFocusAfterUpdate() {
            guard !focusPublicationScheduled else { return }
            focusPublicationScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.focusPublicationScheduled = false
                self.publishLinkFocusAndPress()
            }
        }
        private func clearLinkFocus(deferred: Bool) {
            focusedLinkKey = nil
            keyboardPressedKey = nil
            for view in textViews { twNativeParagraphPublishFocusedElement(view, nil) }
            if deferred { publishLinkFocusAfterUpdate() } else { publishLinkFocusAndPress() }
        }
        private func viewForLink(_ range: NSRange) -> TWNativeParagraphTextView? {
            guard range.length > 0, range.location < storage.length else { return nil }
            if let last = containers.last { manager.ensureLayout(for: last) }
            let glyph = manager.glyphIndexForCharacter(at: range.location)
            guard glyph < manager.numberOfGlyphs else { return nil }
            return manager.textContainer(forGlyphAt: glyph, effectiveRange: nil)?.textView as? TWNativeParagraphTextView
        }
        private func refreshFocusedLinkElement() {
            guard let key = focusedLinkKey else { return }
            guard let binding = eligibleLinkBindings.first(where: { $0.key == key }),
                let responder = window?.firstResponder as? TWNativeParagraphTextView,
                textViews.contains(where: { $0 === responder }), let originalView = viewForLink(binding.range)
            else {
                clearLinkFocus(deferred: true)
                return
            }
            guard let original = twNativeParagraphOriginalAXLink(originalView, range: binding.range)
            else {
                clearLinkFocus(deferred: true)
                return
            }
            var changed = false
            for view in textViews {
                changed = twNativeParagraphPublishFocusedElement(view, view === responder ? original : nil) || changed
            }
            if changed { NSAccessibility.post(element: responder, notification: .focusedUIElementChanged) }
        }
        private func leaveLinkKeyScope(from view: TWNativeParagraphTextView, reverse: Bool) -> Bool {
            clearLinkFocus(deferred: false)
            guard let window else { return false }
            var current: NSView = view
            var visited = Set<ObjectIdentifier>()
            while visited.insert(ObjectIdentifier(current)).inserted {
                guard let next = reverse ? current.previousValidKeyView : current.nextValidKeyView else { return false }
                if textViews.contains(where: { $0 === next }) {
                    current = next
                    continue
                }
                if reverse {
                    window.selectKeyView(preceding: current)
                } else {
                    window.selectKeyView(following: current)
                }
                return true
            }
            return false
        }
        private func moveLinkFocus(from view: TWNativeParagraphTextView, reverse: Bool) -> Bool {
            let bindings = eligibleLinkBindings
            guard !bindings.isEmpty else { return false }
            let index = focusedLinkKey.flatMap { key in bindings.firstIndex(where: { $0.key == key }) }
            let next = index.map { $0 + (reverse ? -1 : 1) } ?? (reverse ? bindings.count - 1 : 0)
            guard bindings.indices.contains(next) else { return leaveLinkKeyScope(from: view, reverse: reverse) }
            let binding = bindings[next]
            guard let target = viewForLink(binding.range), let window,
                twNativeParagraphOriginalAXLink(target, range: binding.range) != nil
            else { return false }
            let selection = selectionState()
            focusTransferInProgress = true
            let accepted = window.makeFirstResponder(target)
            focusTransferInProgress = false
            guard accepted else { return false }
            if let selection {
                restoreSelection(SelectionState(owner: target, ranges: selection.ranges, affinity: selection.affinity))
            }
            focusedLinkKey = binding.key
            keyboardPressedKey = nil
            publishLinkFocusAndPress()
            refreshFocusedLinkElement()
            return true
        }
        private func activateFocusedLink(from view: TWNativeParagraphTextView) -> Bool {
            guard let key = focusedLinkKey, let binding = eligibleLinkBindings.first(where: { $0.key == key }),
                let link = storage.attribute(.link, at: binding.range.location, effectiveRange: nil)
            else { return false }
            // This is the same documented NSTextView action used by native mouse tracking.
            view.clicked(onLink: link, at: binding.range.location)
            return true
        }

        func clearLinkInteractionForRemoval() {
            linkFocusChanged = nil
            linkPressChanged = nil
            linkHoverChanged = nil
            pointerPressedKey = nil
            linkPointerLocation = nil
            clearLinkFocus(deferred: false)
            linkBindings = []
            originalLinkSource = nil
            if let responder = window?.firstResponder as? TWNativeParagraphTextView,
                textViews.contains(where: { $0 === responder })
            {
                window?.makeFirstResponder(nil)
            }
        }

        private var linkPointerLocation: NSPoint?
        private var reportedHoverKey: TWNativeParagraphLinkKey?
        private var hoverRehitScheduled = false
        private func publishLinkHover(_ key: TWNativeParagraphLinkKey?) {
            guard reportedHoverKey != key else { return }
            reportedHoverKey = key
            linkHoverChanged?(key)
        }
        private func currentLinkHover() -> TWNativeParagraphLinkKey? {
            guard let point = linkPointerLocation else { return nil }
            for view in textViews {
                let local = view.convert(point, from: nil)
                if view.bounds.contains(local), let key = view.linkAtPoint?(local) { return key }
            }
            return nil
        }
        private func rehitLinkHoverAfterLayout() {
            guard !hoverRehitScheduled, currentLinkHover() != reportedHoverKey else { return }
            hoverRehitScheduled = true
            // SwiftUI state publication must happen after this native layout pass.
            // Re-read the latest pointer and glyphs rather than capturing old keys.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.hoverRehitScheduled = false
                self.publishLinkHover(self.currentLinkHover())
            }
        }
        private func configureLinkEvents(_ view: TWNativeParagraphTextView) {
            view.linkFocusMove = { [weak self, weak view] reverse in
                guard let self, let view else { return false }
                return self.moveLinkFocus(from: view, reverse: reverse)
            }
            view.linkKeyboardFocusPresent = { [weak self] in
                guard let self, let key = self.focusedLinkKey else { return false }
                return self.eligibleLinkBindings.contains(where: { $0.key == key })
            }
            view.linkFocusActivate = { [weak self, weak view] in
                guard let self, let view else { return false }
                return self.activateFocusedLink(from: view)
            }
            view.linkFocusResigned = { [weak self] in
                guard let self, !self.focusTransferInProgress else { return }
                self.clearLinkFocus(deferred: true)
            }
            view.linkKeyboardPressChanged = { [weak self] pressed in
                guard let self else { return }
                self.keyboardPressedKey = pressed ? self.focusedLinkKey : nil
                self.publishLinkFocusAndPress()
            }
            view.linkPointerLocationChanged = { [weak self] point in self?.linkPointerLocation = point }
            view.linkHoverChanged = { [weak self] key in self?.publishLinkHover(key) }
            view.linkPressChanged = { [weak self] key in
                guard let self else { return }
                self.pointerPressedKey = key
                self.publishLinkFocusAndPress()
            }
            view.linkAtPoint = { [weak self, weak view] point in
                guard let self, let view, let container = view.textContainer, self.storage.length > 0 else {
                    return nil
                }
                let origin = view.textContainerOrigin
                let local = NSPoint(x: point.x - origin.x, y: point.y - origin.y)
                self.manager.ensureLayout(for: container)
                let glyph = self.manager.glyphIndex(for: local, in: container)
                guard glyph < self.manager.numberOfGlyphs,
                    self.manager.textContainer(forGlyphAt: glyph, effectiveRange: nil) === container,
                    self.manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
                        .contains(local)
                else { return nil }
                let character = self.manager.characterIndexForGlyph(at: glyph)
                return self.linkBindings.first { NSLocationInRange(character, $0.range) }?.key
            }
        }
        var count: Int?
        var preferredWidth: CGFloat?
        var gap: CGFloat = 0
        var fill: TW.ColumnFill = .balance
        var rightToLeft = false
        var committedPlan: TWNativeParagraphPlan?
        var displayScale: CGFloat = 1
        var floatExclusionRects: [CGRect]?
        private var floatPaths: [ObjectIdentifier: [NSBezierPath]] = [:]
        var selectable = true
        weak var textDelegate: (any NSTextViewDelegate)? {
            didSet { for view in textViews { view.delegate = textDelegate } }
        }

        override var isFlipped: Bool { true }

        override init(frame: NSRect) {
            super.init(frame: frame)
            storage.addLayoutManager(manager)
            manager.typesetter = TWNativeParagraphTypesetter(geometry: lineGeometry)
            lineGeometry.linkSelection = TWNativeParagraphLinkSelection(manager)
            manager.nativeLineGeometry = lineGeometry
            manager.delegate = lineGeometry
        }
        required init?(coder: NSCoder) { return nil }

        private struct SelectionState {
            let owner: TWNativeParagraphTextView
            let ranges: [NSValue]
            let affinity: NSSelectionAffinity
        }
        private var pendingSelection: SelectionState?
        private func selectionState() -> SelectionState? {
            guard let owner = textViews.first(where: { $0 === window?.firstResponder }) ?? textViews.first else {
                return nil
            }
            return SelectionState(owner: owner, ranges: owner.selectedRanges, affinity: owner.selectionAffinity)
        }
        private func restoreSelection(_ selection: SelectionState?) {
            guard let selection,
                let owner = textViews.first(where: { $0 === selection.owner }) ?? textViews.first
            else { return }
            let clamped = selection.ranges.map { value in
                let range = value.rangeValue
                let location = min(range.location, storage.length)
                return NSRange(location: location, length: min(range.length, storage.length - location))
            }
            let nonempty = clamped.filter { $0.length > 0 }
            let ranges = nonempty.isEmpty ? [clamped.first ?? NSRange(location: 0, length: 0)] : nonempty
            owner.setSelectedRanges(
                ranges.map { NSValue(range: $0) }, affinity: selection.affinity, stillSelecting: false)
        }

        private var declaredSource: NSAttributedString?
        private var whitespaceMapping: TWParagraphWhitespaceMapping?
        private var whitespaceLayout: TWParagraphWhitespaceLayout?
        private var whitespaceBounds: TWParagraphWhitespaceBounds?

        func update(
            source: NSAttributedString, font: NSFont, foreground: NSColor = .labelColor,
            whitespaceMapping mapping: TWParagraphWhitespaceMapping? = nil,
            originalLinkSource rawSource: NSAttributedString? = nil
        ) {
            let raw = rawSource ?? source
            if originalLinkSource?.isEqual(to: raw) != true {
                for view in textViews { twNativeParagraphPublishFocusedElement(view, nil) }
                originalLinkSource = NSAttributedString(attributedString: raw)
            }
            let attributed = twNativeParagraphSource(source, font: font, foreground: foreground)
            let changed = declaredSource?.isEqual(to: attributed) != true
            if let container = manager.textContainers.first {
                let width = (container as? TWParagraphWhitespaceContainer)?.logicalWidth ?? container.size.width
                lineGeometry.prepare(
                    source: attributed, storage: storage, width: width, padding: container.lineFragmentPadding,
                    exclusionPaths: containers.map(\.exclusionPaths))
            }
            let formattingChanged = changed || mapping?.mode != whitespaceMapping?.mode
            if formattingChanged {
                manager.whitespaceBounds = nil
                for view in textViews { view.whitespaceBounds = nil }
            }
            if changed {
                declaredSource = NSAttributedString(attributedString: attributed)
                pendingSelection = (pendingSelection ?? selectionState()).map { state in
                    SelectionState(
                        owner: state.owner,
                        ranges: state.ranges.map { value in
                            NSValue(
                                range: whitespaceMapping.flatMap { old in
                                    mapping.flatMap { old.remap(value.rangeValue, to: $0) }
                                } ?? value.rangeValue)
                        }, affinity: state.affinity)
                }
                storage.setAttributedString(attributed)
            }
            if formattingChanged && (mapping?.mode == .pre || whitespaceLayout != nil) {
                whitespaceLayout = mapping?.mode == .pre ? TWParagraphWhitespaceLayout(source: attributed) : nil
                whitespaceLayout?.lineGeometry = lineGeometry
                manager.delegate = whitespaceLayout ?? lineGeometry
                manager.invalidateGlyphs(
                    forCharacterRange: NSRange(location: 0, length: storage.length), changeInLength: 0,
                    actualCharacterRange: nil)
            }
            if formattingChanged {
                whitespaceBounds = (mapping?.mode).flatMap {
                    $0.wraps ? nil : TWParagraphWhitespaceBounds(source: attributed, mode: $0)
                }
                manager.whitespaceBounds = whitespaceBounds
                for view in textViews { view.whitespaceBounds = whitespaceBounds }
            }
            whitespaceMapping = mapping
            needsLayout = true
        }
        func plan(_ proposal: ProposedViewSize) -> TWNativeParagraphPlan {
            twNativeParagraphPlan(
                storage, proposal: proposal, count: count, preferredWidth: preferredWidth, gap: gap,
                fill: fill, whitespace: whitespaceMapping?.mode, exclusionRects: floatExclusionRects ?? [])
        }
        override func layout() {
            super.layout()
            let result = committedPlan ?? plan(ProposedViewSize(width: bounds.width, height: bounds.height))
            lineGeometry.prepare(
                source: declaredSource ?? storage, storage: storage, width: max(1, result.columnWidth), padding: 0,
                exclusionPaths: containers.isEmpty ? [[]] : containers.map(\.exclusionPaths))
            let physical =
                committedPlan.map { $0.physicalBounds(gap: gap, rightToLeft: rightToLeft, displayScale: displayScale) }
                ?? .zero
            let selection = pendingSelection ?? selectionState()
            while textViews.count > result.columnCount {
                let focused = textViews.firstIndex { $0 === window?.firstResponder }
                let index = textViews.indices.reversed().first { $0 != focused } ?? textViews.count - 1
                let removed = textViews.remove(at: index)
                if removed === window?.firstResponder { window?.makeFirstResponder(nil) }
                removed.removeFromSuperview()
                floatPaths.removeValue(forKey: ObjectIdentifier(containers[index]))
                manager.removeTextContainer(at: index)
                containers.remove(at: index)
            }
            // Size existing containers before registering new ones. A native text-view
            // initializer or selection update can synchronously request linked layout.
            for index in containers.indices {
                containers[index].widthTracksTextView = false
                containers[index].heightTracksTextView = false
                let region = result.columnRegion(index)
                let overflow = whitespaceMapping?.mode != nil
                (containers[index] as? TWParagraphWhitespaceContainer)?.setLogicalWidth(
                    overflow ? max(1, result.columnWidth) : nil)
                containers[index].size = CGSize(
                    width: max(1, overflow ? max(result.columnWidth, region.maxX) : result.columnWidth),
                    height: result.columnHeights[index])
            }
            while textViews.count < result.columnCount {
                let index = textViews.count
                let region = result.columnRegion(index)
                let overflow = whitespaceMapping?.mode != nil
                let size = CGSize(
                    width: max(1, overflow ? max(result.columnWidth, region.maxX) : result.columnWidth),
                    height: result.columnHeights[index])
                let frame = result.pixelColumnFrame(
                    index, gap: gap, rightToLeft: rightToLeft, displayScale: displayScale
                )
                .offsetBy(dx: -physical.minX, dy: -physical.minY)
                let container = TWParagraphWhitespaceContainer(size: size)
                container.setLogicalWidth(overflow ? max(1, result.columnWidth) : nil)
                container.lineFragmentPadding = 0
                container.widthTracksTextView = false
                container.heightTracksTextView = false
                manager.addTextContainer(container)
                let view = TWNativeParagraphTextView(frame: frame, textContainer: container)
                view.drawsBackground = false
                view.whitespaceBounds = whitespaceBounds
                view.delegate = textDelegate
                view.isEditable = false
                view.isSelectable = selectable
                view.textContainerInset = .zero
                view.isHorizontallyResizable = false
                view.isVerticallyResizable = false
                container.widthTracksTextView = false
                container.heightTracksTextView = false
                container.size = size
                addSubview(view)
                configureLinkEvents(view)
                textViews.append(view)
                containers.append(container)
            }
            for index in textViews.indices {
                if result.floatColumnExclusions != nil || floatExclusionRects != nil || !floatPaths.isEmpty
                    || !result.reservedColumns.isEmpty
                {
                    let container = containers[index]
                    let key = ObjectIdentifier(container)
                    let previous = floatPaths[key] ?? []
                    let foreign = container.exclusionPaths.filter { path in !previous.contains { $0 === path } }
                    let logical = CGRect(
                        x: 0, y: 0, width: max(1, result.columnWidth), height: result.columnHeights[index])
                    let exclusions =
                        result.floatColumnExclusions?[index]
                        ?? (result.floatColumnExclusions == nil && index == 0 ? floatExclusionRects ?? [] : [])
                    var paths: [NSBezierPath] = exclusions.compactMap { rect in
                        let clipped = rect.intersection(logical)
                        return clipped.isEmpty ? nil : NSBezierPath(rect: clipped)
                    }
                    if result.reservedColumns.contains(index) {
                        paths.append(NSBezierPath(rect: CGRect(origin: .zero, size: container.size)))
                    }
                    container.exclusionPaths = foreign + paths
                    let installed = Array(container.exclusionPaths.suffix(paths.count))
                    if installed.isEmpty { floatPaths.removeValue(forKey: key) } else { floatPaths[key] = installed }
                }
                textViews[index].isSelectable = selectable
                let region = result.columnRegion(index)
                let raw = result.columnFrame(index, gap: gap, rightToLeft: rightToLeft)
                let projected = result.pixelColumnFrame(
                    index, gap: gap, rightToLeft: rightToLeft, displayScale: displayScale)
                let inset = CGSize(
                    width: raw.minX - projected.minX - region.minX,
                    height: raw.minY - projected.minY - region.minY)
                if textViews[index].textContainerInset != inset { textViews[index].textContainerInset = inset }
                textViews[index].columnOrigin = NSPoint(x: inset.width, y: inset.height)
            }
            lineGeometry.prepare(
                source: declaredSource ?? storage, storage: storage, width: max(1, result.columnWidth),
                padding: 0, exclusionPaths: containers.map(\.exclusionPaths))
            if let last = containers.last { manager.ensureLayout(for: last) }
            lineGeometry.prepareContinuation(source: declaredSource ?? storage, storage: storage, manager: manager)
            for (index, container) in containers.enumerated() {
                textViews[index].nativeInkBounds = twNativeParagraphInkBounds(manager: manager, container: container)
            }
            // Place after native layout, which can initialize a newly linked text
            // view's fitting size. Insets retain the unrounded glyph origin.
            for index in textViews.indices {
                textViews[index].frame = result.pixelColumnFrame(
                    index, gap: gap, rightToLeft: rightToLeft, displayScale: displayScale
                )
                .offsetBy(dx: -physical.minX, dy: -physical.minY)
            }
            restoreSelection(selection)
            pendingSelection = nil
            rehitLinkHoverAfterLayout()
            refreshFocusedLinkElement()
        }
    }

    private struct TWNativeParagraphAdapter: NSViewRepresentable {
        let source: NSAttributedString
        let whitespaceMapping: TWParagraphWhitespaceMapping
        let linkBindings: [(key: TWNativeParagraphLinkKey, range: NSRange)]
        let originalLinkSource: NSAttributedString
        let linkFocusChanged: (TWNativeParagraphLinkKey?) -> Void
        let linkHoverChanged: (TWNativeParagraphLinkKey?) -> Void
        let linkPressChanged: (TWNativeParagraphLinkKey?) -> Void
        let font: NSFont
        let foreground: NSColor
        let openURL: OpenURLAction
        let count: Int?
        let preferredWidth: CGFloat?
        let gap: CGFloat
        let fill: TW.ColumnFill
        let rightToLeft: Bool
        let plan: TWNativeParagraphPlan
        let displayScale: CGFloat

        final class Coordinator: NSObject, NSTextViewDelegate {
            var openURL: OpenURLAction
            init(openURL: OpenURLAction) { self.openURL = openURL }
            func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
                guard let url = link as? URL ?? (link as? String).flatMap(URL.init(string:)) else { return false }
                openURL(url)
                return true
            }
        }
        func makeCoordinator() -> Coordinator { Coordinator(openURL: openURL) }
        func makeNSView(context: Context) -> TWNativeParagraphColumnsView { .init(frame: .zero) }
        static func dismantleNSView(_ view: TWNativeParagraphColumnsView, coordinator: Coordinator) {
            view.clearLinkInteractionForRemoval()
        }
        func updateNSView(_ view: TWNativeParagraphColumnsView, context: Context) {
            context.coordinator.openURL = openURL
            view.textDelegate = context.coordinator
            view.linkBindings = linkBindings
            view.linkFocusChanged = linkFocusChanged
            view.linkHoverChanged = linkHoverChanged
            view.linkPressChanged = linkPressChanged
            view.count = count
            view.preferredWidth = preferredWidth
            view.gap = gap
            view.fill = fill
            view.rightToLeft = rightToLeft
            view.committedPlan = plan
            view.displayScale = displayScale
            view.update(
                source: source, font: font, foreground: foreground, whitespaceMapping: whitespaceMapping,
                originalLinkSource: originalLinkSource)
        }
        func sizeThatFits(_ proposal: ProposedViewSize, nsView: TWNativeParagraphColumnsView, context: Context)
            -> CGSize?
        {
            CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
        }
    }

    final class TWNativeParagraphMeasuringView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    private struct TWNativeParagraphMeasurer: NSViewRepresentable {
        let source: NSAttributedString
        let count: Int?
        let preferredWidth: CGFloat?
        let gap: CGFloat
        let fill: TW.ColumnFill
        var whitespace: TW.ParagraphWhitespace? = nil

        func makeNSView(context: Context) -> NSView {
            let view = TWNativeParagraphMeasuringView(frame: .zero)
            view.setAccessibilityElement(false)
            view.setAccessibilityChildren([])
            return view
        }
        func updateNSView(_ view: NSView, context: Context) {}
        func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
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
        @State private var focusedLink: TWNativeParagraphLinkKey?
        @State private var hoveredLink: TWNativeParagraphLinkKey?
        @State private var pressedLink: TWNativeParagraphLinkKey?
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
            let nativeFont = resolved.ctFont as NSFont
            let foreground = NSColor(cgColor: (textColor ?? Color.primary).resolve(in: environment).cgColor)!
            let paragraph = defaults.resolve(
                font: nativeFont, height: lineHeight, alignment: alignment, direction: direction,
                fallbackHeight: lineHeightSpec)
            let declarations = twNativeParagraphLinkDeclarations(source)
            let styled = twNativeParagraphStyledLinks(
                source, declarations: declarations,
                focused: focusedLink, hovered: hoveredLink, pressed: pressedLink)
            let mapping = TWParagraphWhitespaceMapping(source: source, mode: whitespace)
            let bindings = declarations.map { declaration in
                let start = mapping.boundaries[declaration.key.location]
                let end = mapping.boundaries[declaration.key.location + declaration.key.length]
                return (key: declaration.key, range: NSRange(location: start, length: end - start))
            }
            let formatted = twFormatParagraphs(
                twNativeParagraphSource(
                    styled, font: nativeFont, foreground: foreground,
                    paragraph: paragraph, modernLineHeight: lineHeight != nil), formatting)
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
            TWNativeParagraphMeasurer(
                source: attributed, count: count, preferredWidth: preferredWidth, gap: columnGap, fill: fill,
                whitespace: whitespace
            )
            .allowsHitTesting(false)
            .overlay(alignment: rightToLeft ? .topTrailing : .topLeading) {
                TWNativeParagraphAdapter(
                    source: attributed, whitespaceMapping: mapping,
                    linkBindings: bindings, originalLinkSource: source, linkFocusChanged: { focusedLink = $0 },
                    linkHoverChanged: { hoveredLink = $0 }, linkPressChanged: { pressedLink = $0 }, font: nativeFont,
                    foreground: foreground,
                    openURL: openURL, count: count, preferredWidth: preferredWidth, gap: columnGap,
                    fill: fill, rightToLeft: rightToLeft, plan: plan, displayScale: displayScale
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
