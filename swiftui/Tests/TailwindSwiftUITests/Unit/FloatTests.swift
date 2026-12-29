import SwiftUI
import TailwindSwiftUI
import Testing

@Suite
struct FloatTests {
    #if os(macOS)
    @Test
    @MainActor
    func floatWithLeftRightAndClearBothLaysOutAndIncreasesHeight() {
        let paragraph = NSAttributedString(
            string: "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat."
        )

        var heightWithoutClear: CGFloat = 0
        var widthWithoutClear: CGFloat = 0
        let withoutClearView = TW.float(paragraph) {
            Color.blue
                .frame(width: 80, height: 80)
                .floatLeft()
            Color.green
                .frame(width: 60, height: 100)
                .floatRight()
        }
        .frame(width: 320, alignment: .topLeading)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            widthWithoutClear = size.width
            heightWithoutClear = size.height
        }

        _ = hostAndMeasure(
            VStack(alignment: .leading, spacing: 0) {
                withoutClearView
                Spacer(minLength: 0)
            }.frame(width: 320, height: 600, alignment: .topLeading),
            size: CGSize(width: 320, height: 600)
        )

        var heightWithClear: CGFloat = 0
        var widthWithClear: CGFloat = 0
        let withClearView = TW.float(paragraph) {
            Color.blue
                .frame(width: 80, height: 80)
                .floatLeft()
            Color.green
                .frame(width: 60, height: 100)
                .floatRight()
            Color.orange
                .frame(width: 140, height: 48)
                .clearBoth()
        }
        .frame(width: 320, alignment: .topLeading)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            widthWithClear = size.width
            heightWithClear = size.height
        }

        _ = hostAndMeasure(
            VStack(alignment: .leading, spacing: 0) {
                withClearView
                Spacer(minLength: 0)
            }.frame(width: 320, height: 600, alignment: .topLeading),
            size: CGSize(width: 320, height: 600)
        )

        #expect(widthWithoutClear == 320)
        #expect(heightWithoutClear >= 100)
        #expect(widthWithClear == 320)
        #expect(heightWithClear >= 148)
        #expect(heightWithClear > heightWithoutClear)
    }
    #endif
}
