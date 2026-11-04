import SwiftUI
import Combine
import Testing
@testable import swiftui

#if os(macOS)
import AppKit

@MainActor private final class VariantState: ObservableObject {
    let snapTargets = TW.SnapTargets()
    @Published var enabled = false
    @Published var text = "Kept"
    @Published var viewportHeight: CGFloat = 100
    var groupFocusMatches = false
    var clicks = 0
}

private struct NativeInputVariantScene: View {
    @ObservedObject var state: VariantState
    let kind: NativeVariantKind
    @FocusState private var focused: Bool
    private var input: some View { TextField("Input", text: $state.text) }
    var body: some View {
        Group {
            switch kind {
            case .transparencyReduce:
                input.transparencyReduce { view, active in view.bg(active && state.enabled ? .red : .clear).p(active && state.enabled ? 1 : 0) }
            case .transparencySafe:
                input.transparencySafe { view, active in view.bg(active && state.enabled ? .red : .clear).p(active && state.enabled ? 1 : 0) }
            case .negativeOutline:
                input.outline(.red, width: 4, offset: state.enabled ? -100 : 3)
            case .textCase:
                input.uppercase(state.enabled).lowercase(!state.enabled)
                    .environment(\.locale, Locale(identifier: state.enabled ? "tr_TR" : "en_US"))
            case .customRadius:
                input.rounded(state.enabled ? 3.5 : 80.0)
            case .tokenRadius:
                input.rounded(state.enabled ? .full : .none)
            case .physicalCornerOverflow:
                input.clipShape(TW.roundedShape(topLeft: state.enabled ? .full : .x4l,
                    topRight: TW.Radius(state.enabled ? 3.5 : 27.5), bottomRight: .lg, bottomLeft: .sm))
                    .environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .logicalCornerOverflow:
                input.clipShape(TW.logicalRoundedShape(topStart: state.enabled ? .full : .x4l,
                    topEnd: TW.Radius(state.enabled ? 3.5 : 27.5), bottomEnd: .lg, bottomStart: .sm))
                    .environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .explicit:
                input.variant(state.enabled) { view, active in view.bg(active ? .red : .clear).p(active ? 1 : 0) }
            case .dark:
                input.dark { view, active in view.bg(active ? .red : .clear).p(active ? 1 : 0) }
                    .environment(\.colorScheme, state.enabled ? .dark : .light)
            case .orientation:
                input.portrait(width: state.enabled ? 100 : 200, height: 100) { view, active in
                    view.bg(active ? .red : .clear).p(active ? 1 : 0)
                }
            case .themeLength:
                input.w(TW.ThemeLength("field", fallback: 120)).p(TW.ThemeLength("inset", fallback: 0))
                    .mx(TW.ThemeLength("margin", fallback: 0), negative: true)
                    .theme(lengths: ["field": state.enabled ? 150 : 180, "inset": state.enabled ? 4 : 0, "margin": state.enabled ? 4 : 0])
            case .themeContainer:
                input.atContainer(.sm, name: "input") { view, active in
                    view.bg(active ? .red : .clear).p(active ? 1 : 0)
                }.frame(width: 150, height: 40).queryContainer(name: "input")
                    .theme(containers: ["sm": state.enabled ? 100 : 200])
            case .themeBreakpoint:
                input.at(.md, until: .lg, width: 150) { view, active in
                    view.bg(active ? .red : .clear).p(active ? 1 : 0)
                }.theme(breakpoints: ["md": state.enabled ? 100 : 160, "lg": 200])
            case .themeColor:
                input.bg(TW.ThemeColor("surface", fallback: .clear).opacityPercent(state.enabled ? 50 : 100))
                    .text(TW.ThemeColor("ink", fallback: .black).opacityPercent(state.enabled ? 50 : 100))
                    .borderS(TW.ThemeColor("ink", fallback: .black).opacityPercent(state.enabled ? 50 : 100), width: 2)
                    .ring(TW.ThemeColor("ink", fallback: .black), inset: true)
                    .theme(colors: ["surface": state.enabled ? .red : .clear, "ink": state.enabled ? .blue : .black])
            case .groupConditions:
                VStack {
                    input.groupWhen(.all([.checked, .not(.invalid)])) { view, active in
                        view.bg(active ? .red : .clear).p(active ? 1 : 0)
                    }
                }.group(checked: state.enabled, invalid: !state.enabled)
            case .groupStates:
                VStack {
                    input.groupChecked { view, active in view.p(active ? 1 : 0) }
                        .groupSelected { view, active in view.bg(active ? .red : .clear) }
                        .groupInvalid { view, active in view.textDecoration(underline: active) }
                }.group(checked: state.enabled, selected: state.enabled, invalid: state.enabled)
            case .groupFocus:
                input.groupFocus(name: "field") { view, active in
                    view.bg(active ? .red : .clear).p(active ? 1 : 0)
                        .onChange(of: active, initial: true) { state.groupFocusMatches = active }
                }.focused($focused).group(name: "field", focused: focused && state.enabled)
            case .groupHover:
                VStack {
                    input.groupHover(name: "parent") { view, active in
                        view.bg(active ? .red : .clear).p(active ? 1 : 0)
                    }
                }.group(name: "parent", hovered: state.enabled)
            case .viewport:
                input.at(minWidth: 100, maxWidth: 160) { view, active in
                    view.bg(active ? .red : .clear).p(active ? 1 : 0)
                }.portrait { view, active in view.textDecoration(underline: active) }
                    .frame(width: state.enabled ? 120 : 180, height: state.enabled ? 120 : 60).queryViewport()
            case .containerWidth:
                input.atContainer(minWidth: 100, maxWidth: 160, minHeight: 30, maxHeight: 50, name: "main") { view, active in
                    view.bg(active ? .red : .clear).p(active ? 1 : 0)
                }.frame(width: state.enabled ? 120 : 180, height: state.enabled ? 40 : 60).queryContainer(name: "main", size: true)
            case .breakpointRange:
                input.at(.md, until: .lg, width: state.enabled ? 768 : 1024) { view, active in
                    view.bg(active ? .red : .clear).p(active ? 1 : 0)
                }
            case .customWidthRange:
                input.at(minWidth: 700, maxWidth: 900, width: state.enabled ? 700 : 900) { view, active in
                    view.bg(active ? .red : .clear).p(active ? 1 : 0)
                }
            case .breakpoint:
                input.at(.md, width: state.enabled ? 800 : 400) { view, active in
                    view.bg(active ? .red : .clear).p(active ? 1 : 0)
                }
            case .rtl:
                input.rtl { view, active in view.bg(active ? .red : .clear).p(active ? 1 : 0) }
                    .environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .ltr:
                input.ltr { view, active in view.bg(active ? .red : .clear).p(active ? 1 : 0) }
                    .environment(\.layoutDirection, state.enabled ? .leftToRight : .rightToLeft)
            case .sticky:
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 40)
                        input.frame(width: 180, height: 32).sticky(top: 0, enabled: state.enabled)
                        Color.clear.frame(height: 160)
                    }.positionContainer()
                }.scrollViewport().frame(width: 220, height: 100)
            case .gridAutoTracks:
                TWGridLayout(columns: [.auto], rows: [.auto],
                             justifyContent: state.enabled ? .stretch : .start,
                             alignContent: state.enabled ? .stretch : .start) {
                    input.gridItem(stretchWidth: true, stretchHeight: true)
                }.frame(width: 300, height: 120)
            case .gridStretchLayout:
                let layout = state.enabled ? AnyLayout(TWGridLayout(columns: 1, rows: 1))
                    : AnyLayout(TWFlexLayout(direction: .row, wrap: .nowrap, gapX: 0, gapY: 0,
                                             justify: .start, items: .start, contentAlignment: .stretch))
                layout {
                    input.maxW(50).maxH(20).gridItem(stretchWidth: true, stretchHeight: true)
                }.frame(width: 300, height: 120)
            case .gridStretch:
                TWGridLayout(columns: 1, rows: 1) {
                    input.maxW(50).maxH(20).gridItem(stretchWidth: state.enabled, stretchHeight: state.enabled)
                }.frame(width: 300, height: 120)
            case .gridAutoMargins:
                TWGridLayout(columns: [.points(200)], rows: [.points(50)]) {
                    input.w(30).h(6).gridItem(alignment: .bottomTrailing,
                        autoMargins: state.enabled ? [.start, .end, .top, .bottom] : [])
                }.environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .childSpace:
                VStack(spacing: 0) {
                    input.spaceY(TW.ThemeLength("gutter", fallback: 4), index: 0, count: 2,
                                 reverse: state.enabled, negative: state.enabled)
                    Color.clear.frame(height: 1)
                }.theme(lengths: ["gutter": state.enabled ? 8 : 4])
            case .dividers:
                let items = state.enabled ? [0] : [0, 1]
                VStack {
                    ForEach(Array(items.enumerated()), id: \.element) { index, id in
                        if id == 0 {
                            input.divideY(TW.ThemeColor("divider", fallback: .blue).opacityPercent(50),
                                          index: index, count: items.count, width: 2, reverse: state.enabled)
                                .theme(colors: ["divider": state.enabled ? .red : .blue])
                        } else { Color.clear.frame(height: 1) }
                    }
                }
            case .relativeInsets:
                input.relativeInset(top: state.enabled ? -1 : 0, right: 2, left: 1, start: state.enabled ? 3 : 0)
                    .environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .gradientStops:
                input.bgLinear([.init(color: .black, location: -1),
                                .init(color: .white, location: state.enabled ? 2 : 1)], degrees: 90, interpolation: state.enabled ? .sRGB : .oklab)
            case .childPosition:
                let items = state.enabled ? [1, 0] : [0, 1]
                VStack {
                    ForEach(Array(items.enumerated()), id: \.element) { index, id in
                        if id == 0 {
                            input.atChild(.all([.first, .not(.only)]), index: index, count: items.count) { view, active in
                                view.bg(active ? .red : .clear).p(active ? 1 : 0)
                            }
                        } else { Color.clear.frame(height: 1) }
                    }
                }
            case .physicalTextAlignment:
                input.textLeft().environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .sepia:
                input.variant(state.enabled) { view, active in view.sepia(active ? 100 : 0) }
            case .contentSizing:
                input.wMax().hMax().maxW(state.enabled ? 32 : 48).minH(state.enabled ? 8 : 6)
            case .windowViewport:
                input.wViewport(state.enabled ? 0.5 : 0.75).hViewport(0.5).minWViewport(0.25)
            case .viewportBounds:
                input.w(40).h(10).minWViewport(state.enabled ? 0.75 : 0.25).maxWViewport(0.5)
                    .minHViewport(state.enabled ? 0.75 : 0.25).maxHViewport(0.5)
                    .frame(width: 200, height: 80).queryViewport()
            case .viewportSizing:
                input.wViewport(state.enabled ? 0.5 : 0.75).hViewport(0.5)
                    .frame(width: 200, height: 80).queryViewport()
            case .fontSize:
                input.text(state.enabled ? .xxl : .base).font(.custom("Georgia-BoldItalic", fixedSize: 40))
            case .fontStyle:
                input.italicText(state.enabled).tabularNums()
            case .fontFamily:
                input.fontFamily(state.enabled ? .mono : .serif)
            case .themedShapeDecoration:
                input.background(CompoundTestShape().fill(TW.ThemeColor("shape-fill", fallback: .green, opacityPercent: 50), evenOdd: state.enabled))
                    .overlay(Circle().stroke(TW.ThemeColor("shape-stroke", fallback: .blue), width: 4).allowsHitTesting(false))
                    .theme(colors: state.enabled ? ["shape-fill": .red] : ["shape-stroke": .green], replace: state.enabled)
            case .shapeDecoration:
                input.background(CompoundTestShape().fill(state.enabled ? Color.red : Color.blue, evenOdd: state.enabled))
                    .overlay(Circle().stroke(LinearGradient(colors: state.enabled ? [.red, .blue] : [.blue, .red], startPoint: .leading, endPoint: .trailing),
                        width: state.enabled ? 4 : 0).allowsHitTesting(false))
            case .edgeBorder:
                input.borderS(.red, width: 6, style: state.enabled ? .dotted : .none)
            case .themeGridGap:
                let layout = TWGridLayout(columns: [.points(80), .points(80)], rows: [.points(30), .points(30)])
                    .gapX(TW.ThemeLength("x", fallback: 0)).gapY(TW.ThemeLength("y", fallback: 0))
                layout {
                    Color.clear
                    input
                }.theme(lengths: ["x": state.enabled ? 12 : 4, "y": state.enabled ? 8 : 0])
            case .absoluteAlignment:
                TWFlex(justify: state.enabled ? .end : .start, items: state.enabled ? .center : .start) {
                    input.w(30).h(8).selfAlign(state.enabled ? .end : .start).absolute()
                    Color.clear.size(5).flexNone()
                }.frame(width: 300, height: 120)
            case .absoluteGrid:
                TWGridLayout(columns: 2, rows: 2) {
                    input.gridItem(row: 1, column: state.enabled ? 2 : 0, rowEnd: 2, columnEnd: state.enabled ? 3 : 0)
                        .absolute(top: 5, start: 2.5, enabled: state.enabled).wFraction(0.5).hFraction(1)
                    Color.clear.size(5)
                }.frame(width: 300, height: 120)
            case .absoluteFraction:
                TWFlex {
                    input.absolute(top: 5, start: 2.5, enabled: state.enabled).wFraction(0.5).hFraction(0.5)
                    Color.clear.size(5).flexNone()
                }.frame(width: 300, height: 120)
            case .absolute:
                TWFlex {
                    input.w(30).h(8).absolute(top: 5, start: 2.5, enabled: state.enabled).flexNone()
                    Color.clear.size(5).flexNone()
                }.frame(width: 300, height: 120)
            case .gridFlexFractions:
                let layout = state.enabled ? AnyLayout(TWGridLayout(columns: 2, rows: 1))
                    : AnyLayout(TWFlexLayout(direction: .row, wrap: .nowrap, gapX: 0, gapY: 0,
                                             justify: .start, items: .stretch, contentAlignment: .stretch))
                layout {
                    input.wFraction(0.5).hFull()
                    Color.clear.wFraction(0.5).hFull()
                }.frame(width: 300, height: 80)
            case .flexFractions:
                TWFlex(direction: state.enabled ? .column : .row) {
                    input.grow(state.enabled ? 1 : 0).wFraction(0.5).hFraction(0.5)
                    Color.clear.wFraction(0.25).hFraction(0.25).grow(1)
                }.frame(width: 300, height: 120)
            case .flexAutoMargins:
                TWFlex {
                    input.w(30).h(8).flexNone().autoMargins(state.enabled ? [.start, .top] : [.end, .bottom])
                }.frame(width: 300, height: 120)
            case .flexSizing:
                TWFlex(direction: state.enabled ? .column : .row) {
                    input.w(30).h(8).grow().order(state.enabled ? 1 : 0)
                    Color.clear.size(5).grow().order(state.enabled ? 0 : 1)
                }.frame(width: 300, height: 120)
            case .themeFlexGap:
                TWFlex {
                    Color.clear.frame(width: 20, height: 20).flexNone()
                    input
                }.gapX(TW.ThemeLength("x", fallback: 0))
                    .theme(lengths: ["x": state.enabled ? 12 : 4])
            case .gridDense:
                TWGridLayout(columns: 3, rows: 2, flow: state.enabled ? .rowDense : .row) {
                    Color.clear.gridItem(columnSpan: 2)
                    Color.clear.gridItem(columnSpan: 2)
                    input
                }
            case .textDecoration:
                input.textDecoration(underline: state.enabled, lineThrough: !state.enabled)
            case .wideInsetShadow:
                input.insetShadow(layers: [.init(x: 10, y: 0, blur: 0, spread: -2, opacity: 1)],
                    color: state.enabled ? TW.Palette.green500 : TW.Palette.blue500, radius: .lg)
            case .wideShadow:
                input.dropShadow(color: state.enabled ? TW.Palette.green500 : TW.Palette.blue500, blur: 1, x: 4)
            case .wideGradient:
                input.bgLinear([.init(color: TW.Palette.green500, location: 0),
                    .init(color: state.enabled ? TW.Palette.blue500 : .white, location: 1)],
                    interpolation: state.enabled ? .oklab : .linearRGB)
            case .paletteColor:
                input.bg(TW.ThemeColor("brand", fallback: .clear)).borderBS(TW.Palette.blue500, width: 2)
                    .theme(colors: ["brand": state.enabled ? TW.Palette.mauve500 : TW.Palette.olive500])
            case .blockBorder:
                input.borderBS(.red, width: state.enabled ? 4 : 2, style: state.enabled ? .double : .dotted)
                    .borderBE(TW.ThemeColor("edge", fallback: .blue), width: 2)
                    .theme(colors: ["edge": state.enabled ? .green : .blue])
            case .blockSpacing:
                input.pbs(TW.ThemeLength("before", fallback: 4)).pbe(2)
                    .mbs(TW.ThemeLength("overlap", fallback: 4), negative: true).mbe(1)
                    .theme(lengths: ["before": state.enabled ? 8 : 4, "overlap": state.enabled ? 4 : 2])
            case .sizeBoundsAxes:
                TWFlex(direction: state.enabled ? .row : .column) {
                    input.grow().w(45)
                }.frame(width: 240, height: 80)
            case .sizeBounds:
                input.w(60).maxW(TW.ThemeLength("cap", fallback: 180)).h(10).maxH(8)
                    .theme(lengths: ["cap": state.enabled ? 160 : 180])
            case .logicalSizing:
                input.inlineFraction(state.enabled ? 1 : 0.5).blockSize(state.enabled ? 10 : 8)
                    .minInlineSize(20).maxInlineSize(60).minBlockSize(6).maxBlockSize(12)
            case .fractionalSize:
                input.wFraction(state.enabled ? 1.5 : 0.5).hFraction(state.enabled ? 1.5 : 0.5)
            case .gridDistribution:
                TWGridLayout(columns: [.points(state.enabled ? 120 : 40), .points(state.enabled ? 120 : 80)],
                             rows: [.points(state.enabled ? 40 : 20), .points(state.enabled ? 40 : 20)],
                             justifyContent: .center, alignContent: .center, justifySafe: state.enabled, alignSafe: state.enabled) {
                    Color.clear.gridItem(row: 1, column: 1)
                    input.gridItem(row: 2, column: 2)
                }.environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .grid:
                TWGridLayout(columns: [.minmax(minimum: state.enabled ? 60 : 80, fr: 2), state.enabled ? .maxContent : .fr(1)], rows: [.minmax(minimum: state.enabled ? 24 : 16, fr: 2), state.enabled ? .maxContent : .fr(1)]) {
                    input.gridItem(row: state.enabled ? 2 : 1, column: state.enabled ? 2 : 1, alignment: state.enabled ? .bottomTrailing : .topLeading)
                    Color.clear.gridItem(row: 1, column: 2)
                }
            case .triggeredKeyframePause, .triggeredKeyframes, .triggeredKeyframeDelay, .fractionalKeyframes, .keyframeFill:
                input.animateKeyframes(initialValue: 1,
                    frames: [.init(0.7, at: 100, ease: .linear), .init(1, at: 200, ease: .out)],
                    trigger: state.enabled, iterations: kind == .fractionalKeyframes ? (state.enabled ? 2.5 : 0.25) : (state.enabled ? 2 : 1), direction: state.enabled ? .alternate : .reverse,
                    delay: kind == .triggeredKeyframeDelay ? (state.enabled ? -100 : 200) : 0,
                    fillMode: kind == .keyframeFill ? (state.enabled ? .none : .both) : .both,
                    paused: kind == .triggeredKeyframePause && state.enabled) { view, opacity in view.opacity(opacity) }
            case .backfaceRotation3D:
                input.rotate3D(x: state.enabled ? 120 : 0, y: 0, z: 20, perspective: 600, backface: .hidden)
            case .combinedRotation3D:
                input.rotate3D(x: state.enabled ? 25 : -20, y: state.enabled ? 20 : -15, z: state.enabled ? 10 : -10,
                    perspective: state.enabled ? 600 : nil, origin: state.enabled ? .center : .topLeading)
            case .subgridGap:
                TWGridLayout(columns: [.points(30), .points(70)], rows: [.points(30), .points(70)], gap: 2) {
                    TWGridLayout(columns: 1, rows: 1, gap: state.enabled ? 0 : 4) {
                        input.gridItem(row: 1, column: 1, stretchWidth: true)
                        Color.clear.gridItem(row: 2, column: 2)
                    }.subgridRows().subgridColumns().gridItem(rowSpan: 2, columnSpan: 2, stretchWidth: true, stretchHeight: true)
                }.frame(width: 108, height: 108)
            case .subgridRows, .subgridBothAxes:
                TWGridLayout(columns: [.points(60), .points(40)], rows: [.points(state.enabled ? 60 : 40), .points(state.enabled ? 40 : 60)], gap: 2) {
                    TWGridLayout(columns: 1, rows: 1) {
                        input.gridItem(row: 1, column: 1, stretchWidth: true)
                        Color.clear.gridItem(row: 2, column: kind == .subgridBothAxes ? 2 : 1)
                    }.subgridRows(state.enabled).subgridColumns(kind == .subgridBothAxes && state.enabled)
                        .gridItem(rowSpan: 2, columnSpan: 2, stretchWidth: true, stretchHeight: true)
                }.frame(width: 108, height: 108)
            case .subgridColumns:
                TWGridLayout(columns: [.points(state.enabled ? 60 : 30), .points(state.enabled ? 40 : 70)], rows: [.points(40)], gapX: 2) {
                    TWGridLayout(columns: 1, rows: [.points(40)]) {
                        input.gridItem(column: 1, stretchWidth: true)
                        Color.clear.gridItem(column: 2)
                    }.subgridColumns(state.enabled).gridItem(columnSpan: 2, stretchWidth: true)
                }.frame(width: 108, height: 40)
            case .scrollSnapGrid:
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 0), GridItem(.flexible(), spacing: 0)], spacing: 0) {
                        input.frame(height: 40).snapTarget(in: state.snapTargets)
                        ForEach(0..<9) { _ in Color.clear.frame(height: 40).snapTarget(in: state.snapTargets) }
                    }.snapTargetLayout(in: state.snapTargets).padding(state.enabled ? 7 : 11)
                }.scrollTargetBehavior(TW.snap(state.enabled ? .end : .start, enabled: state.enabled, padding: TW.scrollPadding(top: 2, end: 5, bottom: 4, start: 3), targets: state.snapTargets))
                    .frame(width: 200, height: 100)
            case .scrollProximity:
                ScrollView {
                    VStack(spacing: 0) {
                        input.frame(height: 80).snapTarget()
                        Color.clear.frame(height: 240).snapTarget()
                    }.snapTargetLayout()
                }.snap(strictness: state.enabled ? .proximity : .mandatory).frame(width: 200, height: 100)
            case .scrollSnap:
                ScrollView {
                    VStack(spacing: 0) {
                        input.frame(height: 40).snapTarget(in: state.snapTargets)
                        Color.clear.frame(height: 40).snapTarget(in: state.snapTargets)
                        Color.clear.frame(height: 200).snapTarget(in: state.snapTargets)
                    }.snapTargetLayout(in: state.snapTargets).padding(state.enabled ? 7 : 11)
                }.scrollTargetBehavior(TW.snap(state.enabled ? .center : .start, enabled: state.enabled, padding: TW.scrollPadding(top: 2, end: 5, bottom: 4, start: 3), targets: state.snapTargets))
                    .frame(width: 200, height: 100)
            case .cursor:
                input.cursor(state.enabled ? .pointer : .text)
            case .extendedCursor:
                input.cursor(state.enabled ? .neResize : .copy)
                    .environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .spinPause: input.animateSpin(paused: state.enabled)
            case .pulsePause: input.animatePulse(paused: state.enabled)
            case .pingPause: input.animatePing(paused: state.enabled)
            case .bouncePause: input.animateBounce(paused: state.enabled)
            case .repeatingKeyframePause:
                input.animateKeyframes(initialValue: 1,
                    frames: [.init(0.7, at: 0), .init(1, at: 200, ease: .out)],
                    direction: .alternate, delay: 200, fillMode: .both, paused: state.enabled) { view, opacity in view.opacity(opacity) }
            case .repeatingKeyframeFill:
                input.animateKeyframes(initialValue: 1,
                    frames: state.enabled ? [.init(0.7, at: 0), .init(1, at: 200, ease: .out)] : [.init(0.7, at: 0)],
                    direction: .alternateReverse, delay: 200, fillMode: state.enabled ? .none : .both) { view, opacity in view.opacity(opacity) }
            case .keyframeDirection, .repeatingKeyframeDelay:
                input.animateKeyframes(initialValue: 1,
                    frames: [.init(0.7, at: 100, ease: .in), .init(1, at: 200, ease: .out)],
                    direction: state.enabled ? .alternateReverse : .reverse,
                    delay: kind == .repeatingKeyframeDelay ? (state.enabled ? -500 : 200) : 0) { view, opacity in view.opacity(opacity) }
            case .customKeyframes:
                input.animateKeyframes(initialValue: 1,
                    frames: [.init(0.7, at: 100, ease: .linear), .init(1, at: 200, ease: .out)],
                    enabled: state.enabled) { view, opacity in
                    view.opacity(opacity)
                }
            case .luminanceMask:
                input.maskLayers([TW.MaskLayer(GraphicsContext.Shading.color(.white.opacity(0.8)),
                    mode: state.enabled ? .luminance : .alpha)])
            case .physicalTransform:
                input.rotate(state.enabled ? 10 : -10, origin: .topLeading)
                    .scaleX(state.enabled ? 90 : 100, origin: .topLeading)
                    .skewX(state.enabled ? 5 : 0, origin: .topLeading)
                    .rotateY(state.enabled ? 5 : 0, perspective: 400, origin: .topLeading)
                    .environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .tracking:
                input.variant(state.enabled) { view, active in view.tracking(active ? 0.1 : -0.025, size: .base) }
            case .dropShadow:
                input.dropShadow(state.enabled ? .lg : .none)
            case .fixedBackground:
                input.frame(width: 180, height: 32)
                    .bgImage(Image(systemName: "circle.fill"), size: .fraction(width: 0.5),
                             attachment: state.enabled ? .fixed : .scroll)
                    .frame(width: 220, height: 60).queryViewport()
            case .backgroundImage:
                input.bgImage(Image(systemName: "circle.fill"), size: .dimensions(width: state.enabled ? .points(16) : .fraction(0.5)),
                    position: TW.ObjectPosition(offsetX: state.enabled ? 4 : -4, offsetY: state.enabled ? -2 : 2),
                    repeatX: state.enabled ? .space : .round, repeatY: state.enabled ? .round : .noRepeat)
            case .nested:
                input.dark { view, dark in
                    view.rtl { view, rtl in
                        view.motionSafe { view, safe in
                            view.at(.md, width: state.enabled ? 800 : 400) { view, wide in
                                view.animateBounce(dark && rtl && safe && wide)
                            }
                        }
                    }
                }
                .environment(\.colorScheme, state.enabled ? .dark : .light)
                .environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
            case .bounce:
                input.animateBounce(state.enabled)
            case .ping:
                input.animatePing(state.enabled)
            case .pulse:
                input.animatePulse(state.enabled)
            case .spin:
                input.animateSpin(state.enabled)
            case .animation:
                input.variant(state.enabled) { view, active in view.p(active ? 1 : 0) }
                    .transition(value: state.enabled, duration: 80)
            }
        }.frame(width: 200, height: 60)
    }
}

