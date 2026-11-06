import SwiftUI
import UIKit
import Darwin
@testable import swiftui

@MainActor private final class ProbeState: ObservableObject {
    @Published var width: CGFloat = 80
    @Published var side = TW.FloatSide.start
    @Published var direction = LayoutDirection.leftToRight
    @Published var clear = true
    @Published var font: CGFloat = 20
    @Published var field = "Float"
    @Published var text = String(repeating: "Native 漢字 original paragraph. ", count: 6)
    var urls: [URL] = []
    var originalButtonActions = 0
    weak var first: UIView?
    weak var second: UIView?
}
private final class ProbeMarkerView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}
private struct ProbeMarker: UIViewRepresentable {
    let state: ProbeState
    let first: Bool
    func makeUIView(context: Context) -> UIView {
        let view = ProbeMarkerView()
        view.isAccessibilityElement = false
        if first { state.first = view } else { state.second = view }
        return view
    }
    func updateUIView(_ view: UIView, context: Context) {}
}
private struct ProbeScene: View {
    @ObservedObject var state: ProbeState
    var body: some View {
        let source = NSMutableAttributedString(string: state.text)
        if source.length > 0 {
            source.addAttributes([.font: UIFont.boldSystemFont(ofSize: 28), .foregroundColor: UIColor.red,
                .link: URL(string: "https://example.com/float")!], range: NSRange(location: 0, length: min(6, source.length)))
        }
        return TW.float(source, selectable: true) {
            Button("Original") { state.originalButtonActions += 1; print("FLOAT_ORIGINAL_BUTTON_ACTION", state.originalButtonActions); fflush(stdout) }
                .frame(width: state.width, height: 65)
                .background(ProbeMarker(state: state, first: true)).float(state.side)
            TextField("Original input", text: $state.field).textFieldStyle(.plain)
                .frame(width: 70, height: 28)
                .background(ProbeMarker(state: state, first: false)).floatRight().clearBoth(state.clear)
        }
        .font(.system(size: state.font)).text(Color(red: 0.1, green: 0.7, blue: 0.2))
        .environment(\.layoutDirection, state.direction)
        .environment(\.openURL, OpenURLAction { state.urls.append($0); return .handled })
    }
}
@MainActor private final class NativeLinkDelegate: NSObject, UITextViewDelegate {
    var urls: [URL] = []
    func textView(_ textView: UITextView, primaryActionFor item: UITextItem, defaultAction: UIAction) -> UIAction? {
        guard case .link(let url) = item.content else { return defaultAction }
        print("REFERENCE_NATIVE_PRIMARY_ACTION", url, "attributes", defaultAction.attributes.rawValue,
            "state", defaultAction.state.rawValue, "identifier", defaultAction.identifier.rawValue)
        fflush(stdout)
        return UIAction(title: defaultAction.title) { [weak self] _ in
            print("REFERENCE_NATIVE_RETURNED_ACTION", url); fflush(stdout)
            self?.urls.append(url)
        }
    }
}
@MainActor private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap(descendants) }

@MainActor private func nativeInkDiagnostics(_ view: UITextView, rectangles: [CGRect], name: String) -> [String: Any] {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    format.opaque = false
    var rendered = false
    let image = UIGraphicsImageRenderer(size: view.bounds.size, format: format).image { _ in
        rendered = view.drawHierarchy(in: view.bounds, afterScreenUpdates: true)
    }
    try? image.pngData()?.write(to: URL(fileURLWithPath: "/tmp/tailwind-native-uikit-float-ink-" + name + ".png"))
    guard let cg = image.cgImage else { return ["rendered": rendered, "failure": "no CGImage"] }
    let w = cg.width, h = cg.height
    var pixels = [UInt8](repeating: 0, count: w * h * 4)
    guard let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
        return ["rendered": rendered, "failure": "no CGContext"]
    }
    context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    var allInk = 0
    var inside = Array(repeating: 0, count: rectangles.count)
    var inkBounds = CGRect.null
    for y in 0..<h { for x in 0..<w {
        let i = (y * w + x) * 4
        let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2]), a = Int(pixels[i + 3])
        let sourceInk = a > 0 && ((r > g * 2 && r > b * 2) || (g > r * 2 && g > b * 2))
        if sourceInk {
            allInk += 1
            let point = CGPoint(x: (Double(x) + 0.5) / 2, y: (Double(y) + 0.5) / 2)
            inkBounds = inkBounds.union(CGRect(origin: point, size: CGSize(width: 0.5, height: 0.5)))
            for index in rectangles.indices where rectangles[index].contains(point) { inside[index] += 1 }
        }
    }}
    return ["rendered": rendered, "allSourceInkPixels": allInk, "insideFloatPixels": inside,
        "pixelWidth": w, "pixelHeight": h, "inkBounds": String(describing: inkBounds)]
}

