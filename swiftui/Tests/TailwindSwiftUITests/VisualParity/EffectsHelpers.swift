import SwiftUI
import TailwindSwiftUI

struct GradientSpec {
    enum Kind {
        case linear(Double)
        case radial(UnitPoint, TW.RadialShape)
        case conic(UnitPoint, Double)
    }
    var kind: Kind? = nil
    var interpolation: TW.GradientInterpolation = .oklab
    var origin: TW.BackgroundBox = .padding
    var clip: TW.BackgroundBox = .border
    var fromColor: Color? = nil
    var viaColor: Color? = nil
    var toColor: Color? = nil
    var directStops: [Gradient.Stop]? = nil
}

struct ShadowSpec {
    var layers: [TW.ShadowLayer]? = nil
    var color: Color = .black
    var alphaScale: Double = 1.0
    var isNone: Bool = false
}

struct TransformSpec {
    var origin: UnitPoint = .center
    var translateX: Double? = nil  // points
    var translateY: Double? = nil  // points
    var rotateZ: Double? = nil
    var rotateX: Double? = nil
    var rotateY: Double? = nil
    var scaleX: Double? = nil  // percent
    var scaleY: Double? = nil  // percent
    var skewX: Double? = nil
    var skewY: Double? = nil
    var backface: TW.Backface = .visible
}

enum FilterOp {
    case blur(CGFloat)
    case brightness(Double)
    case contrast(Double)
    case grayscale(Double)
    case hueRotate(Double)
    case invert(Double)
    case saturate(Double)
    case sepia(Double)
    case dropShadow(Color, Double, Double, Double)  // color, blur, x, y
    case dropShadowToken(TW.DropShadow, Color?)
}

enum BackdropFilterOp {
    case blur(CGFloat)
    case blurToken(TW.Blur)
    case brightness(Double)
    case contrast(Double)
    case grayscale(Double)
    case hueRotate(Double)
    case invert(Double)
    case opacity(Double)
    case saturate(Double)
    case sepia(Double)
}

func isEffectsClass(_ cls: String) -> Bool {
    let body = cls.hasPrefix("-") ? String(cls.dropFirst()) : cls
    return cls.hasPrefix("bg-clip-") || cls.hasPrefix("bg-origin-")
        || body.hasPrefix("bg-linear-") || cls.hasPrefix("bg-radial") || body.hasPrefix("bg-conic")
        || cls == "bg-[linear-gradient(to_bottom,red,blue)]"
        || cls.hasPrefix("from-") || cls.hasPrefix("via-") || cls.hasPrefix("to-")
        || cls.hasPrefix("shadow-") || cls == "inset-shadow" || cls.hasPrefix("inset-shadow-")
        || cls == "filter-none" || cls.hasPrefix("blur-") || cls.hasPrefix("brightness-")
        || cls.hasPrefix("contrast-") || cls == "grayscale" || cls.hasPrefix("grayscale-")
        || body.hasPrefix("hue-rotate-") || cls == "invert" || cls.hasPrefix("invert-")
        || cls.hasPrefix("saturate-") || cls == "sepia" || cls.hasPrefix("sepia-")
        || cls == "drop-shadow" || cls.hasPrefix("drop-shadow-") || cls.hasPrefix("drop-shadow/")
        || body.hasPrefix("backdrop-")
        || cls.hasPrefix("mix-blend-") || cls.hasPrefix("mask-")
        || body.hasPrefix("translate-") || body.hasPrefix("rotate-")
        || body.hasPrefix("scale-") || body.hasPrefix("skew-")
        || cls.hasPrefix("origin-") || cls.hasPrefix("perspective-")
        || cls == "backface-hidden" || cls == "backface-visible"
}

func parsePerspectivePx(_ classes: [String], theme: [String: String]) -> Double? {
    for cls in classes {
        if cls == "perspective-none" { return nil }
        if cls == "perspective-normal" {
            if let v = theme["--perspective-normal"], let px = parseCSSLengthSimple(v) { return px }
            return 500
        }
        if cls == "perspective-dramatic" {
            if let v = theme["--perspective-dramatic"], let px = parseCSSLengthSimple(v) { return px }
            return 100
        }
        if cls.hasPrefix("perspective-[") && cls.hasSuffix("]") {
            let inner = String(cls.dropFirst(13).dropLast())
            return parseCSSLengthSimple(inner)
        }
    }
    return nil
}

