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
@Config(sdk = [31, 34], qualifiers = "w800dp-h1200dp-xhdpi")
class VariantsTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun groupStatesCombinedWithDarkAndDisabledEvaluateCorrectly() {
        val interactionSource = MutableInteractionSource()

        composeRule.setContent {
            TWPreflight(dark = true) {
                Column(
                    modifier =
                        Modifier.group(
                            source = interactionSource,
                            enabled = false,
                            checked = true,
                            invalid = true,
                        ),
                ) {
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .groupHover { width(100.dp) }
                                .width(40.dp)
                                .testTag("group-hover"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .groupPressed { width(100.dp) }
                                .width(40.dp)
                                .testTag("group-pressed"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .groupFocus { width(100.dp) }
                                .width(40.dp)
                                .testTag("group-focus"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .groupChecked { width(100.dp) }
                                .width(40.dp)
                                .testTag("group-checked"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .groupInvalid { width(100.dp) }
                                .width(40.dp)
                                .testTag("group-invalid"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .groupDisabled { width(100.dp) }
                                .width(40.dp)
                                .testTag("group-disabled"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .dark { width(100.dp) }
                                .width(40.dp)
                                .testTag("dark-variant"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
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
        val tags =
            listOf(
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
                    modifier =
                        Modifier.size(20.dp)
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
                    modifier =
                        Modifier.height(20.dp)
                            .peerChecked(scope, index = 1) { width(100.dp) }
                            .width(40.dp)
                            .testTag("peer-checked"),
                )
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .peerInvalid(scope, index = 1) { width(100.dp) }
                            .width(40.dp)
                            .testTag("peer-invalid"),
                )
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .peerRequired(scope, index = 1) { width(100.dp) }
                            .width(40.dp)
                            .testTag("peer-required"),
                )
                Box(
                    modifier =
                        Modifier.height(20.dp)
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
                Column {
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .pressed(interactionSource) { width(100.dp) }
                                .width(40.dp)
                                .testTag("pressed-variant"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .hover(interactionSource) { width(100.dp) }
                                .width(40.dp)
                                .testTag("hover-variant"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .focus(interactionSource) { width(100.dp) }
                                .width(40.dp)
                                .testTag("focus-variant"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .disabled(enabled = false) { width(100.dp) }
                                .width(40.dp)
                                .testTag("disabled-env-variant"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .dark { width(100.dp) }
                                .width(40.dp)
                                .testTag("dark-env-variant"),
                    )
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
        val matchingTags =
            listOf(
                "pressed-variant",
                "hover-variant",
                "focus-variant",
                "disabled-env-variant",
                "dark-env-variant",
            )
        for (tag in matchingTags) {
            val bounds = composeRule.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals("Expected $tag to match", 100f, bounds.width.value, 1f)
        }
    }

    @Test
    fun enabledAndTransparencyVariantsEvaluateBothStates() {
        composeRule.setContent {
            Column {
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .enabled(enabled = true) { width(100.dp) }
                            .width(40.dp)
                            .testTag("enabled-true"),
                )
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .enabled(enabled = false) { width(100.dp) }
                            .width(40.dp)
                            .testTag("enabled-false"),
                )
                TWTransparencyMode(reduced = true) {
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .transparencyReduce { width(100.dp) }
                                .width(40.dp)
                                .testTag("transparency-reduce-active"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .transparencySafe { width(100.dp) }
                                .width(40.dp)
                                .testTag("transparency-safe-inactive"),
                    )
                }
                TWTransparencyMode(reduced = false) {
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .transparencyReduce { width(100.dp) }
                                .width(40.dp)
                                .testTag("transparency-reduce-inactive"),
                    )
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .transparencySafe { width(100.dp) }
                                .width(40.dp)
                                .testTag("transparency-safe-active"),
                    )
                }
            }
        }

        composeRule.waitForIdle()
        val matched =
            listOf(
                "enabled-true",
                "transparency-reduce-active",
                "transparency-safe-active",
            )
        val unmatched =
            listOf(
                "enabled-false",
                "transparency-safe-inactive",
                "transparency-reduce-inactive",
            )
        for (tag in matched) {
            val bounds = composeRule.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals("Expected $tag to match", 100f, bounds.width.value, 1f)
        }
        for (tag in unmatched) {
            val bounds = composeRule.onNodeWithTag(tag).getUnclippedBoundsInRoot()
            assertEquals("Expected $tag not to match", 40f, bounds.width.value, 1f)
        }
    }

    @Test
    fun hoverVariantReactsToEnterAndExitInteractions() {
        val interactionSource = MutableInteractionSource()

        composeRule.setContent {
            Box(
                modifier =
                    Modifier.height(20.dp)
                        .hover(interactionSource) { width(100.dp) }
                        .width(40.dp)
                        .testTag("hover-toggle"),
            )
        }

        composeRule.waitForIdle()
        assertEquals(
            40f,
            composeRule.onNodeWithTag("hover-toggle").getUnclippedBoundsInRoot().width.value,
            1f,
        )

        val enter = HoverInteraction.Enter()
        composeRule.runOnIdle {
            interactionSource.tryEmit(enter)
        }
        composeRule.waitForIdle()
        assertEquals(
            100f,
            composeRule.onNodeWithTag("hover-toggle").getUnclippedBoundsInRoot().width.value,
            1f,
        )

        composeRule.runOnIdle {
            interactionSource.tryEmit(HoverInteraction.Exit(enter))
        }
        composeRule.waitForIdle()
        assertEquals(
            40f,
            composeRule.onNodeWithTag("hover-toggle").getUnclippedBoundsInRoot().width.value,
            1f,
        )
    }

    @Test
    fun motionSafeMotionReduceAndContrastMoreEvaluateAgainstSystemDefaults() {
        composeRule.setContent {
            Column {
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .motionSafe { width(100.dp) }
                            .width(40.dp)
                            .testTag("motion-safe"),
                )
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .motionReduce { width(100.dp) }
                            .width(40.dp)
                            .testTag("motion-reduce"),
                )
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .contrastMore { width(100.dp) }
                            .width(40.dp)
                            .testTag("contrast-more-default"),
                )
            }
        }

        composeRule.waitForIdle()
        assertEquals(
            100f,
            composeRule.onNodeWithTag("motion-safe").getUnclippedBoundsInRoot().width.value,
            1f,
        )
        assertEquals(
            40f,
            composeRule.onNodeWithTag("motion-reduce").getUnclippedBoundsInRoot().width.value,
            1f,
        )
        assertEquals(
            40f,
            composeRule
                .onNodeWithTag("contrast-more-default")
                .getUnclippedBoundsInRoot()
                .width
                .value,
            1f,
        )
    }

    @Test
    fun reducedContrastModeEvaluatesContrastLessVariant() {
        composeRule.setContent {
            Column {
                TWReducedContrastMode(enabled = true) {
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .contrastLess { width(100.dp) }
                                .width(40.dp)
                                .testTag("contrast-less-active"),
                    )
                }
                TWReducedContrastMode(enabled = false) {
                    Box(
                        modifier =
                            Modifier.height(20.dp)
                                .contrastLess { width(100.dp) }
                                .width(40.dp)
                                .testTag("contrast-less-disabled"),
                    )
                }
                Box(
                    modifier =
                        Modifier.height(20.dp)
                            .contrastLess { width(100.dp) }
                            .width(40.dp)
                            .testTag("contrast-less-default"),
                )
            }
        }

        composeRule.waitForIdle()
        assertEquals(
            100f,
            composeRule
                .onNodeWithTag("contrast-less-active")
                .getUnclippedBoundsInRoot()
                .width
                .value,
            1f,
        )
        assertEquals(
            40f,
            composeRule
                .onNodeWithTag("contrast-less-disabled")
                .getUnclippedBoundsInRoot()
                .width
                .value,
            1f,
        )
        assertEquals(
            40f,
            composeRule
                .onNodeWithTag("contrast-less-default")
                .getUnclippedBoundsInRoot()
                .width
                .value,
            1f,
        )
    }
}
