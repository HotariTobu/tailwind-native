package dev.tailwind.nativeui

import android.content.Context
import android.text.Spanned
import android.text.style.URLSpan
import android.text.style.ClickableSpan
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.text.selection.rememberSelectionState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.click
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.LinkInteractionListener
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphComposeBehaviorBaselineTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun nativeBasicTextStylesLinksAndRoutesListenerBeforeUriHandler() {
        val clicks = mutableListOf<LinkAnnotation>()
        val uris = mutableListOf<String>()
        val source = AnnotatedString.Builder().apply {
            append("alpha bravo link dest")
            addLink(LinkAnnotation.Url("https://example.invalid/listener", TextLinkStyles(SpanStyle(color = Color.Blue,
                textDecoration = TextDecoration.Underline, fontSize = 24.sp)), LinkInteractionListener { clicks.add(it) }), 12, 16)
            addLink(LinkAnnotation.Url("https://example.invalid/uri"), 17, 21)
        }.toAnnotatedString()
        var layout: TextLayoutResult? = null
        var platform: android.view.View? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalUriHandler provides object : UriHandler {
                override fun openUri(uri: String) { uris.add(uri) }
            }) {
                platform = LocalView.current
                BasicText(source, Modifier.width(280.dp).testTag("text"), TextStyle(fontSize = 18.sp), onTextLayout = { layout = it })
            }
        }
        compose.runOnIdle {
            assertTrue(layout!!.layoutInput.text.spanStyles.any { it.start == 12 && it.end == 16 && it.item.fontSize == 24.sp })
        }
        val first = compose.runOnIdle { layout!!.getBoundingBox(14).center }
        compose.onNodeWithTag("text").performTouchInput { click(first) }
        compose.runOnIdle { assertEquals(1, clicks.size); assertTrue(uris.isEmpty()) }
        val second = compose.runOnIdle { layout!!.getBoundingBox(19).center }
        compose.onNodeWithTag("text").performTouchInput { click(second) }
        compose.runOnIdle { assertEquals(listOf("https://example.invalid/uri"), uris) }
        val id = compose.onNodeWithTag("text").fetchSemanticsNode().id
        compose.runOnIdle {
            val node = platform!!.accessibilityNodeProvider.createAccessibilityNodeInfo(id)!!
            val text = node.text
            println("BasicText AX class=${node.className} text=$text spans=" + (text as? Spanned)?.getSpans(0, text.length, ClickableSpan::class.java)?.size)
            assertTrue(text is Spanned)
            assertTrue((text as Spanned).getSpans(0, text.length, ClickableSpan::class.java).size >= 2)
        }
    }
    @Suppress("DEPRECATION")
    @Test fun selectionContainerKeyboardCopyRetainsActualComposeSpanStyles() {
        val source = AnnotatedString.Builder().apply {
            append("alpha bravo link charlie")
            addStyle(SpanStyle(fontWeight = FontWeight.Bold, color = Color.Red), 6, 11)
            addLink(LinkAnnotation.Url("https://example.invalid/link"), 12, 16)
        }.toAnnotatedString()
        lateinit var state: androidx.compose.foundation.text.selection.SelectionState
        lateinit var clipboard: androidx.compose.ui.platform.ClipboardManager
        val requester = FocusRequester()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                clipboard = LocalClipboardManager.current
                state = rememberSelectionState()
                SelectionContainer(state, Modifier.width(280.dp).focusRequester(requester).testTag("selection")) {
                    BasicText(source, style = TextStyle(fontSize = 18.sp))
                }
            }
        }
        compose.runOnIdle { requester.requestFocus() }
        compose.onNodeWithTag("selection").performKeyInput { keyDown(Key.CtrlLeft); pressKey(Key.A); keyUp(Key.CtrlLeft) }
        compose.runOnIdle { println("BasicText CTRL_A selected=" + state.selectedTexts.map { it.text }) }
        compose.runOnIdle { state.select(TextRange(6, 16)) }
        compose.onNodeWithTag("selection").performKeyInput { keyDown(Key.CtrlLeft); pressKey(Key.C); keyUp(Key.CtrlLeft) }
        compose.runOnIdle {
            val copied = clipboard.getText()!!
            assertEquals("bravo link", copied.text)
            assertTrue(copied.spanStyles.any { it.item.fontWeight == FontWeight.Bold && it.item.color == Color.Red })
            val native = (compose.activity.getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager).primaryClip!!.getItemAt(0).text
            val urls = (native as? Spanned)?.getSpans(0, native.length, URLSpan::class.java)?.size ?: 0
            println("BasicText rich copy styles=${copied.spanStyles.size} links=${copied.getLinkAnnotations(0, copied.length).size} nativeURLs=$urls")
        }
    }
}
