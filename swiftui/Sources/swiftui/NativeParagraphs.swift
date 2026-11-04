import Foundation

#if os(macOS)
import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
import UIKit
#endif

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
private func twNativeParagraphStyle(_ source: NSParagraphStyle,
                                    transform: (NSMutableParagraphStyle) -> Void) -> NSParagraphStyle {
    let result = NSMutableParagraphStyle()
    result.setParagraphStyle(source)
    transform(result)
    return result.copy() as! NSParagraphStyle
}

private func twNativeParagraphs(_ text: NSAttributedString,
                                transform: (NSParagraphStyle) -> NSParagraphStyle) -> NSAttributedString {
    let result = NSMutableAttributedString(attributedString: text)
    text.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: text.length)) { value, range, _ in
        let paragraph = value as? NSParagraphStyle ?? .default
        result.addAttribute(.paragraphStyle, value: transform(paragraph), range: range)
    }
    return NSAttributedString(attributedString: result)
}

public extension NSParagraphStyle {
    /// Disable dictionary and soft-hyphen opportunities without changing source text.
    func hyphensNone() -> NSParagraphStyle {
        twNativeParagraphStyle(self) {
            $0.hyphenationFactor = 0
            $0.usesDefaultHyphenation = false
        }
    }

    func hyphensAuto() -> NSParagraphStyle {
        twNativeParagraphStyle(self) {
            $0.hyphenationFactor = 0
            $0.usesDefaultHyphenation = true
        }
    }
    func textJustify() -> NSParagraphStyle {
        twNativeParagraphStyle(self) { $0.alignment = .justified }
    }
    func indent(_ value: Double) -> NSParagraphStyle {
        let indent = headIndent + TW.signedSpacing(value)
        precondition(indent.isFinite, "Text indent exceeds the native numeric range")
        return twNativeParagraphStyle(self) { $0.firstLineHeadIndent = indent }
    }
}

public extension NSAttributedString {
    func hyphensNone() -> NSAttributedString {
        twNativeParagraphs(self) { $0.hyphensNone() }
    }

    func hyphensAuto() -> NSAttributedString {
        twNativeParagraphs(self) { $0.hyphensAuto() }
    }

    /// Native TextKit paragraph formatting for NSTextView and UITextView.
    /// SwiftUI Text does not consume platform paragraph-style attributes.
    func textJustify() -> NSAttributedString {
        twNativeParagraphs(self) { $0.textJustify() }
    }

    /// Set the first-line offset from the paragraph's leading indent in signed spacing units.
    func indent(_ value: Double) -> NSAttributedString {
        twNativeParagraphs(self) { $0.indent(value) }
    }
}
#endif
