import SwiftUI
import Testing
@testable import swiftui

@Test func flexDistributesSpaceByGrowAndScaledShrink() {
    #expect(twFlexLengths([.init(basis: 20, grow: 1), .init(basis: 20, grow: 3)],
                          available: 100, gap: 8) == [33, 59])
    #expect(twFlexLengths([.init(basis: 80), .init(basis: 40)],
                          available: 90, gap: 0) == [60, 30])
}

@Test func flexRedistributesAfterFreezingConstraints() {
    #expect(twFlexLengths([.init(basis: 20, grow: 1, maximum: 30),
                           .init(basis: 20, grow: 1)], available: 100, gap: 0) == [30, 70])
    #expect(twFlexLengths([.init(basis: 80, minimum: 70), .init(basis: 40)],
                          available: 90, gap: 0) == [70, 20])
}

@Test func fractionalFlexFactorsCanLeaveSpaceUnused() {
    #expect(twFlexLengths([.init(basis: 20, grow: 0.25), .init(basis: 20, grow: 0.25)],
                          available: 100, gap: 0) == [35, 35])
    #expect(twFlexLengths([.init(basis: 80, shrink: 0.25)],
                          available: 40, gap: 0) == [70])
}

@Test func flexChoosesGrowUsingConstrainedSizesAndFreezesBeforeInitialFreeSpace() {
    #expect(twFlexLengths([.init(basis: 80, grow: 1, maximum: 20),
                           .init(basis: 40, grow: 1, shrink: 0)],
                          available: 100, gap: 0) == [20, 80])
    #expect(twFlexLengths([.init(basis: 80, shrink: 0.25, minimum: 100),
                           .init(basis: 40, shrink: 0.25)],
                          available: 90, gap: 0) == [100, 27.5])
}

@Test func flexSpacingHandlesOverflowAndSingleChild() {
    let between = twFlexDistribution(.between, free: 40, count: 1)
    #expect(between.start == 0 && between.gap == 0)
    let around = twFlexDistribution(.around, free: -20, count: 2)
    #expect(around.start == 0 && around.gap == 0)
}

#if os(macOS)
@MainActor @Test func flexWrapUsesMinMaxConstrainedSizes() throws {
    let maximum = ImageRenderer(content: TWFlex(wrap: .wrap) {
        Color.red.frame(height: 20).basis(20).maxW(5)
        Color.green.frame(height: 20).basis(20).maxW(5)
        Color.blue.frame(height: 20).basis(20).maxW(5)
    }.frame(width: 60))
    #expect(try #require(maximum.cgImage).height == 20)
    let minimum = ImageRenderer(content: TWFlex(wrap: .wrap) {
        Color.red.frame(height: 20).basis(5).minW(10)
        Color.blue.frame(height: 20).basis(5).minW(10)
    }.frame(width: 60))
    #expect(try #require(minimum.cgImage).height == 40)
    let columns = ImageRenderer(content: TWFlex(direction: .column, wrap: .wrap) {
        Color.red.frame(width: 20).basis(20).maxH(5)
        Color.green.frame(width: 20).basis(20).maxH(5)
        Color.blue.frame(width: 20).basis(20).maxH(5)
    }.frame(height: 60))
    #expect(try #require(columns.cgImage).width == 20)
}

@MainActor @Test func wrappedFlexMeasuresSeparateLinesAndAxisGaps() throws {
    let renderer = ImageRenderer(content: TWFlex(wrap: .wrap, gapX: 2, gapY: 3) {
        Color.red.frame(height: 20).basis(10)
        Color.green.frame(height: 20).basis(10)
        Color.blue.frame(height: 20).basis(10)
    }.frame(width: 100))
    let image = try #require(renderer.cgImage)
    #expect(image.width == 100)
    #expect(image.height == 52)
}
#endif

#if os(macOS)
@MainActor @Test func logicalSizingKeepsFlexMinimaAndPhysicalSizesInEitherDirection() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let view = TWFlex(items: .start) {
            Color.red.inlineSize(20).blockSize(5).minInlineSize(15).maxInlineSize(16).minBlockSize(4).maxBlockSize(6)
            Color.blue.inlineSize(20).blockSize(5).minInlineSize(0)
        }.frame(width: 100, height: 20).environment(\.layoutDirection, direction)
        let image = try #require(ImageRenderer(content: view).cgImage)
        #expect(image.width == 100 && image.height == 20)
        let redX = direction == .leftToRight ? 59 : 40
        let blueX = direction == .leftToRight ? 60 : 39
        #expect(try pixel(image: image, x: redX, y: 10)[0] == 255)
        #expect(try pixel(image: image, x: blueX, y: 10)[2] == 255)
    }
}

