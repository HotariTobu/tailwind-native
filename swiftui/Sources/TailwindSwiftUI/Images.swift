import SwiftUI

extension TW {
    public enum ObjectFit: CaseIterable, Sendable { case contain, cover, fill, none, scaleDown }

    public struct ObjectPosition: Sendable, Equatable {
        public let x, y, offsetX, offsetY: Double
        public init(x: Double = 0.5, y: Double = 0.5, offsetX: Double = 0, offsetY: Double = 0) {
            self.x = TW.finite(x)
            self.y = TW.finite(y)
            self.offsetX = TW.finite(offsetX)
            self.offsetY = TW.finite(offsetY)
        }
        public static let topLeft = Self(x: 0, y: 0)
        public static let top = Self(x: 0.5, y: 0)
        public static let topRight = Self(x: 1, y: 0)
        public static let left = Self(x: 0, y: 0.5)
        public static let center = Self()
        public static let right = Self(x: 1, y: 0.5)
        public static let bottomLeft = Self(x: 0, y: 1)
        public static let bottom = Self(x: 0.5, y: 1)
        public static let bottomRight = Self(x: 1, y: 1)
    }
}

private struct TWObjectPositionKey: EnvironmentKey {
    static let defaultValue: TW.ObjectPosition? = nil
}
extension EnvironmentValues {
    fileprivate var twObjectPosition: TW.ObjectPosition? {
        get { self[TWObjectPositionKey.self] }
        set { self[TWObjectPositionKey.self] = newValue }
    }
}

extension Image {
    public func objectFit(_ fit: TW.ObjectFit = .fill, position: TW.ObjectPosition? = nil) -> some View {
        TWObjectFitImage(image: resizable(), fit: fit, position: position)
    }
}
extension View {
    /// Fractions align corresponding points of the image and its content box.
    /// Physical positions do not reverse in RTL; values outside 0...1 are allowed.
    public func objectPosition(_ position: TW.ObjectPosition) -> some View {
        environment(\.twObjectPosition, position)
    }
}

struct TWObjectFitImage: View {
    let image: Image
    let fit: TW.ObjectFit
    let position: TW.ObjectPosition?
    var cornerDeclarations: [TWCornerDeclaration] = []
    @Environment(\.twObjectPosition) private var inheritedPosition
    @Environment(\.layoutDirection) private var layoutDirection
    var body: some View {
        let shape = TWCornerShape(cornerDeclarations, direction: layoutDirection)
        TWImageLayout(fit: fit, position: position ?? inheritedPosition ?? .center) {
            image.environment(\.layoutDirection, layoutDirection)
        }
        // Keep physical placement while preserving the image's own RTL environment.
        .environment(\.layoutDirection, .leftToRight)
        .clipShape(shape)
        .contentShape(.interaction, shape)
    }
}

private struct TWImageLayout: Layout {
    let fit: TW.ObjectFit
    let position: TW.ObjectPosition

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let image = subviews.first else { return .zero }
        let natural = image.sizeThatFits(.unspecified)
        let width = proposal.width.flatMap { $0.isFinite ? max(0, $0) : nil }
        let height = proposal.height.flatMap { $0.isFinite ? max(0, $0) : nil }
        if let width, let height { return CGSize(width: width, height: height) }
        if let width, natural.width > 0 { return CGSize(width: width, height: width * natural.height / natural.width) }
        if let height, natural.height > 0 {
            return CGSize(width: height * natural.width / natural.height, height: height)
        }
        return natural
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let image = subviews.first else { return }
        let natural = image.sizeThatFits(.unspecified)
        let drawn = twObjectSize(natural: natural, box: bounds.size, fit: fit)
        image.place(
            at: CGPoint(
                x: bounds.minX + (bounds.width - drawn.width) * position.x + position.offsetX,
                y: bounds.minY + (bounds.height - drawn.height) * position.y + position.offsetY),
            anchor: .topLeading, proposal: ProposedViewSize(drawn))
    }
}

func twObjectSize(natural: CGSize, box: CGSize, fit: TW.ObjectFit) -> CGSize {
    guard natural.width > 0, natural.height > 0 else { return box }
    let scale: CGFloat
    switch fit {
    case .fill: return box
    case .none: return natural
    case .contain: scale = min(box.width / natural.width, box.height / natural.height)
    case .cover: scale = max(box.width / natural.width, box.height / natural.height)
    case .scaleDown: scale = min(1, min(box.width / natural.width, box.height / natural.height))
    }
    return CGSize(width: natural.width * scale, height: natural.height * scale)
}
