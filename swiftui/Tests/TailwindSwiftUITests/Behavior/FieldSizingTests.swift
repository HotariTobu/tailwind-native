import SwiftUI
import TailwindSwiftUI
import Testing

@Suite
struct FieldSizingTests {
    #if os(macOS)
    @Test
    @MainActor
    func fieldSizingContentExpandsWidthForLongerText() {
        var shortWidth: CGFloat = 0
        var longWidth: CGFloat = 0

        let view = VStack(alignment: .leading, spacing: 12) {
            TextField("", text: .constant("Hi"))
                .textFieldStyle(.roundedBorder)
                .fieldSizingContent()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { shortWidth = $0 }

            TextField("", text: .constant("Field Sizing Content Auto-Expands"))
                .textFieldStyle(.roundedBorder)
                .fieldSizingContent()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { longWidth = $0 }
        }
        .frame(width: 600, height: 200, alignment: .topLeading)

        _ = hostAndMeasure(view, size: CGSize(width: 600, height: 200))

        #expect(shortWidth > 0)
        #expect(longWidth > shortWidth + 80)
    }

    @Test
    @MainActor
    func fieldSizingFixedKeepsConsistentWidthAcrossTextLengths() {
        var shortFixedWidth: CGFloat = 0
        var longFixedWidth: CGFloat = 0

        let view = VStack(alignment: .leading, spacing: 12) {
            TextField("", text: .constant("Hi"))
                .textFieldStyle(.roundedBorder)
                .fieldSizingFixed()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { shortFixedWidth = $0 }

            TextField("", text: .constant("Field Sizing Content Auto-Expands"))
                .textFieldStyle(.roundedBorder)
                .fieldSizingFixed()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { longFixedWidth = $0 }
        }
        .frame(width: 400, height: 200, alignment: .topLeading)

        _ = hostAndMeasure(view, size: CGSize(width: 400, height: 200))

        #expect(shortFixedWidth > 0)
        #expect(abs(longFixedWidth - shortFixedWidth) < 1)
    }
    #endif
}
