import SwiftUI
import Testing
@testable import swiftui

@Test func backgroundBoxesResolveLogicalInsetsAndEmptyContent() {
    let border = EdgeInsets(top: 4, leading: 10, bottom: 8, trailing: 20)
    let padding = EdgeInsets(top: 6, leading: 5, bottom: 12, trailing: 8)
    #expect(twBackgroundRect(size: CGSize(width: 100, height: 80), box: .border, border: border, padding: padding, direction: .leftToRight) == CGRect(x: 0, y: 0, width: 100, height: 80))
    #expect(twBackgroundRect(size: CGSize(width: 100, height: 80), box: .padding, border: border, padding: padding, direction: .leftToRight) == CGRect(x: 10, y: 4, width: 70, height: 68))
    #expect(twBackgroundRect(size: CGSize(width: 100, height: 80), box: .content, border: border, padding: padding, direction: .rightToLeft) == CGRect(x: 28, y: 10, width: 57, height: 50))
    #expect(twBackgroundRect(size: CGSize(width: 5, height: 5), box: .content, border: border, padding: padding, direction: .leftToRight).isEmpty)
}

#if os(macOS)
import AppKit

@MainActor @Test func imageBackgroundOriginAndClipAreIndependentAndNeverClipTheForeground() throws {
    let data = Data([UInt8](arrayLiteral: 255, 0, 0, 255))
    let provider = try #require(CGDataProvider(data: data as CFData))
    let cg = try #require(CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    let source = Image(cg, scale: 1, label: Text("Red")).interpolation(.none)
    let border = EdgeInsets(top: 4, leading: 10, bottom: 8, trailing: 20)
    let padding = EdgeInsets(top: 6, leading: 5, bottom: 12, trailing: 8)
    for solid in [false, true] { for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for origin in [TW.BackgroundBox.border, .padding, .content] {
            for clip in [TW.BackgroundBox.border, .padding, .content] {
                let base = Color.clear.frame(width: 100, height: 80)
                    .overlay(alignment: .topLeading) { Color(.sRGB, red: 1, green: 0, blue: 1).frame(width: 8, height: 8) }
                let scene = Group {
                    if solid { base.bg(Color(.sRGB, red: 1, green: 0, blue: 0), clip: clip, border: border, padding: padding) }
                    else { base.bgImage(source, size: .fraction(width: 1, height: 1), repeat: .noRepeat,
                        origin: origin, clip: clip, border: border, padding: padding) }
                }.background(.white).environment(\.layoutDirection, direction)
                let rendered = try renderedImage(scene)
                let originRect = twBackgroundRect(size: CGSize(width: 100, height: 80), box: origin, border: border, padding: padding, direction: direction)
                let clipRect = twBackgroundRect(size: CGSize(width: 100, height: 80), box: clip, border: border, padding: padding, direction: direction)
                for y in [2, 6, 12, 40, 65, 75] { for x in [2, 6, 12, 22, 40, 75, 90, 98] {
                    let color = try pixel(image: rendered, x: x, y: y)
                    let point = CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5)
                    let foreground = y < 8 && (direction == .leftToRight ? x < 8 : x >= 92)
                    let red = (solid || originRect.contains(point)) && clipRect.contains(point)
                    let expected: [UInt8] = foreground ? [255, 0, 255, 255] : red ? [255, 0, 0, 255] : [255, 255, 255, 255]
                    #expect(color == expected,
                        "solid=\(solid), origin=\(origin), clip=\(clip), point=\(point), direction=\(direction)")
                } }
            }
        }
    } }
}

@MainActor @Test func mixedBackgroundRepeatsPaintBeyondThePositioningBox() throws {
    let bytes = Data([UInt8](arrayLiteral: 255, 0, 0, 255))
    let provider = try #require(CGDataProvider(data: bytes as CFData))
    let cg = try #require(CGImage(width: 1, height: 1, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
    let source = Image(cg, scale: 1, label: Text("Red")).interpolation(.none)
    let border = EdgeInsets(top: 4, leading: 10, bottom: 8, trailing: 20)
    let padding = EdgeInsets(top: 6, leading: 5, bottom: 12, trailing: 8)
    for intrinsic in [false, true] {
        let scene = Color.clear.frame(width: 100, height: 80)
            .bgImage(source, size: intrinsic ? .auto : .fraction(width: 1, height: 1),
                origin: .content, clip: .border,
                border: EdgeInsets(top: 40, leading: 50, bottom: 40, trailing: 50))
            .background(.white)
        let rendered = try renderedImage(scene)
        for (x, y) in [(2, 2), (50, 40), (98, 78)] {
            #expect(try pixel(image: rendered, x: x, y: y) == (intrinsic ? [255, 0, 0, 255] : [255, 255, 255, 255]))
        }
    }
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for repeated in [TW.BackgroundAxisRepeat.repeat, .round] {
            for horizontal in [false, true] {
                let scene = Color.clear.frame(width: 100, height: 80)
                    .bgImage(source, size: .points(width: 16, height: 16),
                        repeatX: horizontal ? repeated : .space, repeatY: horizontal ? .space : repeated,
                        origin: .content, clip: .border, border: border, padding: padding)
                    .background(.white).environment(\.layoutDirection, direction)
                let rendered = try renderedImage(scene)
                let content = twBackgroundRect(size: CGSize(width: 100, height: 80), box: .content,
                    border: border, padding: padding, direction: direction)
                let samples: [(Int, Int)] = horizontal ? [(2, 12), (98, 12)] : [(Int(content.minX) + 2, 2), (Int(content.minX) + 2, 78)]
                for (x, y) in samples {
                    let color = try pixel(image: rendered, x: x, y: y)
                    #expect(color == [255, 0, 0, 255],
                        "repeat=\(repeated), horizontal=\(horizontal), direction=\(direction), point=\(x),\(y)")
                }
            }
        }
    }
}

#endif
