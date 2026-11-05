package dev.tailwind.nativeui

import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.LinkInteractionListener
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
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
@Config(sdk = [31, 37], qualifiers = "w400dp-h800dp-mdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphWhitespaceLinkStatesTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun originalLinkTargetsKeepNativeFocusTabStylesAndPressedStateWhileHoverRehitsMovedGlyphs() {
        val raw = " A          LINK      Z"
        val start = raw.indexOf("LINK")
        val clicks = mutableListOf<String>()
        val styles = TextLinkStyles(SpanStyle(fontSize = 20.sp, color = Color.Blue),
            focusedStyle = SpanStyle(fontSize = 24.sp, color = Color.Magenta),
            hoveredStyle = SpanStyle(color = Color.Green), pressedStyle = SpanStyle(fontSize = 28.sp, color = Color.Red))
        val source = AnnotatedString.Builder(raw).apply {
            // The first raw range includes discarded leading whitespace; an
            // inverse offset guess cannot recover this declaration's identity.
            addLink(LinkAnnotation.Clickable("a", styles, LinkInteractionListener { clicks.add("a") }), 0, 2)
            addLink(LinkAnnotation.Clickable("link", styles, LinkInteractionListener { clicks.add("link") }), start, start + 4)
            addLink(LinkAnnotation.Clickable("z", styles, LinkInteractionListener { clicks.add("z") }), raw.lastIndexOf('Z'), raw.length)
        }.toAnnotatedString()
        val mode = mutableStateOf<TWParagraphWhitespace?>(TWParagraphWhitespace.Pre)
        lateinit var input: InputModeManager
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                input = LocalInputModeManager.current
                TW.Columns(source, Modifier.width(50.dp).testTag("whitespace-links"),
                    TextStyle(fontSize = 18.sp, color = Color.Black), count = 1, columnGap = 0.dp, whitespace = mode.value)
            }
        }
        fun locate(view: View): TWNativeParagraphColumnView? = (view as? TWNativeParagraphColumnView) ?: (view as? ViewGroup)?.let { group ->
            (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) }
        }
        val owner = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
        val first = compose.runOnIdle { owner.getChildAt(0) }
        val second = compose.runOnIdle { owner.getChildAt(1) }
        val third = compose.runOnIdle { owner.getChildAt(2) }
        fun span() = compose.runOnIdle {
            val text = owner.flow.layout.layoutInput.text
            val index = text.text.indexOf("LINK")
            text.spanStyles.last { it.start == index && it.end == index + 4 }.item
        }
        fun point() = compose.runOnIdle {
            val index = owner.flow.layout.layoutInput.text.text.indexOf("LINK") + 3
            owner.flow.layout.getBoundingBox(index).center + owner.flow.lineForOffset(index).translation
        }
        fun hover(action: Int, point: Offset) = compose.runOnIdle {
            val time = android.os.SystemClock.uptimeMillis()
            val event = MotionEvent.obtain(time, time, action, point.x, point.y, 0).apply { this.source = android.view.InputDevice.SOURCE_MOUSE }
            owner.dispatchGenericMotionEvent(event); event.recycle()
        }
        fun painted(color: Color) = compose.runOnIdle {
            val bitmap = android.graphics.Bitmap.createBitmap(owner.width, owner.height, android.graphics.Bitmap.Config.ARGB_8888)
            owner.draw(android.graphics.Canvas(bitmap))
            val pixels = IntArray(bitmap.width * bitmap.height)
            bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height); bitmap.recycle()
            pixels.any { pixel -> android.graphics.Color.alpha(pixel) > 100 && when (color) {
                Color.Green -> android.graphics.Color.green(pixel) > 150 && android.graphics.Color.red(pixel) < 50 && android.graphics.Color.blue(pixel) < 50
                Color.Red -> android.graphics.Color.red(pixel) > 150 && android.graphics.Color.green(pixel) < 50 && android.graphics.Color.blue(pixel) < 50
                else -> android.graphics.Color.red(pixel) > 150 && android.graphics.Color.blue(pixel) > 150 && android.graphics.Color.green(pixel) < 50
            } }
        }
        compose.runOnIdle {
            input.requestInputMode(InputMode.Keyboard)
            assertFalse(owner.isInTouchMode)
            assertTrue(second.requestFocus())
            owner.selection = TextRange(start, start + 2)
        }
        assertEquals(24.sp, span().fontSize); assertTrue(painted(Color.Magenta))
        val oldHover = point()
        hover(MotionEvent.ACTION_HOVER_ENTER, oldHover)
        compose.runOnIdle { assertTrue(second.isHovered) }
        assertEquals(Color.Green, span().color); assertTrue(painted(Color.Green))
        compose.runOnIdle { mode.value = TWParagraphWhitespace.Nowrap }
        compose.runOnIdle {
            assertSame(second, owner.getChildAt(1)); assertTrue(second.isFocused)
            assertFalse("A stationary pointer must not retain hover after its glyph moved", second.isHovered)
        }
        assertEquals(Color.Magenta, span().color)
        hover(MotionEvent.ACTION_HOVER_MOVE, point())
        compose.runOnIdle { assertTrue(second.isHovered) }
        hover(MotionEvent.ACTION_HOVER_EXIT, point())
        for (value in listOf(TWParagraphWhitespace.Pre, TWParagraphWhitespace.Nowrap, null, TWParagraphWhitespace.Pre, TWParagraphWhitespace.Nowrap)) {
            compose.runOnIdle { mode.value = value }
            compose.runOnIdle {
                assertSame(owner, locate(compose.activity.window.decorView))
                assertSame(first, owner.getChildAt(0)); assertSame(second, owner.getChildAt(1)); assertSame(third, owner.getChildAt(2))
                assertTrue(second.isFocused)
                val text = owner.flow.layout.layoutInput.text.text
                assertEquals("LI", text.substring(owner.selection.min, owner.selection.max))
                assertSame(second, first.focusSearch(View.FOCUS_FORWARD))
                assertTrue(first.requestFocus())
            }
            compose.onNodeWithTag("whitespace-links").performKeyInput { pressKey(Key.Tab) }
            compose.runOnIdle {
                assertTrue(second.isFocused)
                assertTrue(owner.dispatchKeyShortcutEvent(android.view.KeyEvent(0, 0, android.view.KeyEvent.ACTION_DOWN,
                    android.view.KeyEvent.KEYCODE_C, 0, android.view.KeyEvent.META_CTRL_ON)))
                val clipboard = compose.activity.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
                assertEquals("LI", clipboard.primaryClip!!.getItemAt(0).text.toString())
            }
            assertEquals(24.sp, span().fontSize); assertEquals(Color.Magenta, span().color)
            assertTrue(painted(Color.Magenta))
        }
        compose.onNodeWithTag("whitespace-links").performKeyInput { keyDown(Key.Enter) }
        for (value in listOf(TWParagraphWhitespace.Pre, TWParagraphWhitespace.Nowrap, null)) {
            compose.runOnIdle { mode.value = value }
            compose.runOnIdle { assertSame(second, owner.getChildAt(1)); assertTrue(second.isFocused && second.isPressed) }
            assertEquals(28.sp, span().fontSize); assertEquals(Color.Red, span().color); assertTrue(painted(Color.Red))
        }
        compose.onNodeWithTag("whitespace-links").performKeyInput { keyUp(Key.Enter) }
        compose.runOnIdle { assertEquals(listOf("link"), clicks); assertTrue(second.isFocused); assertFalse(second.isPressed) }
    }
}
