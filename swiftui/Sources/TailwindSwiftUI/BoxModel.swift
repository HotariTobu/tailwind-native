import SwiftUI

extension TW {
    /// The box to which authored width, height and their bounds apply.
    public enum BoxSizing: Equatable, Sendable { case border, content }
}

/// Percentage padding uses the containing block's inline size for every edge.
/// An unresolved percentage contributes zero to an intrinsic size calculation.
enum TWBoxPaddingLength: Equatable, Sendable {
    case points(CGFloat)
    case fraction(Double)
    func resolve(inlineReference: CGFloat?, nativeScale: CGFloat = 1) -> CGFloat {
        precondition(nativeScale.isFinite && nativeScale > 0)
        switch self {
        case .points(let value):
            precondition(value.isFinite && value >= 0)
            return value * nativeScale
        case .fraction(let value):
            precondition(value.isFinite && value >= 0)
            guard let inlineReference else { return 0 }
            precondition(inlineReference.isFinite && inlineReference >= 0)
            return inlineReference * CGFloat(value)
        }
    }
}

/// CSS geometry, independent of the native view graph and measurement transport.
/// All inputs are resolved logical points. Margins are deliberately absent.
struct TWBoxAxis: Equatable, Sendable {
    let content: CGFloat
    let paddingBox: CGFloat
    let borderBox: CGFloat

    static func resolve(
        declared: CGFloat?, minimum: CGFloat? = nil, maximum: CGFloat? = nil,
        intrinsicContent: CGFloat, padding: CGFloat, border: CGFloat,
        sizing: TW.BoxSizing = .border, intrinsicKeyword: Bool = false
    ) -> Self {
        precondition([intrinsicContent, padding, border].allSatisfy { $0.isFinite && $0 >= 0 })
        precondition([declared, minimum, maximum].compactMap { $0 }.allSatisfy { $0.isFinite && $0 >= 0 })
        let insets = padding + border
        func borderLength(_ length: CGFloat) -> CGFloat {
            sizing == .content ? length + insets : max(insets, length)
        }
        // Intrinsic keywords always describe intrinsic content; box-sizing only
        // changes how definite lengths (including min/max) are interpreted.
        let preferred =
            intrinsicKeyword || declared == nil
            ? intrinsicContent + insets : borderLength(declared!)
        let low = minimum.map(borderLength) ?? insets
        let high = max(low, maximum.map(borderLength) ?? .infinity)
        let outer = min(max(preferred, low), high)
        return Self(content: max(0, outer - insets), paddingBox: max(0, outer - border), borderBox: outer)
    }
}
