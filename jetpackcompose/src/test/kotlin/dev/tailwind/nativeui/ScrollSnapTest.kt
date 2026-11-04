package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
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
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import kotlin.math.abs

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class ScrollSnapTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun snapPaddingChoosesNearestReachablePositionAtContentEdges() {
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        val strictness = mutableStateOf(TW.SnapStrictness.Mandatory)
        val grid = mutableStateOf(false)
        lateinit var state: LazyListState
        lateinit var gridState: androidx.compose.foundation.lazy.grid.LazyGridState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(1f)) {
                state = rememberLazyListState()
                gridState = androidx.compose.foundation.lazy.grid.rememberLazyGridState()
                scope = rememberCoroutineScope()
                val padding = TW.scrollPadding(top = 3, bottom = 6)
                behavior = if (grid.value) TW.snap(gridState, alignment.value, padding = padding, strictness = strictness.value)
                    else TW.snap(state, alignment.value, padding = padding, strictness = strictness.value)
                if (grid.value) {
                    androidx.compose.foundation.lazy.grid.LazyVerticalGrid(androidx.compose.foundation.lazy.grid.GridCells.Fixed(2),
                        Modifier.size(120.dp, 100.dp), state = gridState, flingBehavior = behavior) {
                        items(40) { BasicText("Item $it", Modifier.height(40.dp)) }
                    }
                } else {
                    LazyColumn(Modifier.size(120.dp, 100.dp), state = state, flingBehavior = behavior) {
                        items(20) { BasicText("Item $it", Modifier.height(40.dp)) }
                    }
                }
            }
        }
        for (useGrid in listOf(false, true)) for (anchor in TW.SnapAlign.entries)
            for (mode in TW.SnapStrictness.entries) for (end in listOf(false, true)) {
            compose.runOnIdle { grid.value = useGrid; alignment.value = anchor; strictness.value = mode }
            compose.runOnIdle {
                scope.launch {
                    if (useGrid) {
                        gridState.scrollToItem(if (end) 34 else 0, if (end) 15 else 5)
                        gridState.scroll { with(behavior) { performFling(0f) } }
                    } else {
                        state.scrollToItem(if (end) 17 else 0, if (end) 15 else 5)
                        state.scroll { with(behavior) { performFling(0f) } }
                    }
                }
            }
            compose.waitForIdle()
            compose.runOnIdle {
                val expected = if (end) { if (anchor == TW.SnapAlign.Center) 696 else 700 }
                    else if (anchor == TW.SnapAlign.End) 4 else 0
                val actual = if (useGrid) gridState.firstVisibleItemIndex / 2 * 40 + gridState.firstVisibleItemScrollOffset
                    else state.firstVisibleItemIndex * 40 + state.firstVisibleItemScrollOffset
                assertEquals("grid=$useGrid $anchor $mode end=$end", expected, actual)
            }
        }
    }

    @Test fun proximityOnlySnapsNearbyNaturalRestingPositionsAndKeepsInput() {
        val strictness = mutableStateOf(TW.SnapStrictness.Proximity)
        val grid = mutableStateOf(false)
        val variable = mutableStateOf(false)
        lateinit var state: LazyListState
        lateinit var gridState: androidx.compose.foundation.lazy.grid.LazyGridState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        var density = 1f
        compose.setContent {
            state = rememberLazyListState()
            gridState = androidx.compose.foundation.lazy.grid.rememberLazyGridState()
            input = androidx.compose.foundation.text.input.rememberTextFieldState("Kept")
            density = androidx.compose.ui.platform.LocalDensity.current.density
            behavior = if (grid.value) TW.snap(gridState, strictness = strictness.value)
                else TW.snap(state, strictness = strictness.value)
            scope = rememberCoroutineScope()
            androidx.compose.foundation.layout.Column {
                if (grid.value) {
                    androidx.compose.foundation.lazy.grid.LazyVerticalGrid(
                        androidx.compose.foundation.lazy.grid.GridCells.Fixed(2),
                        Modifier.size(120.dp, 100.dp), state = gridState, flingBehavior = behavior) {
                        items(40) { BasicText("Item $it", Modifier.height((if (variable.value && (it / 2) % 2 == 1) 100 else 80).dp)) }
                    }
                } else {
                    LazyColumn(Modifier.size(120.dp, 100.dp), state = state, flingBehavior = behavior) {
                        items(20) { BasicText("Item $it", Modifier.height((if (variable.value && it % 2 == 1) 100 else 80).dp)) }
                    }
                }
                androidx.compose.foundation.text.BasicTextField(input, Modifier.testTag("proximityInput"))
            }
        }
        compose.onNodeWithTag("proximityInput").performClick()
            .performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (mixed in listOf(false, true)) for (useGrid in listOf(false, true))
            for (mode in TW.SnapStrictness.entries) for (offset in listOf(10, 40)) {
            compose.runOnIdle {
                variable.value = mixed
                grid.value = useGrid
                strictness.value = mode
            }
            compose.runOnIdle {
                scope.launch {
                    if (useGrid) {
                        gridState.scrollToItem(6, (offset*density).toInt())
                        gridState.scroll { with(behavior) { performFling(0f) } }
                    } else {
                        state.scrollToItem(3, (offset*density).toInt())
                        state.scroll { with(behavior) { performFling(0f) } }
                    }
                }
            }
            compose.waitForIdle()
            compose.runOnIdle {
                if (mode == TW.SnapStrictness.Proximity && offset == 40) {
                    assertEquals(if (useGrid) 6 else 3, if (useGrid) gridState.firstVisibleItemIndex else state.firstVisibleItemIndex)
                    assertEquals((40*density).toInt(), if (useGrid) gridState.firstVisibleItemScrollOffset else state.firstVisibleItemScrollOffset)
                } else assertEquals(0, if (useGrid) gridState.firstVisibleItemScrollOffset else state.firstVisibleItemScrollOffset)
                assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection)
            }
            compose.onNodeWithTag("proximityInput").assertIsFocused().assertTextEquals("Kept")
        }
        compose.onNodeWithTag("proximityInput").performTextInput("XX")
        compose.onNodeWithTag("proximityInput").assertTextEquals("KXXt")
    }

    @Test fun nativeLazyListSnapsToEachItemAnchorAndCanBeDisabled() {
        val padded = mutableStateOf(false)
        val contentPadded = mutableStateOf(false)
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        val enabled = mutableStateOf(true)
        val reverse = mutableStateOf(false)
        lateinit var state: LazyListState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        compose.setContent {
            state = rememberLazyListState()
            behavior = TW.snap(state, alignment.value, enabled.value,
                padding = if (padded.value) TW.scrollPadding(top = 3, bottom = 6) else TW.scrollPadding())
            scope = rememberCoroutineScope()
            LazyColumn(Modifier.size(120.dp, 100.dp).testTag("viewport"), state = state, flingBehavior = behavior, reverseLayout = reverse.value,
                contentPadding = if (contentPadded.value) PaddingValues(top = 7.dp, bottom = 11.dp) else PaddingValues(0.dp)) {
                items(30) { BasicText("Item $it", Modifier.height(40.dp).testTag("item$it")) }
            }
        }
        for (withContentPadding in listOf(false, true)) for (withPadding in listOf(false, true)) for (reverseLayout in listOf(false, true)) for (value in TW.SnapAlign.entries) {
            compose.runOnIdle {
                alignment.value = value
                reverse.value = reverseLayout
                padded.value = withPadding; contentPadded.value = withContentPadding
            }
            compose.runOnIdle {
                scope.launch {
                    state.scrollToItem(3, 13)
                    state.scroll { with(behavior) { performFling(0f) } }
                }
            }
            compose.waitForIdle()
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val top = viewport.top + if (withPadding) 12.dp else 0.dp
            val bottom = viewport.bottom - if (withPadding) 24.dp else 0.dp
            val target = when (value) {
                TW.SnapAlign.Start -> top
                TW.SnapAlign.Center -> (top + bottom) / 2
                TW.SnapAlign.End -> bottom
            }
            val indices = compose.runOnIdle { state.layoutInfo.visibleItemsInfo.map { it.index } }
            val coordinates = indices.map { index ->
                val item = compose.onNodeWithTag("item$index").getUnclippedBoundsInRoot()
                when (value) {
                    TW.SnapAlign.Start -> item.top
                    TW.SnapAlign.Center -> (item.top + item.bottom) / 2
                    TW.SnapAlign.End -> item.bottom
                }
            }
            assertTrue("$value reverse=$reverseLayout contentPadding=$withContentPadding snapPadding=$withPadding: $coordinates vs $target", coordinates.any { abs((it - target).value) <= 1 })
        }

        compose.runOnIdle { enabled.value = false }
        compose.runOnIdle {
            scope.launch {
                state.scrollToItem(3, 13)
                state.scroll { with(behavior) { performFling(0f) } }
            }
        }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals(13, state.firstVisibleItemScrollOffset) }
    }
    @Test fun horizontalSnapAnchorsRespectRTLAndReverseLayout() {
        val padded = mutableStateOf(false)
        val contentPadded = mutableStateOf(false)
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        val rtl = mutableStateOf(false)
        val reverse = mutableStateOf(false)
        lateinit var state: LazyListState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                state = rememberLazyListState()
                behavior = TW.snap(state, alignment.value, padding = if (padded.value) TW.scrollPadding(start = 3, end = 6) else TW.scrollPadding())
                scope = rememberCoroutineScope()
                androidx.compose.foundation.lazy.LazyRow(Modifier.size(100.dp, 60.dp).testTag("viewport"),
                    state = state, flingBehavior = behavior, reverseLayout = reverse.value,
                    contentPadding = if (contentPadded.value) PaddingValues(start = 7.dp, end = 11.dp) else PaddingValues(0.dp)) {
                    items(30) { BasicText("Item $it", Modifier.size(40.dp, 60.dp).testTag("item$it")) }
                }
            }
        }
        for (withContentPadding in listOf(false, true)) for (withPadding in listOf(false, true)) for (rightToLeft in listOf(false, true)) for (reverseLayout in listOf(false, true)) for (value in TW.SnapAlign.entries) {
            compose.runOnIdle { rtl.value = rightToLeft; reverse.value = reverseLayout; alignment.value = value; padded.value = withPadding; contentPadded.value = withContentPadding }
            compose.runOnIdle {
                scope.launch {
                    state.scrollToItem(3, 13)
                    state.scroll { with(behavior) { performFling(0f) } }
                }
            }
            compose.waitForIdle()
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val before = if (withPadding) 12.dp else 0.dp
            val after = if (withPadding) 24.dp else 0.dp
            val start = if (rightToLeft) viewport.right - before else viewport.left + before
            val end = if (rightToLeft) viewport.left + after else viewport.right - after
            val target = when (value) {
                TW.SnapAlign.Start -> start
                TW.SnapAlign.Center -> (start + end) / 2
                TW.SnapAlign.End -> end
            }
            val indices = compose.runOnIdle { state.layoutInfo.visibleItemsInfo.map { it.index } }
            val coordinates = indices.map { index ->
                val item = compose.onNodeWithTag("item$index").getUnclippedBoundsInRoot()
                when (value) {
                    TW.SnapAlign.Start -> if (rightToLeft) item.right else item.left
                    TW.SnapAlign.Center -> (item.left + item.right) / 2
                    TW.SnapAlign.End -> if (rightToLeft) item.left else item.right
                }
            }
            assertTrue("$value RTL=$rightToLeft reverse=$reverseLayout contentPadding=$withContentPadding snapPadding=$withPadding: $coordinates vs $target",
                coordinates.any { abs((it - target).value) <= 1 })
        }
    }

    @Test fun snapConfigurationChangesPreserveNativeInputFocusAndSelection() {
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        val enabled = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = androidx.compose.foundation.text.input.rememberTextFieldState()
            val state = rememberLazyListState()
            LazyColumn(Modifier.size(200.dp, 100.dp), state = state, flingBehavior = TW.snap(state, alignment.value, enabled.value, padding = PaddingValues(if (enabled.value) 8.dp else 16.dp))) {
                item(key = "input") {
                    androidx.compose.foundation.text.BasicTextField(input, Modifier.height(40.dp).testTag("input"))
                }
                items(20) { BasicText("Item $it", Modifier.height(40.dp)) }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(androidx.compose.ui.text.TextRange(1, 3))
        for (value in TW.SnapAlign.entries) for (active in listOf(false, true)) {
            compose.runOnIdle { alignment.value = value; enabled.value = active }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(androidx.compose.ui.text.TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

}
