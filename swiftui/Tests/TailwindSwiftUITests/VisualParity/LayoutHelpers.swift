import SwiftUI
import TailwindSwiftUI

struct SpaceSpec {
    var horizontal: Bool
    var units: Double
    var reverse: Bool
}

struct GridChildDefaults {
    var justifyItems: String = "stretch"
    var alignItems: String = "stretch"
    var justifySafe: Bool = false
    var alignSafe: Bool = false
}

struct GridItemSpec {
    var row: Int = 0
    var column: Int = 0
    var rowSpan: Int? = nil
    var columnSpan: Int? = nil
    var rowEnd: Int = 0
    var columnEnd: Int = 0
    var alignment: UnitPoint = .topLeading
    var stretchWidth: Bool = true
    var stretchHeight: Bool = true
    var justifySafe: Bool = false
    var alignSafe: Bool = false
}

struct FlexItemSpec {
    var grow: Double? = nil
    var shrink: Double? = nil
    var basis: TW.FlexBasis? = nil
    var flexShorthand: (Double, Double, TW.FlexBasis)? = nil
    var order: Int? = nil
    var selfAlign: (TW.Align, Bool)? = nil
}

struct PositionSpec {
    var isAbsolute: Bool = false
    var isRelative: Bool = false
    var top: Double? = nil
    var right: Double? = nil
    var bottom: Double? = nil
    var left: Double? = nil
    var start: Double? = nil
    var end: Double? = nil
}

func isFlexContainerClass(_ cls: String) -> Bool {
    if cls == "flex" || cls == "flex-row" || cls == "flex-col" || cls == "flex-row-reverse" || cls == "flex-col-reverse"
        || cls == "flex-nowrap" || cls == "flex-wrap" || cls == "flex-wrap-reverse"
    {
        return true
    }
    return cls.hasPrefix("gap-") || cls.hasPrefix("justify-") || cls.hasPrefix("items-") || cls.hasPrefix("content-")
}

func isGridContainerClass(_ cls: String) -> Bool {
    if cls == "grid" { return true }
    return cls.hasPrefix("grid-cols-") || cls.hasPrefix("grid-rows-") || cls.hasPrefix("grid-flow-")
        || cls.hasPrefix("auto-cols-") || cls.hasPrefix("auto-rows-")
        || cls.hasPrefix("place-content-") || cls.hasPrefix("place-items-")
        || cls.hasPrefix("justify-items-") || cls.hasPrefix("justify-")
        || cls.hasPrefix("items-") || cls.hasPrefix("content-") || cls.hasPrefix("gap-")
}

func isSpaceClass(_ cls: String) -> Bool {
    let body = cls.hasPrefix("-") ? String(cls.dropFirst()) : cls
    return body.hasPrefix("space-x-") || body.hasPrefix("space-y-")
}

func parseJustifyValue(_ raw: String) -> (TW.Justify, Bool) {
    let safe = raw.hasSuffix("-safe")
    let base = safe ? String(raw.dropLast(5)) : raw
    switch base {
    case "normal", "start": return (.start, safe)
    case "end": return (.end, safe)
    case "center": return (.center, safe)
    case "between": return (.between, safe)
    case "around": return (.around, safe)
    case "evenly": return (.evenly, safe)
    case "stretch": return (.stretch, safe)
    default: return (.start, safe)
    }
}

func parseAlignValue(_ raw: String) -> (TW.Align, Bool)? {
    let safe = raw.hasSuffix("-safe")
    let base = safe ? String(raw.dropLast(5)) : raw
    switch base {
    case "start": return (.start, safe)
    case "end": return (.end, safe)
    case "center": return (.center, safe)
    case "stretch": return (.stretch, safe)
    case "baseline": return (.baseline, safe)
    default: return nil
    }
}

func parseAlignContentValue(_ raw: String) -> (TW.AlignContent, Bool) {
    let safe = raw.hasSuffix("-safe")
    let base = safe ? String(raw.dropLast(5)) : raw
    switch base {
    case "normal", "stretch": return (.stretch, safe)
    case "start": return (.start, safe)
    case "end": return (.end, safe)
    case "center": return (.center, safe)
    case "between": return (.between, safe)
    case "around": return (.around, safe)
    case "evenly": return (.evenly, safe)
    default: return (.stretch, safe)
    }
}

