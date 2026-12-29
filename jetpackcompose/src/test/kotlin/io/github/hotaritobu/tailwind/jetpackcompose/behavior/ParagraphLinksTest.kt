package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.width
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
class ParagraphLinksTest {
    @get:Rule val composeRule = createComposeRule()

    @Test
    fun twoColumnParagraphLinksFlowAcrossColumnsAndInvokeClickListeners() {
        val clickedUrls = mutableListOf<String>()

        val primaryStyles =
            TextLinkStyles(
                style =
                    SpanStyle(color = Color(0xFF2563EB), textDecoration = TextDecoration.Underline),
                focusedStyle = SpanStyle(color = Color(0xFF1D4ED8)),
                hoveredStyle = SpanStyle(color = Color(0xFF4F46E5)),
                pressedStyle = SpanStyle(color = Color(0xFF1E40AF)),
            )
        val secondaryStyles =
            TextLinkStyles(
                style =
                    SpanStyle(color = Color(0xFFDB2777), textDecoration = TextDecoration.Underline),
                pressedStyle = SpanStyle(color = Color(0xFFBE185D)),
            )

        val annotated = buildAnnotatedString {
            append("Read the ")
            withLink(
                LinkAnnotation.Url(
                    url = "https://example.com/alpha",
                    styles = primaryStyles,
                    linkInteractionListener = { link ->
                        clickedUrls.add((link as LinkAnnotation.Url).url)
                    },
                ),
            ) {
                append("Tailwind Native docs")
            }
            append(
                " for an overview of multi-column typography, automatic column balancing, and native text shaping across columns. " +
                    "Then inspect the ",
            )
            withLink(
                LinkAnnotation.Url(
                    url = "https://example.com/beta",
                    styles = secondaryStyles,
                    linkInteractionListener = { link ->
                        clickedUrls.add((link as LinkAnnotation.Url).url)
                    },
                ),
            ) {
                append("multi-column specification")
            }
            append(
                " to verify that links spanning the second column remain independently clickable.",
            )
        }

        composeRule.setContent {
            TW.Columns(
                text = annotated,
                count = 2,
                columnGap = 24.dp,
                textStyle = TextStyle(fontSize = 14.sp),
                modifier = Modifier.width(480.dp).testTag("columns-links"),
            )
        }

        composeRule.waitForIdle()
        val containerBounds = composeRule.onNodeWithTag("columns-links").getUnclippedBoundsInRoot()
        assertEquals(480f, containerBounds.width.value, 1f)
        assertTrue(
            "Expected positive height for two-column links",
            containerBounds.height.value > 0f,
        )

        val linkNodes = composeRule.onAllNodes(hasClickAction())
        linkNodes.fetchSemanticsNodes().let { nodes ->
            assertEquals("Expected two clickable link nodes across columns", 2, nodes.size)
        }

        val link0Bounds = linkNodes[0].getUnclippedBoundsInRoot()
        val link1Bounds = linkNodes[1].getUnclippedBoundsInRoot()
        val midpointX = containerBounds.left + containerBounds.width / 2
        assertTrue(
            "First link should reside in left column (link0.right=${link0Bounds.right}, midpoint=$midpointX)",
            link0Bounds.right <= midpointX,
        )
        assertTrue(
            "Second link should reside in right column (link1.left=${link1Bounds.left}, midpoint=$midpointX)",
            link1Bounds.left >= midpointX - 12.dp,
        )

        linkNodes[0].performClick()
        composeRule.waitForIdle()
        assertEquals(listOf("https://example.com/alpha"), clickedUrls)

        linkNodes[1].performClick()
        composeRule.waitForIdle()
        assertEquals(
            listOf("https://example.com/alpha", "https://example.com/beta"),
            clickedUrls,
        )
    }
}
