package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.intl.LocaleList
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class HyphenationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeNoneIgnoresSoftHyphensWhileAutoChangesDictionaryBreaksWithoutChangingSource() {
        val automatic = mutableStateOf(false)
        val text = "ack\u00adnowledgement ack\u00adnowledgement"
        val plain = text.replace("\u00ad", "")
        val results = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            val base = TextStyle(fontSize = 20.sp, localeList = LocaleList("en-US"), lineBreak = LineBreak.Paragraph)
            val style = if (automatic.value) base.hyphensAuto() else base.hyphensNone()
            Column {
                BasicText(text, Modifier.width(100.dp), style = style, onTextLayout = { results["soft"] = it })
                BasicText(plain, Modifier.width(100.dp), style = style, onTextLayout = { results["plain"] = it })
            }
        }
        var originalPlain: List<Int>? = null
        for (auto in listOf(false, true, false)) {
            compose.runOnIdle { automatic.value = auto }
            compose.waitForIdle()
            compose.runOnIdle {
                val soft = results.getValue("soft")
                val bare = results.getValue("plain")
                assertEquals(text, soft.layoutInput.text.text)
                assertTrue(soft.lineCount > 1 && bare.lineCount > 1)
                val softEnds = (0 until soft.lineCount).map { soft.getLineEnd(it) }
                val plainEnds = (0 until bare.lineCount).map { bare.getLineEnd(it) }
                if (!auto) {
                    assertTrue(softEnds.none { it > 0 && text[it - 1] == '\u00ad' })
                    if (originalPlain == null) originalPlain = plainEnds
                    else assertEquals(originalPlain, plainEnds)
                } else assertTrue("automatic mode changes dictionary-based breaks", originalPlain != plainEnds)
            }
        }
    }
}
