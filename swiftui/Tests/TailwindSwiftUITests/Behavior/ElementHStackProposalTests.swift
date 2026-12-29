import SwiftUI
import TailwindSwiftUI
import Testing

@Suite
struct ElementHStackProposalTests {
    #if os(macOS)
        private struct ChildMeasurement: Equatable {
            var textSize: CGSize = .zero
            var itemFrame: CGRect = .zero
        }

        @MainActor
        private func measureSpaceX(wrapped: Bool, direction: LayoutDirection) -> [ChildMeasurement] {
            let labels = ["Alpha", "Bravo", "Charlie"]
            var results = Array(repeating: ChildMeasurement(), count: labels.count)

            let stack = HStack(spacing: 0) {
                ForEach(Array(labels.enumerated()), id: \.offset) { idx, label in
                    Text(label)
                        .font(.system(size: 14))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.15))
                        .onGeometryChange(for: CGSize.self) {
                            $0.size
                        } action: { size in
                            results[idx].textSize = size
                        }
                        .spaceX(4, index: idx, count: labels.count)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .named("container"))
                        } action: { rect in
                            results[idx].itemFrame = rect
                        }
                }
            }

            let root = Group {
                if wrapped {
                    stack
                        .p(2)
                        .bg(TW.Palette.white)
                        .border(TW.Palette.slate300, width: 1)
                } else {
                    stack
                }
            }
            .coordinateSpace(name: "container")
            .environment(\.layoutDirection, direction)
            .frame(width: 480, height: 120, alignment: .topLeading)

            _ = hostAndMeasure(root, size: CGSize(width: 480, height: 120))
            return results
        }

        @MainActor
        private func measureDivideX(wrapped: Bool, direction: LayoutDirection) -> [ChildMeasurement] {
            let labels = ["Item One", "Item Two", "Item Three"]
            var results = Array(repeating: ChildMeasurement(), count: labels.count)

            let stack = HStack(spacing: 0) {
                ForEach(Array(labels.enumerated()), id: \.offset) { idx, label in
                    Text(label)
                        .font(.system(size: 14))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .onGeometryChange(for: CGSize.self) {
                            $0.size
                        } action: { size in
                            results[idx].textSize = size
                        }
                        .divideX(TW.Palette.slate300, index: idx, count: labels.count, width: 2)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .named("container"))
                        } action: { rect in
                            results[idx].itemFrame = rect
                        }
                }
            }

            let root = Group {
                if wrapped {
                    stack
                        .p(2)
                        .bg(TW.Palette.white)
                        .border(TW.Palette.slate300, width: 1)
                } else {
                    stack
                }
            }
            .coordinateSpace(name: "container")
            .environment(\.layoutDirection, direction)
            .frame(width: 480, height: 120, alignment: .topLeading)

            _ = hostAndMeasure(root, size: CGSize(width: 480, height: 120))
            return results
        }

        @MainActor
        private func measurePlainEdgeInsets(wrapped: Bool, direction: LayoutDirection) -> [ChildMeasurement] {
            let labels = ["First", "Second", "Third"]
            var results = Array(repeating: ChildMeasurement(), count: labels.count)

            let stack = HStack(spacing: 0) {
                ForEach(Array(labels.enumerated()), id: \.offset) { idx, label in
                    Text(label)
                        .font(.system(size: 14))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.15))
                        .onGeometryChange(for: CGSize.self) {
                            $0.size
                        } action: { size in
                            results[idx].textSize = size
                        }
                        .padding(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: idx < labels.count - 1 ? 16 : 0))
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .named("container"))
                        } action: { rect in
                            results[idx].itemFrame = rect
                        }
                }
            }

            let root = Group {
                if wrapped {
                    stack
                        .p(2)
                        .bg(TW.Palette.white)
                        .border(TW.Palette.slate300, width: 1)
                } else {
                    stack
                }
            }
            .coordinateSpace(name: "container")
            .environment(\.layoutDirection, direction)
            .frame(width: 480, height: 120, alignment: .topLeading)

            _ = hostAndMeasure(root, size: CGSize(width: 480, height: 120))
            return results
        }

        @MainActor
        private func assertCleanHStackLayout(
            wrapped: [ChildMeasurement],
            baseline: [ChildMeasurement],
            direction: LayoutDirection
        ) {
            #expect(wrapped.count == baseline.count)
            for idx in wrapped.indices {
                #expect(wrapped[idx].textSize.width > 0)
                #expect(wrapped[idx].textSize.height > 0)
                // No clipping or narrowing of text items compared to unwrapped HStack.
                #expect(abs(wrapped[idx].textSize.width - baseline[idx].textSize.width) < 1.0)
                // No unexpected wrapping onto 2 lines.
                #expect(abs(wrapped[idx].textSize.height - baseline[idx].textSize.height) < 1.0)
                #expect(abs(wrapped[idx].itemFrame.width - baseline[idx].itemFrame.width) < 1.0)
                #expect(abs(wrapped[idx].itemFrame.height - baseline[idx].itemFrame.height) < 1.0)
            }
            // Adjacent children must not overlap.
            let ordered = wrapped.map(\.itemFrame).sorted { $0.minX < $1.minX }
            for idx in 0..<(ordered.count - 1) {
                #expect(ordered[idx].maxX <= ordered[idx + 1].minX + 0.5)
            }
            // Verify visual order matches layout direction.
            if direction == .leftToRight {
                #expect(wrapped[0].itemFrame.minX < wrapped[1].itemFrame.minX)
                #expect(wrapped[1].itemFrame.minX < wrapped[2].itemFrame.minX)
            } else {
                #expect(wrapped[0].itemFrame.minX > wrapped[1].itemFrame.minX)
                #expect(wrapped[1].itemFrame.minX > wrapped[2].itemFrame.minX)
            }
        }

        @Test
        @MainActor
        func wrappedHStackWithSpaceXRendersWithoutClippingOrWrappingInLTRAndRTL() {
            for direction in [LayoutDirection.leftToRight, LayoutDirection.rightToLeft] {
                let baseline = measureSpaceX(wrapped: false, direction: direction)
                let wrapped = measureSpaceX(wrapped: true, direction: direction)
                assertCleanHStackLayout(wrapped: wrapped, baseline: baseline, direction: direction)
            }
        }

        @Test
        @MainActor
        func wrappedHStackWithDivideXRendersWithoutClippingOrWrappingInLTRAndRTL() {
            for direction in [LayoutDirection.leftToRight, LayoutDirection.rightToLeft] {
                let baseline = measureDivideX(wrapped: false, direction: direction)
                let wrapped = measureDivideX(wrapped: true, direction: direction)
                assertCleanHStackLayout(wrapped: wrapped, baseline: baseline, direction: direction)
            }
        }

        @Test
        @MainActor
        func wrappedHStackWithPlainEdgeInsetsRendersWithoutClippingOrWrappingInLTRAndRTL() {
            for direction in [LayoutDirection.leftToRight, LayoutDirection.rightToLeft] {
                let baseline = measurePlainEdgeInsets(wrapped: false, direction: direction)
                let wrapped = measurePlainEdgeInsets(wrapped: true, direction: direction)
                assertCleanHStackLayout(wrapped: wrapped, baseline: baseline, direction: direction)
            }
        }
    #endif
}
