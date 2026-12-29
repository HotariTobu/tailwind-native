import CoreText
import SwiftUI

struct TWPreflightModifier: ViewModifier {
    @Environment(\.font) private var inheritedFont
    @Environment(\.lineHeight) private var inheritedLineHeight
    @Environment(\.fontResolutionContext) private var fontContext
    @ScaledMetric(relativeTo: .body) private var baseSize = TW.TextSize.base.rawValue
    func body(content: Content) -> some View {
        let font = inheritedFont ?? .system(size: baseSize)
        let height = inheritedLineHeight ?? .exact(points: CTFontGetSize(font.resolve(in: fontContext).ctFont) * 1.5)
        let reset = content.buttonStyle(.plain).textFieldStyle(.plain).font(font).lineHeight(height)
            .listStyle(.plain)
            .listRowInsets(.all, 0)
            .environment(\.defaultMinListRowHeight, 0)
            .environment(\.defaultMinListHeaderHeight, 0)
        #if os(iOS) || os(visionOS)
            reset.scrollContentBackground(.hidden)
                .textEditorStyle(TWUIKitPreflightTextEditorStyle())
                .groupBoxStyle(TWPreflightGroupBoxStyle())
                #if os(iOS)
                    .background(TWNativePreflightRowBackground())
                #endif
                .listRowSeparator(.hidden)
                .listSectionSeparator(.hidden)
                .listRowSpacing(0)
                .listSectionSpacing(0)
                .listSectionMargins(.all, 0)
        #elseif os(macOS)
            reset.scrollContentBackground(.hidden)
                .textEditorStyle(TWPreflightTextEditorStyle())
                .groupBoxStyle(TWPreflightGroupBoxStyle())
                .datePickerStyle(TWPreflightDatePickerStyle())
                .listRowSeparator(.hidden)
                .listSectionSeparator(.hidden)
        #elseif os(watchOS)
            reset.scrollContentBackground(.hidden)
                .listSectionSpacing(0)
        #else
            reset
        #endif
    }
}