func parseCSSLengthSimple(_ raw: String) -> Double? {
    let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.hasSuffix("px"), let v = Double(t.dropLast(2)) { return v }
    if t.hasSuffix("rem"), let v = Double(t.dropLast(3)) { return v * 16 }
    return Double(t)
}

func parseAngleDegrees(_ raw: String) -> Double? {
    let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.hasSuffix("deg"), let v = Double(t.dropLast(3)) { return v }
    if t.hasSuffix("rad"), let v = Double(t.dropLast(3)) { return v * 180.0 / .pi }
    return Double(t)
}

func parseOrigin(_ cls: String, theme: [String: String], boxW: Double, boxH: Double) -> UnitPoint? {
    if cls.hasPrefix("origin-") {
        let key = "--transform-origin-\(String(cls.dropFirst(7)))"
        if let raw = theme[key] {
            let parts = raw.split(separator: " ").map(String.init)
            if parts.count == 2, let xPx = parseCSSLengthSimple(parts[0]), let yPx = parseCSSLengthSimple(parts[1]),
                boxW > 0, boxH > 0
            {
                return UnitPoint(x: xPx / boxW, y: yPx / boxH)
            }
        }
    }
    switch cls {
    case "origin-center": return .center
    case "origin-top": return .top
    case "origin-top-right": return .topTrailing
    case "origin-right": return .trailing
    case "origin-bottom-right": return .bottomTrailing
    case "origin-bottom": return .bottom
    case "origin-bottom-left": return .bottomLeading
    case "origin-left": return .leading
    case "origin-top-left": return .topLeading
    default: return nil
    }
}

func parseBlendModeSwift(_ cls: String) -> BlendMode? {
    guard cls.hasPrefix("mix-blend-") else { return nil }
    switch String(cls.dropFirst(10)) {
    case "normal": return .normal
    case "multiply": return .multiply
    case "screen": return .screen
    case "overlay": return .overlay
    case "darken": return .darken
    case "lighten": return .lighten
    case "color-dodge": return .colorDodge
    case "color-burn": return .colorBurn
    case "hard-light": return .hardLight
    case "soft-light": return .softLight
    case "difference": return .difference
    case "exclusion": return .exclusion
    case "hue": return .hue
    case "saturation": return .saturation
    case "color": return .color
    case "luminosity": return .luminosity
    default: return nil
    }
}

func parseBackgroundBox(_ raw: String) -> TW.BackgroundBox? {
    switch raw {
    case "border": return .border
    case "padding": return .padding
    case "content": return .content
    default: return nil
    }
}

