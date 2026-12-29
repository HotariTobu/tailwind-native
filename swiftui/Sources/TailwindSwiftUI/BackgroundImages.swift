import SwiftUI

extension TW {
    public enum BackgroundAttachment: Sendable { case scroll, fixed }
    public enum BackgroundDimension: Sendable {
        case auto
        case points(Double)
        case fraction(Double)

        func resolved(relative: CGFloat) -> Double? {
            switch self {
            case .auto: return nil
            case .points(let value):
                precondition(value.isFinite && value >= 0, "Background dimension must be finite and nonnegative")
                return value
            case .fraction(let value):
                precondition(value.isFinite && value >= 0, "Background dimension must be finite and nonnegative")
                return value * Double(relative)
            }
        }
    }
    public enum BackgroundSize: Sendable {
        case auto, contain, cover
        case points(width: Double? = nil, height: Double? = nil)
        case fraction(width: Double? = nil, height: Double? = nil)
        case dimensions(width: BackgroundDimension = .auto, height: BackgroundDimension = .auto)
    }
    public enum BackgroundAxisRepeat: Sendable { case `repeat`, noRepeat, space, round }
    public enum BackgroundRepeat: Sendable {
        case `repeat`, repeatX, repeatY, noRepeat, space, round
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
    case .dimensions(let width, let height):
        return twBackgroundImageSize(
            natural: natural, box: box,
            size: .points(width: width.resolved(relative: box.width), height: height.resolved(relative: box.height)))
    case .fraction(let width, let height):
        return twBackgroundImageSize(
            natural: natural, box: box,
            size: .points(width: width.map { $0 * box.width }, height: height.map { $0 * box.height }))
    case .points(let width, let height):
        return CGSize(
            width: width ?? height.map { $0 * natural.width / natural.height } ?? natural.width,
            height: height ?? width.map { $0 * natural.height / natural.width } ?? natural.height)
    }
}

extension View {
    /// Omitted insets use the shared element's actual border and padding boxes.
    public func bgImage(
        _ image: Image, size: TW.BackgroundSize = .auto,
        position: TW.ObjectPosition = .topLeft, repeat repetition: TW.BackgroundRepeat = .repeat,
        attachment: TW.BackgroundAttachment = .scroll,
        origin: TW.BackgroundBox = .padding, clip: TW.BackgroundBox = .border,
        border: EdgeInsets? = nil, padding: EdgeInsets? = nil
    ) -> some View {
        bgImage(
            image, size: size, position: position, repeatX: repetition.axes.0, repeatY: repetition.axes.1,
            attachment: attachment, origin: origin, clip: clip, border: border, padding: padding)
    }
    public func bgImage(
        _ image: Image, size: TW.BackgroundSize = .auto,
        position: TW.ObjectPosition = .topLeft,
        repeatX: TW.BackgroundAxisRepeat, repeatY: TW.BackgroundAxisRepeat,
        attachment: TW.BackgroundAttachment = .scroll,
        origin: TW.BackgroundBox = .padding, clip: TW.BackgroundBox = .border,
        border: EdgeInsets? = nil, padding: EdgeInsets? = nil
    ) -> some View {
        switch size {
        case .points(let width, let height), .fraction(let width, let height):
            precondition(
                [width, height].compactMap { $0 }.allSatisfy { $0.isFinite && $0 >= 0 },
                "Background image dimensions must be finite and nonnegative")
        default: break
        }
        var paint = TWElementBackgroundPaint(
            source: .image(image), size: size, position: position,
            repeatX: repeatX, repeatY: repeatY, attachment: attachment)
        paint.geometry = twElementBackgroundConfiguration(
            origin: origin, clip: clip, border: border,
            padding: padding, shape: Rectangle())
        return twElementRichBackground(paint)
    }
}

func twBackgroundAutoAxes(_ size: TW.BackgroundSize) -> (width: Bool, height: Bool) {
    switch size {
    case .auto: return (true, true)
    case .points(let width, let height), .fraction(let width, let height): return (width == nil, height == nil)
    case .dimensions(let width, let height):
        func automatic(_ dimension: TW.BackgroundDimension) -> Bool {
            if case .auto = dimension { return true }
            return false
        }
        return (automatic(width), automatic(height))
    case .contain, .cover: return (false, false)
    }
}
func twBackgroundTilePositions(
    length: CGFloat, tile: CGFloat, position: Double, repetition: TW.BackgroundAxisRepeat, offset: CGFloat = 0,
    painting: ClosedRange<CGFloat>? = nil
) -> [CGFloat] {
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
