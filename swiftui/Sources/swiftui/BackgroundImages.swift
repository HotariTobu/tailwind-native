import SwiftUI

public extension TW {
    enum BackgroundAttachment: Sendable { case scroll, fixed }
    enum BackgroundDimension: Sendable {
        case auto
        case points(Double)
        case fraction(Double)

        func resolved(relative: CGFloat) -> Double? {
            switch self {
            case .auto: return nil
            case let .points(value):
                precondition(value.isFinite && value >= 0, "Background dimension must be finite and nonnegative")
                return value
            case let .fraction(value):
                precondition(value.isFinite && value >= 0, "Background dimension must be finite and nonnegative")
                return value * Double(relative)
            }
        }
    }
    enum BackgroundSize: Sendable {
        case auto, contain, cover
        case points(width: Double? = nil, height: Double? = nil)
        case fraction(width: Double? = nil, height: Double? = nil)
        case dimensions(width: BackgroundDimension = .auto, height: BackgroundDimension = .auto)
    }
    enum BackgroundAxisRepeat: Sendable { case `repeat`, noRepeat, space, round }
    enum BackgroundRepeat: Sendable { case `repeat`, repeatX, repeatY, noRepeat, space, round
        var axes: (BackgroundAxisRepeat, BackgroundAxisRepeat) {
            switch self {
            case .repeat: (.repeat, .repeat)
            case .repeatX: (.repeat, .noRepeat)
            case .repeatY: (.noRepeat, .repeat)
            case .noRepeat: (.noRepeat, .noRepeat)
            case .space: (.space, .space)
            case .round: (.round, .round)
            }
        }
    }
}

func twBackgroundImageSize(natural: CGSize, box: CGSize, size: TW.BackgroundSize) -> CGSize {
    guard natural.width > 0, natural.height > 0 else { return .zero }
    switch size {
    case .auto: return natural
    case .contain: return twObjectSize(natural: natural, box: box, fit: .contain)
    case .cover: return twObjectSize(natural: natural, box: box, fit: .cover)
    case let .dimensions(width, height):
        return twBackgroundImageSize(natural: natural, box: box,
            size: .points(width: width.resolved(relative: box.width), height: height.resolved(relative: box.height)))
    case let .fraction(width, height):
        return twBackgroundImageSize(natural: natural, box: box,
            size: .points(width: width.map { $0 * box.width }, height: height.map { $0 * box.height }))
    case let .points(width, height):
        return CGSize(width: width ?? height.map { $0 * natural.width / natural.height } ?? natural.width,
                      height: height ?? width.map { $0 * natural.height / natural.width } ?? natural.height)
    }
}

public extension View {
    /// Insets describe the native layout in points; existing padding and border modifiers are not inspected.
    func bgImage(_ image: Image, size: TW.BackgroundSize = .auto,
                 position: TW.ObjectPosition = .topLeft, repeat repetition: TW.BackgroundRepeat = .repeat, attachment: TW.BackgroundAttachment = .scroll,
                 origin: TW.BackgroundBox = .padding, clip: TW.BackgroundBox = .border,
                 border: EdgeInsets = EdgeInsets(), padding: EdgeInsets = EdgeInsets()) -> some View {
        bgImage(image, size: size, position: position, repeatX: repetition.axes.0, repeatY: repetition.axes.1, attachment: attachment, origin: origin, clip: clip, border: border, padding: padding)
    }
    func bgImage(_ image: Image, size: TW.BackgroundSize = .auto,
                 position: TW.ObjectPosition = .topLeft,
                 repeatX: TW.BackgroundAxisRepeat, repeatY: TW.BackgroundAxisRepeat, attachment: TW.BackgroundAttachment = .scroll,
                 origin: TW.BackgroundBox = .padding, clip: TW.BackgroundBox = .border,
                 border: EdgeInsets = EdgeInsets(), padding: EdgeInsets = EdgeInsets()) -> some View {
        switch size {
        case let .points(width, height), let .fraction(width, height):
            precondition([width, height].compactMap { $0 }.allSatisfy { $0.isFinite && $0 >= 0 },
                         "Background image dimensions must be finite and nonnegative")
        default: break
        }
        return background {
            TWBackgroundImage(image: image, size: size, position: position, repeatX: repeatX, repeatY: repeatY, attachment: attachment, origin: origin, clip: clip, border: border, padding: padding)
        }
    }
}

