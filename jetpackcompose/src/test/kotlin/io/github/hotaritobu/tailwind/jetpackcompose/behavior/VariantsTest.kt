package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.HoverInteraction
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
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
class VariantsTest {
    @get:Rule
    val composeRule = createComposeRule()

    @Test
    fun groupStatesCombinedWithDarkAndDisabledEvaluateCorrectly() {
        val interactionSource = MutableInteractionSource()

        composeRule.setContent {
            TWPreflight(dark = true) {
                Column(
                    modifier = Modifier.group(
                        source = interactionSource,
                        enabled = false,
                        checked = true,
                        invalid = true,
                    ),
                ) {
                    Box(
                        modifier = Modifier
                            .height(20.dp)
                            .groupHover { width(100.dp) }
                            .width(40.dp)
                            .testTag("group-hover"),
                    )
                    Box(
                        modifier = Modifier
                            .height(20.dp)
                            .groupPressed { width(100.dp) }
                            .width(40.dp)
                            .testTag("group-pressed"),
                    )
                    Box(
                        modifier = Modifier
                            .height(20.dp)
                            .groupFocus { width(100.dp) }
                            .width(40.dp)
                            .testTag("group-focus"),
                    )
                    Box(
                        modifier = Modifier
                            .height(20.dp)
                            .groupChecked { width(100.dp) }
                            .width(40.dp)
                            .testTag("group-checked"),
                    )
                    Box(
                        modifier = Modifier
                            .height(20.dp)
                            .groupInvalid { width(100.dp) }
                            .width(40.dp)
                            .testTag("group-invalid"),
                    )
                    Box(
                        modifier = Modifier
                            .height(20.dp)
                            .groupDisabled { width(100.dp) }
                            .width(40.dp)
                            .testTag("group-disabled"),
                    )
                    Box(
                        modifier = Modifier
                            .height(20.dp)
                            .dark { width(100.dp) }
                            .width(40.dp)
                            .testTag("dark-variant"),
                    )
                    Box(
                        modifier = Modifier
                            .height(20.dp)
                            .disabled(enabled = false) { width(100.dp) }
                            .width(40.dp)
                            .testTag("disabled-variant"),
                    )
                }
            }
        }

        composeRule.waitForIdle()
        composeRule.runOnIdle {
            interactionSource.tryEmit(HoverInteraction.Enter())
            interactionSource.tryEmit(PressInteraction.Press(Offset.Zero))
            interactionSource.tryEmit(FocusInteraction.Focus())
        }
        composeRule.waitForIdle()
        val tags = listOf(
            "group-hover",
            "group-pressed",
            "group-focus",
            "group-checked",
            "group-invalid",
            "group-disabled",
            "dark-variant",
            "disabled-variant",
        )
        for (tag in tags) {
            val bounds = composeRule.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals("Expected $tag to match", 100f, bounds.width.value, 1f)
        }
    }

    @Test
    fun peerStatesMatchPrecedingSiblingOnly() {
        var capturedScope: TWPeerScope? = null

        composeRule.setContent {
            val scope = TW.rememberPeerScope()
            capturedScope = scope

            Column {
                Box(
                    modifier = Modifier
                        .size(20.dp)
                        .peer(
                            scope = scope,
                            index = 0,
                            checked = true,
                            invalid = true,
                            readOnly = true,
                            required = true,
                        ),
                )
                Box(
                    modifier = Modifier
                        .height(20.dp)
                        .peerChecked(scope, index = 1) { width(100.dp) }
                        .width(40.dp)
                        .testTag("peer-checked"),
                )
                Box(
                    modifier = Modifier
                        .height(20.dp)
                        .peerInvalid(scope, index = 1) { width(100.dp) }
                        .width(40.dp)
                        .testTag("peer-invalid"),
                )
                Box(
                    modifier = Modifier
                        .height(20.dp)
                        .peerRequired(scope, index = 1) { width(100.dp) }
                        .width(40.dp)
                        .testTag("peer-required"),
                )
                Box(
                    modifier = Modifier
                        .height(20.dp)
                        .peerReadOnly(scope, index = 1) { width(100.dp) }
                        .width(40.dp)
                        .testTag("peer-readonly"),
                )
            }
        }

        composeRule.waitForIdle()
        for (tag in listOf("peer-checked", "peer-invalid", "peer-required", "peer-readonly")) {
            val bounds = composeRule.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals("Expected $tag to match", 100f, bounds.width.value, 1f)
        }
        val scope = checkNotNull(capturedScope)
        assertFalse(scope.matches(TW.PeerCondition.Checked, before = 0))
        assertTrue(scope.matches(TW.PeerCondition.Checked, before = 1))
    }

    @Test
    fun interactiveAndEnvironmentVariantsWithInteractionSourceAndDark() {
        val interactionSource = MutableInteractionSource()

        composeRule.setContent {
            TWPreflight(dark = true) {
                TWPrintMode(enabled = true) {
                    Column {
                        Box(
                            modifier = Modifier
                                .height(20.dp)
                                .pressed(interactionSource) { width(100.dp) }
                                .width(40.dp)
                                .testTag("pressed-variant"),
                        )
                        Box(
                            modifier = Modifier
                                .height(20.dp)
                                .hover(interactionSource) { width(100.dp) }
                                .width(40.dp)
                                .testTag("hover-variant"),
                        )
                        Box(
                            modifier = Modifier
                                .height(20.dp)
                                .focus(interactionSource) { width(100.dp) }
                                .width(40.dp)
                                .testTag("focus-variant"),
                        )
                        Box(
                            modifier = Modifier
                                .height(20.dp)
                                .disabled(enabled = false) { width(100.dp) }
                                .width(40.dp)
                                .testTag("disabled-env-variant"),
                        )
                        Box(
                            modifier = Modifier
                                .height(20.dp)
                                .dark { width(100.dp) }
                                .width(40.dp)
                                .testTag("dark-env-variant"),
                        )
                        Box(
                            modifier = Modifier
                                .height(20.dp)
                                .print { width(100.dp) }
                                .width(40.dp)
                                .testTag("print-env-variant"),
                        )
                        Box(
                            modifier = Modifier
                                .height(20.dp)
                                .landscape(width = 800f, height = 600f) { width(100.dp) }
                                .width(40.dp)
                                .testTag("landscape-variant"),
                        )
                        Box(
                            modifier = Modifier
                                .height(20.dp)
                                .portrait(width = 800f, height = 600f) { width(100.dp) }
                                .width(40.dp)
                                .testTag("portrait-nonmatch"),
                        )
                    }
                }
            }
        }

        composeRule.waitForIdle()
        composeRule.runOnIdle {
            interactionSource.tryEmit(PressInteraction.Press(Offset.Zero))
            interactionSource.tryEmit(HoverInteraction.Enter())
            interactionSource.tryEmit(FocusInteraction.Focus())
        }
        composeRule.waitForIdle()
        val matchingTags = listOf(
            "pressed-variant",
            "hover-variant",
            "focus-variant",
            "disabled-env-variant",
            "dark-env-variant",
            "print-env-variant",
            "landscape-variant",
        )
        for (tag in matchingTags) {
            val bounds = composeRule.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals("Expected $tag to match", 100f, bounds.width.value, 1f)
        }
        val portraitNonMatch = composeRule.onNodeWithTag("portrait-nonmatch").getUnclippedBoundsInRoot()
        assertEquals(40f, portraitNonMatch.width.value, 1f)
    }
}
