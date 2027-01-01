import SwiftUI
import TailwindSwiftUI
import Testing

#if os(macOS)
    import AppKit

    @Suite
    struct GridFlexHostingTests {
        @MainActor
        @Test
        func gridCardContainingFlexDoesNotHangInHostingView() {
            var cardFrames: [CGRect] = Array(repeating: .zero, count: 3)
            var flexFrames: [CGRect] = Array(repeating: .zero, count: 3)

            let view = VStack(alignment: .center, spacing: 16) {
                TWGridLayout(columns: 3, gap: 4) {
                    ForEach(0..<3, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(0..<3, id: \.self) { row in
                                TWFlex(justify: .between, items: .center) {
                                    Text("Metric \(index)-\(row)")
                                        .font(.system(size: 13, weight: .medium))
                                        .text(TW.Palette.slate600)
                                    Text("+\(index + 1)2%")
                                        .font(.system(size: 12, weight: .semibold))
                                        .text(TW.Palette.slate800)
                                }
                                .wFull()
                                .px(2.5)
                                .py(1.5)
                                .bg(TW.Palette.slate50)
                                .rounded(.lg)
                                .border(TW.Palette.slate200, width: 0.5)
                                .onGeometryChange(for: CGRect.self) {
                                    $0.frame(in: .named("grid"))
                                } action: { rect in
                                    if row == 0 { flexFrames[index] = rect }
                                }
                            }

                            Text("\(1000 * (index + 1))")
                                .font(.system(size: 24, weight: .bold))
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .p(4)
                        .bg(TW.Palette.white)
                        .rounded(.lg)
                        .border(TW.Palette.slate200, width: 1)
                        .gridItem(stretchWidth: true, stretchHeight: true)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .named("grid"))
                        } action: { rect in
                            cardFrames[index] = rect
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .coordinateSpace(name: "grid")
            .px(7)
            .py(8)
            .bg(TW.Palette.slate50)
            .frame(width: 720, alignment: .top)

            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)

            let start = CFAbsoluteTimeGetCurrent()
            let hostingView = NSHostingView(rootView: view)
            let size = hostingView.fittingSize
            let window = NSWindow(
                contentRect: NSRect(
                    origin: .zero, size: CGSize(width: max(size.width, 720), height: max(size.height, 200))),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = hostingView
            hostingView.frame = NSRect(origin: .zero, size: window.frame.size)
            hostingView.wantsLayer = true
            window.orderFrontRegardless()
            defer { window.orderOut(nil) }

            for _ in 0..<6 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                hostingView.layoutSubtreeIfNeeded()
            }
            let elapsed = CFAbsoluteTimeGetCurrent() - start

            #expect(elapsed < 2.0, "Hosting grid with nested flex took \(elapsed)s")
            for index in 0..<3 {
                #expect(cardFrames[index].width > 100, "Card \(index) collapsed horizontally: \(cardFrames[index])")
                #expect(cardFrames[index].height > 40, "Card \(index) collapsed vertically: \(cardFrames[index])")
                #expect(flexFrames[index].width > 80, "Flex \(index) collapsed horizontally: \(flexFrames[index])")
                #expect(flexFrames[index].height > 15, "Flex \(index) collapsed vertically: \(flexFrames[index])")
            }
        }

        @MainActor
        @Test
        func asymmetricBentoGridWithRowSpanAndNestedFlexSettlesQuickly() {
            var perfCardFrame: CGRect = .zero
            var securityCardFrame: CGRect = .zero
            var statusRowFrame: CGRect = .zero

            let view = VStack(alignment: .center, spacing: 16) {
                TWGridLayout(columns: 3, gap: 4) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Left Tall")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer(minLength: 80)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .p(5)
                    .bg(TW.Palette.white)
                    .rounded(.xxl)
                    .border(TW.Palette.slate200, width: 1)
                    .gridItem(row: 1, column: 1, rowSpan: 2, stretchWidth: true, stretchHeight: true)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Performance")
                            .font(.system(size: 15, weight: .semibold))
                        ForEach(["Edge Cache", "API p95", "Cold Start"], id: \.self) { label in
                            TWFlex(justify: .between, items: .center) {
                                Text(label)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .text(TW.Palette.slate600)
                                Text("94%")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .text(TW.Palette.slate800)
                            }
                            .wFull()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .p(5)
                    .bg(TW.Palette.white)
                    .rounded(.xxl)
                    .border(TW.Palette.slate200, width: 1)
                    .gridItem(row: 1, column: 2, stretchWidth: true, stretchHeight: true)
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .named("bento"))
                    } action: { rect in
                        perfCardFrame = rect
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Security")
                            .font(.system(size: 15, weight: .semibold))
                        ForEach(["TLS 1.3", "Key Rotation", "Audit Logs"], id: \.self) { label in
                            TWFlex(justify: .between, items: .center) {
                                Text(label)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .text(TW.Palette.slate600)
                                Text("Active")
                                    .font(.system(size: 11, weight: .semibold))
                                    .p(1)
                                    .bg(TW.Palette.emerald50)
                                    .rounded(.md)
                            }
                            .wFull()
                            .px(2.5)
                            .py(1.5)
                            .bg(TW.Palette.slate50)
                            .rounded(.lg)
                            .border(TW.Palette.slate200, width: 0.5)
                            .onGeometryChange(for: CGRect.self) {
                                $0.frame(in: .named("bento"))
                            } action: { rect in
                                if label == "TLS 1.3" { statusRowFrame = rect }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .p(5)
                    .bg(TW.Palette.white)
                    .rounded(.xxl)
                    .border(TW.Palette.slate200, width: 1)
                    .gridItem(row: 2, column: 2, stretchWidth: true, stretchHeight: true)
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .named("bento"))
                    } action: { rect in
                        securityCardFrame = rect
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Right Tall")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer(minLength: 80)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .p(5)
                    .bg(TW.Palette.white)
                    .rounded(.xxl)
                    .border(TW.Palette.slate200, width: 1)
                    .gridItem(row: 1, column: 3, rowSpan: 2, stretchWidth: true, stretchHeight: true)
                }
                .frame(maxWidth: .infinity)
            }
            .coordinateSpace(name: "bento")
            .px(7)
            .py(8)
            .bg(TW.Palette.slate50)
            .frame(width: 800, alignment: .top)

            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)

            let start = CFAbsoluteTimeGetCurrent()
            let hostingView = NSHostingView(rootView: view)
            let size = hostingView.fittingSize
            let window = NSWindow(
                contentRect: NSRect(
                    origin: .zero, size: CGSize(width: max(size.width, 800), height: max(size.height, 300))),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = hostingView
            hostingView.frame = NSRect(origin: .zero, size: window.frame.size)
            hostingView.wantsLayer = true
            window.orderFrontRegardless()
            defer { window.orderOut(nil) }

            for _ in 0..<6 {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                hostingView.layoutSubtreeIfNeeded()
            }
            let elapsed = CFAbsoluteTimeGetCurrent() - start

            #expect(elapsed < 2.0, "Hosting asymmetric bento grid with nested flex took \(elapsed)s")
            #expect(perfCardFrame.width > 180, "Performance card collapsed horizontally: \(perfCardFrame)")
            #expect(perfCardFrame.height > 60, "Performance card collapsed vertically: \(perfCardFrame)")
            #expect(securityCardFrame.width > 180, "Security card collapsed horizontally: \(securityCardFrame)")
            #expect(securityCardFrame.height > 80, "Security card collapsed vertically: \(securityCardFrame)")
            #expect(statusRowFrame.width > 140, "Status TWFlex row collapsed horizontally: \(statusRowFrame)")
            #expect(statusRowFrame.height > 20, "Status TWFlex row collapsed vertically: \(statusRowFrame)")
        }
    }
#endif