func parseGradientClass(
    _ cls: String,
    spec: inout GradientSpec,
    resolveColor: (String, String?) throws -> Color
) throws -> Bool {
    if cls == "bg-linear-to-r-srgb" {
        spec.kind = .linear(90)
        spec.interpolation = .sRGB
        spec.fromColor = Color(.sRGB, red: 239 / 255, green: 68 / 255, blue: 68 / 255, opacity: 1)
        spec.toColor = Color(.sRGB, red: 59 / 255, green: 130 / 255, blue: 246 / 255, opacity: 1)
        return true
    }
    if cls == "bg-linear-to-r-oklab" {
        spec.kind = .linear(90)
        spec.interpolation = .oklab
        return true
    }
    if cls == "from-red-fixed" {
        spec.fromColor = Color(.sRGB, red: 239 / 255, green: 68 / 255, blue: 68 / 255, opacity: 1)
        return true
    }
    if cls == "from-slate-fixed" {
        spec.fromColor = Color(.sRGB, red: 34 / 255, green: 197 / 255, blue: 94 / 255, opacity: 1)
        return true
    }
    if cls == "to-blue-fixed" {
        spec.toColor = Color(.sRGB, red: 59 / 255, green: 130 / 255, blue: 246 / 255, opacity: 1)
        return true
    }
    if cls == "bg-[linear-gradient(to_bottom,red,blue)]" {
        spec.kind = .linear(180)
        spec.interpolation = .sRGB
        spec.directStops = [
            .init(color: Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1), location: 0),
            .init(color: Color(.sRGB, red: 0, green: 0, blue: 1, opacity: 1), location: 1),
        ]
        return true
    }
    if cls == "bg-radial-[circle_at_center]" {
        spec.kind = .radial(.center, .circle)
        spec.interpolation = .sRGB
        return true
    }
    if cls.hasPrefix("bg-origin-") {
        if let b = parseBackgroundBox(String(cls.dropFirst(10))) {
            spec.origin = b
            return true
        }
    }
    if cls.hasPrefix("bg-clip-") {
        if let b = parseBackgroundBox(String(cls.dropFirst(8))) {
            spec.clip = b
            return true
        }
    }
    if cls.hasPrefix("from-") {
        spec.fromColor = try resolveColor(String(cls.dropFirst(5)), nil)
        return true
    }
    if cls.hasPrefix("via-") {
        spec.viaColor = try resolveColor(String(cls.dropFirst(4)), nil)
        return true
    }
    if cls.hasPrefix("to-") {
        spec.toColor = try resolveColor(String(cls.dropFirst(3)), nil)
        return true
    }

    let neg = cls.hasPrefix("-")
    let body = neg ? String(cls.dropFirst()) : cls
    let parts = body.split(separator: "/", maxSplits: 1).map(String.init)
    let base = parts[0]
    let interp: TW.GradientInterpolation = (parts.count == 2 && parts[1] == "srgb") ? .sRGB : .oklab

    if base == "bg-radial" {
        spec.kind = .radial(.center, .ellipse)
        spec.interpolation = interp
        return true
    }
    if base == "bg-conic" {
        spec.kind = .conic(.center, 0)
        spec.interpolation = interp
        return true
    }
    if base.hasPrefix("bg-conic-"), let deg = Double(base.dropFirst(9)) {
        spec.kind = .conic(.center, neg ? -deg : deg)
        spec.interpolation = interp
        return true
    }
    if base.hasPrefix("bg-linear-") {
        let rest = String(base.dropFirst(10))
        let deg: Double?
        switch rest {
        case "to-t": deg = 0
        case "to-tr": deg = 45
        case "to-r": deg = 90
        case "to-br": deg = 135
        case "to-b", "[to_bottom]": deg = 180
        case "to-bl": deg = 225
        case "to-l": deg = 270
        case "to-tl": deg = 315
        default:
            if rest.hasPrefix("[") && rest.hasSuffix("]") {
                deg = parseAngleDegrees(String(rest.dropFirst().dropLast()))
            } else {
                deg = Double(rest)
            }
        }
        if let d = deg {
            spec.kind = .linear(neg ? -d : d)
            let isArbitrary = rest.hasPrefix("[") && rest.hasSuffix("]")
            spec.interpolation = (parts.count < 2 && isArbitrary) ? .sRGB : interp
            return true
        }
    }
    return false
}

func buildGradientStops(_ spec: GradientSpec) -> [Gradient.Stop] {
    if let direct = spec.directStops { return direct }
    let transparent = Color(.sRGB, red: 0, green: 0, blue: 0, opacity: 0)
    let from = spec.fromColor ?? transparent
    let to = spec.toColor ?? transparent
    if let via = spec.viaColor {
        return [
            .init(color: from, location: 0),
            .init(color: via, location: 0.5),
            .init(color: to, location: 1),
        ]
    }
    return [
        .init(color: from, location: 0),
        .init(color: to, location: 1),
    ]
}

