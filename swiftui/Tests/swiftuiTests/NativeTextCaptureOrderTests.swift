import SwiftUI
import AppKit
import Testing
@testable import swiftui

@MainActor private func image<V: View>(_ view: V) -> CGImage { ImageRenderer(content: view).cgImage! }
private func bytes(_ image: CGImage) -> [UInt8] {
    var result = [UInt8](repeating: 0, count: image.width * image.height * 4)
    result.withUnsafeMutableBytes { data in
        let context = CGContext(data: data.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }
    return result
}
@MainActor @Test func nativeTextCaptureKeepsOriginalFixedSizeAndPriorityModifierPositions() throws {
        let text = Text("A").font(.system(size: 20)).foregroundStyle(.black)
        var source = AttributedString("A"); source.font = .system(size: 20)
        let first = Text("AAAAAAA").font(.system(size: 12, design: .monospaced)).foregroundStyle(.red)
        let second = Text("BBBBBB").font(.system(size: 12, design: .monospaced)).foregroundStyle(.blue)
        var prioritySource = AttributedString("AAAAAAA"); prioritySource.font = .system(size: 12, design: .monospaced)
        let fixedNative = image(text.fixedSize().frame(width: 8, height: 12).background(.yellow))
        let priorityNative = image(HStack(spacing: 0) { first.layoutPriority(1).frame(height: 20); second }.frame(width: 80, height: 20))
        let candidates: [(String, CGImage, CGImage)] = [
            ("ordinary-fixedSize", fixedNative, image(text.fixedSize().w(2).h(3).background(.yellow))),
            ("explicit-source-fixedSize", fixedNative, image(text.fixedSize().textIntrinsic(source).w(2).h(3).background(.yellow))),
            ("consumer-root-fixedSize", fixedNative, image(TWLayoutSourceRoot(content: text.fixedSize().w(2).h(3)).background(.yellow))),
            ("ordinary-priority", priorityNative, image(HStack(spacing: 0) { first.layoutPriority(1).h(5); second }.frame(width: 80, height: 20))),
            ("explicit-source-priority", priorityNative, image(HStack(spacing: 0) { first.layoutPriority(1).textIntrinsic(prioritySource).h(5); second }.frame(width: 80, height: 20))),
            ("consumer-root-priority", priorityNative, image(HStack(spacing: 0) { TWLayoutSourceRoot(content: first.layoutPriority(1).h(5)); second }.frame(width: 80, height: 20)))
        ]
        for (name, native, actual) in candidates {
            let a = bytes(native), b = bytes(actual)
            let sameSize = native.width == actual.width && native.height == actual.height
            #expect(sameSize, "\(name): native dimensions")
            if sameSize {
                #expect(zip(a, b).allSatisfy { abs(Int($0) - Int($1)) <= 1 }, "\(name): native pixels")
            }
        }
}

@MainActor @Test func gridTextCaptureKeepsTheOriginalFixedSizeBeforePreferredFrames() throws {
    let text = Text("A").font(.system(size: 20)).foregroundStyle(.black)
    var source = AttributedString("A"); source.font = .system(size: 20)
    func grid<V: View>(_ content: V) -> some View {
        TWGridLayout(columns: [.points(8)], rows: [.points(12)], gap: 0) { content }
    }
    let native = image(grid(AnyView(text.fixedSize().frame(width: 8, height: 12).background(.yellow))))
    let candidates: [(String, CGImage)] = [
        ("raw-source", image(grid(text.fixedSize().w(2).h(3).background(.yellow)))),
        ("explicit-source", image(grid(text.fixedSize().textIntrinsic(source).w(2).h(3).background(.yellow))))
    ]
    for (name, actual) in candidates {
        let a = bytes(native), b = bytes(actual)
        let sameSize = native.width == actual.width && native.height == actual.height
        #expect(sameSize, "\(name): native Grid dimensions")
        if sameSize {
            #expect(zip(a, b).allSatisfy { abs(Int($0) - Int($1)) <= 1 }, "\(name): native Grid pixels")
        }
    }
}
