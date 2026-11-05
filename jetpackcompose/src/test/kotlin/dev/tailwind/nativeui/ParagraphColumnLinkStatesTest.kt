package dev.tailwind.nativeui

import android.view.View
import android.view.ViewGroup
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.text.*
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
class ParagraphColumnLinkStatesTest {
    @get:Rule val compose = androidx.compose.ui.test.junit4.v2.createAndroidComposeRule<ComponentActivity>()
    @Test fun nativeLinkFocusHoverPressRemeasureAndPaintTheSameParagraphAndKeepFocusTargets() {
        val clicks = mutableListOf<String>()
        val styles = TextLinkStyles(SpanStyle(fontSize = 18.sp, color = Color.Blue),
            focusedStyle = SpanStyle(fontSize = 24.sp, color = Color.Magenta),
            hoveredStyle = SpanStyle(fontSize = 26.sp, color = Color.Green),
            pressedStyle = SpanStyle(fontSize = 28.sp, color = Color.Red))
        fun source(generation: Int) = AnnotatedString.Builder().apply {
            append("alpha first bravo second delta echo")
            addLink(LinkAnnotation.Clickable("first", styles, LinkInteractionListener { clicks.add("first$generation") }), 6, 11)
            addLink(LinkAnnotation.Clickable("second", styles, LinkInteractionListener { clicks.add("second$generation") }), 18, 24)
        }.toAnnotatedString()
        val text = mutableStateOf(source(0))
        val count = mutableStateOf(2)
        lateinit var mode: InputModeManager
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                mode = LocalInputModeManager.current
                TW.Columns(text.value, Modifier.width(300.dp).testTag("owned"), TextStyle(fontSize = 18.sp, color = Color.Black), count = count.value, columnGap = 10.dp)
            }
        }
        fun locate(view: View): TWNativeParagraphColumnView? = if (view is TWNativeParagraphColumnView) view else
            (view as? ViewGroup)?.let { group -> (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) } }
        val owner = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
        val first = compose.runOnIdle { owner.getChildAt(0) }
        val second = compose.runOnIdle { owner.getChildAt(1) }
        fun sizes() = compose.runOnIdle { listOf(6, 18).map { start -> owner.flow.layout.layoutInput.text.spanStyles.last { it.start == start }.item.fontSize } }
        fun point(offset: Int) = compose.runOnIdle { owner.flow.layout.getBoundingBox(offset).center + owner.flow.lineForOffset(offset).translation }
        fun motion(action: Int, point: androidx.compose.ui.geometry.Offset, hover: Boolean = false) = compose.runOnIdle {
            val now = android.os.SystemClock.uptimeMillis()
            val event = MotionEvent.obtain(now, now, action, point.x, point.y, 0).apply { source = if (hover) android.view.InputDevice.SOURCE_MOUSE else android.view.InputDevice.SOURCE_TOUCHSCREEN }
            if (hover) owner.dispatchGenericMotionEvent(event) else owner.dispatchTouchEvent(event)
            event.recycle()
        }
        fun painted(color: Color) = compose.runOnIdle {
            val bitmap = android.graphics.Bitmap.createBitmap(owner.width, owner.height, android.graphics.Bitmap.Config.ARGB_8888)
            owner.draw(android.graphics.Canvas(bitmap))
            val pixels = IntArray(bitmap.width * bitmap.height)
            bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
            bitmap.recycle()
            pixels.any { pixel -> android.graphics.Color.alpha(pixel) > 100 &&
                (if (color == Color.Green) android.graphics.Color.green(pixel) > 150 && android.graphics.Color.red(pixel) < 50 && android.graphics.Color.blue(pixel) < 50
                 else if (color == Color.Red) android.graphics.Color.red(pixel) > 150 && android.graphics.Color.green(pixel) < 50 && android.graphics.Color.blue(pixel) < 50
                 else android.graphics.Color.red(pixel) > 150 && android.graphics.Color.blue(pixel) > 150 && android.graphics.Color.green(pixel) < 50) }
        }
        assertEquals(listOf(18.sp, 18.sp), sizes())
        val advance = compose.runOnIdle { owner.flow.layout.getBoundingBox(8).width }
        motion(MotionEvent.ACTION_HOVER_ENTER, point(8), true)
        assertEquals(listOf(26.sp, 18.sp), sizes())
        assertTrue(painted(Color.Green))
        motion(MotionEvent.ACTION_HOVER_EXIT, point(8), true)
        assertEquals(listOf(18.sp, 18.sp), sizes())
        motion(MotionEvent.ACTION_DOWN, point(8))
        assertEquals(listOf(28.sp, 18.sp), sizes())
        assertTrue(painted(Color.Red))
        motion(MotionEvent.ACTION_CANCEL, point(8))
        assertEquals(listOf(18.sp, 18.sp), sizes())
        compose.runOnIdle {
            mode.requestInputMode(InputMode.Keyboard)
            val focused = first.requestFocus()
            assertFalse("actual native touch mode ended", owner.isInTouchMode)
            assertEquals(InputMode.Keyboard, mode.inputMode)
            assertTrue("actual native child requestFocus", focused)
            assertTrue(first.isFocused)
            owner.selection = TextRange(0, 5)
        }
        assertEquals(listOf(24.sp, 18.sp), sizes())
        assertTrue(painted(Color.Magenta))
        compose.runOnIdle { assertTrue(owner.flow.layout.getBoundingBox(8).width > advance) }
        compose.runOnIdle { assertSame(second, first.focusSearch(View.FOCUS_FORWARD)) }
        compose.onNodeWithTag("owned").performKeyInput { pressKey(Key.Tab) }
        compose.runOnIdle { assertTrue(second.isFocused) }
        assertEquals(listOf(18.sp, 24.sp), sizes())
        compose.runOnIdle {
            fun shortcut(code: Int) = owner.dispatchKeyShortcutEvent(android.view.KeyEvent(0, 0, android.view.KeyEvent.ACTION_DOWN, code, 0, android.view.KeyEvent.META_CTRL_ON))
            assertTrue(second.isFocused)
            assertTrue(shortcut(android.view.KeyEvent.KEYCODE_A))
            assertTrue(shortcut(android.view.KeyEvent.KEYCODE_C))
            val clipboard = compose.activity.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
            assertEquals(text.value.text, clipboard.primaryClip!!.getItemAt(0).text.toString())
            assertTrue(owner.performAccessibilityAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_SET_SELECTION, android.os.Bundle().apply {
                putInt(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, 0)
                putInt(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, 5)
            }))
            assertTrue(second.isFocused)
        }
        compose.runOnIdle { text.value = source(1); count.value = 3 }
        compose.runOnIdle {
            assertSame(owner, locate(compose.activity.window.decorView))
            assertSame(first, owner.getChildAt(0)); assertSame(second, owner.getChildAt(1))
            assertTrue(second.isFocused)
            assertEquals(TextRange(0, 5), owner.selection)
            assertEquals(text.value.text, owner.flow.layout.layoutInput.text.text)
        }
        compose.onNodeWithTag("owned").performKeyInput { keyDown(Key.Enter) }
        assertEquals(listOf(18.sp, 28.sp), sizes())
        assertTrue(painted(Color.Red))
        compose.onNodeWithTag("owned").performKeyInput { keyUp(Key.Enter) }
        assertEquals(listOf(18.sp, 24.sp), sizes())
        compose.runOnIdle { assertEquals(listOf("second1"), clicks) }
    }
    @Test fun multilineColumnLinkRejectsBlankUnionAndRetainsNativeFocusThroughRtlAndFontScale() {
        val raw = "alpha bravo charlie delta echo foxtrot golf hotel india juliet ".repeat(2)
        val longEnd = raw.length - 35
        val secondStart = raw.length - 20
        val styles = TextLinkStyles(SpanStyle(fontSize = 18.sp), focusedStyle = SpanStyle(fontSize = 22.sp),
            hoveredStyle = SpanStyle(fontSize = 24.sp), pressedStyle = SpanStyle(fontSize = 26.sp))
        val clicks = mutableListOf<String>()
        val source = AnnotatedString.Builder(raw).apply {
            addLink(LinkAnnotation.Clickable("long", styles, LinkInteractionListener { clicks.add("long") }), 6, longEnd)
            addLink(LinkAnnotation.Clickable("second", styles, LinkInteractionListener { clicks.add("second") }), secondStart, secondStart + 10)
        }.toAnnotatedString()
        val scale = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        lateinit var input: InputModeManager
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value), androidx.compose.ui.platform.LocalLayoutDirection provides if (rtl.value) androidx.compose.ui.unit.LayoutDirection.Rtl else androidx.compose.ui.unit.LayoutDirection.Ltr) {
                input = LocalInputModeManager.current
                TW.Columns(source, Modifier.width(300.dp).testTag("multi"), TextStyle(fontSize = 18.sp), count = 3, columnGap = 10.dp)
            }
        }
        fun locate(view: View): TWNativeParagraphColumnView? = if (view is TWNativeParagraphColumnView) view else
            (view as? ViewGroup)?.let { group -> (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) } }
        val owner = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
        val first = compose.runOnIdle { owner.getChildAt(0) }
        val second = compose.runOnIdle { owner.getChildAt(1) }
        fun size(start: Int) = compose.runOnIdle { owner.flow.layout.layoutInput.text.spanStyles.last { it.start == start }.item.fontSize }
        compose.runOnIdle { input.requestInputMode(InputMode.Keyboard); assertEquals(InputMode.Keyboard, input.inputMode); assertTrue(first.requestFocus()); owner.selection = TextRange(0, 5) }
        assertEquals(22.sp, size(6))
        val initialAdvance = compose.runOnIdle { owner.flow.layout.getBoundingBox(8).width }
        for (direction in listOf(true, false)) for (fontScale in listOf(1f, 1.5f)) {
            compose.runOnIdle { rtl.value = direction; scale.value = fontScale }
            compose.runOnIdle {
                assertSame(owner, locate(compose.activity.window.decorView))
                assertSame(first, owner.getChildAt(0)); assertSame(second, owner.getChildAt(1))
                assertTrue(first.isFocused)
                assertEquals(TextRange(0, 5), owner.selection)
                assertEquals(source.text, owner.flow.layout.layoutInput.text.text)
                assertEquals(source.getLinkAnnotations(0, source.length), owner.flow.layout.layoutInput.text.getLinkAnnotations(0, source.length))
                assertEquals(fontScale, owner.flow.layout.layoutInput.density.fontScale, 0f)
                if (fontScale > 1f) assertTrue(owner.flow.layout.getBoundingBox(8).width > initialAdvance)
                assertSame(second, first.focusSearch(View.FOCUS_FORWARD))
            }
        }
        val blank = compose.runOnIdle {
            val point = androidx.compose.ui.geometry.Offset(owner.flow.geometry.width + 5f, first.top + first.height / 2f)
            assertTrue(android.graphics.Rect(first.left, first.top, first.right, first.bottom).contains(point.x.toInt(), point.y.toInt()))
            assertTrue((6 until longEnd).none { owner.flow.layout.getBoundingBox(it).translate(owner.flow.lineForOffset(it).translation).contains(point) })
            point
        }
        fun event(action: Int, point: androidx.compose.ui.geometry.Offset, hover: Boolean) = compose.runOnIdle {
            val now = android.os.SystemClock.uptimeMillis()
            val event = MotionEvent.obtain(now, now, action, point.x, point.y, 0).apply { this.source = if (hover) android.view.InputDevice.SOURCE_MOUSE else android.view.InputDevice.SOURCE_TOUCHSCREEN }
            if (hover) owner.dispatchGenericMotionEvent(event) else owner.dispatchTouchEvent(event)
            event.recycle()
        }
        event(MotionEvent.ACTION_HOVER_ENTER, blank, true)
        assertEquals(22.sp, size(6))
        event(MotionEvent.ACTION_DOWN, blank, false)
        assertEquals(22.sp, size(6))
        event(MotionEvent.ACTION_UP, blank, false)
        compose.runOnIdle { assertTrue(clicks.isEmpty()); assertTrue(first.isFocused) }
        val glyph = compose.runOnIdle { owner.flow.layout.getBoundingBox(8).center + owner.flow.lineForOffset(8).translation }
        event(MotionEvent.ACTION_HOVER_MOVE, glyph, true)
        assertEquals(24.sp, size(6))
        event(MotionEvent.ACTION_HOVER_EXIT, glyph, true)
        assertEquals(22.sp, size(6))
        compose.onNodeWithTag("multi").performKeyInput { pressKey(Key.Tab) }
        compose.runOnIdle { assertTrue(second.isFocused) }
        assertEquals(18.sp, size(6)); assertEquals(22.sp, size(secondStart))
    }

}
