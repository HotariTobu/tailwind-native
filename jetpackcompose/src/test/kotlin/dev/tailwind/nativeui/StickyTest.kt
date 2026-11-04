package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.click
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.runBlocking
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
class StickyTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun stickyUsesNativeScrollAndStopsAtItsContainingBlock() {
        lateinit var scroll: ScrollState
        val enabled = mutableStateOf(true)
        val inset = mutableStateOf(0.0)
        var clicks = 0
        compose.setContent {
            scroll = rememberScrollState()
            Column(Modifier.width(100.dp).height(100.dp).testTag("viewport").scrollViewport().verticalScroll(scroll)) {
                Column(Modifier.width(100.dp).height(120.dp).positionContainer()) {
                    Spacer(Modifier.height(40.dp))
                    Box(Modifier.width(80.dp).height(20.dp).sticky(top = inset.value, enabled = enabled.value)
                        .testTag("sticky").clickable { clicks++ })
                    Box(Modifier.width(80.dp).height(60.dp).testTag("sibling"))
                }
                Spacer(Modifier.height(200.dp))
            }
        }
        for ((amount, expected) in listOf(0 to 40, 30 to 10, 70 to 0, 110 to -10, 70 to 0)) {
            compose.runOnIdle { runBlocking { scroll.scrollTo(amount) } }
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val sticky = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
            val sibling = compose.onNodeWithTag("sibling").getUnclippedBoundsInRoot()
            assertEquals(expected.dp, sticky.top - viewport.top)
            assertEquals((60 - amount).dp, sibling.top - viewport.top)
        }
        compose.onNodeWithTag("sticky").performTouchInput { click(center) }
        compose.runOnIdle { assertEquals(1, clicks); enabled.value = false }
        val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
        val normal = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
        assertEquals((-30).dp, normal.top - viewport.top)
        compose.runOnIdle { enabled.value = true }
        val pinned = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
        assertEquals(0.dp, pinned.top - viewport.top)
        for ((value, expected) in listOf(5.0 to 20, -2.5 to -10, 0.0 to 0)) {
            compose.runOnIdle { inset.value = value }
            val moved = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
            assertEquals(expected.dp, moved.top - viewport.top)
        }
    }
    @Test fun horizontalStickyUsesLogicalInsetsInBothDirections() {
        lateinit var scroll: ScrollState
        val rtl = mutableStateOf(false)
        compose.setContent {
            scroll = rememberScrollState()
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Row(Modifier.width(100.dp).height(40.dp).testTag("viewport").scrollViewport().horizontalScroll(scroll)) {
                    Row(Modifier.width(120.dp).height(40.dp).positionContainer()) {
                        Spacer(Modifier.width(40.dp))
                        Box(Modifier.width(20.dp).height(20.dp).sticky(start = 0).testTag("sticky"))
                        Spacer(Modifier.width(60.dp))
                    }
                    Spacer(Modifier.width(200.dp))
                }
            }
        }
        for (direction in listOf(false, true)) for ((amount, expected) in listOf(0 to 40, 30 to 10, 70 to 0, 110 to -10, 70 to 0)) {
            compose.runOnIdle { rtl.value = direction; runBlocking { scroll.scrollTo(amount) } }
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val sticky = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
            assertEquals((if (direction) 80 - expected else expected).dp, sticky.left - viewport.left)
        }
    }

    @Test fun nativeInputKeepsFocusAndSelectionWhileSticking() {
        lateinit var scroll: ScrollState
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            scroll = rememberScrollState()
            input = rememberTextFieldState()
            Column(Modifier.width(100.dp).height(100.dp).testTag("viewport").scrollViewport().verticalScroll(scroll)) {
                Column(Modifier.width(100.dp).height(120.dp).positionContainer()) {
                    Spacer(Modifier.height(40.dp))
                    BasicTextField(input, Modifier.width(80.dp).height(20.dp).sticky(top = 0).testTag("input"))
                    Spacer(Modifier.height(60.dp))
                }
                Spacer(Modifier.height(200.dp))
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for ((amount, expected) in listOf(0 to 40, 70 to 0, 110 to -10, 70 to 0)) {
            compose.runOnIdle { runBlocking { scroll.scrollTo(amount) } }
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val inputBounds = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
            assertEquals(expected.dp, inputBounds.top - viewport.top)
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun bottomStickyOnlyMovesUpAndPreservesItsNormalSlot() {
        lateinit var scroll: ScrollState
        compose.setContent {
            scroll = rememberScrollState()
            Column(Modifier.width(100.dp).height(100.dp).testTag("viewport").scrollViewport().verticalScroll(scroll)) {
                Column(Modifier.width(100.dp).height(200.dp).positionContainer()) {
                    Spacer(Modifier.height(160.dp))
                    Box(Modifier.width(80.dp).height(20.dp).sticky(bottom = 0).testTag("sticky"))
                    Spacer(Modifier.height(20.dp))
                }
                Spacer(Modifier.height(200.dp))
            }
        }
        for ((amount, expected) in listOf(0 to 80, 50 to 80, 100 to 60, 180 to -20)) {
            compose.runOnIdle { runBlocking { scroll.scrollTo(amount) } }
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val sticky = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
            assertEquals(expected.dp, sticky.top - viewport.top)
        }
    }

    @Test fun nestedStickyUsesTheNearestMarkedScrollViewport() {
        lateinit var outer: ScrollState
        lateinit var inner: ScrollState
        compose.setContent {
            outer = rememberScrollState(); inner = rememberScrollState()
            Column(Modifier.width(120.dp).height(160.dp).testTag("outer").scrollViewport().verticalScroll(outer).positionContainer()) {
                Spacer(Modifier.height(40.dp))
                Column(Modifier.width(100.dp).height(100.dp).scrollViewport().verticalScroll(inner)) {
                    Column(Modifier.width(100.dp).height(120.dp).positionContainer()) {
                        Spacer(Modifier.height(40.dp))
                        Box(Modifier.width(80.dp).height(20.dp).sticky(top = 0).testTag("sticky"))
                        Spacer(Modifier.height(60.dp))
                    }
                    Spacer(Modifier.height(200.dp))
                }
                Spacer(Modifier.height(300.dp))
            }
        }
        for ((outside, inside, expected) in listOf(Triple(0, 0, 80), Triple(0, 70, 40), Triple(30, 70, 10),
                Triple(70, 70, -30), Triple(30, 30, 20), Triple(30, 110, 0))) {
            compose.runOnIdle { runBlocking { outer.scrollTo(outside); inner.scrollTo(inside) } }
            val viewport = compose.onNodeWithTag("outer").getUnclippedBoundsInRoot()
            val sticky = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
            assertEquals(expected.dp, sticky.top - viewport.top)
        }
    }

    @Test fun oversizedStickyAdjustsTheEndInsetWithoutResizing() {
        lateinit var scroll: ScrollState
        val both = mutableStateOf(false)
        compose.setContent {
            scroll = rememberScrollState()
            Column(Modifier.width(100.dp).height(100.dp).testTag("viewport").scrollViewport().verticalScroll(scroll)) {
                Column(Modifier.width(100.dp).height(400.dp).positionContainer()) {
                    Spacer(Modifier.height(40.dp))
                    Box(Modifier.width(80.dp).height(200.dp).sticky(top = 5, bottom = if (both.value) 0 else null).testTag("sticky"))
                    Spacer(Modifier.height(160.dp))
                }
                Spacer(Modifier.height(200.dp))
            }
        }
        for (edges in listOf(false, true, false)) for ((amount, expected) in listOf(0 to if (edges) 20 else 40, 30 to 20, 70 to 20, 300 to -100)) {
            compose.runOnIdle { both.value = edges; runBlocking { scroll.scrollTo(amount) } }
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val sticky = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
            assertEquals(expected.dp, sticky.top - viewport.top)
            assertEquals(200.dp, sticky.bottom - sticky.top)
        }
    }

    @Test fun viewportResizeRecalculatesBottomStickyPosition() {
        lateinit var scroll: ScrollState
        val height = mutableStateOf(100)
        compose.setContent {
            scroll = rememberScrollState()
            Column(Modifier.width(100.dp).height(height.value.dp).testTag("viewport").scrollViewport().verticalScroll(scroll)) {
                Column(Modifier.width(100.dp).height(200.dp).positionContainer()) {
                    Spacer(Modifier.height(160.dp))
                    Box(Modifier.width(80.dp).height(20.dp).sticky(bottom = 0).testTag("sticky"))
                    Spacer(Modifier.height(20.dp))
                }
                Spacer(Modifier.height(200.dp))
            }
        }
        for (value in listOf(100, 60, 120, 100)) {
            compose.runOnIdle { height.value = value }
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val sticky = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
            assertEquals((value - 20).dp, sticky.top - viewport.top)
        }
    }

    @Test fun oversizedHorizontalStickyPreservesLogicalStartPriority() {
        lateinit var scroll: ScrollState
        val rtl = mutableStateOf(false)
        compose.setContent {
            scroll = rememberScrollState()
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Row(Modifier.width(100.dp).height(40.dp).testTag("viewport").scrollViewport().horizontalScroll(scroll)) {
                    Row(Modifier.width(400.dp).height(40.dp).positionContainer()) {
                        Spacer(Modifier.width(40.dp))
                        Box(Modifier.width(200.dp).height(20.dp).sticky(start = 5, end = 0).testTag("sticky"))
                        Spacer(Modifier.width(160.dp))
                    }
                    Spacer(Modifier.width(200.dp))
                }
            }
        }
        for (direction in listOf(false, true)) for ((amount, expected) in listOf(0 to 20, 30 to 20, 70 to 20, 300 to -100)) {
            compose.runOnIdle { rtl.value = direction; runBlocking { scroll.scrollTo(amount) } }
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val sticky = compose.onNodeWithTag("sticky").getUnclippedBoundsInRoot()
            assertEquals((if (direction) -100 - expected else expected).dp, sticky.left - viewport.left)
            assertEquals(200.dp, sticky.right - sticky.left)
        }
    }

}