private enum NativeVariantKind: CaseIterable { case scrollProximity, physicalCornerOverflow, logicalCornerOverflow, customRadius, tokenRadius, textCase, negativeOutline, transparencyReduce, transparencySafe, themedShapeDecoration, shapeDecoration, contentSizing, windowViewport, viewportBounds, viewportSizing, fontSize, extendedCursor, sizeBoundsAxes, sizeBounds, triggeredKeyframePause, wideInsetShadow, wideShadow, wideGradient, paletteColor, blockBorder, blockSpacing, logicalSizing, spinPause, pulsePause, pingPause, bouncePause, repeatingKeyframePause, repeatingKeyframeFill, keyframeFill, fractionalKeyframes, fontStyle, repeatingKeyframeDelay, triggeredKeyframeDelay, backfaceRotation3D, combinedRotation3D, subgridGap, subgridRows, subgridBothAxes, subgridColumns, scrollSnapGrid, scrollSnap, cursor, keyframeDirection, triggeredKeyframes, customKeyframes, luminanceMask, physicalTransform, tracking, dropShadow, fixedBackground, sticky, gridAutoTracks, gridStretchLayout, gridStretch, absoluteAlignment, absoluteGrid, absoluteFraction, absolute, gridFlexFractions, flexFractions, flexAutoMargins, flexSizing, explicit, dark, breakpoint, breakpointRange, customWidthRange, containerWidth, orientation, viewport, groupHover, groupFocus, groupStates, groupConditions, themeColor, themeBreakpoint, themeContainer, themeLength, themeGridGap, themeFlexGap, rtl, ltr, gridAutoMargins, childSpace, dividers, relativeInsets, gradientStops, childPosition, physicalTextAlignment, sepia, fontFamily, edgeBorder, spin, pulse, ping, bounce, nested, backgroundImage, grid, gridDense, gridDistribution, fractionalSize, textDecoration, animation }

