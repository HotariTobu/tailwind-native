import SwiftUI
import Testing
@testable import swiftui

private func project(_ point: CGPoint, by matrix: ProjectionTransform) -> CGPoint {
    let w = matrix.m13 * point.x + matrix.m23 * point.y + matrix.m33
    return CGPoint(x: (matrix.m11 * point.x + matrix.m21 * point.y + matrix.m31) / w,
                   y: (matrix.m12 * point.x + matrix.m22 * point.y + matrix.m32) / w)
}

@Test func perspectiveDistanceControlsNearAndFarEdges() {
    let x = twTiltProjection(degrees: 60, inverseDistance: 0.01, horizontal: true, origin: CGPoint(x: 20, y: 20))
    let far = project(.zero, by: x)
    let near = project(CGPoint(x: 0, y: 40), by: x)
    #expect(abs(far.x - 2.9527) < 0.001 && abs(far.y - 11.4763) < 0.001)
    #expect(abs(near.x + 4.1898) < 0.001 && abs(near.y - 32.0949) < 0.001)
    let y = twTiltProjection(degrees: 60, inverseDistance: 0.01, horizontal: false, origin: CGPoint(x: 20, y: 20))
    let left = project(.zero, by: y)
    #expect(abs(left.x - 7.9051) < 0.001 && abs(left.y + 4.1898) < 0.001)
}

@Test func orthographicRotationKeepsParallelEdgesAndOrigin() {
    let matrix = twTiltProjection(degrees: 60, inverseDistance: 0, horizontal: true, origin: CGPoint(x: 20, y: 20))
    #expect(project(.zero, by: matrix).x == 0)
    #expect(project(CGPoint(x: 0, y: 40), by: matrix).x == 0)
    let center = project(CGPoint(x: 20, y: 20), by: matrix)
    #expect(abs(center.x - 20) < 0.001 && abs(center.y - 20) < 0.001)
}
