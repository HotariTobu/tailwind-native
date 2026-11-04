import SwiftUI

struct TWPhysicalOffset: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    let x: CGFloat
    var y: CGFloat = 0
    func body(content: Content) -> some View {
        content.offset(x: direction == .leftToRight ? x : -x, y: y)
    }
}

public extension TW { enum Backface: CaseIterable, Sendable { case visible, hidden } }

public extension View {
    /// Composes physical X, Y and Z rotations in CSS transform order, using degrees.
    func rotate3D(x: Double = 0, y: Double = 0, z: Double = 0, perspective: Double? = nil, origin: UnitPoint = .center, backface: TW.Backface = .visible) -> some View {
        modifier(TWRotation3D(x: x, y: y, z: z, perspective: perspective, origin: origin, backface: backface))
    }

    func rotateX(_ degrees: Double, perspective: Double? = nil, origin: UnitPoint = .center, backface: TW.Backface = .visible) -> some View {
        rotate3D(x: degrees, perspective: perspective, origin: origin, backface: backface)
    }
    func rotateY(_ degrees: Double, perspective: Double? = nil, origin: UnitPoint = .center, backface: TW.Backface = .visible) -> some View {
        rotate3D(y: degrees, perspective: perspective, origin: origin, backface: backface)
    }
    func rotateZ(_ degrees: Double, origin: UnitPoint = .center) -> some View { rotate(degrees, origin: origin) }
    func skewX(_ degrees: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWSkew(degrees: TW.finite(degrees), horizontal: true, origin: origin)))
    }
    func skewY(_ degrees: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWSkew(degrees: TW.finite(degrees), horizontal: false, origin: origin)))
    }
}

private struct TWRotation3D: ViewModifier, Animatable {
    @Environment(\.layoutDirection) private var direction
    var x: Double
    var y: Double
    var z: Double
    var inverseDistance: Double
    let origin: UnitPoint
    let backface: TW.Backface
    init(x: Double, y: Double, z: Double, perspective: Double?, origin: UnitPoint, backface: TW.Backface) {
        self.x = TW.finite(x); self.y = TW.finite(y); self.z = TW.finite(z)
        if let perspective {
            precondition(perspective.isFinite && perspective > 0, "Perspective distance must be finite and positive")
        }
        precondition(origin.x.isFinite && origin.y.isFinite, "Transform origin must be finite")
        self.inverseDistance = perspective.map { 1 / $0 } ?? 0
        self.origin = origin; self.backface = backface
    }
    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(x, y), AnimatablePair(z, inverseDistance)) }
        set { x = newValue.first.first; y = newValue.first.second; z = newValue.second.first; inverseDistance = newValue.second.second }
    }
    func body(content: Content) -> some View {
        let hidden = backface == .hidden && cos(x.truncatingRemainder(dividingBy: 360) * .pi / 180) * cos(y.truncatingRemainder(dividingBy: 360) * .pi / 180) < 0
        return content.modifier(TWRotation3DProjectionEffect(x: x, y: y, z: z, inverseDistance: inverseDistance, origin: origin, direction: direction))
            .opacity(hidden ? 0 : 1).allowsHitTesting(!hidden).animation(nil, value: hidden)
    }
}

private struct TWRotation3DProjectionEffect: GeometryEffect {
    typealias AnimatableData = EmptyAnimatableData
    var x: Double
    var y: Double
    var z: Double
    var inverseDistance: Double
    let origin: UnitPoint
    let direction: LayoutDirection
    func effectValue(size: CGSize) -> ProjectionTransform {
        twPhysicalProjection(twRotation3DProjection(x: x, y: y, z: z, inverseDistance: inverseDistance,
            origin: CGPoint(x: size.width * origin.x, y: size.height * origin.y)), width: size.width, direction: direction)
    }
}

func twTiltProjection(degrees: Double, inverseDistance: Double, horizontal: Bool, origin: CGPoint) -> ProjectionTransform {
    twRotation3DProjection(x: horizontal ? degrees : 0, y: horizontal ? 0 : degrees, z: 0, inverseDistance: inverseDistance, origin: origin)
}

