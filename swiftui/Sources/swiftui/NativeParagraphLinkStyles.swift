import Foundation
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

public extension TW {
    /// Native attributed-text attributes applied to an individual link.
    struct LinkStyles {
        public let style: [NSAttributedString.Key: Any]
        public let focused: [NSAttributedString.Key: Any]
        public let hovered: [NSAttributedString.Key: Any]
        public let pressed: [NSAttributedString.Key: Any]

        public init(style: [NSAttributedString.Key: Any] = [:],
                    focused: [NSAttributedString.Key: Any] = [:],
                    hovered: [NSAttributedString.Key: Any] = [:],
                    pressed: [NSAttributedString.Key: Any] = [:]) {
            self.style = style
            self.focused = focused
            self.hovered = hovered
            self.pressed = pressed
        }
    }
}

// The value deliberately contains no declaration/display ranges. Those belong
// to the original source's link bindings, including after whitespace mapping.
final class TWNativeParagraphLinkStylesValue: NSObject, NSCopying {
    let styles: TW.LinkStyles
    init(_ styles: TW.LinkStyles) { self.styles = styles }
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

let twNativeParagraphLinkStylesKey = NSAttributedString.Key("TailwindNative.linkStyles")

public extension NSAttributedString {
    /// Returns a source copy with native styles for links in the given range.
    func linkStyles(_ styles: TW.LinkStyles, in range: NSRange? = nil) -> NSAttributedString {
        let target = range ?? NSRange(location: 0, length: length)
        precondition(target.location <= length && target.length <= length - target.location,
                     "Link style range must lie within the attributed source")
        let result = NSMutableAttributedString(attributedString: self)
        if target.length > 0 {
            result.addAttribute(twNativeParagraphLinkStylesKey,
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
        result.append(TWNativeParagraphLinkDeclaration(
            key: TWNativeParagraphLinkKey(location: range.location, length: range.length, occurrence: occurrence),
            value: value))
    }
    return result
}

func twNativeParagraphStyledLinks(_ source: NSAttributedString,
                                  declarations: [TWNativeParagraphLinkDeclaration],
                                  focused: TWNativeParagraphLinkKey?,
                                  hovered: TWNativeParagraphLinkKey?,
                                  pressed: TWNativeParagraphLinkKey?) -> NSAttributedString {
    let result = NSMutableAttributedString(attributedString: source)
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
        }
    }
    return NSAttributedString(attributedString: result)
}
