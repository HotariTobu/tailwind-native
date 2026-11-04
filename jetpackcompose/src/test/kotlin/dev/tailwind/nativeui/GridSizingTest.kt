package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import kotlin.math.roundToInt
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicText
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
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class GridSizingTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun fractionsUseTheSpannedAreaIncludingGaps() {
        compose.setContent {
            Layout(modifier = Modifier.width(88.dp).height(68.dp).testTag("parent"),
                measurePolicy = TW.grid(List(2) { TW.GridTrack.Points(40f) }, List(2) { TW.GridTrack.Points(30f) }, gap = 2), content = {
                    Box(Modifier.testTag("child").wFraction(.5f).hFraction(.5f)
                        .gridItem(rowSpan = 2, columnSpan = 2, alignment = Alignment.Center))
                })
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
        assertEquals(44.dp, child.right - child.left); assertEquals(34.dp, child.bottom - child.top)
        assertEquals(22.dp, child.left - parent.left); assertEquals(17.dp, child.top - parent.top)
    }

    @Test fun oversizedFractionsAlignUsingActualSizeInBothDirections() {
        val rtl = mutableStateOf(false)
        val end = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.size(80.dp)) {
                    Layout(modifier = Modifier.p(5).width(40.dp).height(40.dp).testTag("parent"),
                        measurePolicy = TW.grid(listOf(TW.GridTrack.Points(40f)), listOf(TW.GridTrack.Points(40f))), content = {
                            Box(Modifier.wFraction(1.5f).hFraction(1.5f).bg(Color.Red)
                                .gridItem(alignment = if (end.value) Alignment.BottomEnd else Alignment.Center).testTag("child"))
                        })
                }
            }
        }
        for (rightToLeft in listOf(false, true)) for (atEnd in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft; end.value = atEnd }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            assertEquals(60.dp, child.right - child.left); assertEquals(60.dp, child.bottom - child.top)
            assertEquals((if (atEnd) if (rightToLeft) 0 else -20 else -10).dp, child.left - parent.left)
            assertEquals((if (atEnd) -20 else -10).dp, child.top - parent.top)
            assertEquals(Color.Red, nearTopLeftColor("child"))
        }
    }

    @Test fun intrinsicRowsSizeBeforeResolvingPercentageHeight() {
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).testTag("parent"), measurePolicy = TW.grid(columns = 1), content = {
                BasicText("M", Modifier.testTag("child").wFraction(.5f).hFraction(.5f), style = TextStyle(fontSize = 20.sp))
            })
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
        assertEquals(50.dp, child.right - child.left)
        assertTrue(parent.bottom - parent.top > 0.dp)
        assertEquals((parent.bottom - parent.top) / 2, child.bottom - child.top)
    }

    @Test fun changingFlexAndGridUpdatesFractionsAndKeepsInputSelection() {
        val grid = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Layout(modifier = Modifier.width(300.dp).height(40.dp),
                measurePolicy = if (grid.value) TW.grid(columns = 2, rows = 1) else TW.flexLayout(), content = {
                    BasicTextField(input, Modifier.wFraction(.5f).hFull().testTag("input"))
                    Box(Modifier.wFraction(.5f).hFull())
                })
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (useGrid in listOf(true, false, true, false)) {
            compose.runOnIdle { grid.value = useGrid }
            val child = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
            assertEquals((if (useGrid) 75 else 150).dp, child.right - child.left)
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
    @Test fun percentageHeightUsesIntrinsicTextHeightAfterWidthHasWrapped() {
        compose.setContent {
            Column {
                BasicText("Alpha beta gamma delta", Modifier.width(50.dp).testTag("reference"), style = TextStyle(fontSize = 20.sp))
                Layout(modifier = Modifier.width(100.dp).testTag("parent"), measurePolicy = TW.grid(columns = 1), content = {
                    BasicText("Alpha beta gamma delta", Modifier.testTag("child").wFraction(.5f).hFraction(.5f), style = TextStyle(fontSize = 20.sp))
                })
            }
        }
        val reference = compose.onNodeWithTag("reference").getUnclippedBoundsInRoot()
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
        val natural = reference.bottom - reference.top
        assertTrue(natural > 24.dp)
        assertEquals(natural, parent.bottom - parent.top)
        assertEquals(natural / 2, child.bottom - child.top)
        assertEquals(50.dp, child.right - child.left)
    }

    private fun nearTopLeftColor(tag: String): Color {
        val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                Color(bitmap.getPixel((bounds.left + 2).roundToInt(), (bounds.top + 2).roundToInt()))
            } finally { bitmap.recycle() }
        }
    }

    @Test fun fullSizesFillSpannedGridAreaIncludingGaps() {
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                measurePolicy = TW.grid(columns = 2, rows = 2, gap = 2), content = {
                    Box(Modifier.wFull().hFull().gridItem(rowSpan = 2, columnSpan = 2).testTag("child"))
                })
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
        assertEquals(parent, child)
    }

    @Test fun stretchFillsOnlyAutomaticAxesAndHonorsSizeLimits() {
        val mode = mutableStateOf(0)
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                measurePolicy = TW.grid(columns = 2, rows = 2, gap = 2), content = {
                    val size = when (mode.value) {
                        1 -> Modifier.w(5).h(5)
                        2 -> Modifier.maxW(10).maxH(8)
                        3 -> Modifier.wFraction(.5f).hFraction(.5f)
                        4 -> Modifier.minW(30).minH(25)
                        else -> Modifier
                    }
                    BasicText("X", size.gridItem(rowSpan = 2, columnSpan = 2,
                        alignment = Alignment.BottomEnd, stretchWidth = true, stretchHeight = true).testTag("child"))
                })
        }
        for ((index, expected) in listOf(100 to 80, 20 to 20, 40 to 32, 50 to 40, 120 to 100).withIndex()) {
            compose.runOnIdle { mode.value = index }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            assertEquals(expected.first.dp, child.right - child.left)
            assertEquals(expected.second.dp, child.bottom - child.top)
            assertEquals((100 - expected.first).dp, child.left - parent.left)
            assertEquals((80 - expected.second).dp, child.top - parent.top)
        }
    }

    @Test fun autoMarginsDisableStretchOnlyOnTheirAxis() {
        val vertical = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                    measurePolicy = TW.grid(columns = 1, rows = 1), content = {
                        BasicText("X", Modifier.autoMargins(if (vertical.value) setOf(TW.Edge.Top, TW.Edge.Bottom)
                            else setOf(TW.Edge.Start, TW.Edge.End))
                            .gridItem(stretchWidth = true, stretchHeight = true).testTag("child"))
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) for (axis in listOf(false, true, false)) {
            compose.runOnIdle { rtl.value = rightToLeft; vertical.value = axis }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            val w = child.right - child.left; val h = child.bottom - child.top
            if (axis) {
                assertEquals(100.dp, w); assertTrue(h < 80.dp)
                assertTrue(kotlin.math.abs(((80.dp - h) / 2 - (child.top - parent.top)).value) <= .5f)
            } else {
                assertEquals(80.dp, h); assertTrue(w < 100.dp)
                assertTrue(kotlin.math.abs(((100.dp - w) / 2 - (child.left - parent.left)).value) <= .5f)
            }
        }
    }

    @Test fun changingStretchKeepsNativeInputAndSelection() {
        val active = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Layout(modifier = Modifier.width(300.dp).height(120.dp),
                measurePolicy = TW.grid(columns = 1, rows = 1), content = {
                    BasicTextField(input, Modifier.maxW(50).maxH(20)
                        .gridItem(stretchWidth = active.value, stretchHeight = active.value).testTag("input"))
                })
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (value in listOf(true, false, true, false)) {
            compose.runOnIdle { active.value = value }
            val child = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
            if (value) {
                assertEquals(200.dp, child.right - child.left)
                assertEquals(80.dp, child.bottom - child.top)
            } else assertTrue(child.bottom - child.top < 80.dp)
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun autoTracksStretchWithoutExpandingMaxContentOrFixedTracks() {
        val stretch = mutableStateOf(true)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.width(200.dp).height(120.dp).testTag("parent"),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.Auto, TW.GridTrack.MaxContent, TW.GridTrack.Points(20f)),
                        listOf(TW.GridTrack.Auto, TW.GridTrack.MaxContent, TW.GridTrack.Points(10f)), gap = 1,
                        justifyContent = if (stretch.value) TW.Justify.Stretch else TW.Justify.Start,
                        alignContent = if (stretch.value) TW.Justify.Stretch else TW.Justify.Start), content = {
                        Box(Modifier.widthIn(min = 20.dp).heightIn(min = 20.dp).wFull().hFull()
                            .gridItem(row = 1, column = 1).bg(Color.Red).testTag("red"))
                        Box(Modifier.w(7.5).h(7.5).gridItem(row = 2, column = 2).bg(Color.Blue).testTag("blue"))
                        Box(Modifier.wFull().hFull().gridItem(row = 3, column = 3).bg(Color.Green).testTag("green"))
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) for (active in listOf(true, false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft; stretch.value = active }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val red = compose.onNodeWithTag("red").getUnclippedBoundsInRoot()
            val blue = compose.onNodeWithTag("blue").getUnclippedBoundsInRoot()
            val green = compose.onNodeWithTag("green").getUnclippedBoundsInRoot()
            assertEquals((if (active) 142 else 20).dp, red.right - red.left)
            assertEquals((if (active) 72 else 20).dp, red.bottom - red.top)
            assertEquals(30.dp, blue.right - blue.left); assertEquals(30.dp, blue.bottom - blue.top)
            val x = if (active) 146 else 24
            assertEquals((if (rightToLeft) 200 - x - 30 else x).dp, blue.left - parent.left)
            assertEquals((if (active) 76 else 24).dp, blue.top - parent.top)
            assertEquals(20.dp, green.right - green.left); assertEquals(10.dp, green.bottom - green.top)
            assertEquals(Color.Red, nearTopLeftColor("red")); assertEquals(Color.Blue, nearTopLeftColor("blue"))
        }
    }

    @Test fun autoTrackStretchRunsAfterFlexibleExpansion() {
        val factor = mutableStateOf(1f)
        compose.setContent {
            Layout(modifier = Modifier.width(200.dp).height(20.dp).testTag("parent"),
                measurePolicy = TW.grid(listOf(TW.GridTrack.Auto, TW.GridTrack.Fr(factor.value)), rows = 1, gapX = 2), content = {
                    Box(Modifier.widthIn(min = 20.dp).wFull().hFull().testTag("auto"))
                    Box(Modifier.wFull().hFull().testTag("flexible"))
                })
        }
        for (value in listOf(1f, .5f, 1f)) {
            compose.runOnIdle { factor.value = value }
            val auto = compose.onNodeWithTag("auto").getUnclippedBoundsInRoot()
            val flexible = compose.onNodeWithTag("flexible").getUnclippedBoundsInRoot()
            assertEquals((if (value == 1f) 20 else 106).dp, auto.right - auto.left)
            assertEquals((if (value == 1f) 172 else 86).dp, flexible.right - flexible.left)
        }
    }

    @Test fun autoTracksStayIntrinsicOnAnUnboundedAxis() {
        compose.setContent {
            Box(Modifier.width(200.dp).height(80.dp)) {
                Layout(modifier = Modifier.wrapContentWidth(unbounded = true).testTag("grid"),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.Auto, TW.GridTrack.Auto), listOf(TW.GridTrack.Points(20f)), gapX = 1), content = {
                        Box(Modifier.widthIn(min = 20.dp).wFull().hFull().testTag("first"))
                        Box(Modifier.widthIn(min = 30.dp).wFull().hFull().testTag("second"))
                    })
            }
        }
        val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
        val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
        val second = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
        assertEquals(54.dp, grid.right - grid.left)
        assertEquals(20.dp, first.right - first.left); assertEquals(30.dp, second.right - second.left)
    }

    @Test fun changingAutoTrackDistributionKeepsNativeInputFocusAndSelection() {
        val stretch = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            Layout(modifier = Modifier.width(300.dp).height(120.dp),
                measurePolicy = TW.grid(listOf(TW.GridTrack.Auto), listOf(TW.GridTrack.Auto),
                    justifyContent = if (stretch.value) TW.Justify.Stretch else TW.Justify.Start,
                    alignContent = if (stretch.value) TW.Justify.Stretch else TW.Justify.Start), content = {
                    BasicTextField(input, Modifier.gridItem(stretchWidth = true, stretchHeight = true).testTag("input"))
                })
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (value in listOf(true, false, true, false)) {
            compose.runOnIdle { stretch.value = value }
            val field = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
            if (value) {
                assertEquals(300.dp, field.right - field.left)
                assertEquals(120.dp, field.bottom - field.top)
            } else assertTrue(field.bottom - field.top < 120.dp)
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun spanPlanningIsIndependentOfSourceOrderOnBothAxes() {
        val vertical = mutableStateOf(false)
        val reversed = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val auto = List(3) { TW.GridTrack.Auto }
                val fixed = List(2) { TW.GridTrack.Points(20f) }
                Layout(modifier = Modifier.width((if (vertical.value) 40 else 150).dp)
                    .height((if (vertical.value) 150 else 40).dp),
                    measurePolicy = TW.grid(if (vertical.value) fixed else auto, if (vertical.value) auto else fixed,
                        justifyContent = TW.Justify.Start, alignContent = TW.Justify.Start), content = {
                        for (index in if (reversed.value) listOf(1, 0) else listOf(0, 1)) {
                            Box(Modifier.w(if (vertical.value) 5 else 25).h(if (vertical.value) 25 else 5)
                                .gridItem(row = if (vertical.value) index + 1 else 1, column = if (vertical.value) 1 else index + 1,
                                    rowSpan = if (vertical.value) 2 else 1, columnSpan = if (vertical.value) 1 else 2))
                        }
                        for (index in 0..2) {
                            Box(Modifier.wFull().hFull()
                                .gridItem(row = if (vertical.value) index + 1 else 2, column = if (vertical.value) 2 else index + 1)
                                .bg(listOf(Color.Red, Color.Blue, Color.Green)[index]).testTag("probe$index"))
                        }
                    })
            }
        }
        for (axis in listOf(false, true)) for (order in listOf(false, true)) for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { vertical.value = axis; reversed.value = order; rtl.value = rightToLeft }
            val bounds = (0..2).map { compose.onNodeWithTag("probe$it").getUnclippedBoundsInRoot() }
            for (child in bounds) assertEquals(50.dp, if (axis) child.bottom - child.top else child.right - child.left)
            for (index in 0..2) assertEquals(listOf(Color.Red, Color.Blue, Color.Green)[index], nearTopLeftColor("probe$index"))
        }
    }

    @Test fun spanningMinimumIsSharedBeforeMaxContentGrowth() {
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(40.dp),
                measurePolicy = TW.grid(listOf(TW.GridTrack.Auto, TW.GridTrack.MaxContent),
                    List(2) { TW.GridTrack.Points(20f) }, justifyContent = TW.Justify.Start), content = {
                    Box(Modifier.w(25).h(5).gridItem(row = 1, columnSpan = 2))
                    Box(Modifier.wFull().hFull().gridItem(row = 2, column = 1).testTag("first"))
                    Box(Modifier.wFull().hFull().gridItem(row = 2, column = 2).testTag("second"))
                })
        }
        for (tag in listOf("first", "second")) {
            val child = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals(50.dp, child.right - child.left)
        }
    }

}