func twRotation3DProjection(x: Double, y: Double, z: Double, inverseDistance: Double, origin: CGPoint) -> ProjectionTransform {
    let ax = x.truncatingRemainder(dividingBy: 360) * .pi / 180
    let ay = y.truncatingRemainder(dividingBy: 360) * .pi / 180
    let az = z.truncatingRemainder(dividingBy: 360) * .pi / 180
    let cx = cos(ax), sx = sin(ax), cy = cos(ay), sy = sin(ay), cz = cos(az), sz = sin(az)
    // Rx * Ry * Rz, with perspective applied after the three rotations.
    let a = cy * cz, c = -cy * sz
    let b = cx * sz + sx * sy * cz, d = cx * cz - sx * sy * sz
    let p = -(sx * sz - cx * sy * cz) * inverseDistance
    let q = -(sx * cz + cx * sy * sz) * inverseDistance
    let ox = origin.x, oy = origin.y
    let w = 1 - p * ox - q * oy
    var result = ProjectionTransform()
    result.m11 = a + ox * p; result.m21 = c + ox * q; result.m31 = ox * w - a * ox - c * oy
    result.m12 = b + oy * p; result.m22 = d + oy * q; result.m32 = oy * w - b * ox - d * oy
    result.m13 = p; result.m23 = q; result.m33 = w
    return result
}

private struct TWSkew: TWDirectionalGeometryEffect {
    var direction: LayoutDirection = .leftToRight
    var degrees: Double
    let horizontal: Bool
    let origin: UnitPoint
    var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let tangent = tan(degrees.truncatingRemainder(dividingBy: 180) * .pi / 180)
        return twPhysicalProjection(ProjectionTransform(CGAffineTransform(
            a: 1, b: horizontal ? 0 : tangent, c: horizontal ? tangent : 0, d: 1,
            tx: horizontal ? -tangent * size.height * origin.y : 0,
            ty: horizontal ? 0 : -tangent * size.width * origin.x)), width: size.width, direction: direction)
    }
}

// SwiftUI mirrors its local transform coordinates in RTL. Conjugate the physical
// matrix by that reflection so x/y and origins retain their physical meaning.
func twPhysicalProjection(_ matrix: ProjectionTransform, width: CGFloat, direction: LayoutDirection) -> ProjectionTransform {
    guard direction == .rightToLeft else { return matrix }
    var result = matrix
    result.m11 = matrix.m11 - width * matrix.m13
    result.m12 = -matrix.m12
    result.m13 = -matrix.m13
    result.m21 = -matrix.m21 + width * matrix.m23
    result.m31 = width * (matrix.m33 - matrix.m11) - matrix.m31 + width * width * matrix.m13
    result.m32 = width * matrix.m12 + matrix.m32
    result.m33 = width * matrix.m13 + matrix.m33
    return result
}

struct TWPhysicalAffine: TWDirectionalGeometryEffect {
    var direction: LayoutDirection = .leftToRight
    var degrees: Double = 0
    var x: Double = 1
    var y: Double = 1
    var origin: UnitPoint
    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(degrees, AnimatablePair(x, y)) }
        set { degrees = newValue.first; x = newValue.second.first; y = newValue.second.second }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let angle = degrees * .pi / 180
        let a = cos(angle) * x, b = sin(angle) * x
        let c = -sin(angle) * y, d = cos(angle) * y
        let ox = size.width * origin.x, oy = size.height * origin.y
        return twPhysicalProjection(ProjectionTransform(CGAffineTransform(a: a, b: b, c: c, d: d,
            tx: ox * (1 - a) - oy * c, ty: oy * (1 - d) - ox * b)), width: size.width, direction: direction)
    }
}

protocol TWDirectionalGeometryEffect: GeometryEffect {
    var direction: LayoutDirection { get set }
}
struct TWDirectionalTransform<Effect: TWDirectionalGeometryEffect>: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    var effect: Effect
    func body(content: Content) -> some View {
        var resolved = effect
        resolved.direction = direction
        return content.modifier(resolved)
    }
}
