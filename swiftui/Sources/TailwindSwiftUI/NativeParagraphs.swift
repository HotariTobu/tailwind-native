import SwiftUI

#if os(macOS)
    import AppKit
#elseif os(iOS) || os(tvOS) || os(visionOS)
    import UIKit
#endif

#if os(macOS) || os(iOS) || os(tvOS) || os(visionOS)
    extension TW {
        public enum ParagraphHyphenation: Sendable { case none, auto }
    }

    struct TWParagraphFormatting {
        var hyphenation: TW.ParagraphHyphenation?
        var justify = false
        var indent: CGFloat?
    }

    private struct TWParagraphFormattingKey: EnvironmentKey {
        static let defaultValue = TWParagraphFormatting()
    }

    extension EnvironmentValues {
        var twParagraphFormatting: TWParagraphFormatting {
            get { self[TWParagraphFormattingKey.self] }
            set { self[TWParagraphFormattingKey.self] = newValue }
        }
    }

    extension View {
        /// Sets hyphenation for paragraphs rendered by `TW.columns` and `TW.float`.
        public func hyphens(_ mode: TW.ParagraphHyphenation) -> some View {
            environment(\.twParagraphFormatting.hyphenation, mode)
        }

        /// Justifies paragraphs rendered by `TW.columns` and `TW.float`.
        public func textJustify(_ active: Bool = true) -> some View {
            environment(\.twParagraphFormatting.justify, active)
        }

        /// Indents the first line of paragraphs rendered by `TW.columns` and `TW.float`.
        public func indent(_ value: Double) -> some View {
            let length = TW.signedSpacing(value)
            precondition(length.isFinite, "Text indent exceeds the native numeric range")
            return environment(\.twParagraphFormatting.indent, length)
        }
    }

    func twFormatParagraphs(_ source: NSAttributedString, _ formatting: TWParagraphFormatting) -> NSAttributedString {
        guard formatting.hyphenation != nil || formatting.justify || formatting.indent != nil else { return source }
        let result = NSMutableAttributedString(attributedString: source)
        source.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: source.length)) { value, range, _ in
            let paragraph = (value as? NSParagraphStyle ?? .default).mutableCopy() as! NSMutableParagraphStyle
            if let mode = formatting.hyphenation {
                paragraph.hyphenationFactor = 0
                paragraph.usesDefaultHyphenation = mode == .auto
            }
            if formatting.justify { paragraph.alignment = .justified }
            if let indent = formatting.indent {
                let firstLine = paragraph.headIndent + indent
                precondition(firstLine.isFinite, "Text indent exceeds the native numeric range")
                paragraph.firstLineHeadIndent = firstLine
            }
            result.addAttribute(.paragraphStyle, value: paragraph.copy() as! NSParagraphStyle, range: range)
        }
        return NSAttributedString(attributedString: result)
    }
#endif