@MainActor private func nativeLineDiagnostics(_ view: UITextView) -> [[String: Any]] {
    guard let manager = view.textLayoutManager, let content = manager.textContentManager else { return [] }
    manager.ensureLayout(for: content.documentRange)
    var values: [[String: Any]] = []
    manager.enumerateTextLayoutFragments(from: content.documentRange.location, options: [.ensuresLayout]) { fragment in
        for line in fragment.textLineFragments where line.characterRange.length > 0 {
            var segments: [String] = []
            var index = -1
            if let range = fragment.textElement?.elementRange {
                index = content.offset(from: content.documentRange.location, to: range.location) + line.characterRange.location
                if let start = content.location(content.documentRange.location, offsetBy: index),
                   let end = content.location(start, offsetBy: 1), let nativeRange = NSTextRange(location: start, end: end) {
                    manager.enumerateTextSegments(in: nativeRange, type: .standard, options: []) { _, rect, baseline, _ in
                        segments.append(String(describing: rect) + " baseline=" + String(describing: baseline)); return true
                    }
                }
            }
            values.append(["index": index, "fragment": String(describing: fragment.layoutFragmentFrame),
                "typographic": String(describing: line.typographicBounds), "renderingSurface": String(describing: fragment.renderingSurfaceBounds), "glyphOrigin": String(describing: line.glyphOrigin),
                "firstCharacter": String(describing: line.locationForCharacter(at: line.characterRange.location)), "segments": segments])
        }
        return true
    }
    return values
}

// This fixture is one intrinsically LTR paragraph; inherited RTL changes alignment only.
// Query native available LINE regions; hanging whitespace and caret extents are not line boxes.
@MainActor private func nativeFixtureLineBoxes(_ view: UITextView) -> (boxes: [CGRect], valid: Bool) {
    guard let manager = view.textLayoutManager, let content = manager.textContentManager else { return ([], false) }
    manager.ensureLayout(for: content.documentRange)
    let source = view.attributedText.string as NSString
    var boxes: [CGRect] = []
    var valid = view.attributedText.string.hasPrefix("Native")
    manager.enumerateTextLayoutFragments(from: content.documentRange.location, options: [.ensuresLayout]) { fragment in
        for line in fragment.textLineFragments where line.characterRange.length > 0 {
            guard let range = fragment.textElement?.elementRange else { valid = false; continue }
            let index = content.offset(from: content.documentRange.location, to: range.location) + line.characterRange.location
            var last = index + line.characterRange.length
            guard index >= 0 && last <= source.length else { valid = false; continue }
            while last > index {
                let unit = source.character(at: last - 1)
                if unit == 0x20 || unit == 0x09 || unit == 0x0a || unit == 0x0d { last -= 1 } else { break }
            }
            guard last > index else { valid = false; continue }
            var anchors: [CGPoint] = []
            var rowY: CGFloat?
            for target in [index, last - 1] {
                guard let start = content.location(content.documentRange.location, offsetBy: target),
                      let end = content.location(start, offsetBy: 1), let nativeRange = NSTextRange(location: start, end: end) else { valid = false; continue }
                manager.enumerateTextSegments(in: nativeRange, type: .standard, options: []) { _, rect, baseline, _ in
                    let character = line.locationForCharacter(at: line.characterRange.location + target - index)
                    let origin = CGPoint(x: fragment.layoutFragmentFrame.minX + line.typographicBounds.minX,
                        y: fragment.layoutFragmentFrame.minY + line.typographicBounds.minY)
                    valid = valid && character.x + origin.x == rect.minX && character.y + origin.y == rect.minY + baseline
                    if rowY == nil { rowY = rect.minY }
                    anchors.append(CGPoint(x: rect.minX, y: rect.midY))
                    return false
                }
            }
            guard anchors.count == 2, let rowY else { valid = false; continue }
            var proposal = CGRect(x: 0, y: rowY, width: view.textContainer.size.width, height: line.typographicBounds.height)
            var regions: [CGRect] = []
            for _ in 0...(view.textContainer.exclusionPaths.count + 1) {
                var remaining = CGRect.zero
                let region = view.textContainer.lineFragmentRect(forProposedRect: proposal, at: index,
                    writingDirection: .leftToRight, remaining: &remaining)
                if !region.isEmpty { regions.append(region) }
                if remaining.isEmpty { break }
                if remaining == proposal { valid = false; break }
                proposal = remaining
            }
            if let region = regions.first(where: { $0.contains(anchors[0]) && $0.contains(anchors[1]) }) { boxes.append(region) }
            else { valid = false }
        }
        return true
    }
    return (boxes, valid && !boxes.isEmpty)
}