func parseGridContentJustify(_ raw: String) -> (TW.Justify, Bool) {
    let safe = raw.hasSuffix("-safe")
    let base = safe ? String(raw.dropLast(5)) : raw
    switch base {
    case "normal", "stretch": return (.stretch, safe)
    case "start": return (.start, safe)
    case "end": return (.end, safe)
    case "center": return (.center, safe)
    case "between": return (.between, safe)
    case "around": return (.around, safe)
    case "evenly": return (.evenly, safe)
    default: return (.stretch, safe)
    }
}

func parseGridTrackToken(_ raw: String) -> TW.GridTrack? {
    let part = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    switch part {
    case "auto": return .auto
    case "min-content", "min": return .minContent
    case "max-content", "max": return .maxContent
    case "fr": return .fr(1)
    default:
        if part.hasSuffix("fr"), let v = Double(part.dropLast(2)) { return .fr(v) }
        if part.hasSuffix("px"), let v = Double(part.dropLast(2)) { return .points(v) }
        if part.hasSuffix("rem"), let v = Double(part.dropLast(3)) { return .points(v * 16) }
        if let v = Double(part) { return .points(v) }
        return nil
    }
}

func parseGridTrackList(_ raw: String) -> [TW.GridTrack]? {
    let parts = raw.split { $0 == " " || $0 == "_" }.map(String.init)
    let tracks = parts.compactMap(parseGridTrackToken)
    return tracks.isEmpty ? nil : tracks
}

func parseGridTrack(_ raw: String, theme: [String: String], namespace: String? = nil) -> TW.GridTrack? {
    if let ns = namespace, let themed = theme["--\(ns)-\(raw)"], let t = parseGridTrackToken(themed) {
        return t
    }
    switch raw {
    case "auto": return .auto
    case "min": return .minContent
    case "max": return .maxContent
    case "fr": return .fr(1)
    default:
        if raw.hasPrefix("[") && raw.hasSuffix("]") {
            let inner = String(raw.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
            return parseGridTrackToken(inner)
        }
        if let n = Double(raw) {
            return .points(n * TW.spacingUnit)
        }
        return nil
    }
}

func parseGridTemplateTracks(_ arg: String, theme: [String: String], namespace: String? = nil) -> [TW.GridTrack]? {
    if let ns = namespace, let themed = theme["--\(ns)-\(arg)"], let tracks = parseGridTrackList(themed) {
        return tracks
    }
    if arg == "none" || arg == "subgrid" { return nil }
    if let count = Int(arg), count > 0 {
        return Array(repeating: .fr(1), count: count)
    }
    if arg.hasPrefix("[") && arg.hasSuffix("]") {
        let inner = String(arg.dropFirst().dropLast())
        return parseGridTrackList(inner)
    }
    return nil
}

func parseSpaceSpec(_ classes: [String], theme: [String: String], parsePx: (String) -> Double?) -> SpaceSpec? {
    var horizontal: Bool? = nil
    var units: Double? = nil
    var reverse = false
    for cls in classes where isSpaceClass(cls) {
        let neg = cls.hasPrefix("-")
        let body = neg ? String(cls.dropFirst()) : cls
        if body == "space-x-reverse" {
            horizontal = true
            reverse = true
            continue
        }
        if body == "space-y-reverse" {
            horizontal = false
            reverse = true
            continue
        }
        let isX = body.hasPrefix("space-x-")
        let arg = String(body.dropFirst(8))
        horizontal = isX
        if arg == "0" || arg == "[0]" || arg == "[-0]" || arg == "[0px]" || arg == "[-0px]" {
            units = 0
        } else if let px = parsePx(arg) {
            units = (neg ? -px : px) / TW.spacingUnit
        }
    }
    guard let h = horizontal, let u = units else { return nil }
    return SpaceSpec(horizontal: h, units: u, reverse: reverse)
}

func gridUnitPoint(justify: String, align: String) -> UnitPoint {
    let x: CGFloat =
        switch justify {
        case "center": 0.5
        case "end": 1.0
        default: 0.0
        }
    let y: CGFloat =
        switch align {
        case "center": 0.5
        case "end": 1.0
        default: 0.0
        }
    return UnitPoint(x: x, y: y)
}
