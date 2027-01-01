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

    enum TWParagraphIndent {
        case points(CGFloat)
        case em(CGFloat)
    }

    struct TWParagraphFormatting {
        var hyphenation: TW.ParagraphHyphenation?
        var justify = false
        var indent: TWParagraphIndent?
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

        /// Enables automatic hyphenation for paragraphs rendered by `TW.columns` and `TW.float`.
        public func hyphensAuto(_ active: Bool = true) -> some View {
            transformEnvironment(\.twParagraphFormatting.hyphenation) { value in
                if active { value = TW.ParagraphHyphenation.auto }
            }
        }

        /// Disables hyphenation for paragraphs rendered by `TW.columns` and `TW.float`.
        public func hyphensNone(_ active: Bool = true) -> some View {
            transformEnvironment(\.twParagraphFormatting.hyphenation) { value in
                if active { value = TW.ParagraphHyphenation.none }
            }
        }

        /// Justifies paragraphs rendered by `TW.columns` and `TW.float`.
        public func textJustify(_ active: Bool = true) -> some View {
            environment(\.twParagraphFormatting.justify, active)
        }

        /// Indents the first line of paragraphs rendered by `TW.columns` and `TW.float`.
        public func indent(_ value: Double) -> some View {
            let length = TW.signedSpacing(value)
            precondition(length.isFinite, "Text indent exceeds the native numeric range")
            return environment(\.twParagraphFormatting.indent, .points(length))
        }

        /// Indents the first line of paragraphs rendered by `TW.columns` and `TW.float` in em units.
        public func indentEm(_ value: Double) -> some View {
            precondition(value.isFinite, "Text indent must be finite")
            return environment(\.twParagraphFormatting.indent, .em(CGFloat(value)))
        }
    }

    private func twParagraphIndentPoints(
        _ indent: TWParagraphIndent, in source: NSAttributedString, at location: Int
    ) -> CGFloat {
        switch indent {
        case .points(let points):
            return points
        case .em(let factor):
            let fontSize: CGFloat
            if location < source.length,
                let font = source.attribute(.font, at: location, effectiveRange: nil) as? TWNativeParagraphFont
            {
                fontSize = font.pointSize
            } else {
                #if os(macOS)
                    fontSize = NSFont.systemFontSize
                #else
                    fontSize = UIFont.preferredFont(forTextStyle: .body).pointSize
                #endif
            }
            return factor * fontSize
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
                let firstLine = paragraph.headIndent + twParagraphIndentPoints(indent, in: source, at: range.location)
                precondition(firstLine.isFinite, "Text indent exceeds the native numeric range")
                paragraph.firstLineHeadIndent = firstLine
            }
            result.addAttribute(.paragraphStyle, value: paragraph.copy() as! NSParagraphStyle, range: range)
        }
        return NSAttributedString(attributedString: result)
    }
#endif
