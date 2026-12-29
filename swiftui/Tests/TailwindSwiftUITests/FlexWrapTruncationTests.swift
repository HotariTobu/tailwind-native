import SwiftUI
import TailwindSwiftUI
import Testing

private struct IdealSizeCollector: Layout {
    let record: @MainActor ([CGSize]) -> Void
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        MainActor.assumeIsolated { record(sizes) }
        return CGSize(width: proposal.width ?? 320, height: proposal.height ?? 100)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for sub in subviews {
            sub.place(at: bounds.origin, proposal: .unspecified)
        }
    }
}

private struct PlacedGeometryProbe: Layout {
    let index: Int
    let record: @MainActor (Int, ProposedViewSize, CGRect) -> Void
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(proposal) ?? .zero
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        MainActor.assumeIsolated { record(index, proposal, bounds) }
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: proposal)
    }
}

@Suite
struct FlexWrapTruncationTests {
    @Test
    @MainActor
    func wrappedMultiWordTagChipsReceiveFullIntrinsicWidthAcrossScales() async throws {
        let tags = ["SwiftUI", "Jetpack Compose", "Cloudsmith", "Visual Parity", "Grid", "Backdrop", "Group/Peer"]
        let containerWidth: CGFloat = 320

        for scale in [1.0, 2.0, 3.0] {
            var idealSizes: [CGSize] = []
            let idealView = IdealSizeCollector(record: { idealSizes = $0 }) {
                ForEach(tags, id: \.self) { tag in
                    Text(tag)
                        .text(.xs)
                        .font(TW.Weight.medium)
                        .text(TW.Palette.indigo700)
                        .px(2.5).py(1)
                        .bg(TW.Palette.indigo50)
                        .rounded(.md)
                }
            }
            let idealRenderer = ImageRenderer(content: idealView.frame(width: 400, height: 100))
            idealRenderer.scale = scale
            _ = idealRenderer.cgImage
            #expect(idealSizes.count == tags.count)

            for justify in [TW.Justify.start, .center, .between] {
                var placedFrames: [Int: CGRect] = [:]
                var proposedWidths: [Int: CGFloat] = [:]
                let flexView = TWFlex(direction: .row, wrap: .wrap, gap: 2, justify: justify) {
                    ForEach(Array(tags.enumerated()), id: \.offset) { idx, tag in
                        PlacedGeometryProbe(index: idx, record: { i, proposal, frame in
                            if let w = proposal.width { proposedWidths[i] = w }
                            placedFrames[i] = frame
                        }) {
                            Text(tag)
                                .text(.xs)
                                .font(TW.Weight.medium)
                                .text(TW.Palette.indigo700)
                                .px(2.5).py(1)
                                .bg(TW.Palette.indigo50)
                                .rounded(.md)
                        }
                    }
                }
                .frame(width: containerWidth, alignment: .topLeading)

                let renderer = ImageRenderer(content: flexView)
                renderer.scale = scale
                _ = renderer.cgImage

                var distinctRows = Set<Int>()
                for i in tags.indices {
                    let ideal = idealSizes[i]
                    let proposed = try #require(proposedWidths[i], "Missing proposed width for \(tags[i]) at scale \(scale)")
                    let frame = try #require(placedFrames[i], "Missing placed frame for \(tags[i]) at scale \(scale)")
                    #expect(proposed >= ideal.width, "Tag '\(tags[i])' proposed \(proposed) < ideal \(ideal.width) at scale \(scale) justify \(justify)")
                    #expect(frame.width >= ideal.width, "Tag '\(tags[i])' placed \(frame.width) < ideal \(ideal.width) at scale \(scale) justify \(justify)")
                    #expect(frame.height == ideal.height, "Tag '\(tags[i])' height \(frame.height) != single-line \(ideal.height) at scale \(scale)")
                    #expect(frame.maxX <= containerWidth + 0.5, "Tag '\(tags[i])' overflowed container width at scale \(scale)")
                    distinctRows.insert(Int(frame.minY.rounded()))
                }
                #expect(distinctRows.count >= 2, "Expected chips to wrap across multiple rows at width \(containerWidth)")
            }
        }
    }
}