@MainActor private func editableField(in view: NSView) -> NSTextField? {
    editableFields(in: view).first
}

@MainActor private func editableFields(in view: NSView) -> [NSTextField] {
    let own = (view as? NSTextField).flatMap { $0.isEditable ? $0 : nil }.map { [$0] } ?? []
    return own + view.subviews.flatMap { editableFields(in: $0) }
}

@MainActor private final class FlexInputState: ObservableObject {
    @Published var rtl = false
    @Published var reversed = false
    @Published var swapped = false
    @Published var first = "Kept"
    @Published var second = "Other"
}

private struct FlexInputScene: View {
    @ObservedObject var state: FlexInputState
    var body: some View {
        TWFlex(direction: state.reversed ? .rowReverse : .row, justify: .between) {
            TextField("First", text: $state.first).textFieldStyle(.plain)
                .frame(width: 100, height: 30).flexNone().order(state.swapped ? 1 : 0)
            TextField("Second", text: $state.second).textFieldStyle(.plain)
                .frame(width: 100, height: 30).flexNone().order(state.swapped ? 0 : 1)
        }.frame(width: 300, height: 40).environment(\.layoutDirection, state.rtl ? .rightToLeft : .leftToRight)
    }
}

private struct NativeStickyScrollScene: View {
    @ObservedObject var state: VariantState
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 40)
                    TextField("Input", text: $state.text).w(20).h(5).sticky(top: 0)
                    Color.clear.frame(height: 60)
                }.frame(width: 100, height: 120).positionContainer()
                Color.clear.frame(height: 200)
            }
        }.scrollIndicators(.hidden).scrollViewport().frame(width: 100, height: 100)
    }
}

