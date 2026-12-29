import SwiftUI

struct TWPhysicalOffset: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    let x: CGFloat
    var y: CGFloat = 0
    func body(content: Content) -> some View {
        content.offset(x: direction == .leftToRight ? x : -x, y: y)
    }
}

extension TW { public enum Backface: CaseIterable, Sendable { case visible, hidden } }

extension View {
    /// Composes physical X, Y and Z rotations in CSS transform order, using degrees.
    public func rotate3D(
        x: Double = 0, y: Double = 0, z: Double = 0, perspective: Double? = nil, origin: UnitPoint = .center,
        backface: TW.Backface = .visible
    ) -> ModifiedContent<Self, TWTransform3D> {
        modifier(
            TWTransform3D(operations: [
                TWTransform3DOperation(x: x, y: y, z: z, perspective: perspective, origin: origin, backface: backface)
            ]))
    }

    public func rotateX(
        _ degrees: Double, perspective: Double? = nil, origin: UnitPoint = .center, backface: TW.Backface = .visible
    ) -> ModifiedContent<Self, TWTransform3D> {
        rotate3D(x: degrees, perspective: perspective, origin: origin, backface: backface)
    }
    public func rotateY(
        _ degrees: Double, perspective: Double? = nil, origin: UnitPoint = .center, backface: TW.Backface = .visible
    ) -> ModifiedContent<Self, TWTransform3D> {
        rotate3D(y: degrees, perspective: perspective, origin: origin, backface: backface)
    }
    public func rotateZ(_ degrees: Double, origin: UnitPoint = .center) -> ModifiedContent<Self, TWTransform3D> {
        modifier(TWTransform3D(operations: [TWTransform3DOperation(z: degrees, perspective: nil, origin: origin)]))
    }
    /// Translates this element along Z, in signed spacing units.
    public func translateZ(_ value: Double, perspective: Double? = nil, origin: UnitPoint = .center) -> ModifiedContent<
        Self, TWTransform3D
    > {
        modifier(
            TWTransform3D(operations: [
                TWTransform3DOperation(depth: TW.signedSpacing(value), perspective: perspective, origin: origin)
            ]))
    }
    public func skewX(_ degrees: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWSkew(degrees: TW.finite(degrees), horizontal: true, origin: origin)))
    }
    public func skewY(_ degrees: Double, origin: UnitPoint = .center) -> some View {
        modifier(TWDirectionalTransform(effect: TWSkew(degrees: TW.finite(degrees), horizontal: false, origin: origin)))
    }
}

func twTiltProjection(degrees: Double, inverseDistance: Double, horizontal: Bool, origin: CGPoint)
    -> ProjectionTransform
{
    twRotation3DProjection(
        x: horizontal ? degrees : 0, y: horizontal ? 0 : degrees, z: 0, inverseDistance: inverseDistance, origin: origin
    )
}

func twRotation3DProjection(x: Double, y: Double, z: Double, inverseDistance: Double, origin: CGPoint)
    -> ProjectionTransform
{
    var operation = TWTransform3DOperation(x: x, y: y, z: z, perspective: nil, origin: .topLeading)
    operation.inverseDistance = inverseDistance
    return
        (TWTransformMatrix4.translation(origin.x, origin.y, 0) * operation.matrix(size: .zero)
        * TWTransformMatrix4.translation(-origin.x, -origin.y, 0)).projection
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
        return twPhysicalProjection(
            ProjectionTransform(
                CGAffineTransform(
                    a: 1, b: horizontal ? 0 : tangent, c: horizontal ? tangent : 0, d: 1,
                    tx: horizontal ? -tangent * size.height * origin.y : 0,
                    ty: horizontal ? 0 : -tangent * size.width * origin.x)), width: size.width, direction: direction)
    }
}

// SwiftUI mirrors its local transform coordinates in RTL. Conjugate the physical
// matrix by that reflection so x/y and origins retain their physical meaning.
func twPhysicalProjection(_ matrix: ProjectionTransform, width: CGFloat, direction: LayoutDirection)
    -> ProjectionTransform
{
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
        set {
            degrees = newValue.first
            x = newValue.second.first
            y = newValue.second.second
        }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        let angle = degrees * .pi / 180
        let a = cos(angle) * x
        let b = sin(angle) * x
        let c = -sin(angle) * y
        let d = cos(angle) * y
        let ox = size.width * origin.x
        let oy = size.height * origin.y
        return twPhysicalProjection(
            ProjectionTransform(
                CGAffineTransform(
                    a: a, b: b, c: c, d: d,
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
