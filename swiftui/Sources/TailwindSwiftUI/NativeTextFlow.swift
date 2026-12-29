import SwiftUI

extension TW {
    public enum FloatSide: Sendable { case none, left, right, start, end }
    public enum ClearSide: Sendable { case none, left, right, both, start, end }

    /// A floating region in the layout's coordinate system.
    internal struct FloatRegion: Sendable {
        var side: FloatSide
        var size: CGSize
        var y: CGFloat
        var clear: ClearSide
        init(side: FloatSide, size: CGSize, y: CGFloat = 0, clear: ClearSide = .none) {
            self.side = side
            self.size = size
            self.y = y
            self.clear = clear
        }
    }
}

func twNativeFloatFrames(_ regions: [TW.FloatRegion], width: CGFloat, direction: LayoutDirection) -> [CGRect?] {
    precondition(width.isFinite && width >= 0)
    var installed: [(left: Bool, frame: CGRect)] = []
    return regions.map { region in
        precondition(
            region.size.width.isFinite && region.size.height.isFinite && region.y.isFinite && region.size.width >= 0
                && region.size.height >= 0 && region.y >= 0)
        guard region.side != .none else { return nil }
        let left =
            region.side == .left || region.side == .start && direction == .leftToRight
            || region.side == .end && direction == .rightToLeft
        let clearLeft =
            region.clear == .left || region.clear == .both || region.clear == .start && direction == .leftToRight
            || region.clear == .end && direction == .rightToLeft
        let clearRight =
            region.clear == .right || region.clear == .both || region.clear == .start && direction == .rightToLeft
            || region.clear == .end && direction == .leftToRight
        // A later float cannot rise above an earlier float's top edge.
        var y = max(region.y, installed.last?.frame.minY ?? 0)
        for previous in installed where previous.left ? clearLeft : clearRight {
            y = max(y, previous.frame.maxY)
        }
        while true {
            let overlapping = installed.filter {
                $0.frame.maxY > y && $0.frame.minY < y + region.size.height
            }
            let leading = overlapping.filter(\.left).map(\.frame.maxX).max() ?? 0
            let trailing = overlapping.filter { !$0.left }.map(\.frame.minX).min() ?? width
            if region.size.width <= trailing - leading || overlapping.isEmpty {
                let frame = CGRect(
                    x: left ? leading : trailing - region.size.width, y: y,
                    width: region.size.width, height: region.size.height)
                installed.append((left, frame))
                return frame
            }
            y = overlapping.map(\.frame.maxY).min()!
        }
    }
}
