package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.focus.focusRequester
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
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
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
class FlexLayoutTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun safeItemsAndSelfOverridesKeepNativeInputAcrossSizingOrderAndRTL() {
        val horizontal = mutableStateOf(true)
        val rtl = mutableStateOf(false)
        val end = mutableStateOf(false)
        val parentSafe = mutableStateOf(false)
        val mode = mutableStateOf(0)
        val before = mutableStateOf(false)
        val size = mutableStateOf(40)
        val focus = androidx.compose.ui.focus.FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                input = rememberTextFieldState("Kept")
                val parent = if (end.value) TW.Align.End else TW.Align.Center
                val own = if (end.value) TW.Align.Center else TW.Align.End
                val item = Modifier.flexItem(shrink = 0.0, alignment = if (mode.value == 0) null else own, safe = mode.value == 2)
                val sizing = Modifier.w(if (horizontal.value) 5 else 20).h(if (horizontal.value) 20 else 5)
                Layout(content = {
                    BasicTextField(input, (if (before.value) item.then(sizing) else sizing.then(item)).focusRequester(focus).testTag("input"))
                }, modifier = Modifier.width((if (horizontal.value) 20 else size.value).dp)
                    .height((if (horizontal.value) size.value else 20).dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(direction = if (horizontal.value) TW.FlexDirection.Row else TW.FlexDirection.Column,
                        items = parent, itemsSafe = parentSafe.value))
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (row in listOf(false, true)) for (rightToLeft in listOf(false, true)) for (atEnd in listOf(false, true))
            for (containerSafe in listOf(false, true)) for (override in 0..<3) for (metadataFirst in listOf(false, true))
            for (available in listOf(40, 120)) {
                compose.runOnIdle { horizontal.value = row; rtl.value = rightToLeft; end.value = atEnd
                    parentSafe.value = containerSafe; mode.value = override; before.value = metadataFirst; size.value = available }
                val free = available - 80
                val isSafe = if (override == 0) containerSafe else override == 2
                val alignEnd = if (override == 0) atEnd else !atEnd
                var expected = if (isSafe && free < 0) 0 else if (alignEnd) free else free / 2
                if (!row && rightToLeft) expected = available - expected - 80
                val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
                val field = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
                assertEquals(expected.dp, if (row) field.top - parent.top else field.left - parent.left)
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
                compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
            }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun safeLineAlignmentPreservesCrossStartAndInputDuringWrapping() {
        val horizontal = mutableStateOf(true)
        val reversed = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val end = mutableStateOf(false)
        val safe = mutableStateOf(false)
        val size = mutableStateOf(40)
        val focus = androidx.compose.ui.focus.FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                input = rememberTextFieldState("Kept")
                val cell = Modifier.w(if (horizontal.value) 10 else 5).h(if (horizontal.value) 5 else 10).flexItem(shrink = 0.0)
                Layout(content = {
                    Box(cell.testTag("first"))
                    BasicTextField(input, cell.focusRequester(focus).testTag("input"))
                    Box(cell.testTag("last"))
                }, modifier = Modifier.width((if (horizontal.value) 40 else size.value).dp)
                    .height((if (horizontal.value) size.value else 40).dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(direction = if (horizontal.value) TW.FlexDirection.Row else TW.FlexDirection.Column,
                        wrap = if (reversed.value) TW.FlexWrap.WrapReverse else TW.FlexWrap.Wrap,
                        items = TW.Align.Start, contentAlignment = if (end.value) TW.AlignContent.End else TW.AlignContent.Center,
                        alignSafe = safe.value))
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (row in listOf(false, true)) for (reverseWrap in listOf(false, true)) for (rightToLeft in listOf(false, true))
            for (atEnd in listOf(false, true)) for (isSafe in listOf(false, true)) for (available in listOf(40, 100)) {
                compose.runOnIdle { horizontal.value = row; reversed.value = reverseWrap; rtl.value = rightToLeft
                    end.value = atEnd; safe.value = isSafe; size.value = available }
                val free = available - 60
                val origin = if (isSafe && free < 0) 0 else if (atEnd) free else free / 2
                val flip = reverseWrap xor (!row && rightToLeft)
                val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
                for ((index, tag) in listOf("first", "input", "last").withIndex()) {
                    val child = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot()
                    val position = origin + index * 20
                    val expected = if (flip) available - position - 20 else position
                    assertEquals(expected.dp, if (row) child.top - parent.top else child.left - parent.left)
                }
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
                compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
            }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun safeStaticPositionKeepsTheSoleFixedItemAtTheMainStart() {
        val direction = mutableStateOf(TW.FlexDirection.Row)
        val rtl = mutableStateOf(false)
        val end = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val horizontal = direction.value == TW.FlexDirection.Row || direction.value == TW.FlexDirection.RowReverse
                Layout(content = {
                    Box(Modifier.w(if (horizontal) 20 else 5).h(if (horizontal) 5 else 20).absolute().testTag("absolute"))
                }, modifier = Modifier.width((if (horizontal) 40 else 20).dp).height((if (horizontal) 20 else 40).dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(direction = direction.value, justify = if (end.value) TW.Justify.End else TW.Justify.Center,
                        items = TW.Align.Start, justifySafe = true))
            }
        }
        for (flow in TW.FlexDirection.entries) for (rightToLeft in listOf(false, true)) for (atEnd in listOf(false, true)) {
            compose.runOnIdle { direction.value = flow; rtl.value = rightToLeft; end.value = atEnd }
            val horizontal = flow == TW.FlexDirection.Row || flow == TW.FlexDirection.RowReverse
            val reversed = flow == TW.FlexDirection.RowReverse || flow == TW.FlexDirection.ColumnReverse
            val expected = if (reversed xor (horizontal && rightToLeft)) -40 else 0
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("absolute").getUnclippedBoundsInRoot()
            assertEquals(expected.dp, if (horizontal) child.left - parent.left else child.top - parent.top)
        }
    }

    @Test fun safeMainAlignmentPreservesFittingPositionsAndTheNativeEditor() {
        val direction = mutableStateOf(TW.FlexDirection.Row)
        val rtl = mutableStateOf(false)
        val end = mutableStateOf(false)
        val safe = mutableStateOf(false)
        val size = mutableStateOf(40)
        val focus = androidx.compose.ui.focus.FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val horizontal = direction.value == TW.FlexDirection.Row || direction.value == TW.FlexDirection.RowReverse
                input = rememberTextFieldState("Kept")
                Layout(content = {
                    Box(Modifier.w(if (horizontal) 10 else 5).h(if (horizontal) 5 else 10).flexItem(shrink = 0.0).testTag("first"))
                    BasicTextField(input, Modifier.w(if (horizontal) 10 else 5).h(if (horizontal) 5 else 10)
                        .flexItem(shrink = 0.0).focusRequester(focus).testTag("input"))
                }, modifier = Modifier.width((if (horizontal) size.value else 20).dp)
                    .height((if (horizontal) 20 else size.value).dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(direction = direction.value, justify = if (end.value) TW.Justify.End else TW.Justify.Center,
                        items = TW.Align.Start, justifySafe = safe.value))
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (flow in TW.FlexDirection.entries) for (rightToLeft in listOf(false, true)) for (atEnd in listOf(false, true))
            for (isSafe in listOf(false, true)) for (available in listOf(40, 120)) {
                compose.runOnIdle { direction.value = flow; rtl.value = rightToLeft; end.value = atEnd; safe.value = isSafe; size.value = available }
                val horizontal = flow == TW.FlexDirection.Row || flow == TW.FlexDirection.RowReverse
                val reversed = flow == TW.FlexDirection.RowReverse || flow == TW.FlexDirection.ColumnReverse
                val free = available - 80
                val origin = if (isSafe && free < 0) 0 else if (atEnd) free else free / 2
                var expected = if (reversed) available - origin - 40 else origin
                if (horizontal && rightToLeft) expected = available - expected - 40
                val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
                val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
                assertEquals(expected.dp, if (horizontal) first.left - parent.left else first.top - parent.top)
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
                compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
            }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @OptIn(androidx.compose.foundation.layout.ExperimentalFlexBoxApi::class)
    @Test fun singleLineNativeFlexIgnoresLineDistribution() {
        compose.setContent {
            androidx.compose.foundation.layout.FlexBox(Modifier.width(48.dp).height(104.dp).testTag("native"),
                config = TW.flex(items = TW.Align.Start, contentAlignment = TW.AlignContent.Evenly)) {
                repeat(3) { Box(Modifier.size(5).flex { flexNone() }.testTag("native$it")) }
            }
        }
        val parent = compose.onNodeWithTag("native").getUnclippedBoundsInRoot()
        for (index in 0..2) {
            val child = compose.onNodeWithTag("native$index").getUnclippedBoundsInRoot()
            assertEquals(0.dp, child.top - parent.top)
        }
    }

    @Test fun evenlySpacedLinesKeepTheirGapsAndNativeEditingAcrossDirections() {
        val direction = mutableStateOf(TW.FlexDirection.Row)
        val reversed = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val focus = androidx.compose.ui.focus.FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                input = rememberTextFieldState("Kept")
                val horizontal = direction.value == TW.FlexDirection.Row || direction.value == TW.FlexDirection.RowReverse
                Layout(content = {
                    Box(Modifier.size(5).flexItem(shrink = 0.0).testTag("first"))
                    BasicTextField(input, Modifier.size(5).flexItem(shrink = 0.0)
                        .then(Modifier.focusRequester(focus)).testTag("input"))
                    Box(Modifier.size(5).flexItem(shrink = 0.0).testTag("last"))
                }, modifier = Modifier.width((if (horizontal) 48 else 104).dp).height((if (horizontal) 104 else 48).dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(direction = direction.value,
                        wrap = if (reversed.value) TW.FlexWrap.WrapReverse else TW.FlexWrap.Wrap,
                        gapX = if (horizontal) 2 else 1, gapY = if (horizontal) 1 else 2,
                        items = TW.Align.Start, contentAlignment = TW.AlignContent.Evenly))
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (flow in TW.FlexDirection.entries) for (wrapReverse in listOf(false, true)) for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { direction.value = flow; reversed.value = wrapReverse; rtl.value = rightToLeft }
            val horizontal = flow == TW.FlexDirection.Row || flow == TW.FlexDirection.RowReverse
            val flip = wrapReverse xor (!horizontal && rightToLeft)
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            for ((tag, logical) in listOf("first" to 20, "input" to 20, "last" to 64)) {
                val child = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot()
                val actual = if (horizontal) child.top - parent.top else child.left - parent.left
                assertEquals("$flow $wrapReverse $rightToLeft $tag", (if (flip) 104 - logical - 20 else logical).dp, actual)
            }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun autoMarginsResolvePhysicalAndLogicalEdgesAcrossDirections() {
        val rtl = mutableStateOf(false)
        val direction = mutableStateOf(TW.FlexDirection.Row)
        val mode = mutableStateOf(0)
        val edges = listOf(setOf(TW.Edge.Left, TW.Edge.Top, TW.Edge.Bottom),
            setOf(TW.Edge.Right, TW.Edge.Top, TW.Edge.Bottom),
            setOf(TW.Edge.Start, TW.Edge.Top, TW.Edge.Bottom),
            setOf(TW.Edge.Start, TW.Edge.End, TW.Edge.Top),
            setOf(TW.Edge.Start, TW.Edge.End, TW.Edge.Top, TW.Edge.Bottom))
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(direction = direction.value, justify = TW.Justify.Center),
                    content = { Box(Modifier.bg(Color.Red).autoMargins(edges[mode.value])
                        .w(5).h(5).flexItem().testTag("child")) })
            }
        }
        for (rightToLeft in listOf(false, true)) for (flow in TW.FlexDirection.entries) for (index in edges.indices) {
            compose.runOnIdle { rtl.value = rightToLeft; direction.value = flow; mode.value = index }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            val x = when (index) { 0 -> 80; 1 -> 0; 2 -> if (rightToLeft) 0 else 80; else -> 40 }
            assertEquals(x.dp, child.left - parent.left)
            assertEquals((if (index == 3) 60 else 30).dp, child.top - parent.top)
            assertEquals(20.dp, (child.right - child.left)); assertEquals(20.dp, (child.bottom - child.top))
            assertEquals(Color.Red, centerColor("child"))
        }
    }

    @Test fun autoMarginsShareOnlySpaceLeftAfterFlexingAndFreezing() {
        val mode = mutableStateOf(0)
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(20.dp).testTag("parent"),
                measurePolicy = TW.flexLayout(justify = TW.Justify.Between), content = {
                    Box(Modifier.bg(Color.Red).w(5).h(5).variant(mode.value == 2) { maxW(10) }
                        .flexItem(grow = if (mode.value == 0) 0.0 else 1.0)
                        .autoMargins(setOf(TW.Edge.Start)).testTag("red"))
                    Box(Modifier.bg(Color.Blue).flexItem(grow = if (mode.value == 2) 1.0 else 0.0).w(5).h(5)
                        .autoMargins(if (mode.value == 0) setOf(TW.Edge.Start, TW.Edge.End) else emptySet()).testTag("blue"))
                })
        }
        for (index in 0..2) {
            compose.runOnIdle { mode.value = index }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val red = compose.onNodeWithTag("red").getUnclippedBoundsInRoot()
            val blue = compose.onNodeWithTag("blue").getUnclippedBoundsInRoot()
            assertEquals((if (index == 0) 20 else 0).dp, red.left - parent.left)
            assertEquals((when (index) { 0 -> 20; 1 -> 80; else -> 40 }).dp, (red.right - red.left))
            assertEquals((when (index) { 0 -> 60; 1 -> 80; else -> 40 }).dp, blue.left - parent.left)
            assertEquals((if (index == 2) 60 else 20).dp, (blue.right - blue.left))
            assertEquals(Color.Red, centerColor("red")); assertEquals(Color.Blue, centerColor("blue"))
        }
    }

    @Test fun wrappingAllocatesMarginsWithinEachLine() {
        val reversed = mutableStateOf(false)
        compose.setContent {
            Layout(modifier = Modifier.width(50.dp).height(40.dp).testTag("parent"),
                measurePolicy = TW.flexLayout(wrap = if (reversed.value) TW.FlexWrap.WrapReverse else TW.FlexWrap.Wrap), content = {
                    repeat(3) { index -> Box(Modifier.size(20.dp).flexItem().autoMargins(setOf(TW.Edge.Start)).testTag("item$index")) }
                })
        }
        for (reverse in listOf(false, true, false)) {
            compose.runOnIdle { reversed.value = reverse }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            for (index in 0..2) {
                val child = compose.onNodeWithTag("item$index").getUnclippedBoundsInRoot()
                assertEquals((if (index == 0) 5 else 30).dp, child.left - parent.left)
                assertEquals((if ((index == 2) != reverse) 20 else 0).dp, child.top - parent.top)
            }
        }
    }

    @Test fun crossAxisAutoMarginsKeepIntrinsicSizeAndOverflowAtStart() {
        compose.setContent {
            Column {
                Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("centerParent"),
                    measurePolicy = TW.flexLayout(items = TW.Align.End), content = {
                        Box(Modifier.size(20.dp).bg(Color.Red).autoMargins(setOf(TW.Edge.Start, TW.Edge.End, TW.Edge.Top, TW.Edge.Bottom)).testTag("center"))
                    })
                Layout(modifier = Modifier.width(100.dp).height(10.dp).testTag("overflowParent"),
                    measurePolicy = TW.flexLayout(items = TW.Align.Center), content = {
                        Box(Modifier.size(20.dp).bg(Color.Blue).autoMargins(setOf(TW.Edge.Start, TW.Edge.End, TW.Edge.Top, TW.Edge.Bottom)).testTag("overflow"))
                    })
            }
        }
        for ((tag, x, y) in listOf(Triple("center", 40, 30), Triple("overflow", 40, 0))) {
            val parent = compose.onNodeWithTag("${tag}Parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals(x.dp, child.left - parent.left); assertEquals(y.dp, child.top - parent.top)
            assertEquals(20.dp, (child.right - child.left)); assertEquals(20.dp, (child.bottom - child.top))
        }
    }

    @Test fun changingMarginsAxesOrderAndThemeKeepsNativeInputState() {
        val active = mutableStateOf(false)
        val fractional = mutableStateOf(false)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            TWTheme(lengths = mapOf("gap" to if (active.value) 12f else 4f)) {
                input = rememberTextFieldState()
                Layout(modifier = Modifier.width(300.dp).height(180.dp),
                    measurePolicy = TW.flexLayout(direction = if (active.value) TW.FlexDirection.ColumnReverse else TW.FlexDirection.Row,
                        gapTheme = TW.ThemeLength("gap", 0f)), content = {
                        val sizing = if (fractional.value) Modifier.wFraction(.5f).hFraction(.5f) else Modifier.w(30).h(8)
                        BasicTextField(input, sizing.flexItem(order = if (active.value) 1 else 0)
                            .autoMargins(if (active.value) setOf(TW.Edge.Top, TW.Edge.End) else setOf(TW.Edge.Start))
                            .testTag("input"))
                        Box(Modifier.w(5).h(5).flexItem().testTag("other"))
                    })
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (fractions in listOf(false, true, false)) for (value in listOf(true, false)) {
            compose.runOnIdle { fractional.value = fractions; active.value = value }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            val field = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
            val other = compose.onNodeWithTag("other").getUnclippedBoundsInRoot()
            assertEquals((if (value) 12 else 4).dp, if (value) other.top - field.bottom else other.left - field.right)
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun basisShrinkFractionsAndMinimumSizesWorkOnBothAxes() {
        val vertical = mutableStateOf(false)
        val mode = mutableStateOf(0)
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(100.dp).testTag("parent"),
                measurePolicy = TW.flexLayout(direction = if (vertical.value) TW.FlexDirection.Column else TW.FlexDirection.Row), content = {
                    val basis = when (mode.value) {
                        0 -> TW.FlexBasis.Spacing(10.0)
                        1 -> TW.FlexBasis.Spacing(20.0)
                        2 -> TW.FlexBasis.Fraction(.25)
                        else -> TW.FlexBasis.Spacing(5.0)
                    }
                    Box(Modifier.size(5).variant(mode.value == 3) { if (vertical.value) minH(15) else minW(15) }
                        .flexItem(grow = if (mode.value == 0 || mode.value == 3) 1.0 else 0.0, basis = basis)
                        .autoMargins(if (mode.value == 2) setOf(if (vertical.value) TW.Edge.Top else TW.Edge.Start) else emptySet()).testTag("red"))
                    Box(Modifier.flexItem(grow = if (mode.value == 0 || mode.value == 3) 1.0 else 0.0,
                        shrink = if (mode.value == 1) 3.0 else 1.0, basis = basis).size(5).testTag("blue"))
                })
        }
        for (column in listOf(false, true)) for (index in 0..3) {
            compose.runOnIdle { vertical.value = column; mode.value = index }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val red = compose.onNodeWithTag("red").getUnclippedBoundsInRoot()
            val blue = compose.onNodeWithTag("blue").getUnclippedBoundsInRoot()
            val redLength = if (column) red.bottom - red.top else red.right - red.left
            val blueLength = if (column) blue.bottom - blue.top else blue.right - blue.left
            assertEquals((when (index) { 0 -> 50; 1 -> 65; 2 -> 25; else -> 60 }).dp, redLength)
            assertEquals((when (index) { 0 -> 50; 1 -> 35; 2 -> 25; else -> 40 }).dp, blueLength)
            if (index == 2) assertEquals(50.dp, if (column) red.top - parent.top else red.left - parent.left)
        }
    }

    @Test fun sizingUtilitiesKeepOuterMarginsAndThemeLengths() {
        val active = mutableStateOf(false)
        compose.setContent {
            TWTheme(lengths = mapOf("square" to if (active.value) 28f else 20f)) {
                Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(), content = {
                        Box(Modifier.testTag("child").m(1).flexItem().size(TW.ThemeLength("square", 20f)).bg(Color.Red)
                            .autoMargins(setOf(TW.Edge.Start, TW.Edge.End, TW.Edge.Top, TW.Edge.Bottom)))
                    })
            }
        }
        for (value in listOf(false, true, false)) {
            compose.runOnIdle { active.value = value }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            val length = if (value) 36 else 28
            assertEquals(length.dp, child.right - child.left)
            assertEquals(length.dp, child.bottom - child.top)
            assertEquals(((100 - length) / 2).dp, child.left - parent.left)
            assertEquals(((80 - length) / 2).dp, child.top - parent.top)
            assertEquals(Color.Red, centerColor("child"))
        }
    }

    @Test fun fractionalSizesUseTheContainerAndRecalculateWhenAxesChange() {
        val direction = mutableStateOf(TW.FlexDirection.Row)
        val rtl = mutableStateOf(false)
        val grow = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.width(100.dp).height(100.dp).testTag("parent"),
                    measurePolicy = TW.flexLayout(direction = direction.value), content = {
                        Box(Modifier.flexItem(grow = if (grow.value) 1.0 else 0.0, shrink = 0.0)
                            .wFraction(if (grow.value) .25f else .5f).hFraction(if (grow.value) .25f else .5f)
                            .bg(Color.Red).testTag("red"))
                        Box(Modifier.wFraction(if (grow.value) .25f else .5f).hFraction(if (grow.value) .25f else .5f)
                            .flexItem(grow = if (grow.value) 3.0 else 0.0, shrink = 0.0).bg(Color.Blue).testTag("blue"))
                    })
            }
        }
        for (growing in listOf(false, true, false)) for (flow in TW.FlexDirection.entries) for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { direction.value = flow; rtl.value = rightToLeft; grow.value = growing }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val red = compose.onNodeWithTag("red").getUnclippedBoundsInRoot()
            val blue = compose.onNodeWithTag("blue").getUnclippedBoundsInRoot()
            val vertical = flow == TW.FlexDirection.Column || flow == TW.FlexDirection.ColumnReverse
            assertEquals((if (growing) 38 else 50).dp, if (vertical) red.bottom - red.top else red.right - red.left)
            assertEquals((if (growing) 62 else 50).dp, if (vertical) blue.bottom - blue.top else blue.right - blue.left)
            assertEquals((if (growing) 25 else 50).dp, if (vertical) red.right - red.left else red.bottom - red.top)
            assertEquals((if (growing) 25 else 50).dp, if (vertical) blue.right - blue.left else blue.bottom - blue.top)
            if (!growing) {
                val reversed = flow == TW.FlexDirection.RowReverse || flow == TW.FlexDirection.ColumnReverse
                val offset = if (if (vertical) reversed else reversed != rightToLeft) 50 else 0
                assertEquals(offset.dp, if (vertical) red.top - parent.top else red.left - parent.left)
            }
            assertEquals(Color.Red, centerColor("red")); assertEquals(Color.Blue, centerColor("blue"))
        }
    }

    @Test fun oversizedFractionsShrinkOnceOrOverflowWhenShrinkingIsDisabled() {
        val shrink = mutableStateOf(false)
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(20.dp).testTag("parent"),
                measurePolicy = TW.flexLayout(), content = {
                    Box(Modifier.flexItem(shrink = if (shrink.value) 1.0 else 0.0)
                        .wFraction(1.5f).hFraction(1.5f).bg(Color.Red).testTag("child"))
                })
        }
        for (shrinking in listOf(false, true, false)) {
            compose.runOnIdle { shrink.value = shrinking }
            val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
            assertEquals((if (shrinking) 100 else 150).dp, child.right - child.left)
            assertEquals(30.dp, child.bottom - child.top)
            assertEquals(0.dp, child.left - parent.left)
            assertEquals(0.dp, child.top - parent.top)
            assertEquals(Color.Red, centerColor("child"))
        }
    }

    @Test fun fractionUtilitiesWorkWithoutExplicitFlexItemConfiguration() {
        compose.setContent {
            Layout(modifier = Modifier.width(100.dp).height(80.dp).testTag("parent"),
                measurePolicy = TW.flexLayout(), content = {
                    Box(Modifier.wFraction(.5f).hFraction(.5f).bg(Color.Red).testTag("red"))
                    Box(Modifier.wFraction(.5f).hFraction(.5f).bg(Color.Blue).testTag("blue"))
                })
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val red = compose.onNodeWithTag("red").getUnclippedBoundsInRoot()
        val blue = compose.onNodeWithTag("blue").getUnclippedBoundsInRoot()
        assertEquals(50.dp, red.right - red.left)
        assertEquals(40.dp, red.bottom - red.top)
        assertEquals(50.dp, blue.left - parent.left)
        assertEquals(50.dp, blue.right - blue.left)
        assertEquals(40.dp, blue.bottom - blue.top)
        assertEquals(Color.Red, centerColor("red")); assertEquals(Color.Blue, centerColor("blue"))
    }

    @Test fun fractionsOnAnUnboundedScrollAxisKeepIntrinsicHeight() {
        compose.setContent {
            Column(Modifier.width(100.dp).height(100.dp).verticalScroll(rememberScrollState())) {
                Layout(modifier = Modifier.width(100.dp).testTag("parent"), measurePolicy = TW.flexLayout(), content = {
                    Box(Modifier.height(20.dp).wFraction(.5f).hFraction(.5f).bg(Color.Red).testTag("child"))
                })
            }
        }
        val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
        val child = compose.onNodeWithTag("child").getUnclippedBoundsInRoot()
        assertEquals(50.dp, child.right - child.left)
        assertEquals(20.dp, child.bottom - child.top)
        assertEquals(20.dp, parent.bottom - parent.top)
        assertEquals(Color.Red, centerColor("child"))
    }

    private fun centerColor(tag: String): Color {
        val center = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow.center
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try { view.draw(Canvas(bitmap)); Color(bitmap.getPixel(center.x.roundToInt(), center.y.roundToInt())) }
            finally { bitmap.recycle() }
        }
    }
    @Test fun fullSizesUsePercentageBasesAndShrinkProportionally() {
        val direction = mutableStateOf(TW.FlexDirection.Row)
        compose.setContent {
            Layout(modifier = Modifier.width(120.dp).height(120.dp),
                measurePolicy = TW.flexLayout(direction = direction.value), content = {
                    Box(Modifier.wFull().hFull().testTag("full"))
                    Box(Modifier.wFraction(.5f).hFraction(.5f).testTag("half"))
                })
        }
        for (flow in TW.FlexDirection.entries) {
            compose.runOnIdle { direction.value = flow }
            val full = compose.onNodeWithTag("full").getUnclippedBoundsInRoot()
            val half = compose.onNodeWithTag("half").getUnclippedBoundsInRoot()
            val row = flow == TW.FlexDirection.Row || flow == TW.FlexDirection.RowReverse
            assertEquals(80.dp, if (row) full.right - full.left else full.bottom - full.top)
            assertEquals(40.dp, if (row) half.right - half.left else half.bottom - half.top)
            assertEquals(120.dp, if (row) full.bottom - full.top else full.right - full.left)
            assertEquals(60.dp, if (row) half.bottom - half.top else half.right - half.left)
        }
    }

}
