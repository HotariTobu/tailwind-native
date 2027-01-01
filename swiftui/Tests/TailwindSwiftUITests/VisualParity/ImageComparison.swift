import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct RGBAImage: Sendable {
    let width: Int
    let height: Int
    /// Non-premultiplied sRGB RGBA bytes (4 bytes per pixel).
    let bytes: [UInt8]
}

enum ComparisonResult: Sendable {
    case pass
    case fail(String)
}

func loadPNGAsRGBA(_ url: URL) throws -> RGBAImage {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else {
        throw NSError(
            domain: "VisualParity", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to load PNG: \(url.path)"])
    }
    return try cgImageToRGBA(cgImage)
}

func unpremultiplyInPlace(_ bytes: inout [UInt8]) {
    for i in stride(from: 0, to: bytes.count, by: 4) {
        let a = Int(bytes[i + 3])
        if a == 0 {
            bytes[i] = 0
            bytes[i + 1] = 0
            bytes[i + 2] = 0
        } else if a < 255 {
            bytes[i] = UInt8(min(255, (Int(bytes[i]) * 255 + a / 2) / a))
            bytes[i + 1] = UInt8(min(255, (Int(bytes[i + 1]) * 255 + a / 2) / a))
            bytes[i + 2] = UInt8(min(255, (Int(bytes[i + 2]) * 255 + a / 2) / a))
        }
    }
}

func cgImageToRGBA(_ image: CGImage) throws -> RGBAImage {
    let width = image.width
    let height = image.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: &bytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: srgb,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    else {
        throw NSError(
            domain: "VisualParity", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to create sRGB CGContext"])
    }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    unpremultiplyInPlace(&bytes)
    return RGBAImage(width: width, height: height, bytes: bytes)
}

/// Normalized sRGB RGBA Euclidean pixel distance in [0, 1].
@inline(__always)
private func pixelDistance(_ b: [UInt8], _ bi: Int, _ n: [UInt8], _ ni: Int) -> Double {
    let ba = Int(b[bi + 3])
    let na = Int(n[ni + 3])
    if ba == 0 && na == 0 { return 0 }
    let dr = (Double(b[bi]) * Double(ba) - Double(n[ni]) * Double(na)) / (255.0 * 255.0)
    let dg = (Double(b[bi + 1]) * Double(ba) - Double(n[ni + 1]) * Double(na)) / (255.0 * 255.0)
    let db = (Double(b[bi + 2]) * Double(ba) - Double(n[ni + 2]) * Double(na)) / (255.0 * 255.0)
    if ba == 255 && na == 255 {
        return sqrt((dr * dr + dg * dg + db * db) / 3.0)
    }
    let da = Double(ba - na) / 255.0
    return sqrt((dr * dr + dg * dg + db * db + da * da) / 4.0)
}

@inline(__always)
private func pixelsMatchAt(_ b: [UInt8], _ bi: Int, _ n: [UInt8], _ ni: Int) -> Bool {
    pixelDistance(b, bi, n, ni) <= 0.01
}

private func verifyUADash(_ browser: RGBAImage, _ native: RGBAImage, rects: [[Int]]) -> (Bool, String) {
    let w = browser.width
    let h = browser.height
    if w != native.width || h != native.height {
        return (false, "dimension mismatch \(w)x\(h) vs \(native.width)x\(native.height)")
    }

    let clampedRects: [(x0: Int, y0: Int, x1: Int, y1: Int)] = rects.compactMap { r in
        guard r.count == 4 else { return nil }
        let x0 = max(0, min(w, r[0]))
        let y0 = max(0, min(h, r[1]))
        let x1 = max(x0, min(w, r[2]))
        let y1 = max(y0, min(h, r[3]))
        guard x1 > x0 && y1 > y0 else { return nil }
        return (x0, y0, x1, y1)
    }
    if clampedRects.isEmpty {
        return (false, "empty stroke band")
    }

    func inBand(_ x: Int, _ y: Int) -> Bool {
        for r in clampedRects {
            if x >= r.x0 && x < r.x1 && y >= r.y0 && y < r.y1 { return true }
        }
        return false
    }

    var outsideDiffs = 0
    var bandIndices: [Int] = []
    var sumR = 0.0
    var sumG = 0.0
    var sumB = 0.0
    var sumA = 0.0

    for y in 0..<h {
        for x in 0..<w {
            let idx = (y * w + x) * 4
            if !inBand(x, y) {
                let dr = abs(Int(browser.bytes[idx]) - Int(native.bytes[idx]))
                let dg = abs(Int(browser.bytes[idx + 1]) - Int(native.bytes[idx + 1]))
                let db = abs(Int(browser.bytes[idx + 2]) - Int(native.bytes[idx + 2]))
                let da = abs(Int(browser.bytes[idx + 3]) - Int(native.bytes[idx + 3]))
                if dr > 3 || dg > 3 || db > 3 || da > 3 {
                    outsideDiffs += 1
                }
            } else {
                bandIndices.append(idx)
                sumR += Double(browser.bytes[idx])
                sumG += Double(browser.bytes[idx + 1])
                sumB += Double(browser.bytes[idx + 2])
                sumA += Double(browser.bytes[idx + 3])
            }
        }
    }

    if outsideDiffs > 0 { return (false, "outside stroke band diff=\(outsideDiffs)") }
    if bandIndices.isEmpty { return (false, "empty stroke band") }

    // Dynamically determine the two contrasting colors (stroke vs gap) from the browser band.
    let count = Double(bandIndices.count)
    let meanColor: [UInt8] = [
        UInt8((sumR / count).rounded()),
        UInt8((sumG / count).rounded()),
        UInt8((sumB / count).rounded()),
        UInt8((sumA / count).rounded()),
    ]
    var anchorAIdx = bandIndices[0]
    var maxDistFromMean = -1.0
    for idx in bandIndices {
        let d = pixelDistance(browser.bytes, idx, meanColor, 0)
        if d > maxDistFromMean {
            maxDistFromMean = d
            anchorAIdx = idx
        }
    }
    var anchorBIdx = bandIndices[0]
    var contrast = -1.0
    for idx in bandIndices {
        let d = pixelDistance(browser.bytes, idx, browser.bytes, anchorAIdx)
        if d > contrast {
            contrast = d
            anchorBIdx = idx
        }
    }
    if contrast < 0.08 {
        return (false, String(format: "low stroke/gap contrast in browser band (%.3f)", contrast))
    }

    let matchThreshold = contrast * 0.35
    var nNearA = 0
    var nNearB = 0
    for idx in bandIndices {
        let dA = pixelDistance(native.bytes, idx, browser.bytes, anchorAIdx)
        let dB = pixelDistance(native.bytes, idx, browser.bytes, anchorBIdx)
        if dA < matchThreshold && dA < dB {
            nNearA += 1
        } else if dB < matchThreshold && dB < dA {
            nNearB += 1
        }
    }

    let ratioA = Double(nNearA) / count
    let ratioB = Double(nNearB) / count
    if ratioA < 0.12 || ratioB < 0.12 {
        return (false, String(format: "not dashed/dotted (colorA=%.2f, colorB=%.2f)", ratioA, ratioB))
    }

    for (rectIdx, r) in clampedRects.enumerated() {
        var transitions = 0
        if (r.x1 - r.x0) >= (r.y1 - r.y0) {
            let my = min(h - 1, (r.y0 + r.y1) / 2)
            let idx0 = (my * w + r.x0) * 4
            var prevOn =
                pixelDistance(native.bytes, idx0, browser.bytes, anchorAIdx)
                < pixelDistance(native.bytes, idx0, browser.bytes, anchorBIdx)
            for x in (r.x0 + 1)..<r.x1 {
                let idx = (my * w + x) * 4
                let on =
                    pixelDistance(native.bytes, idx, browser.bytes, anchorAIdx)
                    < pixelDistance(native.bytes, idx, browser.bytes, anchorBIdx)
                if on != prevOn {
                    transitions += 1
                    prevOn = on
                }
            }
        } else {
            let mx = min(w - 1, (r.x0 + r.x1) / 2)
            let idx0 = (r.y0 * w + mx) * 4
            var prevOn =
                pixelDistance(native.bytes, idx0, browser.bytes, anchorAIdx)
                < pixelDistance(native.bytes, idx0, browser.bytes, anchorBIdx)
            for y in (r.y0 + 1)..<r.y1 {
                let idx = (y * w + mx) * 4
                let on =
                    pixelDistance(native.bytes, idx, browser.bytes, anchorAIdx)
                    < pixelDistance(native.bytes, idx, browser.bytes, anchorBIdx)
                if on != prevOn {
                    transitions += 1
                    prevOn = on
                }
            }
        }
        if transitions < 2 {
            return (false, "insufficient dash transitions (\(transitions)) on rect \(rectIdx)")
        }
    }

    return (true, "ok")
}

func compareRGBAImages(
    browser: RGBAImage,
    native: RGBAImage,
    maxAeRatio: Double,
    uaDashBandRects: [[Int]]?
) -> ComparisonResult {
    if browser.width != native.width || browser.height != native.height {
        return .fail(
            "dimension mismatch: browser=\(browser.width)x\(browser.height), native=\(native.width)x\(native.height)")
    }
    let totalPixels = browser.width * browser.height
    var diffPixels = 0
    var errorSum = 0.0
    for i in stride(from: 0, to: totalPixels * 4, by: 4) {
        let d = pixelDistance(browser.bytes, i, native.bytes, i)
        if d > 0.01 {
            diffPixels += 1
            errorSum += d
        }
    }
    if diffPixels == 0 {
        return .pass
    }
    let ratio = errorSum / Double(max(1, totalPixels))
    if maxAeRatio > 0 && ratio <= maxAeRatio {
        return .pass
    }
    if let rects = uaDashBandRects, !rects.isEmpty {
        let (ok, reason) = verifyUADash(browser, native, rects: rects)
        if ok { return .pass }
        return .fail(
            "AE=\(String(format: "%.3f", errorSum)) (\(String(format: "%.6f", ratio)), px=\(diffPixels)), uaDash=\(reason)"
        )
    }
    return .fail(
        "AE=\(String(format: "%.3f", errorSum)) (\(String(format: "%.6f", ratio)), px=\(diffPixels)), maxAeRatio=\(maxAeRatio)"
    )
}

func writeRGBAPNG(_ image: RGBAImage, to url: URL) {
    guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
        let provider = CGDataProvider(data: Data(image.bytes) as CFData),
        let cg = CGImage(
            width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: image.width * 4, space: srgb,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ),
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { return }
    CGImageDestinationAddImage(dest, cg, nil)
    CGImageDestinationFinalize(dest)
}

func writeDiffPNG(browser: RGBAImage, native: RGBAImage, to url: URL) throws {
    let w = max(browser.width, native.width)
    let h = max(browser.height, native.height)
    var out = [UInt8](repeating: 0, count: w * h * 4)
    for y in 0..<h {
        for x in 0..<w {
            let oi = (y * w + x) * 4
            let inB = x < browser.width && y < browser.height
            let inN = x < native.width && y < native.height
            if inB && inN {
                let bi = (y * browser.width + x) * 4
                let ni = (y * native.width + x) * 4
                if pixelsMatchAt(browser.bytes, bi, native.bytes, ni) {
                    out[oi] = UInt8(Int(browser.bytes[bi]) / 3 + 170)
                    out[oi + 1] = UInt8(Int(browser.bytes[bi + 1]) / 3 + 170)
                    out[oi + 2] = UInt8(Int(browser.bytes[bi + 2]) / 3 + 170)
                    out[oi + 3] = 255
                } else {
                    out[oi] = 255
                    out[oi + 1] = 0
                    out[oi + 2] = 0
                    out[oi + 3] = 255
                }
            } else {
                out[oi] = 255
                out[oi + 1] = 0
                out[oi + 2] = 0
                out[oi + 3] = 255
            }
        }
    }
    guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
        let provider = CGDataProvider(data: Data(out) as CFData),
        let cg = CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: w * 4, space: srgb,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ),
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { return }
    CGImageDestinationAddImage(dest, cg, nil)
    CGImageDestinationFinalize(dest)
}
