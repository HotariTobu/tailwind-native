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
import androidx.compose.ui.text.TextStyle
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
        val colors = mutableMapOf<String, Color>()
        compose.setContent {
            Column {
                Sample("screen", colors)
                TWPrintMode {
                    Sample("print", colors)
                    TWPrintMode(false) { Sample("nested", colors) }
                }
            }
        }
        compose.onNodeWithTag("screen").assertWidthIsEqualTo(20.dp)
        compose.onNodeWithTag("print").assertWidthIsEqualTo(40.dp)
        compose.onNodeWithTag("nested").assertWidthIsEqualTo(20.dp)
        compose.runOnIdle {
            assertEquals(mapOf("screen" to Color.Black, "print" to Color.Red, "nested" to Color.Black), colors)
        }
    }

    @Composable
    private fun Sample(tag: String, colors: MutableMap<String, Color>) {
        Box(Modifier.w(5).h(5).print { w(10) }.testTag(tag))
        BasicText(tag, style = TextStyle(color = Color.Black).print { copy(color = Color.Red) },
            onTextLayout = { colors[tag] = it.layoutInput.style.color })
    }
}
