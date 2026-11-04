package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyGridScope
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyHorizontalGrid
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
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
class GridScrollSnapTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeGridSnapsAcrossAxesDirectionAndReverseLayout() {
        val padded = mutableStateOf(false)
        val contentPadded = mutableStateOf(false)
        val horizontal = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val reverse = mutableStateOf(false)
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        val enabled = mutableStateOf(true)
        lateinit var state: LazyGridState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                state = rememberLazyGridState()
                behavior = TW.snap(state, alignment.value, enabled.value, padding = if (padded.value)
                    PaddingValues(start = 12.dp, top = 8.dp, end = 24.dp, bottom = 20.dp) else PaddingValues(0.dp))
                scope = rememberCoroutineScope()
                val content: LazyGridScope.() -> Unit = {
                    items(40) { BasicText("Item $it", Modifier.size(40.dp).testTag("item$it")) }
                }
                if (horizontal.value) {
                    LazyHorizontalGrid(GridCells.Fixed(2), Modifier.size(100.dp, 120.dp).testTag("viewport"),
                        state = state, reverseLayout = reverse.value, flingBehavior = behavior,
                        contentPadding = if (contentPadded.value) PaddingValues(start = 7.dp, top = 9.dp, end = 11.dp, bottom = 13.dp) else PaddingValues(0.dp), content = content)
                } else {
                    LazyVerticalGrid(GridCells.Fixed(2), Modifier.size(120.dp, 100.dp).testTag("viewport"),
                        state = state, reverseLayout = reverse.value, flingBehavior = behavior,
                        contentPadding = if (contentPadded.value) PaddingValues(start = 7.dp, top = 9.dp, end = 11.dp, bottom = 13.dp) else PaddingValues(0.dp), content = content)
                }
            }
        }
        for (withContentPadding in listOf(false, true)) for (withPadding in listOf(false, true)) for (isHorizontal in listOf(false, true)) for (rightToLeft in listOf(false, true))
            for (reverseLayout in listOf(false, true)) for (value in TW.SnapAlign.entries)
                for (velocity in listOf(0f, 800f, -800f)) {
                compose.runOnIdle {
                    horizontal.value = isHorizontal; rtl.value = rightToLeft
                    reverse.value = reverseLayout; alignment.value = value; padded.value = withPadding; contentPadded.value = withContentPadding
                }
                compose.runOnIdle {
                    scope.launch {
                        state.scrollToItem(6, 13)
                        state.scroll { with(behavior) { performFling(velocity) } }
                    }
                }
                compose.waitForIdle()
                val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
                val beforePadding = if (!withPadding) 0.dp else if (isHorizontal) 12.dp else 8.dp
                val afterPadding = if (!withPadding) 0.dp else if (isHorizontal) 24.dp else 20.dp
                val start = if (isHorizontal) { if (rightToLeft) viewport.right - beforePadding else viewport.left + beforePadding } else viewport.top + beforePadding
                val end = if (isHorizontal) { if (rightToLeft) viewport.left + afterPadding else viewport.right - afterPadding } else viewport.bottom - afterPadding
                val target = when (value) {
                    TW.SnapAlign.Start -> start
                    TW.SnapAlign.Center -> (start + end) / 2
                    TW.SnapAlign.End -> end
                }
                val indices = compose.runOnIdle { state.layoutInfo.visibleItemsInfo.map { it.index } }
                val positions = indices.map { index ->
                    val item = compose.onNodeWithTag("item$index").getUnclippedBoundsInRoot()
                    val before = if (isHorizontal) { if (rightToLeft) item.right else item.left } else item.top
                    val after = if (isHorizontal) { if (rightToLeft) item.left else item.right } else item.bottom
                    when (value) {
                        TW.SnapAlign.Start -> before
                        TW.SnapAlign.Center -> (before + after) / 2
                        TW.SnapAlign.End -> after
                    }
                }
                assertTrue("$value horizontal=$isHorizontal RTL=$rightToLeft reverse=$reverseLayout velocity=$velocity contentPadding=$withContentPadding snapPadding=$withPadding: $positions vs $target",
                    positions.any { abs((it - target).value) <= 1 })
            }
        compose.runOnIdle { enabled.value = false }
        compose.runOnIdle {
            scope.launch {
                state.scrollToItem(6, 13)
                state.scroll { with(behavior) { performFling(0f) } }
            }
        }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals(13, state.firstVisibleItemScrollOffset) }
    }

    @Test fun nativeGridKeepsInputStateWhenSnapConfigurationChanges() {
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        val enabled = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        lateinit var state: LazyGridState
        lateinit var scope: CoroutineScope
        lateinit var behavior: FlingBehavior
        compose.setContent {
            input = rememberTextFieldState()
            state = rememberLazyGridState()
            scope = rememberCoroutineScope()
            behavior = TW.snap(state, alignment.value, enabled.value)
            LazyVerticalGrid(GridCells.Fixed(2), Modifier.size(200.dp, 100.dp), state = state,
                flingBehavior = behavior) {
                item(key = "input", span = { GridItemSpan(maxLineSpan) }) {
                    BasicTextField(input, Modifier.height(40.dp).testTag("input"))
                }
                items(20) { BasicText("Item $it", Modifier.height(40.dp)) }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (value in TW.SnapAlign.entries) for (active in listOf(false, true)) {
            compose.runOnIdle { alignment.value = value; enabled.value = active }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.runOnIdle {
            scope.launch {
                state.scrollToItem(6, 13)
                state.scroll { with(behavior) { performFling(800f) } }
            }
        }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
        compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
}
