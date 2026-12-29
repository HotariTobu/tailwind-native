import SwiftUI

private struct TWPrintModeKey: EnvironmentKey {
    static let defaultValue = false
}

private struct TWReducedContrastPreferenceKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    fileprivate var twPrintMode: Bool {
        get { self[TWPrintModeKey.self] }
        set { self[TWPrintModeKey.self] = newValue }
    }

    fileprivate var twReducedContrastPreference: Bool {
        get { self[TWReducedContrastPreferenceKey.self] }
        set { self[TWReducedContrastPreferenceKey.self] = newValue }
    }
}

private struct DarkVariant<Base: View, Content: View>: View, TWVariantDeclarationSource {
    @Environment(\.colorScheme) private var scheme
    let base: Base
    var twVariantDeclarations = TWVariantDeclarations()
    let transform: (Base, Bool) -> Content
    var body: some View {
        TWVariantContent(content: transform(base, scheme == .dark), declarations: twVariantDeclarations)
    }
}
private struct EnvironmentVariant<Base: View, Content: View>: View, TWVariantDeclarationSource {
    @Environment(\.self) private var environment
    let base: Base
    let matches: (EnvironmentValues) -> Bool
    var twVariantDeclarations = TWVariantDeclarations()
    let transform: (Base, Bool) -> Content
    var body: some View {
        TWVariantContent(content: transform(base, matches(environment)), declarations: twVariantDeclarations)
    }
}
private struct HoverVariant<Base: View, Content: View>: View, TWVariantDeclarationSource {
    @State private var hovered = false
    let base: Base
    var twVariantDeclarations = TWVariantDeclarations()
    let transform: (Base, Bool) -> Content
    var body: some View {
        #if os(macOS) || os(iOS)
            TWVariantContent(content: transform(base, hovered), declarations: twVariantDeclarations).onHover {
                hovered = $0
            }
        #else
            TWVariantContent(content: transform(base, false), declarations: twVariantDeclarations)
        #endif
    }
}
extension View {
    /// Matches the native enabled environment without changing control availability.
    public func enabled<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        EnvironmentVariant(base: self, matches: { $0.isEnabled }, transform: transform)
    }
    /// Matches the native disabled environment without changing control availability.
    public func disabled<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        EnvironmentVariant(base: self, matches: { !$0.isEnabled }, transform: transform)
    }
    public func contrastMore<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        EnvironmentVariant(base: self, matches: { $0.colorSchemeContrast == .increased }, transform: transform)
    }
    /// Supplies the user's reduced-contrast preference from the app's settings.
    public func reducedContrastPreference(_ enabled: Bool = true) -> some View {
        environment(\.twReducedContrastPreference, enabled)
    }
    /// Matches a reduced-contrast preference while the system uses standard contrast.
    public func contrastLess<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        EnvironmentVariant(
            base: self,
            matches: {
                $0.twReducedContrastPreference && $0.colorSchemeContrast == .standard
            }, transform: transform)
    }
    public func rtl<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        EnvironmentVariant(base: self, matches: { $0.layoutDirection == .rightToLeft }, transform: transform)
    }
    public func ltr<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        EnvironmentVariant(base: self, matches: { $0.layoutDirection == .leftToRight }, transform: transform)
    }
    public func transparencyReduce<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content)
        -> some View
    {
        EnvironmentVariant(base: self, matches: { $0.accessibilityReduceTransparency }, transform: transform)
    }
    public func transparencySafe<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content)
        -> some View
    {
        EnvironmentVariant(base: self, matches: { !$0.accessibilityReduceTransparency }, transform: transform)
    }
    public func motionReduce<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        EnvironmentVariant(base: self, matches: { $0.accessibilityReduceMotion }, transform: transform)
    }
    public func motionSafe<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        EnvironmentVariant(base: self, matches: { !$0.accessibilityReduceMotion }, transform: transform)
    }
    /// Marks the view tree rendered by the app's print host.
    public func printMode(_ enabled: Bool = true) -> some View {
        environment(\.twPrintMode, enabled)
    }
    /// Supplies the print condition to a utility applied to the original view.
    public func print<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        EnvironmentVariant(base: self, matches: { $0.twPrintMode }, transform: transform)
    }
    /// Receives the current dark-mode state; vary utility values without replacing the view.
    public func dark<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        DarkVariant(base: self, transform: transform)
    }
    /// Receives hover state on platforms with pointing devices, or false elsewhere.
    public func hover<Content: View>(@ViewBuilder _ transform: @escaping (Self, Bool) -> Content) -> some View {
        HoverVariant(base: self, transform: transform)
    }

}

extension View {
    /// Arbitrary point values support custom viewport or container breakpoints.
    public func at<Content: View>(
        minWidth: Double? = nil, maxWidth: Double? = nil, width: Double,
        @ViewBuilder _ transform: (Self, Bool) -> Content
    ) -> some View {
        variant(TW.matchesWidth(width, min: minWidth, max: maxWidth), transform: transform)
    }
}
extension TW {
    public static func matchesWidth(_ width: Double, min: Double? = nil, max: Double? = nil) -> Bool {
        precondition(width.isFinite && width >= 0, "Width must be finite and nonnegative")
        precondition(min.map { $0.isFinite && $0 >= 0 } ?? true, "Minimum width must be finite and nonnegative")
        precondition(max.map { $0.isFinite && $0 >= 0 } ?? true, "Maximum width must be finite and nonnegative")
        return (min.map { width >= $0 } ?? true) && (max.map { width < $0 } ?? true)
    }
}

extension TW {
    public enum Orientation: Sendable {
        case portrait, landscape
        public func matches(width: Double, height: Double) -> Bool {
            precondition(
                width.isFinite && height.isFinite && width >= 0 && height >= 0, "Size must be finite and nonnegative")
            return self == .portrait ? height >= width : width > height
        }
    }
}
extension View {
    public func portrait<Content: View>(
        width: Double, height: Double, @ViewBuilder _ transform: (Self, Bool) -> Content
    ) -> some View {
        variant(TW.Orientation.portrait.matches(width: width, height: height), transform: transform)
    }
    public func landscape<Content: View>(
        width: Double, height: Double, @ViewBuilder _ transform: (Self, Bool) -> Content
    ) -> some View {
        variant(TW.Orientation.landscape.matches(width: width, height: height), transform: transform)
    }
}
