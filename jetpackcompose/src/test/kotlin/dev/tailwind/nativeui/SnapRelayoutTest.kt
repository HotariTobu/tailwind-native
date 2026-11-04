package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.LazyHorizontalGrid
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.text.TextRange
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class SnapRelayoutTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativePinKeepsASnapItemAliveAndTracksItsKeyAfterInsertion() {
        val prefix = mutableStateOf(240)
        val inserted = mutableStateOf(false)
        var viewport: androidx.compose.ui.layout.LayoutCoordinates? = null
        var target: androidx.compose.ui.layout.LayoutCoordinates? = null
        var pinnedItem: androidx.compose.foundation.lazy.layout.LazyLayoutPinnedItemList.PinnedItem? = null
        var disposed = false
        lateinit var list: LazyListState
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                list = rememberLazyListState()
                scope = rememberCoroutineScope()
                LazyColumn(Modifier.size(200.dp, 100.dp).then(
                    Modifier.onGloballyPositioned { viewport = it }), state = list) {
                    item(key = "prefix") { BasicText("Before", Modifier.height(prefix.value.dp)) }
                    if (inserted.value) item(key = "inserted") { BasicText("Inserted", Modifier.height(40.dp)) }
                    item(key = "target") {
                        val container = androidx.compose.ui.layout.LocalPinnableContainer.current
                        pinnedItem = container as? androidx.compose.foundation.lazy.layout.LazyLayoutPinnedItemList.PinnedItem
                        androidx.compose.runtime.DisposableEffect(container) {
                            val handle = container?.pin()
                            onDispose { handle?.release(); disposed = true }
                        }
                        BasicText("Target", Modifier.height(80.dp).onGloballyPositioned { target = it })
                    }
                    items(20) { BasicText("Item $it", Modifier.height(80.dp)) }
                }
            }
        }
        compose.runOnIdle { scope.launch { list.scrollToItem(1, -10) } }
        compose.waitForIdle()
        compose.runOnIdle {
            assertNotNull(pinnedItem)
            assertEquals("target", pinnedItem?.key)
            assertEquals(1, pinnedItem?.index)
            assertEquals(10f, viewport!!.localPositionOf(target!!, androidx.compose.ui.geometry.Offset.Zero).y, 0.01f)
            prefix.value = 400
        }
        compose.waitForIdle()
        compose.runOnIdle {
            assertEquals(false, disposed)
            assertEquals(170f, viewport!!.localPositionOf(target!!, androidx.compose.ui.geometry.Offset.Zero).y, 0.01f)
            inserted.value = true
        }
        compose.waitForIdle()
        compose.runOnIdle {
            assertEquals(false, disposed)
            assertEquals("target", pinnedItem?.key)
            assertEquals(2, pinnedItem?.index)
            scope.launch { list.scrollToItem(pinnedItem!!.index, -10) }
        }
        compose.waitForIdle()
        compose.runOnIdle {
            assertEquals(false, disposed)
            assertEquals(10f, viewport!!.localPositionOf(target!!, androidx.compose.ui.geometry.Offset.Zero).y, 0.01f)
        }
    }

    @Test fun layoutChangesKeepTheSameSnappedItem() {
        val prefix = mutableStateOf(240)
        val inserted = mutableStateOf(false)
        val grid = mutableStateOf(false)
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        val strictness = mutableStateOf(TW.SnapStrictness.Mandatory)
        lateinit var list: LazyListState
        lateinit var cells: LazyGridState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        val focus = androidx.compose.ui.focus.FocusRequester()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                list = rememberLazyListState()
                cells = rememberLazyGridState()
                scope = rememberCoroutineScope()
                input = androidx.compose.foundation.text.input.rememberTextFieldState("Kept")
                behavior = if (grid.value) TW.snap(cells, alignment.value, strictness = strictness.value)
                    else TW.snap(list, alignment.value, strictness = strictness.value)
                if (grid.value) {
                    LazyVerticalGrid(GridCells.Fixed(2), Modifier.size(200.dp, 100.dp).snapTargetLayout(behavior),
                        state = cells, flingBehavior = behavior) {
                        item(key = "prefix", span = { GridItemSpan(maxLineSpan) }) {
                            BasicText("Before", Modifier.height(prefix.value.dp))
                        }
                        if (inserted.value) item(key = "inserted", span = { GridItemSpan(maxLineSpan) }) {
                            BasicText("Inserted", Modifier.height(40.dp))
                        }
                        item(key = "target", span = { GridItemSpan(maxLineSpan) }) {
                            androidx.compose.foundation.text.BasicTextField(input, Modifier.height(80.dp).focusRequester(focus).snapTarget().testTag("input"))
                        }
                        items(20) { BasicText("Item $it", Modifier.height(80.dp)) }
                    }
                } else {
                    LazyColumn(Modifier.size(200.dp, 100.dp).snapTargetLayout(behavior), state = list, flingBehavior = behavior) {
                        item(key = "prefix") { BasicText("Before", Modifier.height(prefix.value.dp)) }
                        if (inserted.value) item(key = "inserted") { BasicText("Inserted", Modifier.height(40.dp)) }
                        item(key = "target") {
                            androidx.compose.foundation.text.BasicTextField(input, Modifier.height(80.dp).focusRequester(focus).snapTarget().testTag("input"))
                        }
                        items(20) { BasicText("Item $it", Modifier.height(80.dp)) }
                    }
                }
            }
        }
        for (useGrid in listOf(false, true)) for (anchor in TW.SnapAlign.entries)
            for (mode in TW.SnapStrictness.entries) {
                compose.runOnIdle {
                    prefix.value = 240; inserted.value = false; grid.value = useGrid
                    alignment.value = anchor; strictness.value = mode
                }
                compose.runOnIdle {
                    scope.launch {
                        if (useGrid) {
                            cells.scrollToItem(1)
                            cells.scroll { with(behavior) { performFling(0f) } }
                        } else {
                            list.scrollToItem(1)
                            list.scroll { with(behavior) { performFling(0f) } }
                        }
                    }
                }
                compose.waitForIdle()
                val expected = when (anchor) {
                    TW.SnapAlign.Start -> 0
                    TW.SnapAlign.Center -> 10
                    TW.SnapAlign.End -> 20
                }
                fun targetOffset(): Int? = if (useGrid)
                    cells.layoutInfo.visibleItemsInfo.firstOrNull { it.key == "target" }?.offset?.y
                else list.layoutInfo.visibleItemsInfo.firstOrNull { it.key == "target" }?.offset
                compose.runOnIdle { assertEquals(expected, targetOffset()) }
                compose.runOnIdle { focus.requestFocus() }
                compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
                compose.runOnIdle { prefix.value = 400 }
                compose.waitForIdle()
                compose.runOnIdle {
                    assertNotNull("$useGrid $anchor $mode: snapped item left the viewport", targetOffset())
                    assertEquals("$useGrid $anchor $mode: keep the same snap anchor", expected, targetOffset())
                    assertEquals(TextRange(1, 3), input.selection)
                    inserted.value = true
                }
                compose.waitForIdle()
                compose.runOnIdle {
                    assertNotNull("$useGrid $anchor $mode: snapped key was lost after insertion", targetOffset())
                    assertEquals("$useGrid $anchor $mode: follow the key at its new index", expected, targetOffset())
                    assertEquals(TextRange(1, 3), input.selection)
                }
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
                compose.runOnIdle {
                    scope.launch { if (useGrid) cells.scrollToItem(5) else list.scrollToItem(5) }
                }
                compose.waitForIdle()
                compose.runOnIdle {
                    assertEquals("$useGrid $anchor $mode: allow a new native scroll request", 5,
                        if (useGrid) cells.firstVisibleItemIndex else list.firstVisibleItemIndex)
                }
            }
        compose.runOnIdle {
            scope.launch {
                cells.scrollToItem(2)
                cells.scroll { with(behavior) { performFling(0f) } }
            }
        }
        compose.waitForIdle()
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("KXXt")
    }
    @Test fun horizontalLayoutChangesKeepTheSameSnappedItemInRTL() {
        val prefix = mutableStateOf(240)
        val targetWidth = mutableStateOf(80)
        val inserted = mutableStateOf(false)
        val grid = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val reverse = mutableStateOf(false)
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        val strictness = mutableStateOf(TW.SnapStrictness.Mandatory)
        lateinit var list: LazyListState
        lateinit var cells: LazyGridState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        var viewport: androidx.compose.ui.layout.LayoutCoordinates? = null
        var target: androidx.compose.ui.layout.LayoutCoordinates? = null
        val focus = androidx.compose.ui.focus.FocusRequester()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                list = rememberLazyListState()
                cells = rememberLazyGridState()
                scope = rememberCoroutineScope()
                input = androidx.compose.foundation.text.input.rememberTextFieldState("Kept")
                behavior = if (grid.value) TW.snap(cells, alignment.value, strictness = strictness.value)
                    else TW.snap(list, alignment.value, strictness = strictness.value)
                if (grid.value) {
                    LazyHorizontalGrid(GridCells.Fixed(2), Modifier.size(100.dp, 200.dp).snapTargetLayout(behavior).onGloballyPositioned { viewport = it },
                        state = cells, reverseLayout = reverse.value, flingBehavior = behavior) {
                        item(key = "prefix", span = { GridItemSpan(maxLineSpan) }) {
                            BasicText("Before", Modifier.width(prefix.value.dp))
                        }
                        if (inserted.value) item(key = "inserted", span = { GridItemSpan(maxLineSpan) }) {
                            BasicText("Inserted", Modifier.width(40.dp))
                        }
                        item(key = "target", span = { GridItemSpan(maxLineSpan) }) {
                            androidx.compose.foundation.text.BasicTextField(input, Modifier.width(targetWidth.value.dp).focusRequester(focus).snapTarget().onGloballyPositioned { target = it }.testTag("input"))
                        }
                        items(20) { BasicText("Item $it", Modifier.width(80.dp)) }
                    }
                } else {
                    LazyRow(Modifier.size(100.dp, 200.dp).snapTargetLayout(behavior).onGloballyPositioned { viewport = it }, state = list, reverseLayout = reverse.value, flingBehavior = behavior) {
                        item(key = "prefix") { BasicText("Before", Modifier.width(prefix.value.dp)) }
                        if (inserted.value) item(key = "inserted") { BasicText("Inserted", Modifier.width(40.dp)) }
                        item(key = "target") {
                            androidx.compose.foundation.text.BasicTextField(input, Modifier.width(targetWidth.value.dp).focusRequester(focus).snapTarget().onGloballyPositioned { target = it }.testTag("input"))
                        }
                        items(20) { BasicText("Item $it", Modifier.width(80.dp)) }
                    }
                }
            }
        }
        for (reversed in listOf(false, true)) for (rightToLeft in listOf(false, true)) for (useGrid in listOf(false, true)) for (anchor in TW.SnapAlign.entries)
            for (mode in TW.SnapStrictness.entries) {
                compose.runOnIdle {
                    prefix.value = 240; targetWidth.value = 80; inserted.value = false; grid.value = useGrid; rtl.value = rightToLeft
                    alignment.value = anchor; strictness.value = mode; reverse.value = reversed
                }
                compose.runOnIdle {
                    scope.launch {
                        if (useGrid) {
                            cells.scrollToItem(1)
                            cells.scroll { with(behavior) { performFling(0f) } }
                        } else {
                            list.scrollToItem(1)
                            list.scroll { with(behavior) { performFling(0f) } }
                        }
                    }
                }
                compose.waitForIdle()
                val expected = when (anchor) {
                    TW.SnapAlign.Start -> 0
                    TW.SnapAlign.Center -> 10
                    TW.SnapAlign.End -> 20
                }
                val nativeExpected = if (reversed) 20 - expected else expected
                fun targetOffset(): Int? = if (useGrid)
                    cells.layoutInfo.visibleItemsInfo.firstOrNull { it.key == "target" }?.offset?.x
                else list.layoutInfo.visibleItemsInfo.firstOrNull { it.key == "target" }?.offset
                fun assertPhysicalAnchor() {
                    val physical = viewport!!.localPositionOf(target!!, androidx.compose.ui.geometry.Offset.Zero).x
                    assertEquals("$useGrid $rightToLeft $anchor $mode: physical anchor",
                        (if (rightToLeft xor reversed) 20 - nativeExpected else nativeExpected).toFloat(), physical, 0.01f)
                }
                compose.runOnIdle { assertEquals(nativeExpected, targetOffset()); assertPhysicalAnchor() }
                compose.runOnIdle { focus.requestFocus() }
                compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
                compose.runOnIdle { prefix.value = 400 }
                compose.waitForIdle()
                compose.runOnIdle {
                    assertNotNull("$useGrid $anchor $mode: snapped item left the viewport", targetOffset())
                    assertEquals("$useGrid $anchor $mode: keep the same snap anchor", nativeExpected, targetOffset())
                    assertPhysicalAnchor()
                    assertEquals(TextRange(1, 3), input.selection)
                    inserted.value = true
                }
                compose.waitForIdle()
                compose.runOnIdle {
                    assertNotNull("$useGrid $anchor $mode: snapped key was lost after insertion", targetOffset())
                    assertEquals("$useGrid $anchor $mode: follow the key at its new index", nativeExpected, targetOffset())
                    assertPhysicalAnchor()
                    assertEquals(TextRange(1, 3), input.selection)
                }
                compose.runOnIdle { targetWidth.value = 60 }
                compose.waitForIdle()
                compose.runOnIdle {
                    val resized = when (anchor) {
                        TW.SnapAlign.Start -> 0
                        TW.SnapAlign.Center -> 20
                        TW.SnapAlign.End -> 40
                    }
                    assertEquals("resized $useGrid $rightToLeft $reversed $anchor $mode",
                        if (reversed) 40 - resized else resized, targetOffset())
                    assertEquals((if (rightToLeft) 40 - resized else resized).toFloat(),
                        viewport!!.localPositionOf(target!!, androidx.compose.ui.geometry.Offset.Zero).x, 0.01f)
                    assertEquals(TextRange(1, 3), input.selection)
                }
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
                compose.runOnIdle {
                    scope.launch { if (useGrid) cells.scrollToItem(5) else list.scrollToItem(5) }
                }
                compose.waitForIdle()
                compose.runOnIdle {
                    assertEquals("$useGrid $anchor $mode: allow a new native scroll request", 5,
                        if (useGrid) cells.firstVisibleItemIndex else list.firstVisibleItemIndex)
                }
            }
        compose.runOnIdle {
            scope.launch {
                cells.scrollToItem(2)
                cells.scroll { with(behavior) { performFling(0f) } }
            }
        }
        compose.waitForIdle()
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("KXXt")
    }
}
