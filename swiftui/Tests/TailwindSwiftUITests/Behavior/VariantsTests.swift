import SwiftUI
@testable import TailwindSwiftUI
import Testing

@MainActor
private final class VariantRecorder {
    var flags: [String: Bool] = [:]
    func record(_ key: String, _ value: Bool) {
        flags[key] = value
    }
}

@Suite
struct VariantsTests {
    @Test
    func orientationMatchesLandscapeAndPortrait() {
        #expect(TW.Orientation.landscape.matches(width: 800, height: 600))
        #expect(!TW.Orientation.portrait.matches(width: 800, height: 600))
        #expect(TW.Orientation.portrait.matches(width: 600, height: 800))
        #expect(!TW.Orientation.landscape.matches(width: 600, height: 800))
        // Square is portrait by CSS media query convention (height >= width)
        #expect(TW.Orientation.portrait.matches(width: 500, height: 500))
        #expect(!TW.Orientation.landscape.matches(width: 500, height: 500))
    }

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
    func environmentVariantsEvaluateContrastLessPrintAndOrientation() {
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

            Text("Print Active")
                .print { view, active in
                    let _ = recorder.record("printActive", active)
                    return view
                }
                .printMode(true)

            Text("Print Default")
                .print { view, active in
                    let _ = recorder.record("printDefault", active)
                    return view
                }

            Text("Orientation")
                .landscape(width: 800, height: 600) { view, active in
                    let _ = recorder.record("landscape800x600", active)
                    return view
                }
                .portrait(width: 800, height: 600) { view, active in
                    let _ = recorder.record("portrait800x600", active)
                    return view
                }
                .portrait(width: 600, height: 800) { view, active in
                    let _ = recorder.record("portrait600x800", active)
                    return view
                }
        }
        .frame(width: 240, height: 140)

        let _ = hostAndMeasure(view, size: CGSize(width: 240, height: 140))

        #expect(recorder.flags["contrastLessActive"] == true)
        #expect(recorder.flags["contrastLessDefault"] == false)
        #expect(recorder.flags["printActive"] == true)
        #expect(recorder.flags["printDefault"] == false)
        #expect(recorder.flags["landscape800x600"] == true)
        #expect(recorder.flags["portrait800x600"] == false)
        #expect(recorder.flags["portrait600x800"] == true)
    }
    #endif
}
