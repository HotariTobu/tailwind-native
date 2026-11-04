import SwiftUI
import CoreText

private struct TWExplicitTextColorKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}
extension EnvironmentValues {
    var twExplicitTextColor: Color? {
        get { self[TWExplicitTextColorKey.self] }
        set { self[TWExplicitTextColorKey.self] = newValue }
    }
}

struct TWPreflightModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.font) private var inheritedFont
    @Environment(\.lineHeight) private var inheritedLineHeight
    @Environment(\.fontResolutionContext) private var fontContext
    @Environment(\.twExplicitTextColor) private var explicitColor
    @ScaledMetric(relativeTo: .body) private var baseSize = TW.TextSize.base.rawValue
    func body(content: Content) -> some View {
        let font = inheritedFont ?? .system(size: baseSize)
        let height = inheritedLineHeight ?? .exact(points: CTFontGetSize(font.resolve(in: fontContext).ctFont) * 1.5)
        let foreground = explicitColor ?? (scheme == .dark ? TW.Palette.white : TW.Palette.black)
        let reset = content.buttonStyle(.plain).textFieldStyle(.plain).font(font).lineHeight(height)
            .foregroundStyle(foreground).scrollContentBackground(.hidden)
            .listRowInsets(.all, 0)
            .environment(\.defaultMinListRowHeight, 0)
            .environment(\.defaultMinListHeaderHeight, 0)
        #if os(iOS) || os(macOS) || os(visionOS)
        reset.textEditorStyle(.plain)
        #else
        reset
        #endif
    }
}
