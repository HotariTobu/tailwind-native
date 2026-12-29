import SwiftUI

/// Ordered transforms for one element, with native modifiers delimiting the chain.
public struct TWTransform3D: ViewModifier {
    var operations: [TWTransform3DOperation]
    public func body(content: Content) -> some View {
        Group(subviews: content) { subviews in
            ForEach(subviews) { original in
                original.modifier(TWTransform3DModifier(operations: operations))
            }
        }
    }
}

extension ModifiedContent where Content: View, Modifier == TWTransform3D {
    public func rotate3D(
        x: Double = 0, y: Double = 0, z: Double = 0, perspective: Double? = nil,
        origin: UnitPoint = .center, backface: TW.Backface = .visible
    ) -> ModifiedContent<Content, TWTransform3D> {
        appending(
            TWTransform3DOperation(x: x, y: y, z: z, perspective: perspective, origin: origin, backface: backface))
    }
    public func rotateX(
        _ degrees: Double, perspective: Double? = nil, origin: UnitPoint = .center, backface: TW.Backface = .visible
    ) -> ModifiedContent<Content, TWTransform3D> {
        rotate3D(x: degrees, perspective: perspective, origin: origin, backface: backface)
    }
    public func rotateY(
        _ degrees: Double, perspective: Double? = nil, origin: UnitPoint = .center, backface: TW.Backface = .visible
    ) -> ModifiedContent<Content, TWTransform3D> {
        rotate3D(y: degrees, perspective: perspective, origin: origin, backface: backface)
    }
    public func rotateZ(_ degrees: Double, origin: UnitPoint = .center) -> ModifiedContent<Content, TWTransform3D> {
        appending(TWTransform3DOperation(z: degrees, perspective: nil, origin: origin))
    }
    public func translateZ(_ value: Double, perspective: Double? = nil, origin: UnitPoint = .center) -> ModifiedContent<
        Content, TWTransform3D
    > {
        appending(TWTransform3DOperation(depth: TW.signedSpacing(value), perspective: perspective, origin: origin))
    }
    private func appending(_ operation: TWTransform3DOperation) -> ModifiedContent<Content, TWTransform3D> {
        content.modifier(TWTransform3D(operations: modifier.operations + [operation]))
    }
}

struct TWTransform3DOperation: Sendable {
    var x: Double = 0, y: Double = 0, z: Double = 0, depth: Double = 0, inverseDistance: Double = 0
    let origin: UnitPoint
    var backface: TW.Backface?
    init(
        x: Double = 0, y: Double = 0, z: Double = 0, depth: Double = 0, perspective: Double?, origin: UnitPoint,
        backface: TW.Backface? = nil
    ) {
        self.x = TW.finite(x)
        self.y = TW.finite(y)
        self.z = TW.finite(z)
        self.depth = TW.finite(depth)
        if let perspective {
            precondition(perspective.isFinite && perspective > 0, "Perspective distance must be finite and positive")
        }
        precondition(origin.x.isFinite && origin.y.isFinite, "Transform origin must be finite")
        inverseDistance = perspective.map { 1 / $0 } ?? 0
        self.origin = origin
        self.backface = backface
    }
    func matrix(size: CGSize) -> TWTransformMatrix4 {
        let ax = x.truncatingRemainder(dividingBy: 360) * .pi / 180
        let ay = y.truncatingRemainder(dividingBy: 360) * .pi / 180
        let az = z.truncatingRemainder(dividingBy: 360) * .pi / 180
        let cx = cos(ax)
        let sx = sin(ax)
        let cy = cos(ay)
        let sy = sin(ay)
        let cz = cos(az)
        let sz = sin(az)
        let rotation = TWTransformMatrix4([
            cy * cz, -cy * sz, sy, 0,
            cx * sz + sx * sy * cz, cx * cz - sx * sy * sz, -sx * cy, 0,
            sx * sz - cx * sy * cz, sx * cz + cx * sy * sz, cx * cy, 0,
            0, 0, 0, 1,
        ])
        var camera = TWTransformMatrix4.identity
        camera.values[14] = -inverseDistance
        let ox = Double(size.width * origin.x)
        let oy = Double(size.height * origin.y)
        return .translation(ox, oy, 0) * camera * rotation * .translation(0, 0, depth) * .translation(-ox, -oy, 0)
    }
}

