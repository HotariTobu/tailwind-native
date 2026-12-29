import SwiftUI

extension TW {
    public indirect enum ChildCondition: Sendable {
        case first, last, only, odd, even
        case nth(a: Int, b: Int)
        case nthLast(a: Int, b: Int)
        case not(ChildCondition)
        case all([ChildCondition])
        case any([ChildCondition])
    }

    /// Collection indices are zero-based; an+b uses one-based positions and n >= 0.
    public static func matchesChild(_ condition: ChildCondition, index: Int, count: Int) -> Bool {
        precondition(index >= 0 && index < count, "Child index must belong to the collection")
        func nth(_ ordinal: Int, _ a: Int, _ b: Int) -> Bool {
            if a == 0 { return ordinal == b }
            if a < 0 { return ordinal <= b && (ordinal - b) % a == 0 }
            guard ordinal >= b else { return false }
            let remainder = b % a
            return ordinal % a == (remainder < 0 ? remainder + a : remainder)
        }
        func matches(_ condition: ChildCondition) -> Bool {
            switch condition {
            case .first: index == 0
            case .last: index == count - 1
            case .only: count == 1
            case .odd: index % 2 == 0
            case .even: index % 2 == 1
            case .nth(let a, let b): nth(index + 1, a, b)
            case .nthLast(let a, let b): nth(count - index, a, b)
            case .not(let value): !matches(value)
            case .all(let values): values.allSatisfy(matches)
            case .any(let values): values.contains(where: matches)
            }
        }
        return matches(condition)
    }
}

extension View {
    /// Supply the position from the native collection; the original view stays in place.
    public func atChild<Content: View>(
        _ condition: TW.ChildCondition, index: Int, count: Int,
        @ViewBuilder transform: (Self, Bool) -> Content
    ) -> some View {
        variant(TW.matchesChild(condition, index: index, count: count), transform: transform)
    }
}
