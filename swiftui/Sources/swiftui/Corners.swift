import SwiftUI

public extension TW {
    struct RoundedShape: InsettableShape {
        private let topLeft, topRight, bottomRight, bottomLeft: TW.Radius
        private let logical: Bool
        private var insetAmount: CGFloat = 0

        fileprivate init(_ topLeft: TW.Radius, _ topRight: TW.Radius,
                         _ bottomRight: TW.Radius, _ bottomLeft: TW.Radius, logical: Bool) {
            self.topLeft = topLeft; self.topRight = topRight
            self.bottomRight = bottomRight; self.bottomLeft = bottomLeft; self.logical = logical
        }

        public var layoutDirectionBehavior: LayoutDirectionBehavior { logical ? .mirrors : .fixed }

        public func path(in rect: CGRect) -> Path {
            let corners = [topLeft, topRight, bottomRight, bottomLeft]
            // A full corner uses the infinite-radius limit of the common scale.
            let hasFull = corners.contains(.full)
            var radii: [CGFloat] = corners.map { radius in
                if hasFull { return radius == .full ? max(rect.width, rect.height) : 0 }
                return CGFloat(radius.rawValue)
            }
            let edges = [rect.width, rect.height, rect.width, rect.height]
            var factor: CGFloat = 1
            if let largest = radii.max(), largest > max(rect.width, rect.height) {
                radii = radii.map { $0 / largest }
                factor = largest
            }
            for index in 0..<4 {
                let sum = radii[index] + radii[(index + 1) % 4]
                if sum > 0 { factor = min(factor, edges[index] / sum) }
            }
            return UnevenRoundedRectangle(topLeadingRadius: radii[0] * factor,
                bottomLeadingRadius: radii[3] * factor, bottomTrailingRadius: radii[2] * factor,
                topTrailingRadius: radii[1] * factor, style: .circular)
                .inset(by: insetAmount).path(in: rect)
        }

        public func inset(by amount: CGFloat) -> RoundedShape {
            var shape = self; shape.insetAmount += amount; return shape
        }
    }

    static func roundedShape(topLeft: TW.Radius = .none, topRight: TW.Radius = .none,
                             bottomRight: TW.Radius = .none, bottomLeft: TW.Radius = .none) -> RoundedShape {
        RoundedShape(topLeft, topRight, bottomRight, bottomLeft, logical: false)
    }

    static func logicalRoundedShape(topStart: TW.Radius = .none, topEnd: TW.Radius = .none,
                                    bottomEnd: TW.Radius = .none, bottomStart: TW.Radius = .none) -> RoundedShape {
        RoundedShape(topStart, topEnd, bottomEnd, bottomStart, logical: true)
    }
}
