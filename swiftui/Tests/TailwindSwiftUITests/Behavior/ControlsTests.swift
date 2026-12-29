import SwiftUI
import Testing

@testable import TailwindSwiftUI

#if os(macOS)
    @Suite
    struct ControlsTests {
        @Test
        @MainActor
        func buttonPressedInvokesTransformWithUnpressedStateAndReplacesNativeChrome() {
            var observedStates: [Bool] = []

            let styledButton = Button("Save") {}
                .pressed { label, isPressed in
                    observedStates.append(isPressed)
                    return
                        label
                        .frame(width: 90, height: 32)
                        .bg(isPressed ? TW.Palette.indigo700 : TW.Palette.indigo500)
                }

            let host = hostAndMeasure(styledButton, size: CGSize(width: 200, height: 80))

            #expect(observedStates.contains(false))
            #expect(abs(host.fittingSize.width - 90) < 1)
            #expect(abs(host.fittingSize.height - 32) < 1)
        }
    }
#endif
