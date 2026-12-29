import Foundation
import SwiftUI

private func twCapitalized(_ text: String, locale: Locale) -> String {
    let title = text.capitalized(with: locale) as NSString
    var position = 0
    var result = ""
    for character in text {
        let original = String(character)
        let remaining = NSRange(location: position, length: title.length - position)
        var range = title.range(of: original, options: [.caseInsensitive, .anchored], range: remaining, locale: locale)
        if range.location == NSNotFound {
            // Localized casing may add or remove combining marks, as in Lithuanian.
            for candidate in [
                original.lowercased(with: locale), original.uppercased(with: locale),
                original.capitalized(with: locale),
            ] {
                range = title.range(
                    of: candidate, options: [.caseInsensitive, .anchored], range: remaining, locale: locale)
                if range.location != NSNotFound { break }
            }
        }
        guard range.location != NSNotFound else { return text }
        let mapped = title.substring(with: range)
        // Retain the native title mappings, including expansions, without
        // lowercasing the remaining characters of each word.
        let capital = mapped.unicodeScalars.contains {
            $0.properties.generalCategory == .uppercaseLetter || $0.properties.generalCategory == .titlecaseLetter
        }
        result += capital ? mapped : original
        position = NSMaxRange(range)
    }
    return position == title.length ? result : text
}

private struct TWCapitalizedStyle: FormatStyle {
    var active: Bool
    var formattingLocale = Locale.current

    func locale(_ value: Locale) -> Self {
        var result = self
        result.formattingLocale = value
        return result
    }

    func format(_ value: String) -> String {
        active ? twCapitalized(value, locale: formattingLocale) : value
    }
}

extension TW {
    /// A native Text that titlecases word beginnings without lowercasing their remaining characters.
    @MainActor public static func capitalize(_ text: String, _ active: Bool = true) -> some View {
        Text(text, format: TWCapitalizedStyle(active: active))
            .transformEnvironment(\.textCase) { if active { $0 = nil } }
    }
}
