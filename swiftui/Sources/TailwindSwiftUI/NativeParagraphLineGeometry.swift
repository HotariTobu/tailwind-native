#if os(macOS)
    import AppKit
    import Synchronization

    extension NSAttributedString.Key {
        static let twNativeModernLineHeight = NSAttributedString.Key(
            "io.github.hotaritobu.tailwind.swiftui.modernLineHeight")
    }

    /// Read actual attributed-source metrics with the modern native engine while
    /// retaining the linked TextKit 1 views used for native selection across columns.
    final class TWNativeParagraphLineGeometry: NSObject, NSLayoutManagerDelegate {
        var linkSelection: TWNativeParagraphLinkSelection?
        func layoutManager(
            _ manager: NSLayoutManager, shouldUseTemporaryAttributes attributes: [NSAttributedString.Key: Any],
            forDrawingToScreen screen: Bool, atCharacterIndex character: Int,
            effectiveRange: NSRangePointer?
        ) -> [NSAttributedString.Key: Any]? {
            twNativeParagraphLinkTemporaryAttributes(
                manager, attributes: attributes, drawingToScreen: screen,
                character: character, effectiveRange: effectiveRange, selection: linkSelection)
        }

        struct Line: Sendable {
            let characters: NSRange
            let height: CGFloat
            let baseline: CGFloat
        }
        struct Mismatch {
            let linked: NSRange
            let modern: NSRange?
        }
        private struct PathElement: Equatable, Sendable {
            let kind: UInt
            let points: [CGPoint]
        }
        private struct Exclusion: Equatable, Sendable {
            let winding: Int
            let elements: [PathElement]
            init(_ path: NSBezierPath) {
                winding = Int(path.windingRule.rawValue)
                elements = (0..<path.elementCount).map { index in
                    var points = [NSPoint](repeating: .zero, count: 3)
                    let kind = points.withUnsafeMutableBufferPointer {
                        path.element(at: index, associatedPoints: $0.baseAddress)
                    }
                    let count: Int
                    switch kind {
                    case .moveTo, .lineTo: count = 1
                    case .cubicCurveTo: count = 3
                    case .quadraticCurveTo: count = 2
                    case .closePath: count = 0
                    @unknown default: count = 3
                    }
                    return PathElement(kind: UInt(kind.rawValue), points: Array(points.prefix(count)))
                }
            }
        }
        private struct Snapshot: @unchecked Sendable {
            let source: NSAttributedString
            let images: [TWNativeParagraphImageMetric]
            let storageID: ObjectIdentifier
            let styleEpoch: UInt64
            let width: CGFloat
            let padding: CGFloat
            let lines: [Int: Line]
            let exclusions: [Exclusion]
            var containerID: ObjectIdentifier? = nil
        }
        private let snapshots = Mutex<[Snapshot]>([])

        @MainActor private final class MetricsView: NSTextView {
            override var acceptsFirstResponder: Bool { false }
        }
        var lines: [Int: Line] { snapshots.withLock { $0.first?.lines ?? [:] } }
        private(set) var unmatchedLineStarts: [Int] = []
        private(set) var unmatchedLines: [Mismatch] = []

        /// Prepare on the owning view's actor; native layout callbacks only read these metrics.
        @MainActor func prepare(
            source: NSAttributedString, storage: NSTextStorage, width: CGFloat, padding: CGFloat,
            exclusionPaths: [[NSBezierPath]] = [[]]
        ) {
            for manager in storage.layoutManagers.compactMap({ $0 as? TWNativeParagraphLayoutManager }) {
                manager.underlineOwner.manager = manager
            }
            let cached = snapshots.withLock { $0 }
            let images = twNativeParagraphImageMetrics(source)
            let storageID = ObjectIdentifier(storage)
            var complete: [Snapshot] = []
            unmatchedLineStarts = []
            unmatchedLines = []
            for paths in exclusionPaths {
                let shapes = paths.map(Exclusion.init)
                if complete.contains(where: { $0.exclusions == shapes }) { continue }
                if let existing = cached.first(where: {
                    $0.containerID == nil && $0.width == width && $0.padding == padding && $0.exclusions == shapes
                        && $0.images == images && $0.source.isEqual(to: source)
                }) {
                    complete.append(
                        Snapshot(
                            source: existing.source, images: images, storageID: storageID,
                            styleEpoch: existing.styleEpoch,
                            width: width, padding: padding, lines: existing.lines, exclusions: shapes))
                } else {
                    complete.append(
                        measure(
                            source: source, storageID: storageID, width: width, padding: padding,
                            paths: paths, shapes: shapes, epoch: (cached.first?.styleEpoch ?? 0) &+ 1))
                }
            }
            snapshots.withLock { $0 = complete }
        }

        private struct NativeRow: Equatable {
            let container: ObjectIdentifier
            let characters: NSRange
            let rect: CGRect
            let baseline: CGFloat
        }

        /// Measure one full-source modern graph for the actual linked continuation.
        /// Native exclusion paths and unused capacity separate its vertical bands;
        /// neither the source nor a paragraph is restarted at a column boundary.
        @MainActor @discardableResult
        func prepareContinuation(source: NSAttributedString, storage: NSTextStorage, manager: NSLayoutManager) -> Bool {
            var modern = false
            source.enumerateAttribute(.twNativeModernLineHeight, in: NSRange(location: 0, length: source.length)) {
                value, _, _ in
                if value as? Bool == true { modern = true }
            }
            guard modern else { return true }
            let boxes = manager.textContainers
            guard boxes.count > 1, let first = boxes.first,
                boxes.contains(where: { !$0.exclusionPaths.isEmpty })
            else { return true }
            let width = first.size.width
            let padding = first.lineFragmentPadding
            guard boxes.allSatisfy({ $0.size.width == width && $0.lineFragmentPadding == padding }) else {
                return false
            }
            func nativeRows() -> [NativeRow] {
                var result: [NativeRow] = []
                for box in boxes {
                    manager.ensureLayout(for: box)
                    let glyphs = manager.glyphRange(for: box)
                    guard glyphs.length > 0 else { continue }
                    manager.enumerateLineFragments(forGlyphRange: glyphs) { rect, _, _, row, _ in
                        result.append(
                            NativeRow(
                                container: ObjectIdentifier(box),
                                characters: manager.characterRange(forGlyphRange: row, actualGlyphRange: nil),
                                rect: rect, baseline: manager.location(forGlyphAt: row.location).y))
                    }
                }
                return result
            }
            var current = nativeRows()
            var visited: [[NativeRow]] = []
            while !visited.contains(current) {
                visited.append(current)
                var paths: [NSBezierPath] = []
                var origin: CGFloat = 0
                for (index, box) in boxes.enumerated() {
                    let bounds = CGRect(origin: .zero, size: box.size)
                    let mask = CGPath(rect: bounds, transform: nil)
                    for original in box.exclusionPaths {
                        let clipped = original.cgPath.intersection(
                            mask,
                            using: original.windingRule == .evenOdd ? .evenOdd : .winding)
                        let path = NSBezierPath(cgPath: clipped)
                        path.transform(using: AffineTransform(translationByX: 0, byY: origin))
                        paths.append(path)
                    }
                    guard index < boxes.count - 1 else { break }
                    // An unbounded prefix cannot define another fragmentainer's
                    // position. Its caller must first impose a native finite cap.
                    guard box.size.height < CGFloat.greatestFiniteMagnitude,
                        origin <= CGFloat.greatestFiniteMagnitude - box.size.height
                    else { return false }
                    let end = current.filter { $0.container == ObjectIdentifier(box) }.map(\.rect.maxY).max() ?? 0
                    if end < box.size.height {
                        paths.append(
                            NSBezierPath(
                                rect: CGRect(
                                    x: 0, y: origin + end,
                                    width: width, height: box.size.height - end)))
                    }
                    origin += box.size.height
                }
                let reference = measure(
                    source: source, storageID: ObjectIdentifier(storage), width: width,
                    padding: padding, paths: paths, shapes: paths.map(Exclusion.init), epoch: 0)
                let graph = boxes.map { box in
                    Snapshot(
                        source: reference.source, images: reference.images, storageID: reference.storageID,
                        styleEpoch: reference.styleEpoch,
                        width: width, padding: padding, lines: reference.lines,
                        exclusions: box.exclusionPaths.map(Exclusion.init), containerID: ObjectIdentifier(box))
                }
                snapshots.withLock { $0 = graph }
                unmatchedLineStarts = []
                unmatchedLines = []
                manager.invalidateLayout(
                    forCharacterRange: NSRange(location: 0, length: storage.length), actualCharacterRange: nil)
                let next = nativeRows()
                if next == current { return unmatchedLines.isEmpty }
                current = next
            }
            return false
        }

        @MainActor private func measure(
            source: NSAttributedString, storageID: ObjectIdentifier, width: CGFloat,
            padding: CGFloat, paths: [NSBezierPath], shapes: [Exclusion], epoch: UInt64
        ) -> Snapshot {
            var lines: [Int: Line] = [:]
            func result() -> Snapshot {
                Snapshot(
                    source: NSAttributedString(attributedString: source), images: twNativeParagraphImageMetrics(source),
                    storageID: storageID,
                    styleEpoch: epoch, width: width, padding: padding, lines: lines, exclusions: shapes)
            }
            var inherited = false
            source.enumerateAttribute(.twNativeModernLineHeight, in: NSRange(location: 0, length: source.length)) {
                value, _, _ in
                if value as? Bool == true { inherited = true }
            }
            guard inherited, source.length > 0, width > 0 else { return result() }
            let attributes = source.attributes(at: source.length - 1, effectiveRange: nil)
            let reference = MetricsView(usingTextLayoutManager: true)
            reference.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
            reference.isRichText = true
            reference.isHorizontallyResizable = false
            reference.isVerticallyResizable = false
            reference.textContainerInset = .zero
            guard let box = reference.textContainer else { return result() }
            box.widthTracksTextView = false
            box.heightTracksTextView = false
            box.lineFragmentPadding = padding
            box.exclusionPaths = paths.map { $0.copy() as! NSBezierPath }
            box.size = CGSize(width: width, height: .greatestFiniteMagnitude)
            if let font = attributes[.font] as? NSFont { reference.font = font }
            reference.defaultParagraphStyle = attributes[.paragraphStyle] as? NSParagraphStyle
            reference.textStorage?.setAttributedString(source)
            reference.typingAttributes = attributes
            guard let modern = reference.textLayoutManager, let content = modern.textContentManager else {
                return result()
            }
            withExtendedLifetime(reference) {
                modern.ensureLayout(for: content.documentRange)
                modern.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout, .ensuresExtraLineFragment]) {
                    fragment in
                    guard let range = fragment.textElement?.elementRange else { return false }
                    let start = content.offset(from: content.documentRange.location, to: range.location)
                    for line in fragment.textLineFragments {
                        let characters = NSRange(
                            location: start + line.characterRange.location, length: line.characterRange.length)
                        lines[characters.location] = Line(
                            characters: characters,
                            height: line.typographicBounds.height, baseline: line.glyphOrigin.y)
                    }
                    return true
                }
            }
            return result()
        }

        func line(at character: Int, manager: NSLayoutManager, container: NSTextContainer) -> Line? {
            guard let storage = manager.textStorage, storage.length > 0,
                character >= 0, character <= storage.length,
                storage.attribute(
                    .twNativeModernLineHeight, at: min(character, storage.length - 1), effectiveRange: nil) as? Bool
                    == true
            else { return nil }
            let logicalWidth = (container as? TWParagraphWhitespaceContainer)?.logicalWidth ?? container.size.width
            let shapes = container.exclusionPaths.map(Exclusion.init)
            let cached = snapshots.withLock { entries in
                entries.first {
                    ($0.containerID == nil || $0.containerID == ObjectIdentifier(container))
                        && $0.storageID == ObjectIdentifier(storage) && $0.width == logicalWidth
                        && $0.padding == container.lineFragmentPadding && $0.exclusions == shapes
                }
            }
            guard cached?.storageID == ObjectIdentifier(storage), cached?.source.string == storage.string,
                cached?.width == logicalWidth, cached?.padding == container.lineFragmentPadding
            else { return nil }
            return cached?.lines[character]
        }

        func layoutManager(
            _ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
            lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
            in container: NSTextContainer, forGlyphRange glyphs: NSRange
        ) -> Bool {
            let characters = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            guard let storage = manager.textStorage, characters.location < storage.length,
                storage.attribute(.twNativeModernLineHeight, at: characters.location, effectiveRange: nil) as? Bool
                    == true
            else { return false }
            let modern = line(at: characters.location, manager: manager, container: container)
            guard let line = modern, line.characters == characters else {
                unmatchedLineStarts.append(characters.location)
                unmatchedLines.append(Mismatch(linked: characters, modern: lines[characters.location]?.characters))
                return false
            }
            rect.pointee.size.height = line.height
            used.pointee.size.height = line.height
            baselineOffset.pointee = line.baseline
            return true
        }
    }
    /// Keep the native trailing row when the legacy engine registers its extra fragment.
    class TWNativeParagraphLayoutManager: NSLayoutManager {
        let underlineOwner = TWNativeParagraphUnderlineOwner()
        var nativeLineGeometry: TWNativeParagraphLineGeometry?

        final class DrawCoverage {
            struct Paint {
                let glyphs: NSRange
                let clip: CGRect
            }
            let container: NSTextContainer
            let transform: CGAffineTransform?
            var glyphs: [Paint] = []
            var backgrounds: [Paint] = []
            init(container: NSTextContainer) {
                self.container = container
                transform = NSGraphicsContext.current?.cgContext.ctm
            }
            func segments(in range: NSRange, covered: [Paint]) -> [(NSRange, [CGRect])] {
                var boundaries: Set<Int> = [range.location, NSMaxRange(range)]
                for paint in covered {
                    let intersection = NSIntersectionRange(range, paint.glyphs)
                    if intersection.length > 0 {
                        boundaries.insert(intersection.location)
                        boundaries.insert(NSMaxRange(intersection))
                    }
                }
                let sorted = boundaries.sorted()
                return zip(sorted, sorted.dropFirst()).map { start, end in
                    let clips = covered.filter { NSLocationInRange(start, $0.glyphs) }.map(\.clip)
                    return (NSRange(location: start, length: end - start), clips)
                }
            }
            func paint(for glyphs: NSRange) -> Paint? {
                guard let context = NSGraphicsContext.current?.cgContext, let transform else { return nil }
                let clip = context.boundingBoxOfClipPath.applying(context.ctm).applying(transform.inverted())
                guard !clip.isNull, !clip.isEmpty else { return nil }
                return Paint(glyphs: glyphs, clip: clip)
            }
        }
        private var drawingPasses: [DrawCoverage] = []

        func recordingDraw(in container: NSTextContainer, _ draw: () -> Void) -> DrawCoverage {
            let coverage = DrawCoverage(container: container)
            drawingPasses.append(coverage)
            defer { drawingPasses.removeLast() }
            draw()
            return coverage
        }

        override func drawGlyphs(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
            for pass in drawingPasses {
                let intersection = NSIntersectionRange(glyphs, glyphRange(for: pass.container))
                if intersection.length > 0, let paint = pass.paint(for: intersection) { pass.glyphs.append(paint) }
            }
            guard Thread.isMainThread, nativeLineGeometry != nil else {
                super.drawGlyphs(forGlyphRange: glyphs, at: origin)
                return
            }
            let owner = underlineOwner
            MainActor.assumeIsolated { owner.begin(glyphs: glyphs) }
            defer { MainActor.assumeIsolated { owner.end() } }
            super.drawGlyphs(forGlyphRange: glyphs, at: origin)
        }

        override func drawUnderline(
            forGlyphRange glyphs: NSRange, underlineType type: NSUnderlineStyle,
            baselineOffset: CGFloat, lineFragmentRect rect: NSRect, lineFragmentGlyphRange line: NSRange,
            containerOrigin origin: NSPoint
        ) {
            if Thread.isMainThread, let container = textContainer(forGlyphAt: glyphs.location, effectiveRange: nil),
                let characters = textStorage.map({ _ in characterRange(forGlyphRange: line, actualGlyphRange: nil) }),
                let native = nativeLineGeometry?.line(at: characters.location, manager: self, container: container),
                native.characters == characters
            {
                let owner = underlineOwner
                if MainActor.assumeIsolated({ owner.draw(glyphs: glyphs, line: line, rect: rect, origin: origin) }) {
                    return
                }
            }
            super.drawUnderline(
                forGlyphRange: glyphs, underlineType: type, baselineOffset: baselineOffset,
                lineFragmentRect: rect, lineFragmentGlyphRange: line, containerOrigin: origin)
        }

        override func drawBackground(forGlyphRange glyphs: NSRange, at origin: NSPoint) {
            for pass in drawingPasses {
                let intersection = NSIntersectionRange(glyphs, glyphRange(for: pass.container))
                if intersection.length > 0, let paint = pass.paint(for: intersection) { pass.backgrounds.append(paint) }
            }
            super.drawBackground(forGlyphRange: glyphs, at: origin)
        }

        override func setExtraLineFragmentRect(_ rect: NSRect, usedRect: NSRect, textContainer: NSTextContainer) {
            guard let end = textStorage?.length,
                let line = nativeLineGeometry?.line(at: end, manager: self, container: textContainer),
                line.characters == NSRange(location: end, length: 0)
            else {
                super.setExtraLineFragmentRect(rect, usedRect: usedRect, textContainer: textContainer)
                return
            }
            var nativeRect = rect
            var nativeUsedRect = usedRect
            nativeRect.size.height = line.height
            nativeUsedRect.size.height = line.height
            super.setExtraLineFragmentRect(nativeRect, usedRect: nativeUsedRect, textContainer: textContainer)
        }
    }

    /// Supply modern row height before the native typesetter decides whether a row
    /// fits the remaining column; the final delegate then sets its exact baseline.
    final class TWNativeParagraphTypesetter: NSATSTypesetter {
        private let geometry: TWNativeParagraphLineGeometry
        init(geometry: TWNativeParagraphLineGeometry) {
            self.geometry = geometry
            super.init()
        }
        override func getLineFragmentRect(
            _ rect: NSRectPointer?, usedRect: NSRectPointer?, remaining: NSRectPointer?,
            forStartingGlyphAt glyph: Int, proposedRect: NSRect, lineSpacing: CGFloat,
            paragraphSpacingBefore: CGFloat, paragraphSpacingAfter: CGFloat
        ) {
            var proposed = proposedRect
            var spacing = lineSpacing
            if let manager = layoutManager, let container = currentTextContainer,
                let line = geometry.line(
                    at: manager.characterIndexForGlyph(at: glyph), manager: manager, container: container)
            {
                // A zero provisional rectangle means no room to the native typesetter.
                // Keep its incoming proposal until the final delegate applies zero.
                if line.height != 0 { proposed.size.height = line.height }
                spacing = 0
            }
            super.getLineFragmentRect(
                rect, usedRect: usedRect, remaining: remaining,
                forStartingGlyphAt: glyph, proposedRect: proposed, lineSpacing: spacing,
                paragraphSpacingBefore: paragraphSpacingBefore, paragraphSpacingAfter: paragraphSpacingAfter)
        }
    }
#endif
