import SwiftUI
import Testing
@testable import swiftui

@Test(arguments: [false, true])
func nativeRoundedSnapBoundariesRemainInsideTheMeasuredRange(horizontal: Bool) {
    // Actual scale-2 native offset 8027.5 and SwiftUI measurement 8027.586206896551.
    let start: CGFloat = 8027.586206896551
    let frame = horizontal ? CGRect(x: start, y: 0, width: 80, height: 80)
        : CGRect(x: 0, y: start, width: 80, height: 80)
    let leading = twMeasuredSnapChoice(frames: [frame], horizontal: horizontal, proposed: 8027.5,
        viewport: 100, alignment: .start, before: 0, after: 0, containmentTolerance: 0.5 / 2)
    #expect(leading?.offset == start)
    let trailing = twMeasuredSnapChoice(frames: [frame], horizontal: horizontal, proposed: start - 20 + 0.125,
        viewport: 100, alignment: .end, before: 0, after: 0, containmentTolerance: 0.5 / 2)
    #expect(trailing?.offset == start - 20)
}

@Test(arguments: [CGFloat(1), CGFloat(2), CGFloat(3)])
func snapContainmentRejectsDestinationsBeyondHalfANativePixel(scale: CGFloat) {
    let frame = CGRect(x: 100, y: 0, width: 80, height: 80)
    let tolerance = 0.5 / scale
    #expect(twMeasuredSnapChoice(frames: [frame], horizontal: true, proposed: 100 - tolerance - 0.01,
        viewport: 100, alignment: .start, before: 0, after: 0, containmentTolerance: tolerance) == nil)
    #expect(twMeasuredSnapChoice(frames: [frame], horizontal: true, proposed: 80 + tolerance + 0.01,
        viewport: 100, alignment: .end, before: 0, after: 0, containmentTolerance: tolerance) == nil)
}

@Test func snapContainmentKeepsUnknownLazyDestinationsOutsideTheMeasuredRange() {
    let frame = CGRect(x: 100.2, y: 0, width: 80, height: 80)
    #expect(twMeasuredSnapChoice(frames: [frame], horizontal: true, proposed: 100,
        viewport: 100, alignment: .start, before: 0, after: 0) == nil)
    #expect(twMeasuredSnapChoice(frames: [frame], horizontal: true, proposed: 100,
        viewport: 100, alignment: .start, before: 0, after: 0, containmentTolerance: 0.5 / 3) == nil)
    #expect(twMeasuredSnapChoice(frames: [frame], horizontal: true, proposed: 100,
        viewport: 100, alignment: .start, before: 0, after: 0, containmentTolerance: 0.5 / 2)?.offset == frame.minX)
    #expect(twMeasuredSnapChoice(frames: [frame], horizontal: true, proposed: 0,
        viewport: 100, alignment: .start, before: 0, after: 0, containmentTolerance: 0.5 / 2) == nil)
    #expect(twMeasuredSnapChoice(frames: [frame], horizontal: true, proposed: 0,
        viewport: 100, alignment: .start, before: 0, after: 0, preferredIndex: 0, containmentTolerance: 0.5 / 2)?.offset == frame.minX)
}
