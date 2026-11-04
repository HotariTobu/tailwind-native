import SwiftUI
import Testing
@testable import swiftui

#if os(macOS)
import AppKit
import Combine

@MainActor private final class RoundedTransitionState: ObservableObject {
    @Published var enabled = false
}
private struct RoundedTransitionScene: View {
    @ObservedObject var state: RoundedTransitionState
    let custom: Bool
    let gate: ShapeAnimationGate
    var body: some View {
        let base = Color.black.frame(width: 40, height: 40)
        Group {
            if custom { base.rounded(state.enabled ? 20.0 : 0.0) }
            else { base.rounded(state.enabled ? .full : .none) }
        }.padding(40).background(.white)
            .animation(Animation(HalfwayShapeAnimation(gate: gate)), value: state.enabled)
    }
}

private struct CornerReferenceShape: Shape {
    let radii: [CGFloat]
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(topLeadingRadius: radii[0], bottomLeadingRadius: radii[3],
            bottomTrailingRadius: radii[2], topTrailingRadius: radii[1], style: .circular).path(in: rect)
    }
}

@MainActor struct RoundedShapeTests {
    @Test func shadowSpreadUsesTheResolvedCornerRadius() throws {
        for inset in [false, true] {
            for spread in [-4.0, 4.0, 20.0] {
                let layers = [TW.ShadowLayer(x: 0, y: 0, blur: 0, spread: spread, opacity: 1)]
                func image(_ radius: TW.Radius) throws -> CGImage {
                    let base = Color.clear.frame(width: 40, height: 20)
                    let view = inset
                        ? AnyView(base.insetShadow(layers: layers, radius: radius))
                        : AnyView(base.shadow(layers: layers, radius: radius))
                    return try renderedImage(view.padding(30).background(.white))
                }
                let actual = try image(TW.Radius(1000))
                let expected = try image(TW.Radius(10))
                #expect(try #require(actual.dataProvider?.data) as Data == #require(expected.dataProvider?.data) as Data,
                    "inset \(inset), spread \(spread)")
            }
        }
    }

    @Test func cornerOverflowUsesOneScaleFactorForAllFourCorners() throws {
        let cases: [(CGSize, [TW.Radius], [CGFloat])] = [
            (CGSize(width: 40, height: 10), [.xxxl, .md, .none, .none], [10, 2.5, 0, 0]),
            (CGSize(width: 20, height: 100), [.xxl, .none, .none, .xxl], [16, 0, 0, 16]),
            (CGSize(width: 40, height: 20), [.x4l, .lg, .md, .sm], [160.0/9, 40.0/9, 10.0/3, 20.0/9]),
            (CGSize(width: 40, height: 20), [.full, .xxl, .lg, .sm], [20, 0, 0, 0]),
            (CGSize(width: 20, height: 100), [.full, .none, .xl, .full], [20, 0, 0, 20]),
            (CGSize(width: 100, height: 20), [.full, .full, .full, .full], [10, 10, 10, 10]),
            (CGSize(width: 40, height: 20), [TW.Radius(3.5), .lg, TW.Radius(27.5), .sm],
                [140.0/71, 320.0/71, 1100.0/71, 160.0/71]),
            (CGSize(width: 40, height: 20), Array(repeating: TW.Radius(Double.greatestFiniteMagnitude), count: 4),
                [10, 10, 10, 10])
        ]
        for (size, corners, radii) in cases {
            for direction in [LayoutDirection.leftToRight, .rightToLeft] {
                for logical in [false, true] {
                    let shape = logical
                        ? TW.logicalRoundedShape(topStart: corners[0], topEnd: corners[1], bottomEnd: corners[2], bottomStart: corners[3])
                        : TW.roundedShape(topLeft: corners[0], topRight: corners[1], bottomRight: corners[2], bottomLeft: corners[3])
                    let expected = logical && direction == .rightToLeft ? [radii[1], radii[0], radii[3], radii[2]] : radii
                    let base = Color.black.frame(width: size.width, height: size.height)
                    let actual = try renderedImage(base.clipShape(shape).background(.white).environment(\.layoutDirection, direction))
                    let reference = try renderedImage(base.clipShape(CornerReferenceShape(radii: expected))
                        .background(.white).environment(\.layoutDirection, direction))
                    #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data,
                        "size \(size), corners \(corners), logical \(logical), direction \(direction)")
                }
            }
        }
    }

    @Test func uniformAndCustomRadiiUseNativeCircularCorners() throws {
        for size in [CGSize(width: 40, height: 20), CGSize(width: 40, height: 40), CGSize(width: 100, height: 60)] {
            let base = Color.black.frame(width: size.width, height: size.height)
            let cases = TW.Radius.presets.map { radius in
                (AnyView(base.rounded(radius)), radius == .full ? min(size.width, size.height) / 2 : CGFloat(radius.rawValue))
            } + [0.0, 3.5, 12.0, 30.0].map { (AnyView(base.rounded($0)), CGFloat($0)) }
            for direction in [LayoutDirection.leftToRight, .rightToLeft] {
                for (view, radius) in cases {
                    let actual = try renderedImage(view.background(.white).environment(\.layoutDirection, direction))
                    let reference = try renderedImage(base.clipShape(RoundedRectangle(cornerRadius: radius, style: .circular))
                        .background(.white).environment(\.layoutDirection, direction))
                    #expect(actual.width == reference.width && actual.height == reference.height)
                    #expect(try #require(actual.dataProvider?.data) as Data == #require(reference.dataProvider?.data) as Data,
                        "size \(size), radius \(radius), direction \(direction)")
                }
            }
        }
    }

    @Test func tokenAndCustomRadiiInterpolateOnTheNativeView() async throws {
        _ = NSApplication.shared
        for custom in [false, true] {
            let state = RoundedTransitionState()
            let gate = ShapeAnimationGate()
            let host = NSHostingView(rootView: RoundedTransitionScene(state: state, custom: custom, gate: gate))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 120),
                styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            defer { gate.release(); window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
            func samples() throws -> (CGFloat, CGFloat) {
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
                func green(_ x: CGFloat, _ y: CGFloat) throws -> CGFloat {
                    try #require(bitmap.colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.sRGB)).greenComponent
                }
                #expect(try green(60.5, 60.5) < 0.01)
                return try (green(43.5, 43.5), green(40.5, 40.5))
            }
            let initial = try samples()
            #expect(initial.0 < 0.01 && initial.1 < 0.01)
            state.enabled = true
            var halfway = false
            for _ in 0..<30 {
                try await Task.sleep(for: .milliseconds(20))
                let value = try samples()
                if value.0 < 0.01 && value.1 > 0.99 { halfway = true; break }
            }
            #expect(halfway, "custom \(custom): the corner must pass through radius 10 before radius 20")
            gate.release()
            var reachedFinal = false
            for _ in 0..<30 {
                try await Task.sleep(for: .milliseconds(20))
                let final = try samples()
                if final.0 > 0.99 && final.1 > 0.99 { reachedFinal = true; break }
            }
            #expect(reachedFinal, "custom \(custom): the corner must finish after releasing its intermediate frame")
        }
    }
}
#endif
