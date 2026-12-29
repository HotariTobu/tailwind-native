import SwiftUI

extension Button {
    /// Native ButtonStyle drives pressed state, including keyboard activation.
    /// Vary label utility values using the supplied pressed state.
    /// Apply this control-specific utility before generic view modifiers.
    @MainActor public func pressed<PressedLabel: View>(
        _ transform: @escaping (ButtonStyleConfiguration.Label, Bool) -> PressedLabel
    ) -> some View {
        self.buttonStyle(TWPressedButtonStyle(transform: transform))
    }
}

private struct TWPressedButtonStyle<PressedLabel: View>: ButtonStyle {
    let transform: (ButtonStyleConfiguration.Label, Bool) -> PressedLabel
    func makeBody(configuration: Configuration) -> some View {
        transform(configuration.label, configuration.isPressed)
    }
}