@MainActor @Test func logicalSizingUsesThemeLengthsAndBoundedParentFractions() throws {
    let themed = Color.red.inlineSize(TW.ThemeLength("inline", fallback: 1))
        .blockSize(TW.ThemeLength("block", fallback: 1))
        .minInlineSize(TW.ThemeLength("min", fallback: 1)).maxInlineSize(TW.ThemeLength("max", fallback: 100))
        .minBlockSize(TW.ThemeLength("blockMin", fallback: 1)).maxBlockSize(TW.ThemeLength("blockMax", fallback: 100))
        .theme(lengths: ["inline": 48, "block": 24, "min": 32, "max": 64, "blockMin": 16, "blockMax": 32])
    let image = try #require(ImageRenderer(content: themed).cgImage)
    #expect(image.width == 48 && image.height == 24)
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let fractional = Color.red.inlineFraction(0.5).blockFraction(0.5)
            .frame(width: 200, height: 100, alignment: .topLeading).environment(\.layoutDirection, direction)
        let inside = direction == .leftToRight ? 50 : 150
        let outside = direction == .leftToRight ? 150 : 50
        #expect(try pixel(fractional, x: inside, y: 25)[3] == 255)
        #expect(try pixel(fractional, x: outside, y: 25)[3] == 0)
        #expect(try pixel(fractional, x: inside, y: 75)[3] == 0)
    }
}
#endif

