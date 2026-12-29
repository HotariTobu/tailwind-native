#if os(macOS)
    import AppKit

    /// Native image metrics are value cache keys: attributed equality does not notice
    /// a size change to an image retained by the same attachment object.
    struct TWNativeParagraphImageMetric: Equatable, Sendable {
        let characters: NSRange
        let size: CGSize
    }

    @MainActor
    func twNativeParagraphImageMetrics(_ source: NSAttributedString) -> [TWNativeParagraphImageMetric] {
        var result: [TWNativeParagraphImageMetric] = []
        source.enumerateAttribute(.attachment, in: NSRange(location: 0, length: source.length)) { value, range, _ in
            guard let attachment = value as? NSTextAttachment,
                let cell = attachment.attachmentCell as? NSTextAttachmentCell, let image = cell.image
            else { return }
            result.append(TWNativeParagraphImageMetric(characters: range, size: image.size))
        }
        return result
    }

    /// Keep the original TextKit glyph pass and replace only supported modern
    /// paragraph decorations, once per complete native row in that pass.
    @MainActor
    final class TWNativeParagraphUnderlineOwner {
        private struct Pass {
            let glyphs: NSRange
            var renderer: TWNativeParagraphUnderline?
            var rows: [NSRange: Bool] = [:]
        }

        weak var manager: NSLayoutManager?
        private var passes: [Pass] = []
        nonisolated init() {}

        func begin(glyphs: NSRange) { passes.append(Pass(glyphs: glyphs)) }
        func end() { passes.removeLast() }

        func draw(glyphs: NSRange, line: NSRange, rect: CGRect, origin: CGPoint) -> Bool {
            guard let manager, let index = passes.indices.last,
                NSIntersectionRange(passes[index].glyphs, line) == line
            else { return false }
            if let handled = passes[index].rows[line] { return handled }
            if passes[index].renderer == nil { passes[index].renderer = TWNativeParagraphUnderline() }
            let handled =
                passes[index].renderer?.draw(manager: manager, glyphs: glyphs, line: line, rect: rect, origin: origin)
                == true
            passes[index].rows[line] = handled
            return handled
        }
    }

    @MainActor
    final class TWNativeParagraphUnderline {
        struct Attachment: Sendable {
            let characters: NSRange
            let bounds: CGRect
        }
        private final class GeometryAttachment: NSTextAttachment {
            let geometry: Attachment
            init(_ geometry: Attachment) {
                self.geometry = geometry
                super.init(data: nil, ofType: nil)
            }
            required init?(coder: NSCoder) { nil }
            override func attachmentBounds(
                for attributes: [NSAttributedString.Key: Any], location: any NSTextLocation,
                textContainer: NSTextContainer?, proposedLineFragment: CGRect, position: CGPoint
            ) -> CGRect {
                geometry.bounds
            }
            override func image(
                for bounds: CGRect, attributes: [NSAttributedString.Key: Any],
                location: any NSTextLocation, textContainer: NSTextContainer?
            ) -> NSImage? { nil }
            override func viewProvider(
                for parentView: NSView?, location: any NSTextLocation,
                textContainer: NSTextContainer?
            ) -> NSTextAttachmentViewProvider? { nil }
        }
        private final class MetricsView: NSTextView {
            override var acceptsFirstResponder: Bool { false }
        }
        struct Line {
            let characters: NSRange
            let fragment: NSTextLineFragment
            let paragraph: NSTextLayoutFragment
            let positions: [Int: CGFloat]
        }
        struct Layout {
            let view: NSTextView
            let lines: [Line]
            let attachments: [Attachment]
        }
        // Compare against the actual native constructor classes, including an OS's
        // concrete class-cluster implementation, without naming private classes.
        private static let attachmentClass = ObjectIdentifier(type(of: NSTextAttachment()))
        private static let cellClass = ObjectIdentifier(type(of: NSTextAttachmentCell(imageCell: nil)))

        static func supportsAttachments(_ source: NSAttributedString) -> Bool {
            var supported = true
            source.enumerateAttribute(.attachment, in: NSRange(location: 0, length: source.length)) { value, _, stop in
                guard let value else { return }
                guard let attachment = value as? NSTextAttachment,
                    ObjectIdentifier(type(of: attachment)) == attachmentClass,
                    let cell = attachment.attachmentCell as? NSTextAttachmentCell,
                    ObjectIdentifier(type(of: cell)) == cellClass,
                    let image = cell.image, cell.cellSize == image.size,
                    cell.cellBaselineOffset() == .zero, attachment.bounds == .zero,
                    attachment.lineLayoutPadding == 0,
                    attachment.fileType == nil, attachment.contents == nil
                else {
                    supported = false
                    stop.pointee = true
                    return
                }
            }
            return supported
        }

        static func layout(_ source: NSAttributedString, width: CGFloat, padding: CGFloat) -> Layout? {
            guard source.length > 0, width > 0 else { return nil }
            let view = MetricsView(usingTextLayoutManager: true)
            view.isEditable = false
            view.isSelectable = false
            view.drawsBackground = false
            view.textContainerInset = .zero
            guard let box = view.textContainer else { return nil }
            box.widthTracksTextView = false
            box.heightTracksTextView = false
            box.lineFragmentPadding = padding
            box.size = CGSize(width: width, height: .greatestFiniteMagnitude)
            let attributes = source.attributes(at: source.length - 1, effectiveRange: nil)
            if let font = attributes[.font] as? NSFont { view.font = font }
            view.defaultParagraphStyle = attributes[.paragraphStyle] as? NSParagraphStyle
            view.textStorage?.setAttributedString(source)
            view.typingAttributes = attributes
            guard let manager = view.textLayoutManager, let content = manager.textContentManager else { return nil }
            manager.ensureLayout(for: content.documentRange)
            var lines: [Line] = []
            var attachments: [Attachment] = []
            var ranges: [NSRange] = []
            source.enumerateAttribute(.attachment, in: NSRange(location: 0, length: source.length)) { value, range, _ in
                if value != nil { ranges.append(range) }
            }
            var hasProviders = false
            manager.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
                guard let element = fragment.textElement?.elementRange else { return false }
                if !fragment.textAttachmentViewProviders.isEmpty {
                    hasProviders = true
                    return false
                }
                let offset = content.offset(from: content.documentRange.location, to: element.location)
                for line in fragment.textLineFragments {
                    let characters = NSRange(
                        location: offset + line.characterRange.location, length: line.characterRange.length)
                    var positions: [Int: CGFloat] = [:]
                    for index in line.characterRange.location...NSMaxRange(line.characterRange) {
                        positions[offset + index] =
                            fragment.layoutFragmentFrame.minX + line.typographicBounds.minX
                            + line.locationForCharacter(at: index).x
                    }
                    lines.append(
                        Line(characters: characters, fragment: line, paragraph: fragment, positions: positions))
                    for range in ranges where NSLocationInRange(range.location, characters) {
                        guard let location = content.location(content.documentRange.location, offsetBy: range.location)
                        else { continue }
                        let frame = fragment.frameForTextAttachment(at: location)
                            .offsetBy(dx: fragment.layoutFragmentFrame.minX, dy: fragment.layoutFragmentFrame.minY)
                        guard !frame.isEmpty else { continue }
                        let point = line.locationForCharacter(at: range.location - offset)
                        let baseline = CGPoint(
                            x: fragment.layoutFragmentFrame.minX + line.typographicBounds.minX + point.x,
                            y: fragment.layoutFragmentFrame.minY + line.typographicBounds.minY + point.y)
                        // Native layout frames have a top-left origin; attachment
                        // bounds are relative to the glyph's baseline coordinate.
                        attachments.append(
                            Attachment(
                                characters: range,
                                bounds: CGRect(
                                    x: frame.minX - baseline.x, y: baseline.y - frame.maxY,
                                    width: frame.width, height: frame.height)))
                    }
                }
                return true
            }
            guard !hasProviders, attachments.count == ranges.count else { return nil }
            return Layout(view: view, lines: lines, attachments: attachments)
        }

        static func source(_ original: NSAttributedString, attachments: [Attachment], row: NSRange)
            -> NSAttributedString?
        {
            guard row.length > 0, NSMaxRange(row) <= original.length else { return nil }
            let result = NSMutableAttributedString(attributedString: original)
            let whole = NSRange(location: 0, length: result.length)
            result.addAttribute(.foregroundColor, value: NSColor.clear, range: whole)
            for key: NSAttributedString.Key in [
                .link, .backgroundColor, .shadow, .underlineStyle, .strikethroughStyle,
                .strokeWidth, .strokeColor,
            ] {
                result.removeAttribute(key, range: whole)
            }
            var valid = true
            var decorated = false
            original.enumerateAttributes(in: row) { attributes, range, stop in
                let style = attributes[.underlineStyle] as? Int ?? 0
                if attributes[.link] != nil && style == 0 {
                    valid = false
                    stop.pointee = true
                    return
                }
                guard style != 0 else { return }
                guard let color = (attributes[.underlineColor] ?? attributes[.foregroundColor]) as? NSColor,
                    attributes[.link] == nil || attributes[.underlineColor] != nil
                else {
                    valid = false
                    stop.pointee = true
                    return
                }
                decorated = true
                result.addAttributes([.underlineStyle: style, .underlineColor: color], range: range)
            }
            guard valid, decorated else { return nil }
            for attachment in attachments {
                result.addAttribute(.attachment, value: GeometryAttachment(attachment), range: attachment.characters)
            }
            return result
        }

        private var measurement: (width: CGFloat, padding: CGFloat, layout: Layout)?

        fileprivate func draw(manager: NSLayoutManager, glyphs: NSRange, line: NSRange, rect: CGRect, origin: CGPoint)
            -> Bool
        {
            guard let storage = manager.textStorage, let context = NSGraphicsContext.current?.cgContext,
                let container = manager.textContainer(forGlyphAt: glyphs.location, effectiveRange: nil),
                container.exclusionPaths.isEmpty, Self.supportsAttachments(storage)
            else { return false }
            let row = manager.characterRange(forGlyphRange: line, actualGlyphRange: nil)
            guard row.length > 0, NSMaxRange(row) <= storage.length else { return false }
            let views = manager.textContainers.compactMap(\.textView)
            guard
                !views.contains(where: { view in
                    view.hasMarkedText()
                        || view.selectedRanges.contains { NSIntersectionRange($0.rangeValue, row).length > 0 }
                })
            else { return false }
            var index = row.location
            while index < NSMaxRange(row) {
                let temporary = manager.temporaryAttributes(atCharacterIndex: index, effectiveRange: nil)
                let attributes = storage.attributes(at: index, effectiveRange: nil)
                let style = attributes[.underlineStyle] as? Int ?? 0
                if let temporaryStyle = temporary[.underlineStyle] as? Int, temporaryStyle != style { return false }
                if temporary[.underlineColor] != nil
                    || (style != 0 && temporary[.foregroundColor] != nil && attributes[.underlineColor] == nil)
                {
                    return false
                }
                if attributes[.link] != nil {
                    if container.textView?.linkTextAttributes?[.underlineColor] != nil { return false }
                    if let paint = attributes[twNativeParagraphLinkPaintKey] as? TWNativeParagraphLinkPaintValue,
                        paint.attributes[.underlineStyle] != nil || paint.attributes[.underlineColor] != nil
                            || (paint.attributes[.foregroundColor] != nil && attributes[.underlineColor] == nil)
                    {
                        return false
                    }
                }
                index += 1
            }
            let width = (container as? TWParagraphWhitespaceContainer)?.logicalWidth ?? container.size.width
            let padding = container.lineFragmentPadding
            if measurement?.width != width || measurement?.padding != padding {
                guard let layout = Self.layout(storage, width: width, padding: padding) else { return false }
                measurement = (width, padding, layout)
            }
            guard let base = measurement?.layout, let original = base.lines.first(where: { $0.characters == row }),
                let source = Self.source(storage, attachments: base.attachments, row: row),
                let paint = Self.layout(source, width: width, padding: padding),
                let decoration = paint.lines.first(where: { $0.characters == row }),
                decoration.positions == original.positions,
                decoration.fragment.typographicBounds == original.fragment.typographicBounds,
                decoration.fragment.glyphOrigin == original.fragment.glyphOrigin
            else { return false }
            let fragment = decoration.paragraph
            let nativeTop = fragment.layoutFragmentFrame.minY + decoration.fragment.typographicBounds.minY
            context.saveGState()
            context.translateBy(x: origin.x, y: origin.y + rect.minY - nativeTop)
            fragment.draw(at: fragment.layoutFragmentFrame.origin, in: context)
            context.restoreGState()
            withExtendedLifetime(paint.view) {}
            return true
        }
    }
#endif
