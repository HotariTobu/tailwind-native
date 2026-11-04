package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyHorizontalGrid
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class OversizedScrollSnapTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeListsAndGridsKeepInteriorPositionsOfOversizedItems() {
        val grid = mutableStateOf(false)
        val horizontal = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val reverse = mutableStateOf(false)
        val padded = mutableStateOf(false)
        val contentPadded = mutableStateOf(false)
        val alignment = mutableStateOf(TW.SnapAlign.Start)
        lateinit var list: LazyListState
        lateinit var cells: LazyGridState
        lateinit var behavior: FlingBehavior
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                list = rememberLazyListState()
                cells = rememberLazyGridState()
                scope = rememberCoroutineScope()
                val padding = if (padded.value) PaddingValues(start = 12.dp, top = 8.dp, end = 24.dp, bottom = 20.dp) else PaddingValues(0.dp)
                val content = if (contentPadded.value) PaddingValues(start = 7.dp, top = 9.dp, end = 11.dp, bottom = 13.dp) else PaddingValues(0.dp)
                behavior = if (grid.value) TW.snap(cells, alignment.value, padding = padding) else TW.snap(list, alignment.value, padding = padding)
                val item = Modifier.size(if (horizontal.value) 280.dp else 40.dp, if (horizontal.value) 40.dp else 280.dp)
                val viewport = Modifier.size(100.dp)
                if (grid.value) {
                    if (horizontal.value) {
                        LazyHorizontalGrid(GridCells.Fixed(2), viewport, state = cells, reverseLayout = reverse.value,
                            contentPadding = content, flingBehavior = behavior) { items(6) { BasicText("Item $it", item) } }
                    } else {
                        LazyVerticalGrid(GridCells.Fixed(2), viewport, state = cells, reverseLayout = reverse.value,
                            contentPadding = content, flingBehavior = behavior) { items(6) { BasicText("Item $it", item) } }
                    }
                } else if (horizontal.value) {
                    LazyRow(viewport, state = list, reverseLayout = reverse.value, contentPadding = content,
                        flingBehavior = behavior) { items(3) { BasicText("Item $it", item) } }
                } else {
                    LazyColumn(viewport, state = list, reverseLayout = reverse.value, contentPadding = content,
                        flingBehavior = behavior) { items(3) { BasicText("Item $it", item) } }
                }
            }
        }
        for (useGrid in listOf(false, true)) for (isHorizontal in listOf(false, true))
            for (rightToLeft in listOf(false, true)) for (reverseLayout in listOf(false, true))
                for (snapPadding in listOf(false, true)) for (contentPadding in listOf(false, true))
                    for (anchor in TW.SnapAlign.entries) for (offset in listOf(57, 131)) {
                        compose.runOnIdle {
                            grid.value = useGrid; horizontal.value = isHorizontal; rtl.value = rightToLeft
                            reverse.value = reverseLayout; padded.value = snapPadding; contentPadded.value = contentPadding
                            alignment.value = anchor
                        }
                        compose.runOnIdle {
                            scope.launch {
                                if (useGrid) {
                                    cells.scrollToItem(2, offset)
                                    cells.scroll { with(behavior) { performFling(0f) } }
                                } else {
                                    list.scrollToItem(1, offset)
                                    list.scroll { with(behavior) { performFling(0f) } }
                                }
                            }
                        }
                        compose.waitForIdle()
                        compose.runOnIdle {
                            assertEquals("grid=$useGrid horizontal=$isHorizontal RTL=$rightToLeft reverse=$reverseLayout snapPadding=$snapPadding contentPadding=$contentPadding anchor=$anchor",
                                offset, if (useGrid) cells.firstVisibleItemScrollOffset else list.firstVisibleItemScrollOffset)
                        }
                    }
    }
}
