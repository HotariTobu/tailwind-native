import SwiftUI
import Testing
@testable import swiftui

@Test func elementShadowSpreadKeepsSharpCornersAndMatchesTheNativeCubicContour() {
    let box = CGRect(x: 0,y: 0,width: 100,height: 100)
    // CSS corners are elliptical. SwiftUI's rounded-rect default is continuous,
    // which is a different shape even with the same numeric cornerSize.
    let controlBox = CGRect(x: -10,y: -10,width: 120,height: 120)
    let controlCorner = CGSize(width: 13.75,height: 13.75)
    let controlPoint = CGPoint(x: -3.25,y: -7.75)
    let dx = controlPoint.x - 3.75
    let dy = controlPoint.y - 3.75
    #expect(dx * dx + dy * dy < 13.75 * 13.75)
    #expect(Path(roundedRect: controlBox,cornerSize: controlCorner,style: .circular).contains(controlPoint))
    #expect(!Path(roundedRect: controlBox,cornerSize: controlCorner,style: .continuous).contains(controlPoint))
    for radius in [CGFloat(0),CGFloat(5),CGFloat(20)] {
        for spread in [Double(-3),Double(0),Double(10)] {
            let actual = twElementShadowContour(box,cornerRadii: Array(repeating: CGSize(width: radius,height: radius),count: 4),spread: spread)
            // Independent native primitive with the CSS numeric result stated explicitly.
            let expectedRadius: CGFloat
            switch (radius,spread) {
            case (0,_): expectedRadius = 0
            case (5,10): expectedRadius = 13.75
            default: expectedRadius = max(0,radius+CGFloat(spread))
            }
            let expected = Path(roundedRect: box.insetBy(dx: -spread,dy: -spread),
                cornerSize: CGSize(width: expectedRadius,height: expectedRadius),style: .circular)
            for y in stride(from: -12.25,through: 112.25,by: 1.5) {
                for x in stride(from: -12.25,through: 112.25,by: 1.5) {
                    let point = CGPoint(x: x,y: y)
                    let observed = actual.contains(point)
                    let reference = expected.contains(point)
                    #expect(observed == reference,
                        "radius=\(radius) spread=\(spread) point=\(point) actual=\(observed) expected=\(reference)")
                }
            }
        }
    }
}
