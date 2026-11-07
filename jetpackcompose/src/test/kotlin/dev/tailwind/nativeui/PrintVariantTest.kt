package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertWidthIsEqualTo
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class PrintVariantTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun printModeScopesLayoutAndNativeTextStyle() {
        val layouts = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            Column {
                Sample("screen", layouts)
                TWPrintMode {
                    Sample("print", layouts)
                    TWPrintMode(false) { Sample("nested", layouts) }
                }
            }
        }
        compose.onNodeWithTag("screen").assertWidthIsEqualTo(20.dp)
        compose.onNodeWithTag("print").assertWidthIsEqualTo(40.dp)
        compose.onNodeWithTag("nested").assertWidthIsEqualTo(20.dp)
        compose.runOnIdle {
            assertEquals(setOf("screen", "print", "nested"), layouts.keys)
            for ((tag, layout) in layouts) {
                val printing = tag == "print"
                assertEquals(if (printing) Color.Red else Color.Black, layout.layoutInput.style.color)
                assertEquals(if (printing) FontWeight.Bold else FontWeight.Normal,
                    layout.layoutInput.text.spanStyles.single().item.fontWeight)
                assertEquals(if (printing) TextAlign.Right else TextAlign.Left,
                    layout.layoutInput.text.paragraphStyles.single().item.textAlign)
                assertEquals(printing, layout.getLineLeft(0) > 0f)
            }
        }
    }

    @Composable
    private fun Sample(tag: String, layouts: MutableMap<String, TextLayoutResult>) {
        Box(Modifier.w(5).h(5).print { w(10) }.testTag(tag))
        val span = SpanStyle(fontWeight = FontWeight.Normal).print { copy(fontWeight = FontWeight.Bold) }
        val paragraph = ParagraphStyle(textAlign = TextAlign.Left).print { copy(textAlign = TextAlign.Right) }
        val text = buildAnnotatedString {
            withStyle(paragraph) { withStyle(span) { append(tag) } }
        }
        BasicText(text, modifier = Modifier.w(30),
            style = TextStyle(color = Color.Black).print { copy(color = Color.Red) },
            onTextLayout = { layouts[tag] = it })
    }
}
