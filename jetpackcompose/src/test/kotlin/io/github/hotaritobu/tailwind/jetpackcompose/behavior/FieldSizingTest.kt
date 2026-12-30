package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.width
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
class FieldSizingTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun fieldSizingContentExpandsForLongerText() {
        composeRule.setContent {
            var shortLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            var longLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            Column {
                BasicTextField(
                    value = "Hi",
                    onValueChange = {},
                    onTextLayout = { shortLayout = it },
                    modifier = Modifier.fieldSizingContent(shortLayout).testTag("field-short"),
                )
                BasicTextField(
                    value = "Field Sizing Content Auto-Expands",
                    onValueChange = {},
                    onTextLayout = { longLayout = it },
                    modifier = Modifier.fieldSizingContent(longLayout).testTag("field-long"),
                )
            }
        }

        composeRule.waitForIdle()
        val shortBounds = composeRule.onNodeWithTag("field-short").getUnclippedBoundsInRoot()
        val longBounds = composeRule.onNodeWithTag("field-long").getUnclippedBoundsInRoot()

        assertTrue(
            "fieldSizingContent should be significantly wider for longer text (long=${longBounds.width}, short=${shortBounds.width})",
            longBounds.width > shortBounds.width * 2f,
        )
    }

    @Test
    fun fieldSizingContentInsideGridSettlesWithoutInfiniteRecomposition() {
        composeRule.setContent {
            var shortLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            var longLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            Layout(
                measurePolicy = TW.grid(columns = 2, gap = 2),
                content = {
                    BasicTextField(
                        value = "Hi",
                        onValueChange = {},
                        onTextLayout = { shortLayout = it },
                        modifier =
                            Modifier.fieldSizingContent(shortLayout).testTag("grid-field-short"),
                    )
                    BasicTextField(
                        value = "Field Sizing Content Auto-Expands",
                        onValueChange = {},
                        onTextLayout = { longLayout = it },
                        modifier =
                            Modifier.fieldSizingContent(longLayout).testTag("grid-field-long"),
                    )
                },
            )
        }

        composeRule.waitForIdle()
        val shortBounds = composeRule.onNodeWithTag("grid-field-short").getUnclippedBoundsInRoot()
        val longBounds = composeRule.onNodeWithTag("grid-field-long").getUnclippedBoundsInRoot()

        assertTrue(
            "fieldSizingContent inside TW.grid should be significantly wider for longer text (long=${longBounds.width}, short=${shortBounds.width})",
            longBounds.width > shortBounds.width * 2f,
        )
    }

    @Test
    fun fieldSizingContentInsideFlexLayoutSettlesWithoutInfiniteRecomposition() {
        composeRule.setContent {
            var shortLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            var longLayout by remember { mutableStateOf<TextLayoutResult?>(null) }
            Layout(
                measurePolicy =
                    TW.flexLayout(
                        direction = TW.FlexDirection.Column,
                        gap = 2,
                        items = TW.Align.Start,
                    ),
                content = {
                    BasicTextField(
                        value = "Hi",
                        onValueChange = {},
                        onTextLayout = { shortLayout = it },
                        modifier =
                            Modifier.fieldSizingContent(shortLayout).testTag("flex-field-short"),
                    )
                    BasicTextField(
                        value = "Field Sizing Content Auto-Expands",
                        onValueChange = {},
                        onTextLayout = { longLayout = it },
                        modifier =
                            Modifier.fieldSizingContent(longLayout).testTag("flex-field-long"),
                    )
                },
            )
        }

        composeRule.waitForIdle()
        val shortBounds = composeRule.onNodeWithTag("flex-field-short").getUnclippedBoundsInRoot()
        val longBounds = composeRule.onNodeWithTag("flex-field-long").getUnclippedBoundsInRoot()

        assertTrue(
            "fieldSizingContent inside TW.flexLayout should be significantly wider for longer text (long=${longBounds.width}, short=${shortBounds.width})",
            longBounds.width > shortBounds.width * 2f,
        )
    }
}