@MainActor private func nativeScrollViews(in view: NSView) -> [NSScrollView] {
    ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap { nativeScrollViews(in: $0) }
}

private struct NativeStickyButtonScene: View {
    let action: () -> Void
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 40)
                    Button(action: action) { Color.red.frame(width: 80, height: 20) }
                        .buttonStyle(.plain).sticky(top: 0)
                    Color.clear.frame(height: 60)
                }.frame(width: 100, height: 120).positionContainer()
                Color.clear.frame(height: 200)
            }
        }.scrollIndicators(.hidden).scrollViewport().frame(width: 100, height: 100)
    }
}

private struct NativeStickyEdgeScene: View {
    @ObservedObject var state: VariantState
    let horizontal: Bool
    var body: some View {
        ScrollView(horizontal ? .horizontal : .vertical) {
            if horizontal {
                HStack(spacing: 0) {
                    HStack(spacing: 0) {
                        Color.clear.frame(width: 40)
                        TextField("Input", text: $state.text).w(5).h(5).sticky(start: 0)
                        Color.clear.frame(width: 60)
                    }.frame(width: 120, height: 40).positionContainer()
                    Color.clear.frame(width: 200)
                }
            } else {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 160)
                        TextField("Input", text: $state.text).w(20).h(5).sticky(bottom: 0)
                        Color.clear.frame(height: 20)
                    }.frame(width: 100, height: 200).positionContainer()
                    Color.clear.frame(height: 200)
                }
            }
        }.scrollIndicators(.hidden).scrollViewport().frame(width: 100, height: horizontal ? 40 : state.viewportHeight)
            .environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
    }
}

