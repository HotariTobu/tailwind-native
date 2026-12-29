import SwiftUI
import Testing

@testable import TailwindSwiftUI

#if os(macOS)
    @Suite
    struct GridVStackSizingTests {
        @Test
        @MainActor
        func stackedDefaultGridsInVStackHugIntrinsicHeightsWithoutSplitting() throws {
            var grid1Frame: CGRect = .zero
            var grid2Frame: CGRect = .zero
            var grid1LastRowFrame: CGRect = .zero

            let root = VStack(alignment: .leading, spacing: 12) {
                // Taller grid: 3 rows x 2 columns of 44pt cells with 8pt row gap => 3*44 + 2*8 = 148pt
                // (> half of the 220pt VStack height, so a 50/50 split would compress it to ~104pt).
                TWGridLayout(columns: 2, gap: 2) {
                    ForEach(0..<6, id: \.self) { idx in
                        Color.indigo
                            .h(11)
                            .onGeometryChange(for: CGRect.self) {
                                $0.frame(in: .named("vstack-root"))
                            } action: {
                                rect in
                                if idx == 5 { grid1LastRowFrame = rect }
                            }
                    }
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("vstack-root"))
                } action: {
                    grid1Frame = $0
                }

                // Shorter grid: 1 row x 2 columns of 36pt cells => 36pt
                TWGridLayout(columns: 2, gap: 2) {
                    ForEach(0..<2, id: \.self) { _ in
                        Color.teal
                            .h(9)
                    }
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("vstack-root"))
                } action: {
                    grid2Frame = $0
                }
            }
            .coordinateSpace(name: "vstack-root")
            .frame(width: 320, height: 220, alignment: .topLeading)

            _ = hostAndMeasure(root, size: CGSize(width: 320, height: 220))

            #expect(abs(grid1Frame.height - 148) <= 1, "Expected taller grid height ~148, got \(grid1Frame.height)")
            #expect(abs(grid2Frame.height - 36) <= 1, "Expected shorter grid height ~36, got \(grid2Frame.height)")
            #expect(
                abs(grid2Frame.minY - (grid1Frame.maxY + 12)) <= 1,
                "Expected second grid to start below first grid + spacing; grid1=\(grid1Frame), grid2=\(grid2Frame)")
            #expect(
                grid1LastRowFrame.maxY <= grid1Frame.maxY + 1,
                "Bottom row of taller grid must not overflow its container; lastRow=\(grid1LastRowFrame), grid1=\(grid1Frame)"
            )
        }

        @Test
        @MainActor
        func gridWithExplicitHeightStillExpandsAndStretchesRows() throws {
            var gridFrame: CGRect = .zero
            var row1Frame: CGRect = .zero
            var row2Frame: CGRect = .zero

            let root = VStack(alignment: .leading, spacing: 0) {
                TWGridLayout(columns: 1, rows: 2, gap: 2) {
                    Color.blue
                        .gridItem(stretchWidth: true, stretchHeight: true)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .named("explicit-root"))
                        } action: {
                            row1Frame = $0
                        }
                    Color.green
                        .gridItem(stretchWidth: true, stretchHeight: true)
                        .onGeometryChange(for: CGRect.self) {
                            $0.frame(in: .named("explicit-root"))
                        } action: {
                            row2Frame = $0
                        }
                }
                .h(30)  // 120pt
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("explicit-root"))
                } action: {
                    gridFrame = $0
                }
                Spacer(minLength: 0)
            }
            .coordinateSpace(name: "explicit-root")
            .frame(width: 240, height: 240, alignment: .topLeading)

            _ = hostAndMeasure(root, size: CGSize(width: 240, height: 240))

            #expect(
                abs(gridFrame.height - 120) <= 1, "Expected explicit h(30) grid height ~120, got \(gridFrame.height)")
            // Two 1fr rows with 8pt gap inside 120pt => 56pt each
            #expect(abs(row1Frame.height - 56) <= 1, "Expected row1 height ~56, got \(row1Frame.height)")
            #expect(abs(row2Frame.height - 56) <= 1, "Expected row2 height ~56, got \(row2Frame.height)")
        }

        @Test
        @MainActor
        func gridWithExplicitRowCountWithoutExplicitHeightHugsIntrinsicHeightInVStack() throws {
            var grid1Frame: CGRect = .zero
            var grid2Frame: CGRect = .zero

            let root = VStack(alignment: .leading, spacing: 8) {
                TWGridLayout(columns: 1, rows: 3, gap: 1) {
                    Color.orange.h(10)  // 40pt
                    Color.orange.h(10)  // 40pt
                    Color.orange.h(10)  // 40pt
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("rows-root"))
                } action: {
                    grid1Frame = $0
                }

                TWGridLayout(columns: 1, rows: 1) {
                    Color.purple.h(8)  // 32pt
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named("rows-root"))
                } action: {
                    grid2Frame = $0
                }
            }
            .coordinateSpace(name: "rows-root")
            .frame(width: 240, height: 220, alignment: .topLeading)

            _ = hostAndMeasure(root, size: CGSize(width: 240, height: 220))

            // 3 * 40 + 2 * 4 = 128pt
            #expect(abs(grid1Frame.height - 128) <= 1, "Expected 3-row grid height ~128, got \(grid1Frame.height)")
            #expect(abs(grid2Frame.height - 32) <= 1, "Expected 1-row grid height ~32, got \(grid2Frame.height)")
        }
    }
#endif
