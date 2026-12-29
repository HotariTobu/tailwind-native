import SwiftUI
import Testing

@testable import TailwindSwiftUI

#if os(macOS)
    import AppKit

    @MainActor
    private func collectCursorRegions(in root: NSView) -> [TWCursorRegionView] {
        var result: [TWCursorRegionView] = []
        if let region = root as? TWCursorRegionView {
            result.append(region)
        }
        for child in root.subviews {
            result.append(contentsOf: collectCursorRegions(in: child))
        }
        return result
    }
#endif

@MainActor
private final class PointerVariantRecorder {
    var flags: [String: Bool] = [:]
    func record(_ key: String, _ value: Bool) {
        flags[key] = value
    }
}

@Suite
struct PointerTests {
    #if os(macOS)
        @Test
        @MainActor
        func cursorModifierInstallsAppKitCursorForFallbackStylesAndNilForPointerStyleBackedStyles() {
            let view = VStack(spacing: 4) {
                Color.blue.frame(width: 40, height: 20).cursor(.notAllowed)
                Color.green.frame(width: 40, height: 20).cursor(.copy)
                Color.orange.frame(width: 40, height: 20).cursor(.contextMenu)
                Color.purple.frame(width: 40, height: 20).cursor(.alias)
                Color.red.frame(width: 40, height: 20).cursor(.pointer)
                Color.gray.frame(width: 40, height: 20).cursor(.none)
            }
            .frame(width: 80, height: 160)

            let host = hostAndMeasure(view, size: CGSize(width: 80, height: 160))
            let regions = collectCursorRegions(in: host)

            #expect(regions.count == 6)
            let nonNilCursors = regions.compactMap(\.nativeCursor)
            #expect(nonNilCursors.count == 4)
            #expect(nonNilCursors.contains { $0 === NSCursor.operationNotAllowed })
            #expect(nonNilCursors.contains { $0 === NSCursor.dragCopy })
            #expect(nonNilCursors.contains { $0 === NSCursor.contextualMenu })
            #expect(nonNilCursors.contains { $0 === NSCursor.dragLink })
            // Cursor regions must never intercept hit testing
            #expect(regions.allSatisfy { $0.hitTest(.zero) == nil })
        }

        @Test
        @MainActor
        func pointerVariantsEvaluateFineDesktopCapabilitiesOnMacOS() {
            let recorder = PointerVariantRecorder()

            let view = Text("Pointer Target")
                .pointerFine { view, active in
                    let _ = recorder.record("pointerFine", active)
                    return view
                }
                .pointerCoarse { view, active in
                    let _ = recorder.record("pointerCoarse", active)
                    return view
                }
                .pointerNone { view, active in
                    let _ = recorder.record("pointerNone", active)
                    return view
                }
                .anyPointerFine { view, active in
                    let _ = recorder.record("anyPointerFine", active)
                    return view
                }
                .anyPointerCoarse { view, active in
                    let _ = recorder.record("anyPointerCoarse", active)
                    return view
                }
                .anyPointerNone { view, active in
                    let _ = recorder.record("anyPointerNone", active)
                    return view
                }
                .frame(width: 160, height: 40)

            let _ = hostAndMeasure(view, size: CGSize(width: 160, height: 40))

            #expect(recorder.flags["pointerFine"] == true)
            #expect(recorder.flags["pointerCoarse"] == false)
            #expect(recorder.flags["pointerNone"] == false)
            #expect(recorder.flags["anyPointerFine"] == true)
            #expect(recorder.flags["anyPointerCoarse"] == false)
            #expect(recorder.flags["anyPointerNone"] == false)
        }
    #endif
}