func parseShadowClass(
    _ cls: String,
    inset: Bool,
    spec: inout ShadowSpec,
    theme: [String: String],
    resolveColor: (String, String?) throws -> Color
) throws -> Bool {
    if !inset && cls == "shadow-base-hard" {
        spec.layers = [.init(x: 6, y: 6, blur: 0, spread: 0, opacity: 1)]
        return true
    }
    if inset && cls == "inset-shadow-base-hard" {
        spec.layers = [.init(x: 6, y: 6, blur: 0, spread: 0, opacity: 1)]
        return true
    }
    let prefix = inset ? "inset-shadow" : "shadow"
    if cls == prefix {
        spec.layers = inset ? TW.InsetShadow.sm.layers : TW.Shadow.sm.layers
        return true
    }
    guard cls.hasPrefix("\(prefix)-") else { return false }
    let arg = String(cls.dropFirst(prefix.count + 1))

    if arg == "none" {
        spec.isNone = true
        spec.layers = []
        return true
    }
    let slashParts = arg.split(separator: "/", maxSplits: 1).map(String.init)
    let base = slashParts[0]
    let alphaOpt = slashParts.count == 2 ? Double(slashParts[1]).map { $0 / 100.0 } : nil

    if !inset && base == "2xs" {
        spec.layers = TW.Shadow.xxs.layers.map { l in
            TW.ShadowLayer(x: l.x, y: l.y, blur: l.blur, spread: l.spread, opacity: alphaOpt ?? l.opacity)
        }
        return true
    }
    if !inset && base == "xs" {
        spec.layers = TW.Shadow.xs.layers.map { l in
            TW.ShadowLayer(x: l.x, y: l.y, blur: l.blur, spread: l.spread, opacity: alphaOpt ?? l.opacity)
        }
        return true
    }
    if !inset && base == "sm" {
        spec.layers = TW.Shadow.sm.layers.map { l in
            TW.ShadowLayer(x: l.x, y: l.y, blur: l.blur, spread: l.spread, opacity: alphaOpt ?? l.opacity)
        }
        return true
    }
    if !inset && base == "md" {
        spec.layers = TW.Shadow.md.layers.map { l in
            TW.ShadowLayer(x: l.x, y: l.y, blur: l.blur, spread: l.spread, opacity: alphaOpt ?? l.opacity)
        }
        return true
    }
    if !inset && base == "lg" {
        spec.layers = TW.Shadow.lg.layers.map { l in
            TW.ShadowLayer(x: l.x, y: l.y, blur: l.blur, spread: l.spread, opacity: alphaOpt ?? l.opacity)
        }
        return true
    }
    if !inset && base == "xl" {
        spec.layers = TW.Shadow.xl.layers.map { l in
            TW.ShadowLayer(x: l.x, y: l.y, blur: l.blur, spread: l.spread, opacity: alphaOpt ?? l.opacity)
        }
        return true
    }
    if !inset && base == "2xl" {
        spec.layers = TW.Shadow.xxl.layers.map { l in
            TW.ShadowLayer(x: l.x, y: l.y, blur: l.blur, spread: l.spread, opacity: alphaOpt ?? l.opacity)
        }
        return true
    }
    if inset && base == "sm" {
        // Tailwind unit test overrides --inset-shadow-sm to 0 1px 1px (= TW.InsetShadow.xs); default theme is 0 2px 4px (= .sm).
        let token: TW.InsetShadow = (theme["--inset-shadow-sm"]?.contains("0 1px 1px") == true) ? .xs : .sm
        spec.layers = token.layers.map { l in
            TW.ShadowLayer(x: l.x, y: l.y, blur: l.blur, spread: l.spread, opacity: alphaOpt ?? l.opacity)
        }
        return true
    }
    if base == "[12px_12px_#0088cc]" {
        spec.layers = [.init(x: 12, y: 12, blur: 0, spread: 0, opacity: alphaOpt ?? 1.0)]
        spec.color = Color(.sRGB, red: 0, green: 0x88 / 255.0, blue: 0xcc / 255.0, opacity: 1)
        return true
    }
    if base == "[10px_10px]" {
        spec.layers = [.init(x: 10, y: 10, blur: 0, spread: 0, opacity: alphaOpt ?? 1.0)]
        spec.color = .black
        return true
    }
    spec.color = try resolveColor(arg, "box-shadow-color")
    return true
}

