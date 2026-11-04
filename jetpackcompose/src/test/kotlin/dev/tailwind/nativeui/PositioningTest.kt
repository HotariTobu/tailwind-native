package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PositioningTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun positionedChildrenLeaveNoFlowSpaceAndKeepTheirPhysicalHitTarget() {
        var clicks = 0
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"), measurePolicy = TW.flexLayout(), content = {
                Box(Modifier.size(5).bg(Color.Red).testTag("first"))
                Box(Modifier.size(5).absolute(top = 10, left = 15).bg(Color.Green).clickable { clicks++ }.testTag("absolute"))
                Box(Modifier.size(5).bg(Color.Blue).testTag("last"))
            })
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val last = compose.onNodeWithTag("last").getUnclippedBoundsInRoot()
        val absolute = compose.onNodeWithTag("absolute").getUnclippedBoundsInRoot()
        assertEquals(20.dp, last.left - parent.left)
        assertEquals(60.dp, absolute.left - parent.left)
        assertEquals(40.dp, absolute.top - parent.top)
        compose.onNodeWithTag("absolute").performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun physicalAndLogicalInsetsIgnoreFlexFlowDirection() {
        val rtl = mutableStateOf(false)
        val logical = mutableStateOf(false)
        val direction = mutableStateOf(TW.FlexDirection.Row)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(direction = direction.value), content = {
                        Box(Modifier.size(5).absolute(top = 5, left = if (logical.value) null else 2.5,
                            start = if (logical.value) 2.5 else null).testTag("child"))
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) for (flow in TW.FlexDirection.entries) for (useLogical in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft; direction.value = flow; logical.value = useLogical }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            assertEquals((if (useLogical && rightToLeft) 70 else 10).dp, child.left - parent.left)
            assertEquals(20.dp, child.top - parent.top)
            assertEquals(20.dp, child.right - child.left)
            assertEquals(20.dp, child.bottom - child.top)
        }
    }

    @Test fun opposingInsetsStretchAutoSizesAndKeepFixedFractionalAndAutoMarginSizes() {
        val mode = mutableStateOf(0)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"), measurePolicy = TW.flexLayout(), content = {
                    val size = when (mode.value) { 0 -> Modifier; 3 -> Modifier.wFraction(.5f).hFraction(.5f); 4 -> Modifier.maxW(10).maxH(10); else -> Modifier.size(5) }
                    Box(size.absolute(top = if (mode.value == 3) null else 0, right = 0, bottom = 0,
                        left = if (mode.value == 3) null else 0)
                        .autoMargins(if (mode.value == 2 || mode.value == 4) setOf(TW.Edge.Start, TW.Edge.End, TW.Edge.Top, TW.Edge.Bottom) else emptySet())
                        .testTag("child"))
                })
            }
        }
        for (rightToLeft in listOf(false, true)) for (index in 0..4) {
            compose.runOnIdle { rtl.value = rightToLeft; mode.value = index }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            val x = when (index) { 0 -> 0; 1 -> if (rightToLeft) 80 else 0; 2 -> 40; 4 -> 30; else -> 50 }
            val y = when (index) { 2 -> 30; 3 -> 40; 4 -> 20; else -> 0 }
            assertEquals(x.dp, child.left - parent.left); assertEquals(y.dp, child.top - parent.top)
            assertEquals((when (index) { 0 -> 100; 3 -> 50; 4 -> 40; else -> 20 }).dp, child.right - child.left)
            assertEquals((when (index) { 0 -> 80; 3 -> 40; 4 -> 40; else -> 20 }).dp, child.bottom - child.top)
        }
    }

    @Test fun switchingBetweenFlowAndAbsoluteKeepsNativeInputFocusAndSelection() {
        val absolute = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Layout(modifier = Modifier.width(300.dp).height(120.dp).testTag("parent"), measurePolicy = TW.flexLayout(), content = {
                BasicTextField(input, Modifier.w(30).h(8).absolute(top = 5, start = 2.5, enabled = absolute.value).testTag("input"))
                Box(Modifier.size(5).testTag("other"))
            })
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (positioned in listOf(true, false, true, false)) {
            compose.runOnIdle { absolute.value = positioned }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
            val other = compose.onNodeWithTag("other").getUnclippedBoundsInRoot()
            assertEquals((if (positioned) 10 else 0).dp, child.left - parent.left)
            assertEquals((if (positioned) 20 else 0).dp, child.top - parent.top)
            assertEquals((if (positioned) 0 else 120).dp, other.left - parent.left)
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
    @Test fun negativeInsetsAndPositioningBeforeFractionSizingAreSupported() {
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"), measurePolicy = TW.flexLayout(), content = {
                Box(Modifier.absolute(right = 0, bottom = 0).wFraction(.5f).hFraction(.5f).testTag("fraction"))
                Box(Modifier.size(5).absolute(top = -1, left = -2.5).testTag("negative"))
            })
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val fraction = compose.onNodeWithTag("fraction").getUnclippedBoundsInRoot()
        val negative = compose.onNodeWithTag("negative").getUnclippedBoundsInRoot()
        assertEquals(50.dp, fraction.left - parent.left); assertEquals(40.dp, fraction.top - parent.top)
        assertEquals(50.dp, fraction.right - fraction.left); assertEquals(40.dp, fraction.bottom - fraction.top)
        assertEquals((-10).dp, negative.left - parent.left); assertEquals((-4).dp, negative.top - parent.top)
    }

    @Test fun gridAbsoluteChildrenDoNotReserveCellsOrGenerateTracksAndRemainInteractive() {
        var clicks = 0
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                measurePolicy = TW.grid(columns = 2, rows = 2), content = {
                    Box(Modifier.size(5).testTag("first"))
                    Box(Modifier.size(50).gridItem(row = Int.MIN_VALUE, column = Int.MAX_VALUE,
                        rowSpan = Int.MAX_VALUE, columnSpan = Int.MAX_VALUE).absolute(top = 0, left = 0))
                    Box(Modifier.size(5).testTag("second"))
                    Box(Modifier.size(5).gridItem(row = 10, column = 10).absolute(top = 10, left = 15)
                        .clickable { clicks++ }.testTag("absolute"))
                })
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val second = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
        val absolute = compose.onNodeWithTag("absolute").getUnclippedBoundsInRoot()
        assertEquals(50.dp, second.left - parent.left); assertEquals(0.dp, second.top - parent.top)
        assertEquals(60.dp, absolute.left - parent.left); assertEquals(40.dp, absolute.top - parent.top)
        compose.onNodeWithTag("absolute").performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, clicks) }
    }

    @Test fun gridAbsoluteFractionsUseSelectedAreaAndPreserveRtlPlacement() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.width(88.dp).height(68.dp).testTag("parent"),
                    measurePolicy = TW.grid(List(2) { TW.GridTrack.Points(40f) }, List(2) { TW.GridTrack.Points(30f) }, gap = 2), content = {
                        Box(Modifier.gridItem(row = 1, column = 2, rowEnd = 3, columnEnd = 3)
                            .wFraction(.5f).hFraction(.5f).absolute(top = 0, left = 0).testTag("child"))
                    })
            }
        }
        for (rightToLeft in listOf(false, true, false)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 0 else 48).dp, child.left - parent.left)
            assertEquals(0.dp, child.top - parent.top)
            assertEquals(20.dp, child.right - child.left); assertEquals(34.dp, child.bottom - child.top)
        }
    }

    @Test fun gridAbsoluteAutoEdgesSpansAndNegativeLinesUseExistingTracks() {
        data class Case(val column: Int, val end: Int, val span: Int?, val start: Int, val length: Int)
        val cases = listOf(Case(2, 0, null, 40, 60), Case(2, 0, 1, 40, 20), Case(2, 0, 2, 40, 48), Case(2, 0, Int.MAX_VALUE, 40, 60),
            Case(-2, -1, null, 68, 20), Case(4, 2, null, 40, 48), Case(Int.MAX_VALUE, Int.MIN_VALUE, Int.MAX_VALUE, 0, 100))
        val mode = mutableStateOf(0)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val selected = cases[mode.value]
                Layout(modifier = Modifier.width(100.dp).height(40.dp).testTag("parent"),
                    measurePolicy = TW.grid(List(3) { TW.GridTrack.Points(20f) }, listOf(TW.GridTrack.Points(40f)),
                        gapX = 2, justifyContent = TW.Justify.Center), content = {
                        Box(Modifier.testTag("child").gridItem(column = selected.column, columnEnd = selected.end, columnSpan = selected.span)
                            .absolute(top = 0, right = 0, bottom = 0, left = 0))
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) for ((index, selected) in cases.withIndex()) {
            compose.runOnIdle { rtl.value = rightToLeft; mode.value = index }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 100 - selected.start - selected.length else selected.start).dp, child.left - parent.left)
            assertEquals(selected.length.dp, child.right - child.left)
            assertEquals(40.dp, child.bottom - child.top)
        }
    }

    @Test fun gridFlowToAbsoluteSwitchKeepsNativeInputStateAndUpdatesOtherCells() {
        val absolute = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Layout(modifier = Modifier.width(300.dp).height(120.dp).testTag("parent"),
                measurePolicy = TW.grid(columns = 2, rows = 2), content = {
                    BasicTextField(input, Modifier.gridItem(row = 1, column = if (absolute.value) 2 else 0,
                        rowEnd = 2, columnEnd = if (absolute.value) 3 else 0)
                        .absolute(top = 5, start = 2.5, enabled = absolute.value).wFraction(.5f).hFraction(1f).testTag("input"))
                    Box(Modifier.size(5).testTag("other"))
                })
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (positioned in listOf(true, false, true, false)) {
            compose.runOnIdle { absolute.value = positioned }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
            val other = compose.onNodeWithTag("other").getUnclippedBoundsInRoot()
            assertEquals((if (positioned) 160 else 0).dp, child.left - parent.left)
            assertEquals((if (positioned) 20 else 0).dp, child.top - parent.top)
            assertEquals(75.dp, child.right - child.left)
            assertEquals((if (positioned) 0 else 150).dp, other.left - parent.left)
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun gridAbsoluteLinesUseExistingImplicitTracksButNegativeLinesStayExplicit() {
        val before = mutableStateOf(false)
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(40.dp).testTag("parent"),
                measurePolicy = TW.grid(List(2) { TW.GridTrack.Points(20f) }, listOf(TW.GridTrack.Points(40f)),
                    autoColumns = listOf(TW.GridTrack.Points(30f))), content = {
                    Box(Modifier.size(5).gridItem(column = if (before.value) -4 else 3))
                    Box(Modifier.gridItem(column = if (before.value) 1 else -2, columnEnd = if (before.value) 2 else -1)
                        .absolute(top = 0, right = 0, bottom = 0, left = 0).testTag("explicit"))
                    Box(Modifier.gridItem(column = if (before.value) -2 else 3, columnEnd = if (before.value) -1 else 4)
                        .absolute(top = 0, right = 0, bottom = 0, left = 0).testTag("last"))
                })
        }
        for (implicitBefore in listOf(false, true, false)) {
            compose.runOnIdle { before.value = implicitBefore }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val explicit = compose.onNodeWithTag("explicit").getUnclippedBoundsInRoot()
            val last = compose.onNodeWithTag("last").getUnclippedBoundsInRoot()
            assertEquals((if (implicitBefore) 30 else 20).dp, explicit.left - parent.left)
            assertEquals(20.dp, explicit.right - explicit.left)
            assertEquals((if (implicitBefore) 50 else 40).dp, last.left - parent.left)
            assertEquals((if (implicitBefore) 20 else 30).dp, last.right - last.left)
        }
    }

    @Test fun staticFlexPositionUsesSoleItemAlignmentAndIgnoresAutoMargins() {
        data class Case(val direction: TW.FlexDirection, val wrap: TW.FlexWrap, val justify: TW.Justify,
                        val align: TW.Align, val x: Int, val y: Int)
        val cases = listOf(
            Case(TW.FlexDirection.Row, TW.FlexWrap.NoWrap, TW.Justify.Center, TW.Align.Center, 40, 30),
            Case(TW.FlexDirection.RowReverse, TW.FlexWrap.NoWrap, TW.Justify.End, TW.Align.End, 0, 60),
            Case(TW.FlexDirection.ColumnReverse, TW.FlexWrap.NoWrap, TW.Justify.Start, TW.Align.Center, 40, 60),
            Case(TW.FlexDirection.Column, TW.FlexWrap.NoWrap, TW.Justify.Around, TW.Align.End, 80, 30),
            Case(TW.FlexDirection.Row, TW.FlexWrap.NoWrap, TW.Justify.Between, TW.Align.Stretch, 0, 0),
            Case(TW.FlexDirection.RowReverse, TW.FlexWrap.NoWrap, TW.Justify.Evenly, TW.Align.Start, 40, 0),
            Case(TW.FlexDirection.Row, TW.FlexWrap.WrapReverse, TW.Justify.Start, TW.Align.Start, 0, 60),
            Case(TW.FlexDirection.Row, TW.FlexWrap.WrapReverse, TW.Justify.End, TW.Align.End, 80, 0),
            Case(TW.FlexDirection.Column, TW.FlexWrap.WrapReverse, TW.Justify.Center, TW.Align.Start, 80, 30))
        val mode = mutableStateOf(0)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val selected = cases[mode.value]
                Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(direction = selected.direction, wrap = selected.wrap,
                        justify = selected.justify, items = selected.align), content = {
                        Box(Modifier.size(5))
                        Box(Modifier.size(5).flexItem(grow = 1.0, shrink = 1.0).autoMargins(setOf(TW.Edge.Start, TW.Edge.End, TW.Edge.Top, TW.Edge.Bottom))
                            .absolute().testTag("child"))
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) for ((index, selected) in cases.withIndex()) {
            compose.runOnIdle { rtl.value = rightToLeft; mode.value = index }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            assertEquals((if (rightToLeft) 80 - selected.x else selected.x).dp, child.left - parent.left)
            assertEquals(selected.y.dp, child.top - parent.top)
        }
    }

    @Test fun staticGridAlignmentUsesTheContainerAndInsetsOverrideOnlyTheirAxis() {
        val rtl = mutableStateOf(false)
        val align = mutableStateOf(0)
        val mode = mutableStateOf(0)
        val alignments = listOf<Alignment>(Alignment.TopStart, Alignment.Center, Alignment.BottomEnd)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                    measurePolicy = TW.grid(columns = 2, rows = 2), content = {
                        Box(Modifier.size(5).gridItem(row = 2, column = 2, rowEnd = 3, columnEnd = 3, alignment = alignments[align.value])
                            .absolute(top = if (mode.value == 2) 0 else null, left = if (mode.value == 1) 0 else null).testTag("child"))
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) for (alignment in 0..2) for (axis in 0..2) {
            compose.runOnIdle { rtl.value = rightToLeft; align.value = alignment; mode.value = axis }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            val x = if (axis == 1) { if (rightToLeft) 0 else 50 } else if (rightToLeft) 80 - alignment * 40 else alignment * 40
            val y = if (axis == 2) 40 else alignment * 30
            assertEquals(x.dp, child.left - parent.left); assertEquals(y.dp, child.top - parent.top)
        }
    }

    @Test fun staticAlignmentDoesNotChangeThePercentageReferenceArea() {
        compose.setContent {
            Layout(modifier = Modifier.width(104.dp).height(80.dp).testTag("parent"),
                measurePolicy = TW.grid(columns = 2, rows = 2), content = {
                    Box(Modifier.wFraction(.5f).hFraction(.5f)
                        .gridItem(row = 2, column = 2, rowEnd = 3, columnEnd = 3, alignment = Alignment.Center)
                        .absolute().testTag("child"))
                })
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
        assertEquals(39.dp, child.left - parent.left); assertEquals(30.dp, child.top - parent.top)
        assertEquals(26.dp, child.right - child.left); assertEquals(20.dp, child.bottom - child.top)
    }

    @Test fun changingStaticFlexAlignmentKeepsNativeInputFocusAndSelection() {
        val active = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Layout(modifier = Modifier.width(300.dp).height(120.dp).testTag("parent"),
                measurePolicy = TW.flexLayout(justify = if (active.value) TW.Justify.End else TW.Justify.Start,
                    items = if (active.value) TW.Align.Center else TW.Align.Start), content = {
                    BasicTextField(input, Modifier.w(30).h(8)
                        .flexItem(alignment = if (active.value) TW.Align.End else TW.Align.Start).absolute().testTag("input"))
                    Box(Modifier.size(5))
                })
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (centered in listOf(true, false, true, false)) {
            compose.runOnIdle { active.value = centered }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
            assertEquals((if (centered) 180 else 0).dp, child.left - parent.left)
            assertEquals((if (centered) 88 else 0).dp, child.top - parent.top)
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun overflowingStaticFlexPositionKeepsCenterAndSafeDistributedFallback() {
        val justify = mutableStateOf(TW.Justify.Center)
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                measurePolicy = TW.flexLayout(direction = TW.FlexDirection.RowReverse,
                    justify = justify.value, items = TW.Align.Center), content = {
                    Box(Modifier.size(30).absolute().testTag("child"))
                })
        }
        for (value in listOf(TW.Justify.Center, TW.Justify.Around, TW.Justify.Evenly, TW.Justify.Between)) {
            compose.runOnIdle { justify.value = value }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            assertEquals((if (value == TW.Justify.Center) -10 else 0).dp, child.left - parent.left)
            assertEquals((-20).dp, child.top - parent.top)
            assertEquals(120.dp, child.right - child.left)
        }
    }

}
