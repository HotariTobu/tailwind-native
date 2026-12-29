package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.width
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w800dp-h1200dp-xhdpi")
class BackdropTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun backdropFiltersWithRoundedXLComposeAndLayOutWithoutCollapse() {
        var capturedBackdrop: TWBackdrop? = null

        composeRule.setContent {
            val backdrop = TW.rememberBackdrop()
            capturedBackdrop = backdrop

            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.size(width = 420.dp, height = 220.dp),
            ) {
                Box(
                    modifier =
                        Modifier.size(width = 420.dp, height = 220.dp)
                            .bg(TW.Palette.indigo500)
                            .backdropSource(backdrop),
                )

                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Box(
                        modifier =
                            Modifier.size(width = 76.dp, height = 56.dp)
                                .backdropInvert(backdrop)
                                .rounded(TW.Radius.Xl)
                                .testTag("backdrop-invert"),
                    )
                    Box(
                        modifier =
                            Modifier.size(width = 76.dp, height = 56.dp)
                                .backdropHueRotate(backdrop, 90)
                                .rounded(TW.Radius.Xl)
                                .testTag("backdrop-hue"),
                    )
                    Box(
                        modifier =
                            Modifier.size(width = 76.dp, height = 56.dp)
                                .backdropContrastPercent(backdrop, 125)
                                .rounded(TW.Radius.Xl)
                                .testTag("backdrop-contrast"),
                    )
                    Box(
                        modifier =
                            Modifier.size(width = 76.dp, height = 56.dp)
                                .backdropBlur(backdrop, TW.Blur.Md)
                                .rounded(TW.Radius.Xl)
                                .testTag("backdrop-blur"),
                    )
                }
            }
        }

        composeRule.waitForIdle()
        assertNotNull(capturedBackdrop?.geometry)

        for (tag in
            listOf("backdrop-invert", "backdrop-hue", "backdrop-contrast", "backdrop-blur")) {
            val bounds = composeRule.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals(76f, bounds.width.value, 1f)
            assertEquals(56f, bounds.height.value, 1f)
        }
    }

    @Test
    fun combinedBackdropFilterChainWithRoundedXLLaysOutCleanly() {
        composeRule.setContent {
            val backdrop = TW.rememberBackdrop()

            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier.size(width = 240.dp, height = 140.dp),
            ) {
                Box(
                    modifier =
                        Modifier.size(width = 240.dp, height = 140.dp)
                            .bg(TW.Palette.emerald500)
                            .backdropSource(backdrop),
                )

                Box(
                    modifier =
                        Modifier.size(width = 160.dp, height = 80.dp)
                            .backdropInvert(backdrop, 100)
                            .backdropHueRotate(backdrop, 90)
                            .backdropContrastPercent(backdrop, 125)
                            .backdropBlur(backdrop, TW.Blur.Md)
                            .rounded(TW.Radius.Xl)
                            .testTag("backdrop-combined"),
                )
            }
        }

        composeRule.waitForIdle()
        val bounds = composeRule.onNodeWithTag("backdrop-combined").getUnclippedBoundsInRoot()
        assertEquals(160f, bounds.width.value, 1f)
        assertEquals(80f, bounds.height.value, 1f)
    }
}
