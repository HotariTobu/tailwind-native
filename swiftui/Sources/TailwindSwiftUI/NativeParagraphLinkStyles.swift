#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    #if os(macOS)
        import AppKit
    #else
        import UIKit
    #endif

    extension TW {
        /// Native attributed-text attributes applied to an individual link.
        public struct LinkStyles {
            public let style: [NSAttributedString.Key: Any]
            public let focused: [NSAttributedString.Key: Any]
            public let hovered: [NSAttributedString.Key: Any]
            public let pressed: [NSAttributedString.Key: Any]

            public init(
                style: [NSAttributedString.Key: Any] = [:],
                focused: [NSAttributedString.Key: Any] = [:],
                hovered: [NSAttributedString.Key: Any] = [:],
                pressed: [NSAttributedString.Key: Any] = [:]
            ) {
                self.style = twNativeParagraphLinkAttributeSnapshot(style)
                self.focused = twNativeParagraphLinkAttributeSnapshot(focused)
                self.hovered = twNativeParagraphLinkAttributeSnapshot(hovered)
                self.pressed = twNativeParagraphLinkAttributeSnapshot(pressed)
            }
        }
    }

    // Snapshot the mutable standard native attribute types. Unknown caller-defined
    // values retain NSAttributedString's normal requirement that attributes remain
    // immutable after attachment; invoking arbitrary user NSCopying is inappropriate.
    private func twNativeParagraphLinkAttributeSnapshot(_ attributes: [NSAttributedString.Key: Any])
        -> [NSAttributedString.Key: Any]
    {
        attributes.mapValues { value in
            if let paragraph = value as? NSParagraphStyle { return paragraph.copy() }
            if let shadow = value as? NSShadow { return shadow.copy() }
            if let string = value as? NSMutableString { return string.copy() }
            if let data = value as? NSMutableData { return data.copy() }
            return value
        }
    }

    // The value deliberately contains no declaration/display ranges. Those belong
    // to the original source's link bindings, including after whitespace mapping.
    final class TWNativeParagraphLinkStylesValue: NSObject, NSCopying {
        let styles: TW.LinkStyles
        init(_ styles: TW.LinkStyles) {
            self.styles = TW.LinkStyles(
                style: styles.style, focused: styles.focused,
                hovered: styles.hovered, pressed: styles.pressed)
        }
        func copy(with zone: NSZone? = nil) -> Any { self }

        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? TWNativeParagraphLinkStylesValue else { return false }
            return NSDictionary(dictionary: styles.style).isEqual(to: other.styles.style)
                && NSDictionary(dictionary: styles.focused).isEqual(to: other.styles.focused)
                && NSDictionary(dictionary: styles.hovered).isEqual(to: other.styles.hovered)
                && NSDictionary(dictionary: styles.pressed).isEqual(to: other.styles.pressed)
        }
        override var hash: Int { 0 }
    }

    let twNativeParagraphLinkPaintKey = NSAttributedString.Key(
        "io.github.hotaritobu.tailwind.swiftui.resolvedLinkPaint")

    final class TWNativeParagraphLinkPaintValue: NSObject, NSCopying {
        let attributes: [NSAttributedString.Key: Any]
        init(_ attributes: [NSAttributedString.Key: Any]) {
            self.attributes = twNativeParagraphLinkAttributeSnapshot(attributes)
        }
        func copy(with zone: NSZone? = nil) -> Any { self }
        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? TWNativeParagraphLinkPaintValue else { return false }
            return NSDictionary(dictionary: attributes).isEqual(to: other.attributes)
        }
        override var hash: Int { 0 }
    }

    private let twNativeParagraphLinkPaintKeys: Set<NSAttributedString.Key> = [
        .foregroundColor, .backgroundColor, .strokeColor, .strokeWidth, .shadow,
        .underlineStyle, .underlineColor, .strikethroughStyle, .strikethroughColor,
    ]

    let twNativeParagraphLinkStylesKey = NSAttributedString.Key("io.github.hotaritobu.tailwind.swiftui.linkStyles")

    extension NSAttributedString {
        func linkStyles(_ styles: TW.LinkStyles, in range: NSRange? = nil) -> NSAttributedString {
            let target = range ?? NSRange(location: 0, length: length)
            precondition(
                target.location >= 0 && target.location <= length && target.length >= 0
                    && target.length <= length - target.location,
                "Link style range must lie within the attributed source")
            let result = NSMutableAttributedString(attributedString: self)
            if target.length > 0 {
                result.addAttribute(
                    twNativeParagraphLinkStylesKey,
                    value: TWNativeParagraphLinkStylesValue(styles), range: target)
            }
            return NSAttributedString(attributedString: result)
        }
    }

    struct TWNativeParagraphLinkKey: Hashable {
        let location: Int
        let length: Int
        let occurrence: Int
    }

    struct TWNativeParagraphLinkDeclaration {
        let key: TWNativeParagraphLinkKey
        let value: Any
    }

    func twNativeParagraphLinkDeclarations(_ source: NSAttributedString) -> [TWNativeParagraphLinkDeclaration] {
        var result: [TWNativeParagraphLinkDeclaration] = []
        var occurrences: [NSRange: Int] = [:]
        source.enumerateAttribute(.link, in: NSRange(location: 0, length: source.length)) { value, range, _ in
            guard let value else { return }
            // Keep the declaration's complete raw interval even when style metadata
            // subdivides it. Display ranges are resolved later by the forward map.
            let occurrence = occurrences[range, default: 0]
            occurrences[range] = occurrence + 1
            result.append(
                TWNativeParagraphLinkDeclaration(
                    key: TWNativeParagraphLinkKey(
                        location: range.location, length: range.length, occurrence: occurrence),
                    value: value))
        }
        return result
    }

    func twNativeParagraphStyledLinks(
        _ source: NSAttributedString,
        declarations: [TWNativeParagraphLinkDeclaration],
        focused: TWNativeParagraphLinkKey?,
        hovered: TWNativeParagraphLinkKey?,
        pressed: TWNativeParagraphLinkKey?
    ) -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: source)
        result.removeAttribute(twNativeParagraphLinkPaintKey, range: NSRange(location: 0, length: result.length))
        for declaration in declarations {
            let range = NSRange(location: declaration.key.location, length: declaration.key.length)
            source.enumerateAttribute(twNativeParagraphLinkStylesKey, in: range) { value, styledRange, _ in
                guard let value = value as? TWNativeParagraphLinkStylesValue else { return }
                var attributes = value.styles.style
                if focused == declaration.key { attributes.merge(value.styles.focused) { _, new in new } }
                if hovered == declaration.key { attributes.merge(value.styles.hovered) { _, new in new } }
                if pressed == declaration.key { attributes.merge(value.styles.pressed) { _, new in new } }
                // Link presentation must never replace the canonical destination or
                // overwrite the style metadata that drives subsequent state changes.
                attributes.removeValue(forKey: .link)
                attributes.removeValue(forKey: twNativeParagraphLinkStylesKey)
                result.addAttributes(attributes, range: styledRange)
                let paint = attributes.filter { twNativeParagraphLinkPaintKeys.contains($0.key) }
                if !paint.isEmpty {
                    result.addAttribute(
                        twNativeParagraphLinkPaintKey,
                        value: TWNativeParagraphLinkPaintValue(paint), range: styledRange)
                }
            }
        }
        return NSAttributedString(attributedString: result)
    }

#endif
