#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
    import Synchronization

    extension NSAttributedString.Key {
        static let twNativeModernLineHeight = NSAttributedString.Key(
            "io.github.hotaritobu.tailwind.swiftui.modernLineHeight")
    }

    /// Immutable native rows shared by the pre-fit container and post-fit delegate.
    final class TWUIKitParagraphLineGeometry: NSObject, NSLayoutManagerDelegate {
        struct Line: Sendable {
            let characters: NSRange
            let height: CGFloat
            let baseline: CGFloat
            let modern: Bool
        }
        private let source: NSAttributedString
        private let width: CGFloat
        let lines: [Line]

        @MainActor private final class MetricsView: UITextView {
            override var canBecomeFirstResponder: Bool { false }
        }

        @MainActor init?(source: NSAttributedString, width: CGFloat, exclusionPaths: [UIBezierPath] = []) {
            let full = NSRange(location: 0, length: source.length)
            var inherited = false
            source.enumerateAttribute(.twNativeModernLineHeight, in: full) { value, _, _ in
                if value as? Bool == true { inherited = true }
            }
            guard inherited else { return nil }
            self.source = NSAttributedString(attributedString: source)
            self.width = width
            let reference = Self.modernReference(source, width: width)
            let box = reference.textContainer
            if !exclusionPaths.isEmpty { box.exclusionPaths = exclusionPaths }
            guard let modern = reference.textLayoutManager, let content = modern.textContentManager else { return nil }
            modern.ensureLayout(for: content.documentRange)
            var native: [NSRange: Line] = [:]
            modern.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout, .ensuresExtraLineFragment]) {
                fragment in
                guard let range = fragment.textElement?.elementRange else { return false }
                let offset = content.offset(from: content.documentRange.location, to: range.location)
                for line in fragment.textLineFragments {
                    let characters = NSRange(
                        location: offset + line.characterRange.location, length: line.characterRange.length)
                    native[characters] = Line(
                        characters: characters, height: line.typographicBounds.height,
                        baseline: line.glyphOrigin.y, modern: true)
                }
                return true
            }
            withExtendedLifetime(reference) {}
            // Authored native paragraph styles retain the original legacy geometry.
            let storage = NSTextStorage(attributedString: source)
            let legacy = NSLayoutManager()
            storage.addLayoutManager(legacy)
            let legacyBox = NSTextContainer(size: box.size)
            legacyBox.lineFragmentPadding = 0
            legacyBox.exclusionPaths = exclusionPaths
            legacy.addTextContainer(legacyBox)
            legacy.ensureLayout(for: legacyBox)
            var rows: [Line] = []
            func row(_ characters: NSRange, height: CGFloat, baseline: CGFloat) -> Line {
                let index = min(characters.location, source.length - 1)
                if source.attribute(.twNativeModernLineHeight, at: index, effectiveRange: nil) as? Bool == true,
                    let resolved = native[characters]
                {
                    return resolved
                }
                return Line(characters: characters, height: height, baseline: baseline, modern: false)
            }
            legacy.enumerateLineFragments(forGlyphRange: legacy.glyphRange(for: legacyBox)) { rect, _, _, glyphs, _ in
                let characters = legacy.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
                rows.append(
                    row(characters, height: rect.height, baseline: legacy.location(forGlyphAt: glyphs.location).y))
            }
            if legacy.extraLineFragmentTextContainer != nil {
                rows.append(
                    row(
                        NSRange(location: source.length, length: 0),
                        height: legacy.extraLineFragmentRect.height, baseline: 0))
            }
            if exclusionPaths.isEmpty {
                lines = rows
            } else {
                // Inherited modern height can change which exclusion edges a row
                // intersects. Its native source ranges are authoritative; retain
                // the separate legacy rows only for authored paragraph styles.
                func isModern(_ range: NSRange) -> Bool {
                    source.attribute(
                        .twNativeModernLineHeight, at: min(range.location, source.length - 1),
                        effectiveRange: nil) as? Bool == true
                }
                lines = (rows.filter { !isModern($0.characters) } + native.values.filter { isModern($0.characters) })
                    .sorted { $0.characters.location < $1.characters.location }
            }
        }

        @MainActor static func modernReference(_ source: NSAttributedString, width: CGFloat) -> UITextView {
            let attributes = source.attributes(at: source.length - 1, effectiveRange: nil)
            let reference = MetricsView(usingTextLayoutManager: true)
            reference.frame = CGRect(x: 0, y: 0, width: width, height: 1)
            #if !os(tvOS)
                reference.isEditable = false
            #endif
            reference.isUserInteractionEnabled = false
            reference.isAccessibilityElement = false
            reference.accessibilityElementsHidden = true
            reference.textContainerInset = .zero
            let box = reference.textContainer
            box.widthTracksTextView = false
            box.heightTracksTextView = false
            box.size = CGSize(width: width, height: .greatestFiniteMagnitude)
            box.lineFragmentPadding = 0
            reference.font = attributes[.font] as? UIFont
            reference.attributedText = source
            // The extra native row inherits typing defaults, even when its source
            // paragraph contains only a newline and has no drawable glyphs.
            reference.typingAttributes = attributes
            reference.layoutIfNeeded()
            return reference
        }

        func matches(_ source: NSAttributedString, width: CGFloat) -> Bool {
            self.width == width && self.source.isEqual(to: source)
        }

        func layoutManager(
            _ manager: NSLayoutManager, shouldSetLineFragmentRect rect: UnsafeMutablePointer<CGRect>,
            lineFragmentUsedRect used: UnsafeMutablePointer<CGRect>, baselineOffset: UnsafeMutablePointer<CGFloat>,
            in container: NSTextContainer, forGlyphRange glyphs: NSRange
        ) -> Bool {
            let characters = manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            guard let line = lines.first(where: { $0.modern && $0.characters == characters }) else { return false }
            rect.pointee.size.height = line.height
            used.pointee.size.height = line.height
            baselineOffset.pointee = line.baseline
            return true
        }
    }

    /// Apply the native trailing row after the legacy engine creates its extra fragment.
    final class TWUIKitParagraphLayoutManager: NSLayoutManager {
        var nativeLineGeometry: TWUIKitParagraphLineGeometry?

        private let underlines = TWUIKitParagraphUnderlines()

        @MainActor func drawParagraphGlyphs(_ glyphs: NSRange, at origin: CGPoint, selection: NSRange?) {
            guard nativeLineGeometry != nil, glyphs.length > 0 else {
                drawGlyphs(forGlyphRange: glyphs, at: origin)
                return
            }
            underlines.begin(manager: self, glyphs: glyphs, selection: selection)
            defer { underlines.end() }
            drawGlyphs(forGlyphRange: glyphs, at: origin)
        }

        override func drawUnderline(
            forGlyphRange glyphs: NSRange, underlineType type: NSUnderlineStyle,
            baselineOffset: CGFloat, lineFragmentRect rect: CGRect, lineFragmentGlyphRange line: NSRange,
            containerOrigin origin: CGPoint
        ) {
            if Thread.isMainThread {
                let underlines = underlines
                if MainActor.assumeIsolated({ underlines.draw(glyphs: glyphs, line: line, rect: rect, origin: origin) })
                {
                    return
                }
            }
            super.drawUnderline(
                forGlyphRange: glyphs, underlineType: type, baselineOffset: baselineOffset,
                lineFragmentRect: rect, lineFragmentGlyphRange: line, containerOrigin: origin)
        }

        override func setExtraLineFragmentRect(_ rect: CGRect, usedRect: CGRect, textContainer: NSTextContainer) {
            guard let end = textStorage?.length,
                let row = nativeLineGeometry?.lines.first(where: {
                    $0.modern && $0.characters.location == end && $0.characters.length == 0
                })
            else {
                super.setExtraLineFragmentRect(rect, usedRect: usedRect, textContainer: textContainer)
                return
            }
            // The typesetter has supplied the provisional extra fragment. Its final
            // native row may have zero height; the text container remains registered.
            var nativeRect = rect
            var nativeUsedRect = usedRect
            nativeRect.size.height = row.height
            nativeUsedRect.size.height = row.height
            super.setExtraLineFragmentRect(nativeRect, usedRect: nativeUsedRect, textContainer: textContainer)
        }
    }

    /// Keep legacy pre-fit capacity from rejecting a row before its native height is applied.
    class TWUIKitParagraphTextContainer: NSTextContainer {
        private struct Configuration: Sendable {
            var height: CGFloat = 0
            var lines: [TWUIKitParagraphLineGeometry.Line] = []
        }
        private let configuration = Mutex(Configuration())
        var logicalHeight: CGFloat { configuration.withLock { $0.height } }

        func configure(width: CGFloat, height: CGFloat, geometry: TWUIKitParagraphLineGeometry?) {
            configuration.withLock { $0 = Configuration(height: height, lines: geometry?.lines ?? []) }
            // The legacy engine needs a nonempty provisional container. Keep this
            // separate from the actual logical capacity, which may be zero.
            size = CGSize(width: width, height: geometry == nil ? max(1, height) : .greatestFiniteMagnitude)
        }

        override func lineFragmentRect(
            forProposedRect rect: CGRect, at index: Int,
            writingDirection: NSWritingDirection, remaining remainingRect: UnsafeMutablePointer<CGRect>?
        ) -> CGRect {
            let current = configuration.withLock { $0 }
            guard
                let line = current.lines.first(where: {
                    NSLocationInRange(index, $0.characters)
                        || ($0.characters.length == 0 && $0.characters.location == index)
                })
            else {
                return super.lineFragmentRect(
                    forProposedRect: rect, at: index, writingDirection: writingDirection, remaining: remainingRect)
            }
            if rect.minY > 0 && rect.minY + line.height > current.height {
                remainingRect?.pointee = .zero
                return .zero
            }
            var native = rect
            native.size.height = line.height == 0 ? rect.height : line.height
            let fragment = super.lineFragmentRect(
                forProposedRect: native, at: index,
                writingDirection: writingDirection, remaining: remainingRect)
            // Exclusions may advance a line beyond the logical cap even though
            // the legacy provisional container itself is unbounded.
            if !exclusionPaths.isEmpty && fragment.minY > 0 && fragment.minY + line.height > current.height {
                remainingRect?.pointee = .zero
                return .zero
            }
            return fragment
        }
    }
#endif
