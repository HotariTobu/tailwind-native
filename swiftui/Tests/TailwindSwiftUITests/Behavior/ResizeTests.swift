import SwiftUI
import Testing

@testable import TailwindSwiftUI

@Suite
struct ResizeTests {
    @Test
    func resizeAxisFlagsMatchModes() {
        #expect(!TW.Resize.none.horizontal)
        #expect(!TW.Resize.none.vertical)

        #expect(TW.Resize.both.horizontal)
        #expect(TW.Resize.both.vertical)

        #expect(TW.Resize.x.horizontal)
        #expect(!TW.Resize.x.vertical)

        #expect(!TW.Resize.y.horizontal)
        #expect(TW.Resize.y.vertical)

        #expect(TW.Resize.inline.horizontal)
        #expect(!TW.Resize.inline.vertical)

        #expect(!TW.Resize.block.horizontal)
        #expect(TW.Resize.block.vertical)
    }

    #if os(macOS)
        @Test
        @MainActor
        func resizeBothPreservesAuthoredInitialLayoutWithinBounds() {
            var measuredSize: CGSize = .zero

            let view = Color.blue
                .w(40)
                .h(20)
                .resize(.both, minSize: CGSize(width: 120, height: 60), maxSize: CGSize(width: 300, height: 180))
                .onGeometryChange(for: CGSize.self) {
                    $0.size
                } action: {
                    measuredSize = $0
                }
                .frame(width: 400, height: 300, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 400, height: 300))

            #expect(abs(measuredSize.width - 160) < 1)
            #expect(abs(measuredSize.height - 80) < 1)
        }

        @Test
        @MainActor
        func resizeModesHostCleanlyWithMinAndMaxSize() {
            var xSize: CGSize = .zero
            var ySize: CGSize = .zero
            var noneSize: CGSize = .zero

            let view = VStack(alignment: .leading, spacing: 8) {
                Color.red
                    .w(30)
                    .h(12)
                    .resize(.x, minSize: CGSize(width: 80, height: 40), maxSize: CGSize(width: 240, height: 120))
                    .onGeometryChange(for: CGSize.self) {
                        $0.size
                    } action: {
                        xSize = $0
                    }

                Color.green
                    .w(30)
                    .h(12)
                    .resize(.y, minSize: CGSize(width: 80, height: 40), maxSize: CGSize(width: 240, height: 120))
                    .onGeometryChange(for: CGSize.self) {
                        $0.size
                    } action: {
                        ySize = $0
                    }

                Color.gray
                    .w(30)
                    .h(12)
                    .resize(.none)
                    .onGeometryChange(for: CGSize.self) {
                        $0.size
                    } action: {
                        noneSize = $0
                    }
            }
            .frame(width: 400, height: 300, alignment: .topLeading)

            _ = hostAndMeasure(view, size: CGSize(width: 400, height: 300))

            #expect(abs(xSize.width - 120) < 1)
            #expect(abs(xSize.height - 48) < 1)
            #expect(abs(ySize.width - 120) < 1)
            #expect(abs(ySize.height - 48) < 1)
            #expect(abs(noneSize.width - 120) < 1)
            #expect(abs(noneSize.height - 48) < 1)
        }
    #endif
}
