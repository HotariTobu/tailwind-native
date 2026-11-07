package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextIndent
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class ResponsiveTextVariantsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeRichTextFollowsThemeRangesAndOrientation() {
        val width = mutableStateOf(80f)
        val highlight = mutableStateOf(Color.Green)
        val highlightToken = TW.ThemeColor("highlight", Color.Cyan, opacityPercent = 50f)
        val minimum = TW.ThemeBreakpoint("panel", 200f)
        val maximum = TW.ThemeBreakpoint("wide", 250f)
        var nativeLayout: TextLayoutResult? = null
        compose.setContent {
            TWTheme(colors = mapOf("highlight" to highlight.value), breakpoints = mapOf("panel" to 100f, "wide" to 160f)) {
                val w = width.value
                val span = SpanStyle(color = Color.Black, fontWeight = FontWeight.Normal)
                    .below(minimum, width = w) { text(Color.Red) }
                    .at(minimum, until = maximum, width = w) { text(highlightToken) }
                    .at(minWidth = 100f, maxWidth = 160f, width = w) { copy(fontWeight = FontWeight.Bold) }
                    .portrait(w, 100f) { copy(textDecoration = TextDecoration.Underline) }
                    .landscape(w, 100f) { copy(fontStyle = FontStyle.Italic) }
                val paragraph = ParagraphStyle(textAlign = TextAlign.Left)
                    .below(minimum, width = w) { copy(textAlign = TextAlign.Center) }
                    .at(minimum, until = maximum, width = w) { copy(textAlign = TextAlign.Right) }
                    .at(minWidth = 100f, maxWidth = 160f, width = w) { copy(textIndent = TextIndent(8.sp)) }
                    .portrait(w, 100f) { copy(lineHeight = 24.sp) }
                    .landscape(w, 100f) { copy(lineHeight = 32.sp) }
                val text = buildAnnotatedString {
                    withStyle(paragraph) { withStyle(span) { append("Native text") } }
                }
                BasicText(text, Modifier.width(180.dp), onTextLayout = { nativeLayout = it })
            }
        }

        fun check(color: Color, align: TextAlign, inRange: Boolean, portrait: Boolean) {
            compose.waitForIdle()
            compose.runOnIdle {
                val layout = requireNotNull(nativeLayout)
                val span = layout.layoutInput.text.spanStyles.single().item
                val paragraph = layout.layoutInput.text.paragraphStyles.single().item
                assertEquals(color, span.color)
                assertEquals(if (inRange) FontWeight.Bold else FontWeight.Normal, span.fontWeight)
                assertEquals(if (portrait) TextDecoration.Underline else null, span.textDecoration)
                assertEquals(if (portrait) null else FontStyle.Italic, span.fontStyle)
                assertEquals(align, paragraph.textAlign)
                assertEquals(if (inRange) TextIndent(8.sp) else null, paragraph.textIndent)
                assertEquals(if (portrait) 24.sp else 32.sp, paragraph.lineHeight)
                assertEquals(align != TextAlign.Left, layout.getLineLeft(0) > 0f)
            }
        }

        check(Color.Red, TextAlign.Center, inRange = false, portrait = true)
        compose.runOnIdle { width.value = 100f }
        check(Color.Green.copy(alpha = 0.5f), TextAlign.Right, inRange = true, portrait = true)
        compose.runOnIdle { highlight.value = Color.Blue }
        check(Color.Blue.copy(alpha = 0.5f), TextAlign.Right, inRange = true, portrait = true)
        compose.runOnIdle { width.value = 160f }
        check(Color.Black, TextAlign.Left, inRange = false, portrait = false)
    }
}
