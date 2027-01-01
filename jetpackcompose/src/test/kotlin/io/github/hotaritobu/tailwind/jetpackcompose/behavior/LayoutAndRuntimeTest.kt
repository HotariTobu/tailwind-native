package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.SideEffect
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
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w800dp-h1200dp-xhdpi")
class LayoutAndRuntimeTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun stickyUpdatesInSameFrameWithoutRecomposition() {
        lateinit var scrollState: ScrollState
        lateinit var scope: CoroutineScope
        var headerCompositions = 0

        composeRule.setContent {
            scrollState = rememberScrollState()
            scope = rememberCoroutineScope()
            Column(
                modifier =
                    Modifier.size(width = 300.dp, height = 200.dp)
                        .scrollViewport()
                        .verticalScroll(scrollState)
                        .testTag("viewport"),
            ) {
                Column(modifier = Modifier.fillMaxWidth().positionContainer()) {
                    Box(
                        modifier =
                            Modifier.fillMaxWidth().height(40.dp).sticky(top = 0).testTag("sticky"),
                    ) {
                        SideEffect { headerCompositions++ }
                    }
                    Box(modifier = Modifier.fillMaxWidth().height(400.dp))
                }
            }
        }

        composeRule.waitForIdle()
        val initialCompositions = headerCompositions
        val viewportTop = composeRule.onNodeWithTag("viewport").getUnclippedBoundsInRoot().top

        composeRule.runOnIdle { scope.launch { scrollState.scrollTo(150) } }
        composeRule.waitForIdle()

        val stickyBounds = composeRule.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
        assertEquals(viewportTop.value, stickyBounds.top.value, 1f)
        assertEquals(
            "Sticky placement should not trigger recomposition on scroll",
            initialCompositions,
            headerCompositions,
        )
    }

    @Test
    fun transformChainHasStructuralEquality() {
        val a = Modifier.rotateX(30, perspective = 400).rotateY(20)
        val b = Modifier.rotateX(30, perspective = 400).rotateY(20)
        assertEquals(a, b)
        assertEquals(a.hashCode(), b.hashCode())
    }
}
