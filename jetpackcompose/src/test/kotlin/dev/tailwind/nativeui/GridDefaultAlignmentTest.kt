package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class GridDefaultAlignmentTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun automaticRowsStretchOnlyInsideTheDefiniteHeightAndKeepFixedChildren() {
        val bounds = mutableStateOf(1)
        val explicit = mutableStateOf(false)
        compose.setContent {
            Box {
                Layout(modifier = Modifier.width(80.dp)
                    .then(when (bounds.value) {
                        1 -> Modifier.height(100.dp)
                        2 -> Modifier.heightIn(min = 80.dp)
                        else -> Modifier
                    }).testTag("grid"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(80f)),
                        rows = if (explicit.value) listOf(TW.GridTrack.Auto, TW.GridTrack.Auto) else emptyList(), gapY = 2),
                    content = {
                        Box(Modifier.height(10.dp).testTag("first"))
                        Box(Modifier.height(20.dp).testTag("second"))
                    })
            }
        }
        for (defined in listOf(false, true)) for (mode in listOf(1, 0, 2, 1)) {
            compose.runOnIdle { bounds.value = mode; explicit.value = defined }
            val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val second = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            assertEquals((when (mode) { 1 -> 100; 2 -> 80; else -> 38 }).dp, grid.bottom - grid.top)
            assertEquals(10.dp, first.bottom - first.top)
            assertEquals(20.dp, second.bottom - second.top)
            assertEquals((when (mode) { 1 -> 49; 2 -> 39; else -> 18 }).dp, second.top - grid.top)
        }
    }
}
