import SwiftUI
import TailwindSwiftUI

func isVariantClass(_ cls: String) -> Bool {
    cls.hasSuffix(":flex") || cls == "@container" || cls.hasPrefix("@container/")
}

func parseChildCondition(_ prefix: String) -> TW.ChildCondition? {
    switch prefix {
    case "first": return .first
    case "last": return .last
    case "only": return .only
    case "odd": return .odd
    case "even": return .even
    case "nth-3": return .nth(a: 0, b: 3)
    case "nth-[2n+1]": return .nth(a: 2, b: 1)
    case "nth-last-3": return .nthLast(a: 0, b: 3)
    case "nth-last-[2n+1]": return .nthLast(a: 2, b: 1)
    case "not-first": return .not(.first)
    case "not-last": return .not(.last)
    case "not-only": return .not(.only)
    case "not-odd": return .not(.odd)
    case "not-even": return .not(.even)
    default: return nil
    }
}

func parseContainerToken(_ token: String) -> TW.Container? {
    switch token {
    case "3xs": return .xxxs
    case "2xs": return .xxs
    case "xs": return .xs
    case "sm": return .sm
    case "md": return .md
    case "lg": return .lg
    case "xl": return .xl
    case "2xl": return .xxl
    case "3xl": return .xxxl
    case "4xl": return .x4l
    case "5xl": return .x5l
    case "6xl": return .x6l
    case "7xl": return .x7l
    default: return nil
    }
}

func parseContainerName(_ classes: [String]) -> (enabled: Bool, name: String?) {
    for cls in classes {
        if cls == "@container" { return (true, nil) }
        if cls.hasPrefix("@container/") { return (true, String(cls.dropFirst(11))) }
    }
    return (false, nil)
}

@MainActor
func wrapVariantFlex(
    variantClass: String,
    index: Int,
    count: Int,
    theme: [String: String],
    children: [AnyView]
) -> AnyView {
    let prefix = String(variantClass.dropLast(5))  // strip ":flex"

    @ViewBuilder func layoutFor(_ matched: Bool) -> some View {
        if matched {
            TWFlex(direction: .row, wrap: .nowrap) {
                ForEach(Array(children.enumerated()), id: \.offset) { _, c in c }
            }
            .fixedSize()
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(children.enumerated()), id: \.offset) { _, c in c }
            }
            .fixedSize()
        }
    }

    if let cond = parseChildCondition(prefix) {
        return AnyView(Color.clear.atChild(cond, index: index, count: count) { _, matched in layoutFor(matched) })
    }
    if prefix == "rtl" {
        return AnyView(Color.clear.rtl { _, matched in layoutFor(matched) })
    }
    if prefix == "ltr" {
        return AnyView(Color.clear.ltr { _, matched in layoutFor(matched) })
    }
    if prefix == "dark" {
        return AnyView(Color.clear.dark { _, matched in layoutFor(matched) })
    }
    if prefix == "print" {
        return AnyView(Color.clear.print { _, matched in layoutFor(matched) })
    }
    if prefix == "portrait" {
        return AnyView(Color.clear.portrait { _, matched in layoutFor(matched) })
    }
    if prefix == "landscape" {
        return AnyView(Color.clear.landscape { _, matched in layoutFor(matched) })
    }

    // Breakpoints: sm, md, lg, xl, 2xl, min-*, max-*
    let bpMap: [String: Double] = ["sm": 640, "md": 768, "lg": 1024, "xl": 1280, "2xl": 1536]
    if let minW = bpMap[prefix] {
        return AnyView(Color.clear.at(minWidth: minW) { _, matched in layoutFor(matched) })
    }
    if prefix.hasPrefix("min-"), let minW = bpMap[String(prefix.dropFirst(4))] {
        return AnyView(Color.clear.at(minWidth: minW) { _, matched in layoutFor(matched) })
    }
    if prefix.hasPrefix("max-"), let maxW = bpMap[String(prefix.dropFirst(4))] {
        return AnyView(Color.clear.at(maxWidth: maxW) { _, matched in layoutFor(matched) })
    }

    // Container queries: @lg, @[123px], @max-lg, @[456px]/name
    if prefix.hasPrefix("@") {
        let parts = prefix.dropFirst().split(separator: "/", maxSplits: 1).map(String.init)
        let condStr = parts[0]
        let name: String? = parts.count == 2 ? parts[1] : nil
        if condStr == "lg" {
            return AnyView(Color.clear.atContainer(.lg, name: name) { _, matched in layoutFor(matched) })
        }
        if condStr == "max-lg" {
            let maxW = theme["--container-lg"].flatMap(parseCSSLengthSimple) ?? TW.Container.lg.rawValue
            return AnyView(Color.clear.atContainer(maxWidth: maxW, name: name) { _, matched in layoutFor(matched) })
        }
        if condStr.hasPrefix("[") && condStr.hasSuffix("]"),
            let px = parseCSSLengthSimple(String(condStr.dropFirst().dropLast()))
        {
            return AnyView(Color.clear.atContainer(minWidth: px, name: name) { _, matched in layoutFor(matched) })
        }
    }

    return AnyView(layoutFor(false))
}
