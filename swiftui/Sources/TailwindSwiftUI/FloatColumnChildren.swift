import SwiftUI

struct TWFloatColumnChild: Equatable {
    let size: CGSize
    let side: TW.FloatSide
    let clear: TW.ClearSide
}

struct TWFloatColumnPlacement: Equatable, Sendable {
    let column: Int
    let frame: CGRect
}

struct TWFloatColumnChildren {
    var placements: [TWFloatColumnPlacement] = []
    var exclusions: [Int: [CGRect]] = [:]
    var height: CGFloat = 0
    var count: Int { placements.last.map { $0.column + 1 } ?? 0 }
}

/// Children precede the paragraph, as in the single-column float factory.
/// A child is placed whole in its current column or the next one; an
/// oversized child in an empty column overflows without being recreated.
func twFloatColumnChildren(
    _ children: [TWFloatColumnChild], width: CGFloat,
    height: CGFloat, direction: LayoutDirection
) -> TWFloatColumnChildren {
    guard !children.isEmpty else { return .init() }
    var result = TWFloatColumnChildren()
    var column = 0
    var blockY: CGFloat = 0
    var regions: [TW.FloatRegion] = []
    var floats: [CGRect] = []
    var occupied = false
    func isLeft(_ side: TW.FloatSide) -> Bool {
        side == .left || side == .start && direction == .leftToRight || side == .end && direction == .rightToLeft
    }
    func clears(_ clear: TW.ClearSide, left: Bool) -> Bool {
        clear == .both
            || (left
                ? clear == .left || clear == .start && direction == .leftToRight
                    || clear == .end && direction == .rightToLeft
                : clear == .right || clear == .start && direction == .rightToLeft
                    || clear == .end && direction == .leftToRight)
    }
    func position(_ child: TWFloatColumnChild) -> CGRect {
        if child.side == .none {
            let y = zip(regions, floats).reduce(blockY) { y, entry in
                clears(child.clear, left: isLeft(entry.0.side)) ? max(y, entry.1.maxY) : y
            }
            let x = direction == .rightToLeft ? width - child.size.width : 0
            return CGRect(origin: CGPoint(x: x, y: y), size: child.size)
        }
        let region = TW.FloatRegion(side: child.side, size: child.size, y: blockY, clear: child.clear)
        return twNativeFloatFrames(regions + [region], width: width, direction: direction).last!!
    }
    for child in children {
        var frame = position(child)
        if occupied && frame.maxY > height {
            // Earlier columns contain children only. The paragraph may begin
            // in the final child column, never before those source-order blocks.
            result.exclusions[column] = [CGRect(x: 0, y: 0, width: width, height: height)]
            column += 1
            blockY = 0
            regions.removeAll()
            floats.removeAll()
            frame = position(child)
        }
        result.placements.append(.init(column: column, frame: frame))
        result.height = max(result.height, frame.maxY)
        occupied = true
        if child.side == .none {
            blockY = frame.maxY
        } else {
            regions.append(.init(side: child.side, size: child.size, y: blockY, clear: child.clear))
            floats.append(frame)
        }
    }
    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    var paths: [CGRect] = []
    if blockY > 0 { paths.append(CGRect(x: 0, y: 0, width: width, height: blockY)) }
    for (region, frame) in zip(regions, floats) {
        let left = isLeft(region.side)
        paths.append(
            CGRect(
                x: left ? 0 : frame.minX, y: frame.minY,
                width: left ? frame.maxX : width - frame.minX, height: frame.height))
    }
    let clipped = paths.map { $0.intersection(bounds) }.filter { !$0.isEmpty }
    if !clipped.isEmpty { result.exclusions[column] = clipped }
    return result
}