#if os(macOS)
@MainActor @Test func flexEvenlyDistributesWrappedLinesAcrossDirectionsAndRTL() throws {
    for horizontal in [false, true] {
        for reversed in [false, true] {
            for wrapReverse in [false, true] {
                for rtl in [false, true] {
                    let direction: TW.FlexDirection = horizontal ? (reversed ? .rowReverse : .row) : (reversed ? .columnReverse : .column)
                    let view = TWFlex(direction: direction, wrap: wrapReverse ? .wrapReverse : .wrap,
                        gapX: horizontal ? 2 : 1, gapY: horizontal ? 1 : 2, items: .start, contentAlignment: .evenly) {
                        Color.red.w(5).h(5).flexNone()
                        Color.green.w(5).h(5).flexNone()
                        Color.blue.w(5).h(5).flexNone()
                    }.frame(width: horizontal ? 48 : 104, height: horizontal ? 104 : 48)
                        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                    let image = try #require(ImageRenderer(content: view).cgImage)
                    for (cross, expected) in [(19, 0), (20, 40), (39, 40), (40, 0), (63, 0), (64, 20), (83, 20), (84, 0)] {
                        let flipped = wrapReverse != (!horizontal && rtl)
                        let physical = flipped ? 103 - cross : cross
                        var count = 0
                        for main in 0..<48 {
                            if try pixel(image: image, x: horizontal ? main : physical, y: horizontal ? physical : main)[3] > 128 { count += 1 }
                        }
                        #expect(count == expected)
                    }
                }
            }
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func safeFlexJustificationKeepsTheMainStartVisibleWithoutChangingFittingContent() throws {
    for horizontal in [false, true] {
        for reversed in [false, true] {
            for rtl in [false, true] {
                for end in [false, true] {
                    for safe in [false, true] {
                        for size in [40, 120] {
                            let direction: TW.FlexDirection = horizontal ? (reversed ? .rowReverse : .row) : (reversed ? .columnReverse : .column)
                            let view = TWFlex(direction: direction, justify: end ? .end : .center, items: .start, justifySafe: safe) {
                                Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).w(horizontal ? 10 : 5).h(horizontal ? 5 : 10).flexNone()
                                Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1).w(horizontal ? 10 : 5).h(horizontal ? 5 : 10).flexNone()
                            }.frame(width: horizontal ? CGFloat(size) : 20, height: horizontal ? 20 : CGFloat(size))
                                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                            let image = try #require(ImageRenderer(content: view).cgImage)
                            let free = size - 80
                            let origin = safe && free < 0 ? 0 : (end ? free : free / 2)
                            var first = reversed ? size - origin - 40 : origin
                            var second = reversed ? size - origin - 80 : origin + 40
                            if horizontal && rtl { first = size - first - 40; second = size - second - 40 }
                            for position in 0..<size {
                                let actual = try pixel(image: image, x: horizontal ? position : 10, y: horizontal ? 10 : position)
                                if (first..<(first + 40)).contains(position) { #expect(actual == [255, 0, 0, 255]) }
                                else if (second..<(second + 40)).contains(position) { #expect(actual == [0, 0, 255, 255]) }
                                else { #expect(actual[3] == 0) }
                            }
                        }
                    }
                }
            }
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func safeFlexStaticPositionUsesTheSoleFixedItemMainStart() throws {
    for horizontal in [false, true] {
        for reversed in [false, true] {
            for rtl in [false, true] {
                for justify in [TW.Justify.center, .end] {
                    let direction: TW.FlexDirection = horizontal ? (reversed ? .rowReverse : .row) : (reversed ? .columnReverse : .column)
                    let view = TWFlex(direction: direction, justify: justify, items: .start, justifySafe: true) {
                        Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
                            .w(horizontal ? 20 : 5).h(horizontal ? 5 : 20).absolute()
                    }.frame(width: horizontal ? 40 : 20, height: horizontal ? 20 : 40)
                        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                        .padding(horizontal ? .horizontal : .vertical, 40)
                    let image = try #require(ImageRenderer(content: view).cgImage)
                    let origin = reversed != (horizontal && rtl) ? 0 : 40
                    for position in 0..<120 {
                        let actual = try pixel(image: image, x: horizontal ? position : 10, y: horizontal ? 10 : position)
                        #expect(actual[3] == ((origin..<(origin + 80)).contains(position) ? 255 : 0))
                    }
                }
            }
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func safeFlexLineAlignmentPreservesCrossStartAcrossWrapReverseAndRTL() throws {
    let colors = [Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1),
                  Color(.sRGB, red: 0, green: 1, blue: 0, opacity: 1),
                  Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1)]
    let rgba: [[UInt8]] = [[255, 0, 0, 255], [0, 255, 0, 255], [0, 0, 255, 255]]
    for horizontal in [false, true] {
        for wrapReverse in [false, true] {
            for rtl in [false, true] {
                for end in [false, true] {
                    for safe in [false, true] {
                        for size in [40, 100] {
                            let view = TWFlex(direction: horizontal ? .row : .column, wrap: wrapReverse ? .wrapReverse : .wrap,
                                items: .start, contentAlignment: end ? .end : .center, alignSafe: safe) {
                                ForEach(colors.indices, id: \.self) { index in
                                    colors[index].w(horizontal ? 10 : 5).h(horizontal ? 5 : 10).flexNone()
                                }
                            }.frame(width: horizontal ? 40 : CGFloat(size), height: horizontal ? CGFloat(size) : 40)
                                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                            let image = try #require(ImageRenderer(content: view).cgImage)
                            let free = size - 60
                            let origin = safe && free < 0 ? 0 : (end ? free : free / 2)
                            let flip = wrapReverse != (!horizontal && rtl)
                            let positions = (0..<3).map { index in
                                let value = origin + index * 20
                                return flip ? size - value - 20 : value
                            }
                            for cross in 0..<size {
                                let actual = try pixel(image: image, x: horizontal ? 10 : cross, y: horizontal ? cross : 10)
                                if let index = positions.indices.first(where: { (positions[$0]..<(positions[$0] + 20)).contains(cross) }) {
                                    #expect(actual == rgba[index])
                                } else { #expect(actual[3] == 0) }
                            }
                        }
                    }
                }
            }
        }
    }
}
#endif

#if os(macOS)
@MainActor @Test func safeFlexItemsAndSelfAlignmentRespectOverridesAcrossSizingModifiers() throws {
    let red = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1)
    for horizontal in [false, true] {
        for rtl in [false, true] {
            for end in [false, true] {
                for parentSafe in [false, true] {
                    for mode in 0..<3 {
                        for before in [false, true] {
                            for size in [40, 120] {
                                let parent: TW.Align = end ? .end : .center
                                let own: TW.Align = end ? .center : .end
                                let view = TWFlex(direction: horizontal ? .row : .column, items: parent, itemsSafe: parentSafe) {
                                    if mode == 0 {
                                        red.w(horizontal ? 5 : 20).h(horizontal ? 20 : 5).flexNone()
                                    } else if before {
                                        red.selfAlign(own, safe: mode == 2).w(horizontal ? 5 : 20).h(horizontal ? 20 : 5).flexNone()
                                    } else {
                                        red.w(horizontal ? 5 : 20).h(horizontal ? 20 : 5).flexNone().selfAlign(own, safe: mode == 2)
                                    }
                                }.frame(width: horizontal ? 20 : CGFloat(size), height: horizontal ? CGFloat(size) : 20)
                                    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
                                let image = try #require(ImageRenderer(content: view).cgImage)
                                let free = size - 80
                                let safe = mode == 0 ? parentSafe : mode == 2
                                let alignment = mode == 0 ? parent : own
                                var origin = safe && free < 0 ? 0 : (alignment == .end ? free : free / 2)
                                if !horizontal && rtl { origin = size - origin - 80 }
                                for cross in 0..<size {
                                    let actual = try pixel(image: image, x: horizontal ? 10 : cross, y: horizontal ? cross : 10)
                                    #expect(actual[3] == ((origin..<(origin + 80)).contains(cross) ? 255 : 0))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
#endif