private struct NativeNestedStickyScene: View {
    @ObservedObject var state: VariantState
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 40)
                NativeStickyScrollScene(state: state)
                Color.clear.frame(height: 300)
            }.positionContainer()
        }.scrollIndicators(.hidden).scrollViewport().frame(width: 120, height: 160)
    }
}

private struct NativeOversizedStickyScene: View {
    @ObservedObject var state: VariantState
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    Color.clear.frame(height: 40)
                    TextField("Input", text: $state.text).w(20).h(50)
                        .sticky(top: 5, bottom: state.enabled ? 0 : nil)
                    Color.clear.frame(height: 160)
                }.frame(width: 100, height: 400).positionContainer()
                Color.clear.frame(height: 200)
            }
        }.scrollIndicators(.hidden).scrollViewport().frame(width: 100, height: 100)
    }
}

private struct NativeOversizedHorizontalStickyScene: View {
    @ObservedObject var state: VariantState
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                HStack(spacing: 0) {
                    Color.clear.frame(width: 40)
                    TextField("Input", text: $state.text).w(50).h(5).sticky(start: 5, end: 0)
                    Color.clear.frame(width: 160)
                }.frame(width: 400, height: 40).positionContainer()
                Color.clear.frame(width: 200)
            }
        }.scrollIndicators(.hidden).scrollViewport().frame(width: 100, height: 40)
            .environment(\.layoutDirection, state.enabled ? .rightToLeft : .leftToRight)
    }
}

// AppKit editing sessions share process focus state.

@MainActor private final class PreflightEditorState: ObservableObject {
    @Published var text = "Kott"
    @Published var changed = false
}
private struct NativePreflightEditorScene: View {
    @ObservedObject var state: PreflightEditorState
    var nativeReference = false
    var body: some View {
        Group {
            if nativeReference {
                TextEditor(text: $state.text).font(.system(size: state.changed ? 24 : 20))
                    .lineHeight(.exact(points: state.changed ? 32 : 28))
                    .foregroundStyle(state.changed ? Color.blue : .red)
                    .textEditorStyle(.plain).scrollContentBackground(.hidden)
            } else {
                TextEditor(text: $state.text).preflight().text(state.changed ? TW.TextSize.xxl : .xl)
                    .text(state.changed ? Color.blue : .red)
            }
        }.frame(width: 200, height: 100)
            .environment(\.colorScheme, state.changed ? .dark : .light)
    }
}
@MainActor private func nativeEditors(in view: NSView) -> [NSTextView] {
    (view as? NSTextView).map { [$0] } ?? view.subviews.flatMap { nativeEditors(in: $0) }
}

@MainActor private func nativeEditorKeepsCompositionAcrossStyleChanges() async throws -> Bool {
    let state = PreflightEditorState()
    let host = NSHostingView(rootView: NativePreflightEditorScene(state: state, nativeReference: true))
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
    defer { window.close() }
    host.layoutSubtreeIfNeeded()
    try await Task.sleep(for: .milliseconds(50))
    let editor = try #require(nativeEditors(in: host).first)
    #expect(window.makeFirstResponder(editor))
    editor.setSelectedRange(NSRange(location: 1, length: 2))
    editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 1, length: 2))
    try #require(editor.hasMarkedText())
    let selection = editor.selectedRange(), marked = editor.markedRange(), text = editor.string
    state.changed = true
    host.layoutSubtreeIfNeeded()
    try await Task.sleep(for: .milliseconds(50))
    return editor.hasMarkedText() && editor.markedRange() == marked && editor.selectedRange() == selection && editor.string == text
}

private struct NativeSpinHitShape: Shape {
    func path(in rect: CGRect) -> Path { Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width / 2, height: rect.height)) }
}
private struct NativeSpinButtonScene: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Color.red.frame(width: 40, height: 20).contentShape(NativeSpinHitShape())
        }.buttonStyle(.plain).animateSpin().frame(width: 120, height: 120)
    }
}

@MainActor private final class BackfaceButtonState: ObservableObject {
    @Published var x = 0.0
    @Published var y = 0.0
    @Published var mode = TW.Backface.hidden
    var clicks = 0
}
private struct NativeBackfaceButtonScene: View {
    @ObservedObject var state: BackfaceButtonState
    var body: some View {
        Button { state.clicks += 1 } label: { Color.red.frame(width: 40, height: 30) }.buttonStyle(.plain)
            .rotate3D(x: state.x, y: state.y, z: 20, perspective: 100, backface: state.mode)
            .frame(width: 80, height: 80)
    }
}

