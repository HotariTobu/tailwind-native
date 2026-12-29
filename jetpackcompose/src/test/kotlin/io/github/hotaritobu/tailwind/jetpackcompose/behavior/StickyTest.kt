package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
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
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w800dp-h1200dp-xhdpi")
class StickyTest {
    @get:Rule
    val composeRule = createComposeRule()

    @Test
    fun stickyHeaderTracksScrollAndClampsToContainerBottom() {
        lateinit var scrollState: ScrollState
        lateinit var scope: CoroutineScope

        composeRule.setContent {
            scrollState = rememberScrollState()
            scope = rememberCoroutineScope()
            Column(
                modifier = Modifier
                    .size(width = 300.dp, height = 200.dp)
                    .scrollViewport()
                    .verticalScroll(scrollState)
                    .testTag("viewport"),
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .positionContainer()
                        .testTag("section-a"),
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(40.dp)
                            .sticky(top = 0)
                            .testTag("sticky-header"),
                    )
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(260.dp),
                    )
                }
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(600.dp),
                )
            }
        }

        composeRule.waitForIdle()
        val viewportBounds = composeRule.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
        val initialHeaderBounds = composeRule.onNodeWithTag("sticky-header").getUnclippedBoundsInRoot()
        assertEquals(
            "Initially sticky header top should equal viewport top",
            viewportBounds.top.value,
            initialHeaderBounds.top.value,
            1f,
        )

        composeRule.runOnIdle { scope.launch { scrollState.scrollTo(120) } }
        composeRule.waitForIdle()
        val midHeaderBounds = composeRule.onNodeWithTag("sticky-header").getUnclippedBoundsInRoot()
        assertEquals(
            "Sticky header top should remain pinned at viewport top while inside section A",
            viewportBounds.top.value,
            midHeaderBounds.top.value,
            1f,
        )

        composeRule.runOnIdle { scope.launch { scrollState.scrollTo(700) } }
        composeRule.waitForIdle()
        val pastHeaderBounds = composeRule.onNodeWithTag("sticky-header").getUnclippedBoundsInRoot()
        val sectionABounds = composeRule.onNodeWithTag("section-a").getUnclippedBoundsInRoot()
        assertTrue(
            "Sticky header should be pushed upward above viewport top (header top=${pastHeaderBounds.top}, viewport top=${viewportBounds.top})",
            pastHeaderBounds.top < viewportBounds.top,
        )
        assertTrue(
            "Sticky header should be completely above viewport top after scrolling past section A (header bottom=${pastHeaderBounds.bottom}, viewport top=${viewportBounds.top})",
            pastHeaderBounds.bottom <= viewportBounds.top,
        )
        assertEquals(
            "Sticky header bottom should clamp to section A's bottom",
            sectionABounds.bottom.value,
            pastHeaderBounds.bottom.value,
            1f,
        )
    }
}
