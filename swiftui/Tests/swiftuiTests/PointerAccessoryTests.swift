import Testing
@testable import swiftui

struct PointerAccessoryTests {
    @Test func mouseInventoryAndPencilIntentContributeIndependently() {
        let start = ContinuousClock().now
        var state = TWPointerAccessoryState(hasMouse: false, expectsPencil: false)
        #expect(!state.hasFinePointer(at: start))
        state.hasMouse = true
        #expect(state.hasFinePointer(at: start))
        state.updatePencilExpectation(true, now: start)
        state.hasMouse = false
        #expect(state.hasFinePointer(at: start))
        state.updatePencilExpectation(false, now: start)
        #expect(state.hasFinePointer(at: start.advanced(by: .seconds(599))))
        #expect(!state.hasFinePointer(at: start.advanced(by: .seconds(600))))
        state.hasMouse = true
        #expect(state.hasFinePointer(at: start.advanced(by: .seconds(601))))
    }

    @Test func resumedPencilIntentCancelsPreviousExpiry() {
        let start = ContinuousClock().now
        var state = TWPointerAccessoryState(hasMouse: false, expectsPencil: true)
        state.updatePencilExpectation(false, now: start)
        state.updatePencilExpectation(true, now: start.advanced(by: .seconds(599)))
        #expect(state.pencilExpiration == nil)
        #expect(state.hasFinePointer(at: start.advanced(by: .seconds(600))))

        state.updatePencilExpectation(false, now: start.advanced(by: .seconds(601)))
        #expect(state.hasFinePointer(at: start.advanced(by: .seconds(1200))))
        #expect(!state.hasFinePointer(at: start.advanced(by: .seconds(1201))))
    }
}