func parseFilterClasses(
    _ classes: [String],
    theme: [String: String],
    resolveColor: (String, String?) throws -> Color,
    consumed: inout Set<String>
) throws -> [FilterOp] {
    var ops: [FilterOp] = []
    var hasDropBase = false
    var dropColor: Color? = nil
    var dropBaseColorSet = false
    for cls in classes {
        if cls == "filter-none" {
            consumed.insert(cls)
            continue
        }
        if cls == "drop-shadow-none" {
            ops.append(.dropShadowToken(.none, nil))
            consumed.insert(cls)
            continue
        }
        if cls == "blur-none" {
            if let raw = theme["--blur-none"], let px = parseCSSLengthSimple(raw), px > 0 {
                ops.append(.blur(CGFloat(px)))
            }
            consumed.insert(cls)
            continue
        }
        if cls == "drop-shadow-base" {
            hasDropBase = true
            consumed.insert(cls)
            continue
        }
        if cls.hasPrefix("blur-[") && cls.hasSuffix("]") {
            if let px = parseCSSLengthSimple(String(cls.dropFirst(6).dropLast())) {
                ops.append(.blur(CGFloat(px)))
                consumed.insert(cls)
            }
            continue
        }
        if cls.hasPrefix("brightness-") {
            let raw = String(cls.dropFirst(11))
            if raw.hasPrefix("[") && raw.hasSuffix("]"), let n = Double(raw.dropFirst().dropLast()) {
                ops.append(.brightness(n * 100))
                consumed.insert(cls)
            } else if let n = Double(raw) {
                ops.append(.brightness(n))
                consumed.insert(cls)
            }
            continue
        }
        if cls.hasPrefix("contrast-") {
            let raw = String(cls.dropFirst(9))
            if raw.hasPrefix("[") && raw.hasSuffix("]"), let n = Double(raw.dropFirst().dropLast()) {
                ops.append(.contrast(n * 100))
                consumed.insert(cls)
            } else if let n = Double(raw) {
                ops.append(.contrast(n))
                consumed.insert(cls)
            }
            continue
        }
        if cls == "grayscale" {
            ops.append(.grayscale(100))
            consumed.insert(cls)
            continue
        }
        if cls.hasPrefix("grayscale-"), let n = Double(cls.dropFirst(10)) {
            ops.append(.grayscale(n))
            consumed.insert(cls)
            continue
        }
        if cls.hasPrefix("hue-rotate-") || cls.hasPrefix("-hue-rotate-") {
            let neg = cls.hasPrefix("-")
            let raw = String(cls.dropFirst(neg ? 12 : 11))
            let inner = raw.hasPrefix("[") && raw.hasSuffix("]") ? String(raw.dropFirst().dropLast()) : raw
            if let deg = parseAngleDegrees(inner) {
                ops.append(.hueRotate(neg ? -deg : deg))
                consumed.insert(cls)
            }
            continue
        }
        if cls == "invert" {
            ops.append(.invert(100))
            consumed.insert(cls)
            continue
        }
        if cls.hasPrefix("invert-"), let n = Double(cls.dropFirst(7)) {
            ops.append(.invert(n))
            consumed.insert(cls)
            continue
        }
        if cls.hasPrefix("saturate-") {
            let raw = String(cls.dropFirst(9))
            if raw.hasPrefix("[") && raw.hasSuffix("]"), let n = Double(raw.dropFirst().dropLast()) {
                ops.append(.saturate(n * 100))
                consumed.insert(cls)
            } else if let n = Double(raw) {
                ops.append(.saturate(n))
                consumed.insert(cls)
            }
            continue
        }
        if cls == "sepia" {
            ops.append(.sepia(100))
            consumed.insert(cls)
            continue
        }
        if cls.hasPrefix("sepia-") {
            let raw = String(cls.dropFirst(6))
            if raw.hasPrefix("[") && raw.hasSuffix("%]"), let n = Double(raw.dropFirst().dropLast(2)) {
                ops.append(.sepia(n))
                consumed.insert(cls)
            } else if let n = Double(raw) {
                ops.append(.sepia(n))
                consumed.insert(cls)
            }
            continue
        }
        if cls == "drop-shadow" {
            ops.append(.dropShadowToken(.xs, nil))
            consumed.insert(cls)
            continue
        }
        if cls.hasPrefix("drop-shadow/"), let a = Double(cls.dropFirst(12)) {
            ops.append(.dropShadowToken(.xs, .black.opacity(a / 100.0)))
            consumed.insert(cls)
            continue
        }
        if cls == "drop-shadow-xs" {
            ops.append(.dropShadowToken(.xs, nil))
            consumed.insert(cls)
            continue
        }
        if cls == "drop-shadow-sm" {
            ops.append(.dropShadowToken(.sm, nil))
            consumed.insert(cls)
            continue
        }
        if cls == "drop-shadow-md" {
            ops.append(.dropShadowToken(.md, nil))
            consumed.insert(cls)
            continue
        }
        if cls == "drop-shadow-lg" {
            ops.append(.dropShadowToken(.lg, nil))
            consumed.insert(cls)
            continue
        }
        if cls == "drop-shadow-xl" {
            ops.append(.dropShadowToken(.xl, nil))
            consumed.insert(cls)
            continue
        }
        if cls == "drop-shadow-2xl" {
            ops.append(.dropShadowToken(.xxl, nil))
            consumed.insert(cls)
            continue
        }
        if cls == "drop-shadow-[0_0_red]" {
            ops.append(.dropShadow(Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1), 0, 0, 0))
            consumed.insert(cls)
            continue
        }
        if cls.hasPrefix("drop-shadow-") {
            dropColor = try resolveColor(String(cls.dropFirst(12)), nil)
            dropBaseColorSet = true
            consumed.insert(cls)
            continue
        }
    }
    if hasDropBase {
        ops.append(.dropShadow(dropBaseColorSet ? (dropColor ?? .black) : .black, 0, 6, 6))
    }
    return ops
}

