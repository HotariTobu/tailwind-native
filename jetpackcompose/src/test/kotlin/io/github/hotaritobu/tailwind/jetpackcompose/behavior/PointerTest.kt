package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.width
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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
class PointerTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun pointerCapabilitiesResolvePrimaryAndAnyPointerRules() {
        val desktopOnly = TWPointerCapabilities(fine = true, coarse = false)
        assertTrue(desktopOnly.primaryFine)
        assertTrue(desktopOnly.fine)
        assertFalse(desktopOnly.coarse)
        assertFalse(desktopOnly.none)

        val hybridTouchAndMouse = TWPointerCapabilities(fine = true, coarse = true)
        assertFalse(hybridTouchAndMouse.primaryFine)
        assertTrue(hybridTouchAndMouse.fine)
        assertTrue(hybridTouchAndMouse.coarse)
        assertFalse(hybridTouchAndMouse.none)

        val touchOnly = TWPointerCapabilities(fine = false, coarse = true)
        assertFalse(touchOnly.primaryFine)
        assertFalse(touchOnly.fine)
        assertTrue(touchOnly.coarse)
        assertFalse(touchOnly.none)

        val headless = TWPointerCapabilities(fine = false, coarse = false)
        assertFalse(headless.primaryFine)
        assertFalse(headless.fine)
        assertFalse(headless.coarse)
        assertTrue(headless.none)
    }

    @Test
    fun cursorModifierAndPointerVariantsComposeAndLayOutCleanly() {
        composeRule.setContent {
            Column {
                Box(
                    modifier =
                        Modifier.size(width = 80.dp, height = 24.dp)
                            .cursor(TW.Cursor.Pointer)
                            .testTag("cursor-pointer"),
                )
                Box(
                    modifier =
                        Modifier.size(width = 80.dp, height = 24.dp)
                            .cursor(TW.Cursor.NotAllowed, overrideDescendants = true)
                            .testTag("cursor-not-allowed"),
                )
                Box(
                    modifier =
                        Modifier.size(width = 80.dp, height = 24.dp)
                            .cursor(TW.Cursor.None)
                            .testTag("cursor-none"),
                )
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .pointerFine { width(100.dp) }
                            .pointerCoarse { width(110.dp) }
                            .pointerNone { width(120.dp) }
                            .width(40.dp)
                            .testTag("pointer-primary"),
                )
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .anyPointerFine { width(100.dp) }
                            .anyPointerCoarse { width(110.dp) }
                            .anyPointerNone { width(120.dp) }
                            .width(40.dp)
                            .testTag("pointer-any"),
                )
            }
        }

        composeRule.waitForIdle()

        assertEquals(
            80f,
            composeRule.onNodeWithTag("cursor-pointer").getUnclippedBoundsInRoot().width.value,
            1f,
        )
        assertEquals(
            80f,
            composeRule.onNodeWithTag("cursor-not-allowed").getUnclippedBoundsInRoot().width.value,
            1f,
        )
        assertEquals(
            80f,
            composeRule.onNodeWithTag("cursor-none").getUnclippedBoundsInRoot().width.value,
            1f,
        )

        // In Robolectric's headless input environment (no attached InputDevices), pointerNone /
        // anyPointerNone match.
        assertEquals(
            120f,
            composeRule.onNodeWithTag("pointer-primary").getUnclippedBoundsInRoot().width.value,
            1f,
        )
        assertEquals(
            120f,
            composeRule.onNodeWithTag("pointer-any").getUnclippedBoundsInRoot().width.value,
            1f,
        )
    }
}