struct TWTransformMatrix4: Sendable {
    var values: [Double]
    init(_ values: [Double]) { self.values = values }
    static let identity = Self([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])
    static func translation(_ x: Double, _ y: Double, _ z: Double) -> Self {
        var result = identity
        result.values[3] = x
        result.values[7] = y
        result.values[11] = z
        return result
    }
    static func * (lhs: Self, rhs: Self) -> Self {
        Self(
            (0..<16).map { index in
                (0..<4).reduce(0) { $0 + lhs.values[(index / 4) * 4 + $1] * rhs.values[$1 * 4 + index % 4] }
            })
    }
    var projection: ProjectionTransform {
        let m = values
        // Constant positive W is affine. Normalize only the final plane so
        // SwiftUI uses its affine renderer; retain the full ordered 4×4 matrix.
        let affine =
            m[12] == 0 && m[13] == 0 && m[15].isFinite && m[15] > 0
            && [m[0], m[1], m[3], m[4], m[5], m[7]].allSatisfy { ($0 / m[15]).isFinite }
        let divisor = affine ? m[15] : 1
        var result = ProjectionTransform()
        result.m11 = m[0] / divisor
        result.m21 = m[1] / divisor
        result.m31 = m[3] / divisor
        result.m12 = m[4] / divisor
        result.m22 = m[5] / divisor
        result.m32 = m[7] / divisor
        result.m13 = m[12] / divisor
        result.m23 = m[13] / divisor
        result.m33 = m[15] / divisor
        return result
    }
}

private struct TWTransform3DModifier: ViewModifier, Animatable {
    @Environment(\.layoutDirection) private var direction
    var operations: [TWTransform3DOperation]
    @State private var measuredSize = CGSize.zero
    nonisolated var animatableData: TWTransform3DVector {
        get { TWTransform3DVector(values: operations.flatMap { [$0.x, $0.y, $0.z, $0.depth, $0.inverseDistance] }) }
        set {
            for index in operations.indices where newValue.values.count >= (index + 1) * 5 {
                let values = Array(newValue.values[(index * 5)..<(index * 5 + 5)])
                operations[index].x = values[0]
                operations[index].y = values[1]
                operations[index].z = values[2]
                operations[index].depth = values[3]
                operations[index].inverseDistance = values[4]
            }
        }
    }
    func body(content: Content) -> some View {
        let transforms = operations
        let projected = content.modifier(TWTransformChainProjection(operations: transforms, direction: direction))
        if transforms.last(where: { $0.backface != nil })?.backface == .hidden {
            let hidden = twTransformBackfaceHidden(transforms, size: measuredSize)
            projected
                .visualEffect { effect, geometry in
                    effect.opacity(twTransformBackfaceHidden(transforms, size: geometry.size) ? 0 : 1)
                }
                .allowsHitTesting(!hidden)
                // A direct observer on a Subview would discard its native layout traits.
                .background {
                    GeometryReader { _ in
                        Color.clear.onGeometryChange(for: CGSize.self, of: { $0.size }) { measuredSize = $0 }
                    }.allowsHitTesting(false)
                }
                .animation(nil, value: hidden)
        } else {
            projected
        }
    }
}
private struct TWTransformChainProjection: GeometryEffect {
    let operations: [TWTransform3DOperation]
    let direction: LayoutDirection
    func effectValue(size: CGSize) -> ProjectionTransform {
        let matrix = operations.reduce(TWTransformMatrix4.identity) { $1.matrix(size: size) * $0 }
        return twPhysicalProjection(matrix.projection, width: size.width, direction: direction)
    }
}
struct TWTransform3DVector: VectorArithmetic {
    var values: [Double]
    static let zero = Self(values: [])
    static func == (a: Self, b: Self) -> Bool {
        (0..<max(a.values.count, b.values.count)).allSatisfy {
            ($0 < a.values.count ? a.values[$0] : 0) == ($0 < b.values.count ? b.values[$0] : 0)
        }
    }
    static func + (a: Self, b: Self) -> Self { combine(a, b, +) }
    static func - (a: Self, b: Self) -> Self { combine(a, b, -) }
    private static func combine(_ a: Self, _ b: Self, _ operation: (Double, Double) -> Double) -> Self {
        Self(
            values: (0..<max(a.values.count, b.values.count)).map {
                operation($0 < a.values.count ? a.values[$0] : 0, $0 < b.values.count ? b.values[$0] : 0)
            })
    }
    mutating func scale(by rhs: Double) { values = values.map { $0 * rhs } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
}

private func twTransformBackfaceHidden(_ operations: [TWTransform3DOperation], size: CGSize) -> Bool {
    guard operations.last(where: { $0.backface != nil })?.backface == .hidden else { return false }
    let m = operations.reduce(TWTransformMatrix4.identity) { $1.matrix(size: size) * $0 }.values
    // Each authored matrix has determinant 1, so the inverse normal's Z
    // component equals the plane homography's determinant.
    let determinant =
        m[0] * (m[5] * m[15] - m[7] * m[13])
        - m[1] * (m[4] * m[15] - m[7] * m[12]) + m[3] * (m[4] * m[13] - m[5] * m[12])
    return determinant < 0
}