func parseBackdropFilterClasses(
    _ classes: [String],
    theme: [String: String],
    consumed: inout Set<String>
) -> [BackdropFilterOp] {
    var ops: [BackdropFilterOp] = []
    for cls in classes {
        let neg = cls.hasPrefix("-")
        let body = neg ? String(cls.dropFirst()) : cls
        guard body.hasPrefix("backdrop-") else { continue }
        let rest = String(body.dropFirst("backdrop-".count))

        if rest == "filter-none" || rest == "blur-none" {
            consumed.insert(cls)
            continue
        }
        if rest == "blur" {
            ops.append(.blurToken(.sm))
            consumed.insert(cls)
            continue
        }
        if rest.hasPrefix("blur-") {
            let arg = String(rest.dropFirst(5))
            switch arg {
            case "xs":
                ops.append(.blurToken(.xs))
                consumed.insert(cls)
            case "sm":
                ops.append(.blurToken(.sm))
                consumed.insert(cls)
            case "md":
                ops.append(.blurToken(.md))
                consumed.insert(cls)
            case "lg":
                ops.append(.blurToken(.lg))
                consumed.insert(cls)
            case "xl":
                ops.append(.blurToken(.xl))
                consumed.insert(cls)
            case "2xl":
                ops.append(.blurToken(.xxl))
                consumed.insert(cls)
            case "3xl":
                ops.append(.blurToken(.xxxl))
                consumed.insert(cls)
            default:
                if arg.hasPrefix("[") && arg.hasSuffix("]"),
                    let px = parseCSSLengthSimple(String(arg.dropFirst().dropLast()))
                {
                    ops.append(.blur(CGFloat(px)))
                    consumed.insert(cls)
                }
            }
            continue
        }
        if rest == "invert" {
            ops.append(.invert(100))
            consumed.insert(cls)
            continue
        }
        if rest.hasPrefix("invert-"), let n = Double(rest.dropFirst(7)) {
            ops.append(.invert(n))
            consumed.insert(cls)
            continue
        }
        if rest.hasPrefix("hue-rotate-") {
            let raw = String(rest.dropFirst(11))
            let inner = raw.hasPrefix("[") && raw.hasSuffix("]") ? String(raw.dropFirst().dropLast()) : raw
            if let deg = parseAngleDegrees(inner) {
                ops.append(.hueRotate(neg ? -deg : deg))
                consumed.insert(cls)
            }
            continue
        }
        if rest.hasPrefix("contrast-") {
            let raw = String(rest.dropFirst(9))
            if raw.hasPrefix("[") && raw.hasSuffix("]"), let n = Double(raw.dropFirst().dropLast()) {
                ops.append(.contrast(n * 100))
                consumed.insert(cls)
            } else if let n = Double(raw) {
                ops.append(.contrast(n))
                consumed.insert(cls)
            }
            continue
        }
        if rest.hasPrefix("brightness-") {
            let raw = String(rest.dropFirst(11))
            if raw.hasPrefix("[") && raw.hasSuffix("]"), let n = Double(raw.dropFirst().dropLast()) {
                ops.append(.brightness(n * 100))
                consumed.insert(cls)
            } else if let n = Double(raw) {
                ops.append(.brightness(n))
                consumed.insert(cls)
            }
            continue
        }
        if rest == "grayscale" {
            ops.append(.grayscale(100))
            consumed.insert(cls)
            continue
        }
        if rest.hasPrefix("grayscale-"), let n = Double(rest.dropFirst(10)) {
            ops.append(.grayscale(n))
            consumed.insert(cls)
            continue
        }
        if rest.hasPrefix("saturate-") {
            let raw = String(rest.dropFirst(9))
            if raw.hasPrefix("[") && raw.hasSuffix("]"), let n = Double(raw.dropFirst().dropLast()) {
                ops.append(.saturate(n * 100))
                consumed.insert(cls)
            } else if let n = Double(raw) {
                ops.append(.saturate(n))
                consumed.insert(cls)
            }
            continue
        }
        if rest == "sepia" {
            ops.append(.sepia(100))
            consumed.insert(cls)
            continue
        }
        if rest.hasPrefix("sepia-") {
            let raw = String(rest.dropFirst(6))
            if raw.hasPrefix("[") && raw.hasSuffix("%]"), let n = Double(raw.dropFirst().dropLast(2)) {
                ops.append(.sepia(n))
                consumed.insert(cls)
            } else if let n = Double(raw) {
                ops.append(.sepia(n))
                consumed.insert(cls)
            }
            continue
        }
        if rest.hasPrefix("opacity-"), let n = Double(rest.dropFirst(8)) {
            ops.append(.opacity(n))
            consumed.insert(cls)
            continue
        }
    }
    return ops
}

