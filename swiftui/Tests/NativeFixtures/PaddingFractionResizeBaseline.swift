// Standalone windowless native baseline. A failure before Resize identifies a
// base fraction/padding discrepancy rather than a Resize-only regression.
#if os(macOS)
import SwiftUI
import AppKit
import Darwin
import swiftui

@main struct PaddingFractionResizeBaseline {
    @MainActor static func main() {
        func image<V: View>(_ view: V) -> CGImage {
            let renderer = ImageRenderer(content: view)
            guard let image = renderer.cgImage else { print("FAIL native image positive"); exit(2) }
            return image
        }
        func edges(_ image: CGImage) -> [Int] {
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            let data = context.data!.assumingMemoryBound(to: UInt8.self)
            var red = -1, blue = -1
            for x in 0..<image.width {
                let i = 10 * context.bytesPerRow + x * 4
                if data[i] == 255 && data[i+1] == 0 && data[i+2] == 0 { red = x }
                if data[i] == 0 && data[i+1] == 0 && data[i+2] == 255 { blue = x }
            }
            guard red >= 0 && blue >= 0 else { print("FAIL native colors positive"); exit(2) }
            return [red, blue]
        }
        let red = Color(.sRGB, red: 1, green: 0, blue: 0), blue = Color(.sRGB, red: 0, green: 0, blue: 1)
        func capture<V: View>(_ view: V) -> [Int] { edges(image(view.frame(width: 200, height: 40, alignment: .topLeading).background(.white))) }
        let fixed = capture(red.frame(width: 84, height: 24).padding(8).background(blue))
        guard fixed == [91,99] else { print("FAIL independent fixed native border box", fixed); exit(2) }
        let source = red.wFraction(0.5).p(2).background(blue)
        let before = capture(source), none = capture(source.resize(.none)), both = capture(source.resize(.both))
        let bounded = source.h(6)
        let boundedBefore = capture(bounded), boundedNone = capture(bounded.resize(.none)), boundedBoth = capture(bounded.resize(.both))
        print("CONSTANT_ORDER_FRACTION fixed", fixed, "before", before, "none", none, "both", both)
        print("CONSTANT_ORDER_FRACTION_WITH_HEIGHT before", boundedBefore, "none", boundedNone, "both", boundedBoth)
        guard before == none && before == both && boundedBefore == boundedNone && boundedBefore == boundedBoth else {
            print("FAIL untouched Resize changes the same authored source"); exit(1)
        }
        guard before == fixed else {
            print("FAIL base utility fraction padding differs from independent100-point native box before Resize"); exit(1)
        }
        print("CONSTANT_ORDER_NATIVE_FRACTION_COMPLETE")
    }
}
#endif