@MainActor private func runProbe() async {
    var results: [[String: Any]] = []
    let clickRun = UUID().uuidString
    func save() {
        if let data = try? JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: URL(fileURLWithPath: "/tmp/tailwind-native-uikit-attributed-float-results.json"), options: .atomic)
        }
    }
    func demand(_ value: Bool, _ message: String) {
        guard value else { results.append(["failure": message]); save(); print("FAIL", message); fflush(stdout); exit(2) }
    }
    demand(Bundle.main.bundleIdentifier == "dev.tailwind.nativeui.uikit-attributed-float", "bundle")
    var active: UIWindow?
    for _ in 0..<100 {
        active = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }.flatMap(\.windows).first(where: \.isKeyWindow)
        if active != nil { break }
        try? await Task.sleep(for: .milliseconds(20))
    }
    guard let window = active, let parent = window.rootViewController, let root = parent.view else {
        demand(false, "no active own window"); return
    }
    // Independent ordinary native controls, never a copy of a caller's view or input binding.
    let reference = UITextView(usingTextLayoutManager: true)
    reference.isEditable = false; reference.isSelectable = true; reference.isScrollEnabled = false
    reference.accessibilityIdentifier = "TailwindNativeFloatReference"
    reference.textContainerInset = .zero; reference.contentInset = .zero
    reference.contentInsetAdjustmentBehavior = .never
    reference.textContainer.lineFragmentPadding = 0
    reference.textContainer.widthTracksTextView = false; reference.textContainer.heightTracksTextView = false
    reference.frame = CGRect(x: 290, y: 40, width: 260, height: 100)
    root.addSubview(reference)
    let referenceEngine = reference.textLayoutManager
    demand(referenceEngine != nil, "reference modern engine")
    let measure = TWUIKitFloatMeasurer()
    for width: CGFloat in [160, 240] {
        for rectangles in [[], [CGRect(x: 0, y: 0, width: 80, height: 65)], [CGRect(x: width - 60, y: 0, width: 60, height: 90)]] {
            let source = NSMutableAttributedString(string: "Native 漢字 mixed font\nעברית العربية trailing\n",
                attributes: [.font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.black])
            source.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: 32), range: NSRange(location: 0, length: 6))
            reference.attributedText = source
            reference.textContainer.size = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
            reference.textContainer.exclusionPaths = rectangles.map { UIBezierPath(rect: $0) }
            reference.layoutIfNeeded()
            let frame = reference.frame
            let expected = reference.sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
            let actual = measure.size(source: source, width: width, exclusionRects: rectangles)
            results.append(["case": "native-measure", "width": width, "rectangles": rectangles.count,
                "expectedHeight": expected.height, "actualHeight": actual.height])
            demand(abs(actual.height - expected.height) < 0.01, "independent native measure")
            demand(reference.frame == frame && reference.textLayoutManager === referenceEngine, "reference frame/engine")
        }
    }
    let orderSource = NSMutableAttributedString(string: "Native 漢字 mixed font\nעברית العربية trailing\n",
        attributes: [.font: UIFont.systemFont(ofSize: 20), .foregroundColor: UIColor.black])
    orderSource.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: 32), range: NSRange(location: 0, length: 6))
    let orderMeasurer = TWUIKitFloatMeasurer()
    let orderRects = [CGRect(x: 0, y: 0, width: 80, height: 65)]
    let targetBefore = orderMeasurer.size(source: orderSource, width: 160, exclusionRects: orderRects)
    _ = orderMeasurer.size(source: orderSource, width: 240, exclusionRects: [])
    let targetAfter = orderMeasurer.size(source: orderSource, width: 160, exclusionRects: orderRects)
    _ = orderMeasurer.size(source: orderSource, width: 120, exclusionRects: [CGRect(x: 60, y: 0, width: 60, height: 90)])
    let targetAgain = orderMeasurer.size(source: orderSource, width: 160, exclusionRects: orderRects)
    demand(targetBefore == targetAfter && targetBefore == targetAgain, "native measurement query order")
    results.append(["case": "measurement-order", "first": targetBefore.height, "after": targetAfter.height, "again": targetAgain.height])
    let state = ProbeState()
    let host = UIHostingController(rootView: ProbeScene(state: state))
    host.sizingOptions = []
    parent.addChild(host); root.addSubview(host.view); host.didMove(toParent: parent)
    host.view.frame = CGRect(x: 10, y: 10, width: 240, height: 620)
    func settle() async {
        for _ in 0..<10 { host.view.setNeedsLayout(); host.view.layoutIfNeeded(); try? await Task.sleep(for: .milliseconds(20)) }
    }
    await settle()
    guard let body = descendants(host.view).compactMap({ $0 as? UITextView }).first(where: { !$0.isEditable }),
          let field = descendants(host.view).compactMap({ $0 as? UITextField }).first(where: { $0.text == "Float" }),
          let engine = body.textLayoutManager else { demand(false, "native factory views/modern engine"); return }
    let originalBodyDelegate = body.delegate.map { ObjectIdentifier($0) }
    body.accessibilityIdentifier = "TailwindNativeFloatBody"
    demand(body.isSelectable && body.text == state.text, "factory source/selection policy")
    demand(body.attributedText.attribute(.link, at: 0, effectiveRange: nil) as? URL == URL(string: "https://example.com/float"), "factory original URL")
    body.selectedRange = NSRange(location: 7, length: 8)
    demand(body.becomeFirstResponder(), "native body focus baseline")
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        for side in [TW.FloatSide.left, .right, .start, .end] {
            state.direction = direction; state.side = side; state.font = direction == .leftToRight ? 20 : 24
            await settle()
            demand(descendants(host.view).contains { $0 === field } && body.textLayoutManager === engine,
                "original native input/body engine identity")
            demand(body.selectedRange == NSRange(location: 7, length: 8) && body.isFirstResponder, "body native selection/focus")
            demand(body.text == state.text, "whole source")
            demand((body.attributedText.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)?.pointSize == 28, "explicit rich font")
            demand((body.attributedText.attribute(.font, at: 8, effectiveRange: nil) as? UIFont)?.pointSize == state.font, "inherited dynamic font")
            guard let first = state.first, let second = state.second else { demand(false, "native markers"); return }
            let a = first.convert(first.bounds, to: host.view), b = second.convert(second.bounds, to: host.view)
            let bodyFrame = body.convert(body.bounds, to: host.view)
            let left = side == .left || side == .start && direction == .leftToRight || side == .end && direction == .rightToLeft
            demand(abs(a.minX - bodyFrame.minX - (left ? 0 : 240 - state.width)) < 0.01, "physical side")
            demand(abs(b.minX - bodyFrame.minX - 170) < 0.01 && b.minY >= a.maxY - 0.01, "physical right/clear")
            guard let content = engine.textContentManager else { demand(false, "modern content"); return }
            engine.ensureLayout(for: content.documentRange)
            let actualBoxes = nativeFixtureLineBoxes(body)
            demand(actualBoxes.valid, "native first-character/typographic linebox anchor")
            reference.attributedText = body.attributedText
            reference.textContainer.size = body.textContainer.size
            reference.textContainer.exclusionPaths = body.textContainer.exclusionPaths.map { $0.copy() as! UIBezierPath }
            reference.layoutIfNeeded()
            reference.textLayoutManager?.textViewportLayoutController.layoutViewport()
            let referenceBoxes = nativeFixtureLineBoxes(reference)
            demand(referenceBoxes.valid && referenceBoxes.boxes == actualBoxes.boxes, "independent native linebox equality")
            let lines = actualBoxes.boxes
            for line in lines {
                let projected = line.offsetBy(dx: bodyFrame.minX, dy: bodyFrame.minY)
                let avoidsFloats = !projected.insetBy(dx: 0.1, dy: 0.1).intersects(a) && !projected.insetBy(dx: 0.1, dy: 0.1).intersects(b)
                if !avoidsFloats {
                    reference.attributedText = body.attributedText
                    reference.textContainer.size = body.textContainer.size
                    reference.textContainer.exclusionPaths = body.textContainer.exclusionPaths.map { $0.copy() as! UIBezierPath }
                    reference.layoutIfNeeded()
                    _ = reference.sizeThatFits(CGSize(width: body.textContainer.size.width, height: CGFloat.greatestFiniteMagnitude))
                    var referenceLines: [String] = []
                    if let referenceEngine = reference.textLayoutManager, let referenceContent = referenceEngine.textContentManager {
                        referenceEngine.ensureLayout(for: referenceContent.documentRange)
                        referenceEngine.enumerateTextLayoutFragments(from: referenceContent.documentRange.location, options: [.ensuresLayout]) { fragment in
                            for nativeLine in fragment.textLineFragments where nativeLine.characterRange.length > 0 {
                                referenceLines.append(String(describing: nativeLine.typographicBounds.offsetBy(dx: fragment.layoutFragmentFrame.minX, dy: fragment.layoutFragmentFrame.minY)))
                            }
                            return true
                        }
                    }
                    let inkRects = body.textContainer.exclusionPaths.map(\.bounds)
                    results.append(["case": "exclusion-failure-geometry", "independentNativeLines": referenceLines,
                        "actualInk": nativeInkDiagnostics(body, rectangles: inkRects, name: "original"),
                        "referenceInk": nativeInkDiagnostics(reference, rectangles: inkRects, name: "reference"),
                        "actualNativeDiagnostics": nativeLineDiagnostics(body), "referenceNativeDiagnostics": nativeLineDiagnostics(reference), "direction": String(describing: direction),
                        "side": String(describing: side), "bodyFrame": String(describing: bodyFrame),
                        "firstFloat": String(describing: a), "secondFloat": String(describing: b),
                        "line": String(describing: line), "projected": String(describing: projected),
                        "allLines": lines.map { String(describing: $0) },
                        "paths": body.textContainer.exclusionPaths.map { String(describing: $0.bounds) },
                        "inset": String(describing: body.textContainerInset),
                        "offset": String(describing: body.contentOffset),
                        "paragraph": String(describing: body.attributedText.attribute(.paragraphStyle, at: 8, effectiveRange: nil))])
                }
                demand(avoidsFloats, "native glyph exclusion")
            }
            let inkRects = body.textContainer.exclusionPaths.map(\.bounds)
            let inkName = String(describing: direction) + "-" + String(describing: side)
            let actualInk = nativeInkDiagnostics(body, rectangles: inkRects, name: inkName + "-original")
            let referenceInk = nativeInkDiagnostics(reference, rectangles: inkRects, name: inkName + "-reference")
            demand(actualInk["rendered"] as? Bool == true && referenceInk["rendered"] as? Bool == true,
                "native actual/reference paint producer")
            demand((actualInk["allSourceInkPixels"] as? Int ?? 0) > 0 && (referenceInk["allSourceInkPixels"] as? Int ?? 0) > 0,
                "native actual/reference visible ink positives")
            demand(actualInk["insideFloatPixels"] as? [Int] == referenceInk["insideFloatPixels"] as? [Int],
                "native actual/reference float ink consistency")
            results.append(["case": "native-ink-parity", "direction": String(describing: direction), "side": String(describing: side),
                "actual": actualInk, "reference": referenceInk])
            let before = body.textContainer.exclusionPaths.map(\.bounds)
            let oldFrame = body.frame
            for width: CGFloat in [0, 120, 480] { _ = host.sizeThatFits(in: CGSize(width: width, height: 620)) }
            demand(body.frame == oldFrame && body.textContainer.exclusionPaths.map(\.bounds) == before, "proposal display purity")
            results.append(["case": "factory", "side": String(describing: side), "direction": String(describing: direction),
                "lines": lines.count, "modern": body.textLayoutManager === engine])
        }
    }
    // Public source replacements preserve the same native selection/control/modern engine.
    let initialText = state.text
    let equalLength = NSMutableString(string: initialText)
    equalLength.replaceCharacters(in: NSRange(location: 0, length: 6), with: "漢字入力XY")
    for (name, replacement) in [("equalLength", equalLength as String),
        ("longer", (equalLength as String) + "\n追加入力"), ("shorter", "漢字本文")] {
        let oldSelection = body.selectedRange
        state.text = replacement
        await settle()
        let count = (replacement as NSString).length
        let start = min(oldSelection.location, count)
        let expected = NSRange(location: start, length: min(oldSelection.length, count - start))
        demand(body.text == replacement && body.selectedRange == expected, "source replacement native selection " + name)
        demand(body.textLayoutManager === engine && body.isFirstResponder && descendants(host.view).contains { $0 === field },
            "source replacement original CJK/control/engine " + name)
        results.append(["case": "source-replacement", "profile": name, "selection": NSStringFromRange(body.selectedRange), "source": body.text ?? ""])
    }
    state.text = initialText
    await settle()
    let fieldPoint = field.convert(CGPoint(x: field.bounds.midX, y: field.bounds.midY), to: window)
    let fieldHit = window.hitTest(fieldPoint, with: nil)
    demand(fieldHit.map { $0 === field || $0.isDescendant(of: field) } == true, "original input native hit")
    demand(field.becomeFirstResponder(), "original input focus")
    field.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0))
    guard let mark = field.markedTextRange else { demand(false, "original native marked range"); return }
    let marked = field.text(in: mark), raw = field.text
    state.clear = false; state.width = 100
    await settle()
    demand(descendants(host.view).contains { $0 === field } && field.isFirstResponder && field.text == raw,
        "original input survives float move")
    demand(field.markedTextRange.flatMap { field.text(in: $0) } == marked, "original CJK composition")
    field.insertText("確"); field.unmarkText()
    await settle()
    demand(state.field.contains("確"), "original input binding commit")
    demand(state.urls.isEmpty, "no application URL callbacks during measurement")
    // Actual URL clicks are driven by the owned app's public screen target, never delegate calls.
    let nativeDelegate = NativeLinkDelegate()
    reference.delegate = nativeDelegate
    let referenceURL = URL(string: "https://example.com/native-positive")!
    let referenceLinkSource = NSMutableAttributedString(string: "Reference native link", attributes: [.font: UIFont.systemFont(ofSize: 20)])
    referenceLinkSource.addAttribute(.link, value: referenceURL, range: NSRange(location: 0, length: 6))
    reference.attributedText = referenceLinkSource
    reference.textContainer.size = CGSize(width: 260, height: CGFloat.greatestFiniteMagnitude)
    reference.textContainer.exclusionPaths = []
    reference.layoutIfNeeded()
    func publish(_ name: String, view: UITextView, phase: String) {
        guard let position = view.position(from: view.beginningOfDocument, offset: 2) else { demand(false, "URL native position"); return }
        let caret = view.caretRect(for: position)
        let local = CGPoint(x: caret.midX + 1, y: caret.midY)
        let point = view.convert(local, to: window)
        let hit = window.hitTest(point, with: nil)
        demand(hit.map { $0 === view || $0.isDescendant(of: view) } == true, "URL actual native hit")
        let screen = window.convert(point, to: window.screen.coordinateSpace)
        save()
        guard let scene = window.windowScene else { demand(false, "own native scene"); return }
        let geometry = scene.effectiveGeometry
        let scenePoint = window.convert(point, to: geometry.coordinateSpace)
        let expected = name == "reference" ? referenceURL : URL(string: "https://example.com/float")!
        let nativeLink = view.attributedText.attribute(.link, at: 2, effectiveRange: nil) as? URL
        demand(nativeLink == expected, "published target original native source URL")
        guard let nearest = view.closestPosition(to: local) else { demand(false, "native target closest position"); return }
        let nearestOffset = view.offset(from: view.beginningOfDocument, to: nearest)
        demand(nearestOffset >= 0 && nearestOffset < view.attributedText.length, "native target offset inside original source")
        let pointURL = view.attributedText.attribute(.link, at: nearestOffset, effectiveRange: nil) as? URL
        demand(pointURL == expected, "actual native target point source URL")
        let identifier = name == "reference" ? "TailwindNativeFloatReference" : "TailwindNativeFloatBody"
        demand(view.accessibilityIdentifier == identifier, "original native view identifier")
        let bounds = geometry.coordinateSpace.bounds, frame = geometry.systemFrame
        let appState: String
        switch UIApplication.shared.applicationState { case .active: appState = "active"; case .inactive: appState = "inactive"; case .background: appState = "background"; @unknown default: appState = "unknown" }
        let sceneState: String
        switch scene.activationState { case .unattached: sceneState = "unattached"; case .foregroundActive: sceneState = "foregroundActive"; case .foregroundInactive: sceneState = "foregroundInactive"; case .background: sceneState = "background"; @unknown default: sceneState = "unknown" }
        let observed = name == "reference" ? nativeDelegate.urls : state.urls
        let rootPoint = root.convert(point, from: window)
        let rootHit = root.hitTest(rootPoint, with: nil)
        var ancestors: [[String: Any]] = []
        var node: UIView? = view
        for _ in 0..<24 {
            guard let current = node else { break }
            ancestors.append(["target": current === view, "root": current === root, "window": current === window,
                "interaction": current.isUserInteractionEnabled, "hidden": current.isHidden, "alpha": current.alpha,
                "windowFrame": String(describing: current.convert(current.bounds, to: window))])
            node = current.superview
        }
        let responds = view.delegate?.responds(to: #selector(UITextViewDelegate.textView(_:primaryActionFor:defaultAction:))) == true
        let originalDelegate = view === body ? view.delegate.map { ObjectIdentifier($0) } == originalBodyDelegate : view.delegate === nativeDelegate
        let ownerCallback = (view.delegate as? TWUIKitFloatParagraphState)?.openURL != nil
        print("NATIVE_TARGET_METADATA", name, "windowHit", hit.map { $0 === view || $0.isDescendant(of: view) } == true,
            "rootHit", rootHit.map { $0 === view || $0.isDescendant(of: view) } == true, "delegateOriginal", originalDelegate,
            "primarySelector", responds, "ownerOpenURL", ownerCallback, "buttonActions", state.originalButtonActions,
            "bodyFocus", body.isFirstResponder, "fieldFocus", field.isFirstResponder, "selection", body.selectedRange)
        fflush(stdout)
        let record: [String: Any] = ["stage": name, "phase": phase, "run": clickRun, "pid": Int(getpid()), "x": screen.x, "y": screen.y,
            "sceneBounds": [bounds.minX,bounds.minY,bounds.width,bounds.height], "systemFrame": [frame.minX,frame.minY,frame.width,frame.height],
            "targetScene": [scenePoint.x,scenePoint.y], "nativeHit": true, "nativeIdentifier": identifier,
            "expectedURL": expected.absoluteString, "nativeSourceURL": nativeLink!.absoluteString,
            "nativePointOffset": nearestOffset, "nativePointURL": pointURL!.absoluteString,
            "observedURLs": observed.map(\.absoluteString), "referenceURLs": nativeDelegate.urls.map(\.absoluteString),
            "applicationStateName": appState, "sceneStateName": sceneState, "isKeyWindow": window.isKeyWindow,
            "ancestors": ancestors, "originalDelegate": originalDelegate, "primarySelector": responds, "ownerOpenURL": ownerCallback,
            "buttonActions": state.originalButtonActions, "rootHit": rootHit.map { $0 === view || $0.isDescendant(of: view) } == true,
            "windowX": point.x, "windowY": point.y, "bundle": "dev.tailwind.nativeui.uikit-attributed-float"]
        if let data = try? JSONSerialization.data(withJSONObject: record, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: URL(fileURLWithPath: "/tmp/tailwind-native-uikit-attributed-float-stage.json"), options: .atomic)
        }
        print("UIKIT_FLOAT_WAIT", name, phase, clickRun, screen); fflush(stdout)
    }
    func checkCancellation() {
        if let data = try? Data(contentsOf: URL(fileURLWithPath: "/tmp/tailwind-native-uikit-attributed-float-cancel.json")),
           let token = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], token["run"] as? String == clickRun,
           token["cancel"] as? Bool == true { print("UIKIT_FLOAT_CANCELLED", getpid(), clickRun); fflush(stdout); exit(0) }
    }
    func awaitClickTool(_ name: String, view: UITextView) async {
        publish(name, view: view, phase: "attach")
        var ready = false
        for _ in 0..<6000 {
            checkCancellation()
            if let data = try? Data(contentsOf: URL(fileURLWithPath: "/tmp/tailwind-native-uikit-attributed-float-click-ready.json")),
               let token = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
               token["run"] as? String == clickRun, token["stage"] as? String == name, token["ready"] as? Bool == true {
                ready = true; break
            }
            try? await Task.sleep(for: .milliseconds(50))
        }
        demand(ready, "owned click tool readiness timeout " + name)
        publish(name, view: view, phase: "click")
    }
    await awaitClickTool("reference", view: reference)
    demand(nativeDelegate.urls.isEmpty, "no reference URL event before tool-ready deadline")
    for _ in 0..<900 { checkCancellation(); if !nativeDelegate.urls.isEmpty { break }; try? await Task.sleep(for: .milliseconds(50)) }
    demand(nativeDelegate.urls == [referenceURL], "independent ordinary native URL click")
    publish("reference", view: reference, phase: "observed")
    state.text = "Open proof link"; state.direction = .leftToRight; state.side = .left; state.clear = true; state.width = 80
    await settle()
    await awaitClickTool("float", view: body)
    demand(state.urls.isEmpty, "no float URL event before tool-ready deadline")
    for index in 0..<900 {
        checkCancellation()
        if !state.urls.isEmpty { break }
        if index == 0 || index == 20 {
            print("FLOAT_WAIT_NATIVE_STATE", index, "bodyFocus", body.isFirstResponder, "fieldFocus", field.isFirstResponder,
                "selection", body.selectedRange, "delegateOriginal", body.delegate.map { ObjectIdentifier($0) } == originalBodyDelegate,
                "buttonActions", state.originalButtonActions)
            fflush(stdout)
        }
        try? await Task.sleep(for: .milliseconds(50))
    }
    demand(state.urls == [URL(string: "https://example.com/float")!], "actual source-owned native URL event")
    publish("float", view: body, phase: "observed")
    demand(body.textLayoutManager === engine && descendants(host.view).contains { $0 === field }, "final original engine/input")
    let referenceAX = reference.accessibilityAttributedValue?.string ?? reference.accessibilityValue
        ?? reference.accessibilityAttributedLabel?.string ?? reference.accessibilityLabel
    let bodyAX = body.accessibilityAttributedValue?.string ?? body.accessibilityValue
        ?? body.accessibilityAttributedLabel?.string ?? body.accessibilityLabel
    results.append(["case": "native-ax", "reference": referenceAX ?? "nil", "body": bodyAX ?? "nil",
        "referenceElement": reference.isAccessibilityElement, "bodyElement": body.isAccessibilityElement])
    demand(referenceAX?.contains("Reference native link") == true, "independent native AX text positive")
    demand(bodyAX?.contains("Open proof link") == true, "source-owned native AX text")
    results.append(["case": "original-ime-url", "run": clickRun, "sourceURL": state.urls.map(\.absoluteString), "nativeURL": nativeDelegate.urls.map(\.absoluteString)])
    save(); print("UIKIT_ATTRIBUTED_FLOAT_PASS", results.count); fflush(stdout); exit(0)
}

@main struct UIKitAttributedFloatProbe: App {
    var body: some Scene { WindowGroup { Color.white.frame(width: 620, height: 700).task { await runProbe() } } }
}