private struct TWBackgroundImage: View, Animatable {
    @Environment(\.twViewportSpace) private var viewport
    @Environment(\.layoutDirection) private var direction
    let image: Image
    let size: TW.BackgroundSize
    nonisolated var position: TW.ObjectPosition
    let repeatX: TW.BackgroundAxisRepeat
    let repeatY: TW.BackgroundAxisRepeat
    let attachment: TW.BackgroundAttachment
    let origin: TW.BackgroundBox
    let clip: TW.BackgroundBox
    let border: EdgeInsets
    let padding: EdgeInsets
    nonisolated var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(position.x, position.y), AnimatablePair(position.offsetX, position.offsetY)) }
        set {
            position = TW.ObjectPosition(x: newValue.first.first, y: newValue.first.second,
                offsetX: newValue.second.first, offsetY: newValue.second.second)
        }
    }
    var body: some View {
        GeometryReader { geometry in
            let positioning = attachment == .fixed ? viewport.flatMap { geometry.bounds(of: .named($0)) } : nil
            Canvas { context, painting in
                let paintBox = twBackgroundRect(size: painting, box: self.clip, border: border, padding: padding, direction: direction)
                context.clip(to: Path(paintBox))
                let reference = positioning ?? twBackgroundRect(size: painting, box: self.origin, border: border, padding: padding, direction: direction)
                let box = reference.size
                let resolved = context.resolve(image)
                let natural = resolved.size
                var tile = twBackgroundImageSize(natural: natural, box: box, size: size)
                guard tile.width > 0, tile.height > 0 else { return }
                let initial = tile
                if repeatX == .round { tile.width = box.width / max(1, (box.width / tile.width).rounded()) }
                if repeatY == .round { tile.height = box.height / max(1, (box.height / tile.height).rounded()) }
                let automatic = twBackgroundAutoAxes(size)
                if repeatX == .round && repeatY != .round && automatic.height { tile.height *= tile.width / initial.width }
                if repeatY == .round && repeatX != .round && automatic.width { tile.width *= tile.height / initial.height }
                guard tile.width > 0, tile.height > 0 else { return }
                if repeatX == .space || repeatY == .space {
                    let xs = twBackgroundTilePositions(length: box.width, tile: tile.width, position: position.x, repetition: repeatX, offset: position.offsetX, painting: (paintBox.minX - reference.minX)...(paintBox.maxX - reference.minX))
                    let ys = twBackgroundTilePositions(length: box.height, tile: tile.height, position: position.y, repetition: repeatY, offset: position.offsetY, painting: (paintBox.minY - reference.minY)...(paintBox.maxY - reference.minY))
                    context.clip(to: Path(CGRect(origin: .zero, size: painting)))
                    for y in ys { for x in xs {
                        context.draw(resolved, in: CGRect(x: reference.minX + x, y: reference.minY + y, width: tile.width, height: tile.height))
                    } }
                    return
                }
                let origin = CGPoint(x: reference.minX + (box.width - tile.width) * position.x + position.offsetX, y: reference.minY + (box.height - tile.height) * position.y + position.offsetY)
                let repeatsX = repeatX == .repeat || repeatX == .round
                let repeatsY = repeatY == .repeat || repeatY == .round
                let clip = CGRect(x: repeatsX ? 0 : max(0, origin.x), y: repeatsY ? 0 : max(0, origin.y),
                                  width: repeatsX ? painting.width : max(0, min(painting.width, origin.x + tile.width) - max(0, origin.x)),
                                  height: repeatsY ? painting.height : max(0, min(painting.height, origin.y + tile.height) - max(0, origin.y)))
                context.clip(to: Path(clip))
                if !repeatsX && !repeatsY {
                    context.draw(resolved, in: CGRect(origin: origin, size: tile))
                    return
                }
                context.translateBy(x: origin.x, y: origin.y)
                let sx = tile.width / natural.width, sy = tile.height / natural.height
                context.scaleBy(x: sx, y: sy)
                context.fill(Path(CGRect(x: -origin.x / sx, y: -origin.y / sy, width: painting.width / sx, height: painting.height / sy)),
                             with: .tiledImage(image))
            }.allowsHitTesting(false)
        }.allowsHitTesting(false)
    }
}

func twBackgroundAutoAxes(_ size: TW.BackgroundSize) -> (width: Bool, height: Bool) {
    switch size {
    case .auto: return (true, true)
    case let .points(width, height), let .fraction(width, height): return (width == nil, height == nil)
    case let .dimensions(width, height):
        func automatic(_ dimension: TW.BackgroundDimension) -> Bool { if case .auto = dimension { return true }; return false }
        return (automatic(width), automatic(height))
    case .contain, .cover: return (false, false)
    }
}
func twBackgroundTilePositions(length: CGFloat, tile: CGFloat, position: Double, repetition: TW.BackgroundAxisRepeat, offset: CGFloat = 0, painting: ClosedRange<CGFloat>? = nil) -> [CGFloat] {
    let origin = (length - tile) * position + offset
    if repetition == .noRepeat { return [origin] }
    if repetition == .space {
        let count = Int(floor(length / tile))
        guard count > 1 else { return [origin] }
        return (0..<count).map { CGFloat($0) * (length - tile) / CGFloat(count - 1) }
    }
    let lower = painting?.lowerBound ?? 0
    let upper = painting?.upperBound ?? length
    let start = origin + floor((lower - origin) / tile) * tile
    let count = max(0, Int(ceil((upper - start) / tile)))
    return (0..<count).map { start + CGFloat($0) * tile }
}
