package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyHorizontalGrid
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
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
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.math.abs

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class ScrollMarginTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun changingAndRemovingMarginResnapsTheSameNativeTarget() {
        val margin = mutableStateOf(3)
        lateinit var state: LazyListState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                state = rememberLazyListState()
                behavior = TW.snap(state)
                scope = rememberCoroutineScope()
                LazyColumn(Modifier.size(100.dp).testTag("viewport").snapTargetLayout(behavior),
                    state = state, flingBehavior = behavior) {
                    items(30) { BasicText("$it", Modifier.size(40.dp).testTag("item$it")
                        .snapTarget(TW.scrollMargin(top = if (it == 6) margin.value else 0))) }
                }
            }
        }
        compose.runOnIdle { scope.launch {
            state.scrollToItem(6, 13)
            state.scroll { with(behavior) { performFling(0f) } }
        } }
        compose.waitForIdle()
        val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
        val selected = compose.runOnIdle { state.layoutInfo.visibleItemsInfo.map { it.index } }.minBy {
            abs((compose.onNodeWithTag("item$it").getUnclippedBoundsInRoot().top - viewport.top - 12.dp).value)
        }
        assertEquals(6, selected)
        for (value in listOf(3, 5, -2, 0)) {
            compose.runOnIdle { margin.value = value }
            compose.waitForIdle()
            val item = compose.onNodeWithTag("item$selected").getUnclippedBoundsInRoot()
            assertEquals("margin=$value target=$selected", (value * 4).toFloat(), (item.top - viewport.top).value, 1f)
            assertEquals(40f, (item.bottom - item.top).value, 0.01f)
        }
    }

    @Test fun targetLogicalMarginsUseTheTargetsDirectionRatherThanTheScrollersDirection() {
        val childRTL = mutableStateOf(false)
        lateinit var state: LazyListState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides LayoutDirection.Ltr) {
                state = rememberLazyListState()
                behavior = TW.snap(state)
                scope = rememberCoroutineScope()
                LazyRow(Modifier.size(100.dp).testTag("viewport").snapTargetLayout(behavior), state = state,
                    flingBehavior = behavior) {
                    items(30) { index ->
                        CompositionLocalProvider(LocalLayoutDirection provides if (childRTL.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                            BasicText("$index", Modifier.size(40.dp).testTag("item$index")
                                .snapTarget(TW.scrollMargin(start = 3, end = 1)))
                        }
                    }
                }
            }
        }
        compose.runOnIdle { scope.launch {
            state.scrollToItem(6, 13)
            state.scroll { with(behavior) { performFling(0f) } }
        } }
        compose.waitForIdle()
        val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
        val selected = compose.runOnIdle { state.layoutInfo.visibleItemsInfo.map { it.index } }.minBy {
            abs((compose.onNodeWithTag("item$it").getUnclippedBoundsInRoot().left - viewport.left - 12.dp).value)
        }
        for (rightToLeft in listOf(false, true, false)) {
            compose.runOnIdle { childRTL.value = rightToLeft }
            compose.waitForIdle()
            val item = compose.onNodeWithTag("item$selected").getUnclippedBoundsInRoot()
            assertEquals("childRTL=$rightToLeft", if (rightToLeft) 4f else 12f, (item.left - viewport.left).value, 1f)
            assertEquals(40f, (item.right - item.left).value, 0.01f)
        }
    }

    @Test fun signedMarginsChangeTheActualNativeSnapAreaWithoutChangingLayoutOrInput() {
        val horizontal = mutableStateOf(false)
        val grid = mutableStateOf(false)
        val reverse = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        val margin = mutableStateOf(3)
        lateinit var state: LazyListState
        lateinit var gridState: LazyGridState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        lateinit var input: TextFieldState
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                state = rememberLazyListState()
                gridState = rememberLazyGridState()
                scope = rememberCoroutineScope()
                input = rememberTextFieldState("Kept")
                behavior = if (grid.value) TW.snap(gridState, alignment.value) else TW.snap(state, alignment.value)
                val viewport = Modifier.size(100.dp).testTag("viewport").snapTargetLayout(behavior)
                val outsets = TW.scrollMargin(top = margin.value, start = margin.value, end = 1, bottom = 1)
                Column {
                    if (grid.value) {
                        if (horizontal.value) LazyHorizontalGrid(GridCells.Fixed(2), viewport, state = gridState,
                            reverseLayout = reverse.value, flingBehavior = behavior) {
                            items(60) { BasicText("$it", Modifier.size(40.dp).testTag("item$it").snapTarget(outsets)) }
                        } else LazyVerticalGrid(GridCells.Fixed(2), viewport, state = gridState,
                            reverseLayout = reverse.value, flingBehavior = behavior) {
                            items(60) { BasicText("$it", Modifier.size(40.dp).testTag("item$it").snapTarget(outsets)) }
                        }
                    } else if (horizontal.value) LazyRow(viewport, state = state, reverseLayout = reverse.value,
                        flingBehavior = behavior) {
                        items(30) { BasicText("$it", Modifier.size(40.dp).testTag("item$it").snapTarget(outsets)) }
                    } else LazyColumn(viewport, state = state, reverseLayout = reverse.value,
                        flingBehavior = behavior) {
                        items(30) { BasicText("$it", Modifier.size(40.dp).testTag("item$it").snapTarget(outsets)) }
                    }
                    BasicTextField(input, Modifier.testTag("input"))
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        for (h in listOf(false, true)) for (g in listOf(false, true))
            for (r in listOf(false, true)) for (rightToLeft in listOf(false, true))
                for (m in listOf(3, -2)) for (a in TW.SnapAlign.entries) {
            compose.runOnIdle {
                horizontal.value = h; grid.value = g; reverse.value = r; rtl.value = rightToLeft
                margin.value = m; alignment.value = a
            }
            compose.runOnIdle {
                scope.launch {
                    if (g) {
                        gridState.scrollToItem(12, 13)
                        gridState.scroll { with(behavior) { performFling(0f) } }
                    } else {
                        state.scrollToItem(6, 13)
                        state.scroll { with(behavior) { performFling(0f) } }
                    }
                }
            }
            compose.waitForIdle()
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val target = when (a) {
                TW.SnapAlign.Start -> if (h) { if (rightToLeft) viewport.right else viewport.left } else viewport.top
                TW.SnapAlign.Center -> if (h) (viewport.left + viewport.right) / 2 else (viewport.top + viewport.bottom) / 2
                TW.SnapAlign.End -> if (h) { if (rightToLeft) viewport.left else viewport.right } else viewport.bottom
            }
            val indices = compose.runOnIdle {
                if (g) gridState.layoutInfo.visibleItemsInfo.map { it.index } else state.layoutInfo.visibleItemsInfo.map { it.index }
            }
            val anchors = indices.map { index ->
                val item = compose.onNodeWithTag("item$index").getUnclippedBoundsInRoot()
                if (h) assertEquals(40f, (item.right - item.left).value, 0.01f) else assertEquals(40f, (item.bottom - item.top).value, 0.01f)
                val start = if (h) { if (rightToLeft) item.right + (m * 4).dp else item.left - (m * 4).dp } else item.top - (m * 4).dp
                val end = if (h) { if (rightToLeft) item.left - 4.dp else item.right + 4.dp } else item.bottom + 4.dp
                when (a) { TW.SnapAlign.Start -> start; TW.SnapAlign.Center -> (start + end) / 2; TW.SnapAlign.End -> end }
            }
            assertTrue("h=$h grid=$g reverse=$r RTL=$rightToLeft margin=$m $a: $anchors target=$target",
                anchors.any { abs((it - target).value) <= 1 })
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
}
