import SwiftUI
import Testing

@testable import TailwindSwiftUI

#if os(macOS)
    @Suite
    struct ForEachSizingTests {
        @Test
        @MainActor
        func forEachFractionalWidthsInFlexResolveDistinctItemFrames() {
            let items = ["a", "b", "c", "d"]
            var frames: [String: CGRect] = [:]

            let view = TWFlex(direction: .row, wrap: .wrap) {
                ForEach(items, id: \.self) { item in
                    Color.blue
                        .h(6)
                        .wFraction(0.5)
                        .background(
                            GeometryReader { proxy in
                                let _ = { frames[item] = proxy.frame(in: .named("flex-root")) }()
                                Color.clear
                            }
                        )
                }
            }
            .coordinateSpace(name: "flex-root")
            .frame(width: 200, height: 100)

            let _ = hostAndMeasure(view, size: CGSize(width: 200, height: 100))

            #expect(frames.count == 4)
            for item in items {
                let rect = frames[item] ?? .zero
                #expect(abs(rect.width - 100) < 1.0)
                #expect(abs(rect.height - 24) < 1.0)
            }
            #expect(abs((frames["a"]?.minX ?? -1) - 0) < 1.0)
            #expect(abs((frames["b"]?.minX ?? -1) - 100) < 1.0)
            #expect(abs((frames["c"]?.minY ?? -1) - 24) < 1.0)
            #expect(abs((frames["d"]?.minX ?? -1) - 100) < 1.0)
        }

        @Test
        @MainActor
        func forEachFractionalWidthsInGridResolvePerCellWidths() {
            let items = [0, 1, 2]
            var widths: [Int: CGFloat] = [:]

            let view = TWGridLayout(columns: [.fr(1), .fr(1), .fr(1)], gap: 0) {
                ForEach(items, id: \.self) { index in
                    Color.green
                        .h(5)
                        .wFraction(0.5)
                        .background(
                            GeometryReader { proxy in
                                let _ = { widths[index] = proxy.size.width }()
                                Color.clear
                            }
                        )
                }
            }
            .frame(width: 300, height: 60)

            let _ = hostAndMeasure(view, size: CGSize(width: 300, height: 60))

            #expect(widths.count == 3)
            for index in items {
                #expect(abs((widths[index] ?? 0) - 50) < 1.0)
            }
        }
    }
#endif