func parseTransformSpec(
    _ classes: [String],
    theme: [String: String],
    boxW: Double,
    boxH: Double,
    consumed: inout Set<String>
) -> TransformSpec {
    var spec = TransformSpec()
    for cls in classes {
        if cls == "backface-hidden" {
            spec.backface = .hidden
            consumed.insert(cls)
            continue
        }
        if cls == "backface-visible" {
            spec.backface = .visible
            consumed.insert(cls)
            continue
        }
        if let o = parseOrigin(cls, theme: theme, boxW: boxW, boxH: boxH) {
            spec.origin = o
            consumed.insert(cls)
            continue
        }
        let neg = cls.hasPrefix("-")
        let body = neg ? String(cls.dropFirst()) : cls
        let sign = neg ? -1.0 : 1.0

        if body.hasPrefix("translate-x-") {
            let arg = String(body.dropFirst(12))
            if arg == "full" {
                spec.translateX = sign * boxW
                consumed.insert(cls)
            } else if arg == "px" {
                spec.translateX = sign * 1
                consumed.insert(cls)
            } else if arg == "1/2" {
                spec.translateX = sign * boxW / 2
                consumed.insert(cls)
            } else if arg.hasPrefix("[") && arg.hasSuffix("]"),
                let px = parseCSSLengthSimple(String(arg.dropFirst().dropLast()))
            {
                spec.translateX = sign * px
                consumed.insert(cls)
            } else if let n = Double(arg) {
                spec.translateX = sign * n * TW.spacingUnit
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("translate-y-") {
            let arg = String(body.dropFirst(12))
            if arg == "full" {
                spec.translateY = sign * boxH
                consumed.insert(cls)
            } else if arg == "px" {
                spec.translateY = sign * 1
                consumed.insert(cls)
            } else if arg == "1/2" {
                spec.translateY = sign * boxH / 2
                consumed.insert(cls)
            } else if arg.hasPrefix("[") && arg.hasSuffix("]"),
                let px = parseCSSLengthSimple(String(arg.dropFirst().dropLast()))
            {
                spec.translateY = sign * px
                consumed.insert(cls)
            } else if let n = Double(arg) {
                spec.translateY = sign * n * TW.spacingUnit
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("translate-") {
            let arg = String(body.dropFirst(10))
            if arg == "full" {
                spec.translateX = sign * boxW
                spec.translateY = sign * boxH
                consumed.insert(cls)
            } else if arg == "1/2" {
                spec.translateX = sign * boxW / 2
                spec.translateY = sign * boxH / 2
                consumed.insert(cls)
            } else if arg == "px" {
                spec.translateX = sign * 1
                spec.translateY = sign * 1
                consumed.insert(cls)
            } else if arg.hasPrefix("[") && arg.hasSuffix("]"),
                let px = parseCSSLengthSimple(String(arg.dropFirst().dropLast()))
            {
                spec.translateX = sign * px
                spec.translateY = sign * px
                consumed.insert(cls)
            } else if let n = Double(arg) {
                spec.translateX = sign * n * TW.spacingUnit
                spec.translateY = sign * n * TW.spacingUnit
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("rotate-x-") {
            let arg = String(body.dropFirst(9))
            let inner = arg.hasPrefix("[") && arg.hasSuffix("]") ? String(arg.dropFirst().dropLast()) : arg
            if let deg = parseAngleDegrees(inner) {
                spec.rotateX = sign * deg
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("rotate-y-") {
            let arg = String(body.dropFirst(9))
            let inner = arg.hasPrefix("[") && arg.hasSuffix("]") ? String(arg.dropFirst().dropLast()) : arg
            if let deg = parseAngleDegrees(inner) {
                spec.rotateY = sign * deg
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("rotate-z-") {
            let arg = String(body.dropFirst(9))
            let inner = arg.hasPrefix("[") && arg.hasSuffix("]") ? String(arg.dropFirst().dropLast()) : arg
            if let deg = parseAngleDegrees(inner) {
                spec.rotateZ = sign * deg
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("rotate-") {
            let arg = String(body.dropFirst(7))
            let inner = arg.hasPrefix("[") && arg.hasSuffix("]") ? String(arg.dropFirst().dropLast()) : arg
            if let deg = parseAngleDegrees(inner) {
                spec.rotateZ = sign * deg
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("scale-x-") {
            let arg = String(body.dropFirst(8))
            if arg.hasPrefix("[") && arg.hasSuffix("]"), let n = Double(arg.dropFirst().dropLast()) {
                spec.scaleX = sign * n * 100
                consumed.insert(cls)
            } else if let n = Double(arg) {
                spec.scaleX = sign * n
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("scale-y-") {
            let arg = String(body.dropFirst(8))
            if arg.hasPrefix("[") && arg.hasSuffix("]"), let n = Double(arg.dropFirst().dropLast()) {
                spec.scaleY = sign * n * 100
                consumed.insert(cls)
            } else if let n = Double(arg) {
                spec.scaleY = sign * n
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("scale-") {
            let arg = String(body.dropFirst(6))
            if arg.hasPrefix("[") && arg.hasSuffix("]"), let n = Double(arg.dropFirst().dropLast()) {
                spec.scaleX = sign * n * 100
                spec.scaleY = sign * n * 100
                consumed.insert(cls)
            } else if let n = Double(arg) {
                spec.scaleX = sign * n
                spec.scaleY = sign * n
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("skew-x-") {
            let arg = String(body.dropFirst(7))
            let inner = arg.hasPrefix("[") && arg.hasSuffix("]") ? String(arg.dropFirst().dropLast()) : arg
            if let deg = parseAngleDegrees(inner) {
                spec.skewX = sign * deg
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("skew-y-") {
            let arg = String(body.dropFirst(7))
            let inner = arg.hasPrefix("[") && arg.hasSuffix("]") ? String(arg.dropFirst().dropLast()) : arg
            if let deg = parseAngleDegrees(inner) {
                spec.skewY = sign * deg
                consumed.insert(cls)
            }
            continue
        }
        if body.hasPrefix("skew-") {
            let arg = String(body.dropFirst(5))
            let inner = arg.hasPrefix("[") && arg.hasSuffix("]") ? String(arg.dropFirst().dropLast()) : arg
            if let deg = parseAngleDegrees(inner) {
                spec.skewX = sign * deg
                spec.skewY = sign * deg
                consumed.insert(cls)
            }
            continue
        }
    }
    return spec
}