@Suite(.serialized)
@MainActor struct NativeControlTests {
    @Test func spinKeepsItsClockwiseNativeHitRegionInRTL() async throws {
        _ = NSApplication.shared
        for rtl in [false, true] {
            var clicks = 0
            let host = NSHostingView(rootView: NativeSpinButtonScene { clicks += 1 }
                .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(250))
            func click(at y: CGFloat) async throws {
                let point = host.convert(CGPoint(x: 60, y: host.isFlipped ? y : 120 - y), to: nil)
                let time = ProcessInfo.processInfo.systemUptime
                let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [], timestamp: time,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
                let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: point, modifierFlags: [], timestamp: time + 0.02,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 0))
                window.sendEvent(down)
                try await Task.sleep(for: .milliseconds(10))
                window.sendEvent(up)
                try await Task.sleep(for: .milliseconds(10))
            }
            let running = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            try await click(at: 48)
            #expect(clicks == (running ? 1 : 0), "Clockwise upper hit, RTL \(rtl)")
            let before = clicks
            try await click(at: 72)
            #expect(clicks == before, "Counterclockwise lower hit, RTL \(rtl)")
        }
    }

    @Test func preflightTextEditorHasTransparentBackgroundAndPreservesComposition() async throws {
        _ = NSApplication.shared
        let nativePreservesComposition = try await nativeEditorKeepsCompositionAcrossStyleChanges()
        let state = PreflightEditorState()
        let host = NSHostingView(rootView: NativePreflightEditorScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        let editor = try #require(nativeEditors(in: host).first)
        let scroll = try #require(editor.enclosingScrollView)
        #expect(!editor.drawsBackground || editor.backgroundColor.alphaComponent == 0)
        #expect(!scroll.drawsBackground || scroll.backgroundColor.alphaComponent == 0)
        #expect(abs(try #require(editor.font).pointSize - 20) < 0.01)
        #expect(window.makeFirstResponder(editor))
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        editor.setMarkedText("入力", selectedRange: NSRange(location: 2, length: 0), replacementRange: NSRange(location: 1, length: 2))
        #expect(editor.hasMarkedText())
        let selection = editor.selectedRange(), marked = editor.markedRange(), text = editor.string
        state.changed = true
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        let updatedEditor = try #require(nativeEditors(in: host).first)
        #expect(updatedEditor === editor)
        #expect(window.firstResponder === editor)
        let preserved = editor.hasMarkedText() && editor.markedRange() == marked && editor.selectedRange() == selection && editor.string == text
        if nativePreservesComposition { #expect(preserved) }
        else {
            withKnownIssue("Native SwiftUI TextEditor also discards marked text when font/color change during composition") { #expect(preserved) }
        }
        #expect(abs(try #require(editor.font).pointSize - 24) < 0.01)
        #expect(!editor.drawsBackground || editor.backgroundColor.alphaComponent == 0)
        editor.unmarkText()
        editor.insertText("X", replacementRange: NSRange(location: 0, length: 1))
        try await Task.sleep(for: .milliseconds(30))
        #expect(editor.string.hasPrefix("X"))
        #expect(state.text == editor.string)
    }

    @Test func animatedBackfacesUseTheCurrentRotationForNativeHitTesting() async throws {
        _ = NSApplication.shared
        let state = BackfaceButtonState()
        let host = NSHostingView(rootView: NativeBackfaceButtonScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 80, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        func advance(_ milliseconds: Int) async throws {
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(milliseconds))
            host.layoutSubtreeIfNeeded()
        }
        func click(_ visible: Bool) async throws {
            let before = state.clicks
            let point = host.convert(CGPoint(x: 40, y: 40), to: nil)
            let time = ProcessInfo.processInfo.systemUptime
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [], timestamp: time,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: point, modifierFlags: [], timestamp: time + 0.1,
                windowNumber: window.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 0))
            window.sendEvent(down)
            try await Task.sleep(for: .milliseconds(20))
            window.sendEvent(up)
            try await Task.sleep(for: .milliseconds(20))
            #expect(state.clicks == before + (visible ? 1 : 0))
        }
        try await click(true)
        withAnimation(.linear(duration: 1)) { state.x = 180 }
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            try await advance(150)
            try await click(true)
            try await advance(500)
            try await click(false)
        }
        try await advance(1100)
        try await click(false)
        withAnimation(.linear(duration: 1)) { state.x = 0 }
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            try await advance(150)
            try await click(false)
            try await advance(600)
            try await click(true)
        }
        try await advance(1100)
        try await click(true)
    }

    @Test func hiddenBackfacesDoNotReceiveNativeButtonClicks() async throws {
        _ = NSApplication.shared
        let state = BackfaceButtonState()
        let host = NSHostingView(rootView: NativeBackfaceButtonScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 80, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false; window.contentView = host; window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        for (x, y, mode, visible) in [(0.0, 0.0, TW.Backface.hidden, true), (120, 0, .hidden, false),
            (120, 120, .hidden, true), (0, 120, .hidden, false), (0, 120, .visible, true), (0, 0, .hidden, true)] {
            state.x = x; state.y = y; state.mode = mode
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            let before = state.clicks
            let point = host.convert(CGPoint(x: 40, y: 40), to: nil)
            let time = ProcessInfo.processInfo.systemUptime
            let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point, modifierFlags: [], timestamp: time,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: point, modifierFlags: [], timestamp: time + 0.1,
                windowNumber: window.windowNumber, context: nil, eventNumber: 2, clickCount: 1, pressure: 0))
            window.sendEvent(down)
            try await Task.sleep(for: .milliseconds(20))
            window.sendEvent(up)
            try await Task.sleep(for: .milliseconds(20))
            #expect(state.clicks == before + (visible ? 1 : 0))
        }
    }

    @Test func stickyUsesTheNearestMarkedNativeScrollViewport() async throws {
        _ = NSApplication.shared
        let state = VariantState()
        let host = NSHostingView(rootView: NativeNestedStickyScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 160),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let scrolls = nativeScrollViews(in: host).filter {
            ($0.documentView?.bounds.height ?? 0) > $0.contentView.bounds.height + 1
        }
        try #require(scrolls.count == 2)
        let field = try #require(editableFields(in: host).first { $0.stringValue == "Kept" })
        for (outer, inner, expected) in [(0, 0, 80), (0, 70, 40), (30, 70, 10), (70, 70, -30), (30, 30, 20), (30, 110, 0)] {
            for (view, amount) in [(scrolls[0], outer), (scrolls[1], inner)] {
                view.contentView.scroll(to: CGPoint(x: 0, y: amount))
                view.reflectScrolledClipView(view.contentView)
            }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            let bounds = host.convert(field.bounds, from: field)
            let top = host.isFlipped ? bounds.minY : host.bounds.height - bounds.maxY
            #expect(abs(top - CGFloat(expected)) <= 1)
        }
    }

    @Test func oversizedStickyAdjustsTheEndInsetWithoutResizingTheNativeControl() async throws {
        _ = NSApplication.shared
        let state = VariantState()
        let host = NSHostingView(rootView: NativeOversizedStickyScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let scroll = try #require(nativeScrollViews(in: host).first)
        let field = try #require(editableFields(in: host).first { $0.stringValue == "Kept" })
        let nativeHeight = field.bounds.height
        for both in [false, true, false] {
            state.enabled = both
            try await Task.sleep(for: .milliseconds(30))
            for (amount, expected) in [(0, both ? 20 : 40), (30, 20), (70, 20), (300, -100)] {
                scroll.contentView.scroll(to: CGPoint(x: 0, y: amount))
                scroll.reflectScrolledClipView(scroll.contentView)
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(30))
                let bounds = host.convert(field.bounds, from: field)
                let top = host.isFlipped ? bounds.minY : host.bounds.height - bounds.maxY
                #expect(abs(top + bounds.height / 2 - (CGFloat(expected) + 100)) <= 1)
                #expect(abs(bounds.height - nativeHeight) <= 1)
            }
        }
    }

    @Test func oversizedHorizontalStickyPreservesLogicalStartPriority() async throws {
        _ = NSApplication.shared
        let state = VariantState()
        let host = NSHostingView(rootView: NativeOversizedHorizontalStickyScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 40),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let scroll = try #require(nativeScrollViews(in: host).first)
        let field = try #require(editableFields(in: host).first { $0.stringValue == "Kept" })
        for rtl in [false, true] {
            state.enabled = rtl
            try await Task.sleep(for: .milliseconds(30))
            for (amount, expected) in [(0, 20), (30, 20), (70, 20), (300, -100)] {
                let maximum = (scroll.documentView?.bounds.width ?? 0) - scroll.contentView.bounds.width
                scroll.contentView.scroll(to: CGPoint(x: rtl ? maximum - CGFloat(amount) : CGFloat(amount), y: 0))
                scroll.reflectScrolledClipView(scroll.contentView)
                host.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(30))
                let bounds = host.convert(field.bounds, from: field)
                #expect(abs(bounds.minX - CGFloat(rtl ? -100 - expected : expected)) <= 1)
                #expect(abs(bounds.width - 200) <= 1)
            }
        }
    }

    @Test func viewportResizeRecalculatesNativeStickyPosition() async throws {
        _ = NSApplication.shared
        let state = VariantState()
        let host = NSHostingView(rootView: NativeStickyEdgeScene(state: state, horizontal: false))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 140),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let scroll = try #require(nativeScrollViews(in: host).first)
        let field = try #require(editableFields(in: host).first { $0.stringValue == "Kept" })
        for height: CGFloat in [100, 60, 120, 100] {
            state.viewportHeight = height
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            let bounds = host.convert(field.bounds, from: field)
            let viewport = host.convert(scroll.contentView.bounds, from: scroll.contentView)
            let relativeTop = host.isFlipped ? bounds.minY - viewport.minY : viewport.maxY - bounds.maxY
            #expect(abs(relativeTop - (height - 20)) <= 1)
            #expect(editableFields(in: host).contains { $0 === field })
        }
    }

    @Test func stickyHorizontalAndBottomEdgesFollowNativeScrolling() async throws {
        for horizontal in [false, true] {
            let state = VariantState()
            let host = NSHostingView(rootView: NativeStickyEdgeScene(state: state, horizontal: horizontal))
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: horizontal ? 40 : 100),
                                  styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.close() }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            let scroll = try #require(nativeScrollViews(in: host).first)
            let field = try #require(editableFields(in: host).first { $0.stringValue == "Kept" })
            for rtl in [false, true] {
                state.enabled = rtl
                try await Task.sleep(for: .milliseconds(30))
                host.layoutSubtreeIfNeeded()
                let samples = horizontal ? [(0, 40), (30, 10), (70, 0), (110, -10), (70, 0)]
                    : [(0, 80), (50, 80), (100, 60), (180, -20)]
                for (amount, expected) in samples {
                    let maximum = (scroll.documentView?.bounds.width ?? 0) - scroll.contentView.bounds.width
                    scroll.contentView.scroll(to: CGPoint(x: horizontal ? (rtl ? maximum - CGFloat(amount) : CGFloat(amount)) : 0,
                                                         y: horizontal ? 0 : CGFloat(amount)))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    host.layoutSubtreeIfNeeded()
                    try await Task.sleep(for: .milliseconds(30))
                    let bounds = host.convert(field.bounds, from: field)
                    let actual = horizontal ? bounds.minX : (host.isFlipped ? bounds.minY : host.bounds.height - bounds.maxY)
                    #expect(abs(actual - CGFloat(horizontal && rtl ? 80 - expected : expected)) <= 1)
                    #expect(editableFields(in: host).contains { $0 === field })
                }
            }
        }
    }

    @Test func stickyButtonReceivesMouseEventsAtItsPinnedPosition() async throws {
        _ = NSApplication.shared
        let state = VariantState()
        let host = NSHostingView(rootView: NativeStickyButtonScene { state.clicks += 1 })
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let scroll = try #require(nativeScrollViews(in: host).first)
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 70))
        scroll.reflectScrolledClipView(scroll.contentView)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let point = host.convert(CGPoint(x: 40, y: host.isFlipped ? 10 : 90), to: nil)
        let time = ProcessInfo.processInfo.systemUptime
        let down = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: point,
            modifierFlags: [], timestamp: time, windowNumber: window.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1))
        let up = try #require(NSEvent.mouseEvent(with: .leftMouseUp, location: point,
            modifierFlags: [], timestamp: time + 0.1, windowNumber: window.windowNumber, context: nil,
            eventNumber: 2, clickCount: 1, pressure: 0))
        window.sendEvent(down)
        try await Task.sleep(for: .milliseconds(20))
        window.sendEvent(up)
        try await Task.sleep(for: .milliseconds(20))
        #expect(state.clicks == 1)
    }

    @Test func stickyScrollKeepsNativeEditorAndMovesItsNativeFrame() async throws {
        _ = NSApplication.shared
        let state = VariantState()
        let host = NSHostingView(rootView: NativeStickyScrollScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
        let scroll = try #require(nativeScrollViews(in: host).first)
        let field = try #require(editableFields(in: host).first { $0.stringValue == "Kept" })
        try #require(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.setSelectedRange(NSRange(location: 1, length: 2))
        for (amount, expected) in [(0, 40), (30, 10), (70, 0), (110, -10), (70, 0)] {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: amount))
            scroll.reflectScrolledClipView(scroll.contentView)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            let bounds = host.convert(field.bounds, from: field)
            let top = host.isFlipped ? bounds.minY : host.bounds.height - bounds.maxY
            #expect(abs(top - CGFloat(expected)) <= 1)
            #expect(editableFields(in: host).contains { $0 === field })
            #expect(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor))
            #expect(editor.selectedRange() == NSRange(location: 1, length: 2))
        }
        editor.insertText("XX", replacementRange: editor.selectedRange())
        try await Task.sleep(for: .milliseconds(20))
        #expect(state.text == "KXXt")
    }

    @Test func flexLayoutChangesKeepNativeEditorFocusAndSelection() async throws {
        _ = NSApplication.shared
        let state = FlexInputState()
        let host = NSHostingView(rootView: FlexInputScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 300, height: 60),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(20))
        let first = try #require(editableFields(in: host).first { $0.stringValue == "Kept" })
        let second = try #require(editableFields(in: host).first { $0.stringValue == "Other" })
        try #require(window.makeFirstResponder(first))
        let editor = try #require(first.currentEditor() as? NSTextView)
        editor.insertText("!", replacementRange: NSRange(location: 4, length: 0))
        try await Task.sleep(for: .milliseconds(20))
        editor.setSelectedRange(NSRange(location: 5, length: 0))
        for configuration in 0..<8 {
            state.rtl = configuration & 1 != 0
            state.reversed = configuration & 2 != 0
            state.swapped = configuration & 4 != 0
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded()
            let current = editableFields(in: host)
            #expect(current.contains { $0 === first } && current.contains { $0 === second })
            #expect(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor))
            #expect(state.first == "Kept!")
            #expect(editor.selectedRange() == NSRange(location: 5, length: 0))
            let firstX = host.convert(first.bounds, from: first).midX
            let secondX = host.convert(second.bounds, from: second).midX
            let firstOnLeft = [state.rtl, state.reversed, state.swapped].filter { $0 }.count.isMultiple(of: 2)
            #expect((firstX < secondX) == firstOnLeft)
        }
    }

    @Test func variantKeepsTheNativeTextFieldEditorAndInput() async throws {
        for kind in NativeVariantKind.allCases { try await verifyNativeEditor(kind) }
    }

}

