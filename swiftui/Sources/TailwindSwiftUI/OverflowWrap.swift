import SwiftUI

public extension TW {
    /// Emergency wrapping and intrinsic sizing are separate parts of this policy.
    enum OverflowWrap: Sendable { case normal, breakWord, anywhere }
}

struct TWOverflowWrapDeclaration: Equatable, Sendable {
    var policy: TW.OverflowWrap
    var allowsWrapping: Bool
    var permitsEmergencyBreaks: Bool { allowsWrapping && policy != .normal }
    var intrinsicWrapping: TW.TextIntrinsicWrap {
        guard allowsWrapping else { return .nowrap }
        return policy == .anywhere ? .anywhere : .normal
    }
}

public extension View {
    /// Supplies the intrinsic-sizing part of overflow-wrap without replacing the native view or its text.
    /// Native wrapping must be configured on the original control. This does not suppress its emergency breaks.
    func textIntrinsic(_ source: AttributedString, overflowWrap: TW.OverflowWrap,
                       allowsWrapping: Bool = true, hyphens: TW.TextIntrinsicHyphens = .manual,
                       _ active: Bool = true) -> some View {
        let declaration = TWOverflowWrapDeclaration(policy: overflowWrap, allowsWrapping: allowsWrapping)
        return textIntrinsic(source, wrapping: declaration.intrinsicWrapping, hyphens: hyphens, active)
    }
    /// Uses overflow-wrap's source-aware minimum-content contribution on the original native view.
    func wMin(_ source: AttributedString, overflowWrap: TW.OverflowWrap,
              allowsWrapping: Bool = true, hyphens: TW.TextIntrinsicHyphens = .manual,
              _ active: Bool = true) -> some View {
        let declaration = TWOverflowWrapDeclaration(policy: overflowWrap, allowsWrapping: allowsWrapping)
        return wMin(source, wrapping: declaration.intrinsicWrapping, hyphens: hyphens, active)
    }
}
