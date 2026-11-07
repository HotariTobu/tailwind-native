#if os(macOS)
import SwiftUI
import Testing
import swiftui

struct PointerPlatformVariantTests {
    @MainActor @Test func desktopVariantsEvaluateOnceAndSelectNativeText() {
        var conditions: [Bool] = []
        let primary: Text = Text(verbatim: "initial")
            .pointerFine { original, matches in
                conditions.append(matches)
                return matches ? Text(verbatim: "primary fine") : original
            }
            .pointerCoarse { original, matches in
                conditions.append(matches)
                return matches ? Text(verbatim: "primary coarse") : original
            }
            .pointerNone { original, matches in
                conditions.append(matches)
                return matches ? Text(verbatim: "primary none") : original
            }
        let otherCapabilities: Text = primary
            .anyPointerCoarse { original, matches in
                conditions.append(matches)
                return matches ? Text(verbatim: "any coarse") : original
            }
            .anyPointerNone { original, matches in
                conditions.append(matches)
                return matches ? Text(verbatim: "any none") : original
            }
        let result = otherCapabilities.anyPointerFine { original, matches in
            conditions.append(matches)
            #expect(original == Text(verbatim: "primary fine"))
            return matches ? Text(verbatim: "any fine") : original
        }
        #expect(conditions == [true, false, false, false, false, true])
        #expect(result == Text(verbatim: "any fine"))
    }
}
#endif
