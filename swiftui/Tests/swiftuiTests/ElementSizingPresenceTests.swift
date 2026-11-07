import SwiftUI
import Testing
@testable import swiftui

@MainActor struct ElementSizingPresenceTests {
    @Test func explicitAutoZAndAbsentZHaveDifferentPresence() {
        #expect(TWElementState([]).ownZ == nil)
        #expect(TWElementState([.z(2),.z(0)]).ownZ == 0)
        #expect(TWElementState([.z(0),.z(2)]).ownZ == 2)
    }
    @Test func coldScalarMetadataKeepsFractionsAndExplicitNilResets() {
        let declared = TWElementSizingMetadata(TWResolvedSizeOptions(widthFraction: 0.5, elementPresence: .width))
        let cold = declared.applying(to: TWSizingTraits())
        #expect(cold.widthFraction == 0.5 && cold.hasWidth && cold.projectsIntrinsicWidth)
        var stale = cold; stale.maxWidth = 100
        let cleared = TWElementSizingMetadata(TWResolvedSizeOptions(elementPresence: [.width, .maxWidth])).applying(to: stale)
        #expect(cleared.widthFraction == nil && !cleared.hasWidth && !cleared.projectsIntrinsicWidth && cleared.maxWidth == nil)
    }
    @Test func explicitAutoAndNoneResetRawAndResolvedProperties() {
        let initial=TWSizeOptions(width:.points(80),minWidth:.points(12),maxWidth:.points(100),widthFraction:0.5)
        let raw=initial.merged(TWSizeOptions(elementPresence:[.width,.maxWidth]))
        #expect(raw.width==nil && raw.widthFraction==nil && raw.maxWidth==nil)
        #expect(raw.minWidth != nil && raw.hasDeclarations)
        #expect(raw.elementFields.contains([.width,.maxWidth]))
        let state=TWElementState([
            .sizing(TWElementSizingDeclaration(TWResolvedSizeOptions(width:80,minWidth:12,maxWidth:100,widthFraction:0.5))),
            .sizing(TWElementSizingDeclaration(TWResolvedSizeOptions(),fields:[.width,.maxWidth]))
        ])
        #expect(state.sizing.width==nil && state.sizing.widthFraction==nil && state.sizing.maxWidth==nil)
        #expect(state.sizing.minWidth==12 && state.sizingFields.contains([.width,.maxWidth]))
    }
    @Test func laterValuesKeepTheOriginalAllocationContextAndInstanceScopeCapability() {
        let first=TWPreferredSizeContext(),later=TWPreferredSizeContext()
        let state=TWElementState([
            .sizing(TWElementSizingDeclaration(TWResolvedSizeOptions(width:80),context:first)),
            .sizing(TWElementSizingDeclaration(TWResolvedSizeOptions(width:120),context:later)),
            .sizing(TWElementSizingDeclaration(TWResolvedSizeOptions(),fields:.width,context:later))
        ])
        #expect(state.preferredContext===first && state.sizing.width==nil)
        let native=Color.clear.frame(width:20,height:10)
        #expect((native as? any TWElementDeclarationSource)?.twHasElementScope != true)
        #expect(TWPreferredSize(content:native,options:TWSizeOptions()).twHasElementScope==false)
        #expect(TWPreferredSize(content:native,options:TWSizeOptions(),elementFields:.width).twHasElementScope)
        #expect(TWPreferredSize(content:native,width:80).twHasElementScope)
    }
}
