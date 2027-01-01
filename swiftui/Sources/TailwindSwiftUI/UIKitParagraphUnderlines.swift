#if os(iOS) || os(tvOS) || os(visionOS)
    import UIKit

    /// Only the decoration is drawn by TextKit 2. The linked view keeps the
    /// original TextKit 1 glyphs, backgrounds, selection and attachments.
    @MainActor
    final class TWUIKitParagraphUnderlines {
        private struct Pass {
            let glyphs: NSRange
            let selection: NSRange?
            var rows: [NSRange: Bool] = [:]
        }

        private static let standardAttachmentClass = ObjectIdentifier(type(of: NSTextAttachment()))
        private static let transparentAttachmentImage: UIImage = {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = false
            return UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).image { _ in }
        }()
        private weak var manager: TWUIKitParagraphLayoutManager?
        private var passes: [Pass] = []
        nonisolated init() {}

        func begin(manager: TWUIKitParagraphLayoutManager, glyphs: NSRange, selection: NSRange?) {
            self.manager = manager
            passes.append(Pass(glyphs: glyphs, selection: selection))
        }

        func end() { passes.removeLast() }

        func draw(glyphs: NSRange, line: NSRange, rect: CGRect, origin: CGPoint) -> Bool {
            guard let manager, let pass = passes.indices.last,
                NSIntersectionRange(passes[pass].glyphs, line) == line
            else { return false }
            if let handled = passes[pass].rows[line] { return handled }
            let row = manager.characterRange(forGlyphRange: line, actualGlyphRange: nil)
            if let selection = passes[pass].selection, NSIntersectionRange(selection, row).length > 0 { return false }
            let handled = paint(manager: manager, glyphs: glyphs, row: row, rect: rect, origin: origin)
            passes[pass].rows[line] = handled
            return handled
        }

        private func paint(
            manager: TWUIKitParagraphLayoutManager, glyphs: NSRange, row: NSRange,
            rect: CGRect, origin: CGPoint
        ) -> Bool {
            guard let storage = manager.textStorage, let context = UIGraphicsGetCurrentContext(),
                row.length > 0, NSMaxRange(row) <= storage.length,
                let box = manager.textContainer(forGlyphAt: glyphs.location, effectiveRange: nil),
                box.exclusionPaths.isEmpty, box.lineFragmentPadding == 0,
                let original = manager.nativeLineGeometry?.lines.first(where: { $0.modern && $0.characters == row }),
                let source = decorationSource(storage, row: row)
            else { return false }
            let view = TWUIKitParagraphLineGeometry.modernReference(source, width: box.size.width)
            guard let layout = view.textLayoutManager, let content = layout.textContentManager else { return false }
            layout.ensureLayout(for: content.documentRange)
            var painted = false
            layout.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
                guard fragment.textAttachmentViewProviders.isEmpty, let element = fragment.textElement?.elementRange
                else { return false }
                let offset = content.offset(from: content.documentRange.location, to: element.location)
                guard
                    let native = fragment.textLineFragments.first(where: {
                        NSRange(location: offset + $0.characterRange.location, length: $0.characterRange.length) == row
                    })
                else { return true }
                guard native.typographicBounds.height == original.height, native.glyphOrigin.y == original.baseline
                else { return false }
                let nativeTop = fragment.layoutFragmentFrame.minY + native.typographicBounds.minY
                context.saveGState()
                context.translateBy(x: origin.x, y: origin.y + rect.minY - nativeTop)
                fragment.draw(at: fragment.layoutFragmentFrame.origin, in: context)
                context.restoreGState()
                painted = true
                return false
            }
            withExtendedLifetime(view) {}
            return painted
        }

        private func decorationSource(_ original: NSAttributedString, row: NSRange) -> NSAttributedString? {
            let source = NSMutableAttributedString(attributedString: original)
            let whole = NSRange(location: 0, length: original.length)
            var valid = true
            var decorated = false
            original.enumerateAttribute(.attachment, in: whole) { value, range, stop in
                guard let value else { return }
                // A standard image attachment uses its public bounds, or image size
                // when bounds are zero. UIKit can report usesTextAttachmentView
                // for these images too, even when there is no provider or file.
                guard let attachment = value as? NSTextAttachment,
                    ObjectIdentifier(type(of: attachment)) == Self.standardAttachmentClass,
                    attachment.lineLayoutPadding.isFinite, attachment.fileType == nil, attachment.contents == nil,
                    let image = attachment.image
                else {
                    valid = false
                    stop.pointee = true
                    return
                }
                let bounds = attachment.bounds == .zero ? CGRect(origin: .zero, size: image.size) : attachment.bounds
                guard bounds.origin.x.isFinite, bounds.origin.y.isFinite,
                    bounds.width.isFinite, bounds.height.isFinite, !bounds.isEmpty
                else {
                    valid = false
                    stop.pointee = true
                    return
                }
                let geometry = NSTextAttachment()
                // UIKit draws a placeholder for a bounds-only attachment.
                geometry.image = Self.transparentAttachmentImage
                geometry.bounds = bounds
                geometry.lineLayoutPadding = attachment.lineLayoutPadding
                geometry.allowsTextAttachmentView = false
                source.addAttribute(.attachment, value: geometry, range: range)
            }
            guard valid else { return nil }
            source.addAttribute(.foregroundColor, value: UIColor.clear, range: whole)
            for key: NSAttributedString.Key in [
                .link, .backgroundColor, .shadow, .underlineStyle,
                .strikethroughStyle, .strokeWidth, .strokeColor,
            ] {
                source.removeAttribute(key, range: whole)
            }
            original.enumerateAttributes(in: row) { attributes, range, stop in
                let style = attributes[.underlineStyle] as? Int ?? 0
                if attributes[.link] != nil && (style == 0 || attributes[.underlineColor] == nil) {
                    valid = false
                    stop.pointee = true
                    return
                }
                guard style != 0 else { return }
                guard let color = (attributes[.underlineColor] ?? attributes[.foregroundColor]) as? UIColor else {
                    valid = false
                    stop.pointee = true
                    return
                }
                decorated = true
                source.addAttributes([.underlineStyle: style, .underlineColor: color], range: range)
            }
            return valid && decorated ? source : nil
        }
    }
#endif
