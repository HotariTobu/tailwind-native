import SwiftUI
import Testing

@testable import TailwindSwiftUI

@MainActor
private final class VariantRecorder {
    var flags: [String: Bool] = [:]
    func record(_ key: String, _ value: Bool) {
        flags[key] = value
    }
}

@Suite
struct VariantsTests {
    #if os(macOS)
        @Test
        @MainActor
        func groupStatesCombinedWithDarkAndDisabledEvaluateCorrectly() {
            let recorder = VariantRecorder()

            let view = VStack(spacing: 4) {
                Text("Item")
                    .groupHover { view, active in
                        let _ = recorder.record("groupHover", active)
                        return view
                    }
                    .groupPressed { view, active in
                        let _ = recorder.record("groupPressed", active)
                        return view
                    }
                    .groupFocus { view, active in
                        let _ = recorder.record("groupFocus", active)
                        return view
                    }
                    .groupChecked { view, active in
                        let _ = recorder.record("groupChecked", active)
                        return view
                    }
                    .groupInvalid { view, active in
                        let _ = recorder.record("groupInvalid", active)
                        return view
                    }
                    .groupDisabled { view, active in
                        let _ = recorder.record("groupDisabled", active)
                        return view
                    }
                    .dark { view, active in
                        let _ = recorder.record("dark", active)
                        return view
                    }
                    .disabled { view, active in
                        let _ = recorder.record("disabled", active)
                        return view
                    }
            }
            .group(hovered: true, pressed: true, focused: true, checked: true, invalid: true)
            .disabled(true)
            .environment(\.colorScheme, .dark)
            .frame(width: 200, height: 60)

            let _ = hostAndMeasure(view, size: CGSize(width: 200, height: 60))

            #expect(recorder.flags["groupHover"] == true)
            #expect(recorder.flags["groupPressed"] == true)
            #expect(recorder.flags["groupFocus"] == true)
            #expect(recorder.flags["groupChecked"] == true)
            #expect(recorder.flags["groupInvalid"] == true)
            #expect(recorder.flags["groupDisabled"] == true)
            #expect(recorder.flags["dark"] == true)
            #expect(recorder.flags["disabled"] == true)
        }

        @Test
        @MainActor
        func peerStatesMatchPrecedingSiblingOnly() {
            let scope = TWPeerScope()
            let recorder = VariantRecorder()

            let view = VStack(spacing: 4) {
                Text("Input")
                    .peer(scope, index: 0, checked: true, invalid: true, readOnly: true, required: true)

                Text("Helper")
                    .peerChecked(scope: scope, index: 1) { view, active in
                        let _ = recorder.record("peerChecked", active)
                        return view
                    }
                    .peerInvalid(scope: scope, index: 1) { view, active in
                        let _ = recorder.record("peerInvalid", active)
                        return view
                    }
                    .peerRequired(scope: scope, index: 1) { view, active in
                        let _ = recorder.record("peerRequired", active)
                        return view
                    }
                    .peerReadOnly(scope: scope, index: 1) { view, active in
                        let _ = recorder.record("peerReadOnly", active)
                        return view
                    }
            }
            .frame(width: 200, height: 80)

            let _ = hostAndMeasure(view, size: CGSize(width: 200, height: 80))

            #expect(recorder.flags["peerChecked"] == true)
            #expect(recorder.flags["peerInvalid"] == true)
            #expect(recorder.flags["peerRequired"] == true)
            #expect(recorder.flags["peerReadOnly"] == true)
            #expect(!scope.matches(.checked, before: 0))
            #expect(scope.matches(.checked, before: 1))
        }

        @Test
        @MainActor
        func environmentVariantEvaluatesContrastLess() {
            let recorder = VariantRecorder()

            let view = VStack(spacing: 4) {
                Text("ContrastLess Active")
                    .contrastLess { view, active in
                        let _ = recorder.record("contrastLessActive", active)
                        return view
                    }
                    .reducedContrastPreference(true)

                Text("ContrastLess Default")
                    .contrastLess { view, active in
                        let _ = recorder.record("contrastLessDefault", active)
                        return view
                    }
            }
            .frame(width: 240, height: 80)

            let _ = hostAndMeasure(view, size: CGSize(width: 240, height: 80))

            #expect(recorder.flags["contrastLessActive"] == true)
            #expect(recorder.flags["contrastLessDefault"] == false)
        }