@MainActor private func verifyNativeEditor(_ kind: NativeVariantKind) async throws {
    _ = NSApplication.shared
    let state = VariantState()
    let host = NSHostingView(rootView: NativeInputVariantScene(state: state, kind: kind))
    let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 100),
                          styleMask: [.titled], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    defer { window.close() }
    host.layoutSubtreeIfNeeded()
    try await Task.sleep(for: .milliseconds(20))
    let field = try #require(editableField(in: host))
    #expect(window.makeFirstResponder(field))
    let editor = try #require(field.currentEditor() as? NSTextView)
    editor.insertText(" state", replacementRange: NSRange(location: 4, length: 0))
    #expect(state.text == "Kept state")
    try await Task.sleep(for: .milliseconds(20))
    host.layoutSubtreeIfNeeded()
    try #require(editableField(in: host).map(ObjectIdentifier.init) == ObjectIdentifier(field), "Identity after native input, before any variant change")
    try #require(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor), "Focus before any variant change")
    editor.setSelectedRange(NSRange(location: 10, length: 0))
    let selection = editor.selectedRange()
    #expect(selection == NSRange(location: 10, length: 0))
    for enabled in [true, false, true] {
        state.enabled = enabled
        try await Task.sleep(for: .milliseconds(20))
        host.layoutSubtreeIfNeeded()
        try #require(editableField(in: host).map(ObjectIdentifier.init) == ObjectIdentifier(field), "\(kind): native input identity")
        try #require(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor), "\(kind): native editor focus")
        #expect(state.text == "Kept state")
        #expect(editor.selectedRange() == selection)
        if case .fontSize = kind {
            let font = try #require(field.font)
            #expect(font.fontName == "Georgia-BoldItalic")
            #expect(abs(font.pointSize - (enabled ? 24 : 16)) < 0.01)
        }
        if case .groupFocus = kind { #expect(state.groupFocusMatches == enabled) }
        if case .physicalTextAlignment = kind {
            #expect(field.alignment == .left)
            #expect(editor.alignment == .left)
        }
    }
    editor.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
    #expect(state.text == "Kept state!")
    editor.setMarkedText("仮", selectedRange: NSRange(location: 1, length: 0),
                         replacementRange: NSRange(location: NSNotFound, length: 0))
    try #require(editor.hasMarkedText())
    let marked = editor.markedRange()
    state.enabled = false
    try await Task.sleep(for: .milliseconds(20))
    host.layoutSubtreeIfNeeded()
    try #require(window.firstResponder.map(ObjectIdentifier.init) == ObjectIdentifier(editor), "\(kind): native editor focus")
    #expect(editor.hasMarkedText())
    #expect(editor.markedRange() == marked)
    editor.unmarkText()
}

private struct TypographyVariantScene: View {
    @ObservedObject var state: VariantState
    var body: some View {
        Text("A\nA\nA").text(.base).variant(state.enabled) { view, active in
            view.leading(active ? 8 : 6)
        }
    }
}

@MainActor @Test func variantUpdatesInheritedTypographyValues() async throws {
    let state = VariantState()
    let renderer = ImageRenderer(content: TypographyVariantScene(state: state))
    #expect(try #require(renderer.cgImage).height == 72)
    state.enabled = true
    try await Task.sleep(for: .milliseconds(20))
    #expect(try #require(renderer.cgImage).height == 96)
    state.enabled = false
    try await Task.sleep(for: .milliseconds(20))
    #expect(try #require(renderer.cgImage).height == 72)
}

@MainActor private final class IdentityLog {
    var values: [UUID] = []
}

private struct StatefulVariantProbe: View {
    @State private var identity = UUID()
    let log: IdentityLog
    var body: some View {
        let _ = log.values.append(identity)
        Text("Native state").frame(width: 120, height: 30)
    }
}

private struct ModifierVariantScene: View {
    @ObservedObject var state: VariantState
    let log: IdentityLog
    var body: some View {
        StatefulVariantProbe(log: log).variant(state.enabled) { view, active in view.bg(active ? .red : .clear) }
    }
}

@MainActor @Test func conditionalUtilityValuesRetainOriginalContentState() async throws {
    let state = VariantState()
    let log = IdentityLog()
    let renderer = ImageRenderer(content: ModifierVariantScene(state: state, log: log))
    _ = try #require(renderer.cgImage)
    let initial = try #require(log.values.last)
    state.enabled = true
    try await Task.sleep(for: .milliseconds(20))
    _ = try #require(renderer.cgImage)
    #expect(log.values.last == initial)
    state.enabled = false
    try await Task.sleep(for: .milliseconds(20))
    _ = try #require(renderer.cgImage)
    #expect(log.values.last == initial)
}
#endif

#if os(macOS)
@MainActor @Test func directionVariantsRenderOnlyInTheMatchingNativeEnvironment() throws {
    for direction in [LayoutDirection.leftToRight, .rightToLeft] {
        let rtl = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).size(5)
            .rtl { view, active in view.opacityPercent(active ? 100 : 0) }
            .environment(\.layoutDirection, direction)
        let ltr = Color(.sRGB, red: 1, green: 0, blue: 0, opacity: 1).size(5)
            .ltr { view, active in view.opacityPercent(active ? 100 : 0) }
            .environment(\.layoutDirection, direction)
        let rtlPixel = try pixel(rtl, x: 10, y: 10)
        let ltrPixel = try pixel(ltr, x: 10, y: 10)
        #expect(rtlPixel[3] == (direction == .rightToLeft ? 255 : 0), "RGBA: \(rtlPixel)")
        #expect(ltrPixel[3] == (direction == .leftToRight ? 255 : 0), "RGBA: \(ltrPixel)")
    }
}
#endif

@Test func widthRangesIncludeMinimumAndExcludeMaximum() {
    #expect(!TW.matchesWidth(767.5, min: 768, max: 1024))
    #expect(TW.matchesWidth(768, min: 768, max: 1024))
    #expect(TW.matchesWidth(1023.5, min: 768, max: 1024))
    #expect(!TW.matchesWidth(1024, min: 768, max: 1024))
    #expect(TW.matchesWidth(0, max: 768))
    #expect(!TW.matchesWidth(768, max: 768))
    #expect(!TW.matchesWidth(800, min: 900, max: 700))
    #expect(TW.matchesWidth(800, min: 700.5))
}

#if os(macOS)
@MainActor private final class ContainerProbeState: ObservableObject {
    @Published var width: CGFloat = 300
    @Published var height: CGFloat = 200
    @Published var themedMinimum: Double = 300
    @Published var containerMinimum: Double = 300
    @Published var containerSmMinimum: Double = 384
    var outer = false
    var inner = false
    var nearest = false
    var ancestor: Bool? = nil
    var missing: Bool? = nil
    var shadow: Bool? = nil
    var heightAncestor: Bool? = nil
    var heightInline: Bool? = nil
    var bothAxes: Bool? = nil
    var portrait: Bool? = nil
    var landscape: Bool? = nil
    var viewportRange: Bool? = nil
    var viewportPortrait: Bool? = nil
    var themedViewport: Bool? = nil
    var themedContainer: Bool? = nil
}
private struct ContainerProbeScene: View {
    @ObservedObject var state: ContainerProbeState
    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(width: 10, height: 10).atContainer(.sm) { view, active in
                view.onChange(of: active, initial: true) { state.outer = active }
            }
            VStack(spacing: 0) {
                Color.clear.frame(width: 10, height: 10).atContainer(minWidth: 300, maxWidth: 350) { view, active in
                    view.onChange(of: active, initial: true) { state.inner = active }
                }
                Color.clear.frame(width: 10, height: 10).atContainer(.sm) { view, active in
                    view.onChange(of: active, initial: true) { state.nearest = active }
                }
                Color.clear.frame(width: 10, height: 10).atContainer(.sm, name: "main") { view, active in
                    view.onChange(of: active, initial: true) { state.ancestor = active }
                }
                Color.clear.frame(width: 10, height: 10).atContainer(.sm, name: "missing") { view, active in
                    view.onChange(of: active, initial: true) { state.missing = active }
                }
                VStack {
                    Color.clear.frame(width: 10, height: 10).atContainer(.sm, name: "main") { view, active in
                        view.onChange(of: active, initial: true) { state.shadow = active }
                    }
                }.frame(width: 200).queryContainer(name: "main")
                Color.clear.frame(width: 10, height: 10).atContainer(minHeight: 150, maxHeight: 250) { view, active in
                    view.onChange(of: active, initial: true) { state.heightAncestor = active }
                }
                Color.clear.frame(width: 10, height: 10).atContainer(minHeight: 150, name: "panel") { view, active in
                    view.onChange(of: active, initial: true) { state.heightInline = active }
                }
                Color.clear.frame(width: 10, height: 10).atContainer(minWidth: 384, minHeight: 150, maxHeight: 250) { view, active in
                    view.onChange(of: active, initial: true) { state.bothAxes = active }
                }
                Color.clear.frame(width: 10, height: 10).atContainer(orientation: .portrait) { view, active in
                    view.onChange(of: active, initial: true) { state.portrait = active }
                }
                Color.clear.frame(width: 10, height: 10).atContainer(orientation: .landscape) { view, active in
                    view.onChange(of: active, initial: true) { state.landscape = active }
                }
                Color.clear.frame(width: 10, height: 10).at(minWidth: 384, maxWidth: 448) { view, active in
                    view.onChange(of: active, initial: true) { state.viewportRange = active }
                }
                Color.clear.frame(width: 10, height: 10).portrait { view, active in
                    view.onChange(of: active, initial: true) { state.viewportPortrait = active }
                }
                Color.clear.frame(width: 10, height: 10).at(.md, until: .lg) { view, active in
                    view.onChange(of: active, initial: true) { state.themedViewport = active }
                }
                Color.clear.frame(width: 10, height: 10).atContainer(TW.ThemeContainer("compact", fallback: 500)) { view, active in
                    view.onChange(of: active, initial: true) { state.themedContainer = active }
                }
            }.frame(width: state.width).queryContainer(name: "panel")
        }.frame(width: 400, height: state.height).queryContainer(name: "main", size: true).queryViewport().theme(breakpoints: ["md": state.themedMinimum, "lg": 450], containers: ["compact": state.containerMinimum, "sm": state.containerSmMinimum])
    }
}
extension NativeControlTests {
    @Test func containerVariantsFollowNearestNativeBoundsAndResize() async throws {
        let state = ContainerProbeState()
        let host = NSHostingView(rootView: ContainerProbeScene(state: state))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 500, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for width: CGFloat in [300, 350, 400, 299] {
            state.width = width
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            host.layoutSubtreeIfNeeded()
            #expect(state.outer)
            #expect(state.ancestor == true && state.missing == false && state.shadow == false)
            #expect(state.inner == (width >= 300 && width < 350))
            #expect(state.nearest == (width >= 384))
            #expect(state.themedContainer == (width >= 300))
            #expect(state.heightAncestor == true && state.heightInline == false && state.bothAxes == true)
            #expect(state.viewportRange == true && state.viewportPortrait == false)
        }
        #expect(state.themedViewport == true)
        state.containerMinimum = 280
        state.containerSmMinimum = 280
        try await Task.sleep(for: .milliseconds(30))
        host.layoutSubtreeIfNeeded()
        #expect(state.themedContainer == true && state.nearest == true)
        state.themedMinimum = 420
        try await Task.sleep(for: .milliseconds(30))
        host.layoutSubtreeIfNeeded()
        #expect(state.themedViewport == false)
        for height: CGFloat in [250, 149, 150, 400, 399, 500] {
            state.height = height
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(30))
            host.layoutSubtreeIfNeeded()
            #expect(state.heightAncestor == (height >= 150 && height < 250))
            #expect(state.bothAxes == (height >= 150 && height < 250))
            #expect(state.portrait == (height >= 400) && state.landscape == (height < 400))
            #expect(state.viewportRange == true && state.viewportPortrait == (height >= 400))
        }
    }
}
#endif