        @Test
        @MainActor
        func enabledVariantEvaluatesBothStates() {
            let recorder = VariantRecorder()

            let view = VStack(spacing: 4) {
                Text("Enabled Default")
                    .enabled { view, active in
                        let _ = recorder.record("enabledDefault", active)
                        return view
                    }
                Text("Enabled When Disabled")
                    .enabled { view, active in
                        let _ = recorder.record("enabledWhenDisabled", active)
                        return view
                    }
                    .disabled(true)
            }
            .frame(width: 240, height: 80)

            let _ = hostAndMeasure(view, size: CGSize(width: 240, height: 80))

            #expect(recorder.flags["enabledDefault"] == true)
            #expect(recorder.flags["enabledWhenDisabled"] == false)
        }

        @Test
        @MainActor
        func contrastMoreMotionTransparencyAndHoverVariantsEvaluateCorrectly() {
            struct EnvironmentProbe: View {
                @Environment(\.colorSchemeContrast) private var contrast
                @Environment(\.accessibilityReduceMotion) private var reduceMotion
                @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
                let recorder: VariantRecorder
                var body: some View {
                    let _ = recorder.record("envContrastIncreased", contrast == .increased)
                    let _ = recorder.record("envReduceMotion", reduceMotion)
                    let _ = recorder.record("envReduceTransparency", reduceTransparency)
                    return Color.clear.frame(width: 1, height: 1)
                }
            }

            let recorder = VariantRecorder()

            let view = VStack(spacing: 4) {
                EnvironmentProbe(recorder: recorder)

                Text("ContrastMore")
                    .contrastMore { view, active in
                        let _ = recorder.record("contrastMore", active)
                        return view
                    }

                Text("Motion")
                    .motionSafe { view, active in
                        let _ = recorder.record("motionSafe", active)
                        return view
                    }
                    .motionReduce { view, active in
                        let _ = recorder.record("motionReduce", active)
                        return view
                    }

                Text("Transparency")
                    .transparencySafe { view, active in
                        let _ = recorder.record("transparencySafe", active)
                        return view
                    }
                    .transparencyReduce { view, active in
                        let _ = recorder.record("transparencyReduce", active)
                        return view
                    }

                Text("Hover")
                    .hover { view, active in
                        let _ = recorder.record("hoverInitial", active)
                        return view
                    }
            }
            .frame(width: 240, height: 140)

            let _ = hostAndMeasure(view, size: CGSize(width: 240, height: 140))

            let envContrastIncreased = recorder.flags["envContrastIncreased"]
            #expect(envContrastIncreased != nil)
            #expect(recorder.flags["contrastMore"] == envContrastIncreased)

            let envReduceMotion = recorder.flags["envReduceMotion"]
            #expect(envReduceMotion != nil)
            #expect(recorder.flags["motionReduce"] == envReduceMotion)
            #expect(recorder.flags["motionSafe"] == !(envReduceMotion ?? true))

            let envReduceTransparency = recorder.flags["envReduceTransparency"]
            #expect(envReduceTransparency != nil)
            #expect(recorder.flags["transparencyReduce"] == envReduceTransparency)
            #expect(recorder.flags["transparencySafe"] == !(envReduceTransparency ?? true))

            #expect(recorder.flags["hoverInitial"] == false)
        }

        @Test
        @MainActor
        func focusVariantEvaluatesBothStates() {
            let recorder = VariantRecorder()

            let view = VStack(spacing: 4) {
                TextField("Focused", text: .constant(""))
                    .focus(true) { view, active in
                        let _ = recorder.record("focusTrue", active)
                        return view
                    }

                TextField("Unfocused", text: .constant(""))
                    .focus(false) { view, active in
                        let _ = recorder.record("focusFalse", active)
                        return view
                    }
            }
            .frame(width: 240, height: 80)

            let _ = hostAndMeasure(view, size: CGSize(width: 240, height: 80))

            #expect(recorder.flags["focusTrue"] == true)
            #expect(recorder.flags["focusFalse"] == false)
        }
    #endif
}
