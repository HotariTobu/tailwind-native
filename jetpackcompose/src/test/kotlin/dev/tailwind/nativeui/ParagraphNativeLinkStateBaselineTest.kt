package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalInputModeManager
import androidx.compose.ui.input.InputMode
import androidx.compose.ui.input.InputModeManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.*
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
class ParagraphNativeLinkStateBaselineTest {
    @get:Rule val compose = androidx.compose.ui.test.junit4.v2.createAndroidComposeRule<ComponentActivity>()
    @Test fun nativeBasicTextHoverAndPressStylesActuallyChangeItsContinuousLayout() {
        var layout: TextLayoutResult? = null
        val source = AnnotatedString.Builder().apply {
            append("alpha link bravo")
            addLink(LinkAnnotation.Clickable("link", TextLinkStyles(style = SpanStyle(fontSize = 18.sp),
                hoveredStyle = SpanStyle(fontSize = 26.sp), pressedStyle = SpanStyle(fontSize = 28.sp)), LinkInteractionListener { }), 6, 10)
        }.toAnnotatedString()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                BasicText(source, Modifier.width(300.dp).testTag("native"), TextStyle(fontSize = 18.sp), onTextLayout = { layout = it })
            }
        }
        fun size() = compose.runOnIdle { layout!!.layoutInput.text.spanStyles.last { it.start == 6 && it.end == 10 }.item.fontSize }
        assertEquals(18.sp, size())
        val originalAdvance = compose.runOnIdle { layout!!.getBoundingBox(8).width }
        val point = compose.runOnIdle { layout!!.getBoundingBox(8).center }
        compose.onNodeWithTag("native").performMouseInput { enter(point) }
        assertEquals(26.sp, size())
        compose.runOnIdle { assertTrue(layout!!.getBoundingBox(8).width > originalAdvance) }
        compose.onNodeWithTag("native").performMouseInput { exit() }
        assertEquals(18.sp, size())
        val press = compose.runOnIdle { layout!!.getBoundingBox(8).center }
        compose.onNodeWithTag("native").performTouchInput { down(press) }
        assertEquals(28.sp, size())
        compose.runOnIdle { assertTrue(layout!!.getBoundingBox(8).width > originalAdvance) }
        compose.onNodeWithTag("native").performTouchInput { up() }
        assertEquals(18.sp, size())
    }
    @Test fun nativeLinkFocusIsPerSourceRangeAndMovesThroughActualForwardTab() {
        var layout: TextLayoutResult? = null
        lateinit var focus: androidx.compose.ui.focus.FocusManager
        lateinit var inputMode: InputModeManager
        val requester = FocusRequester()
        val source = AnnotatedString.Builder().apply {
            append("alpha first bravo second")
            for ((tag, from, to) in listOf(Triple("first", 6, 11), Triple("second", 18, 24)))
                addLink(LinkAnnotation.Clickable(tag, TextLinkStyles(style = SpanStyle(fontSize = 18.sp),
                    focusedStyle = SpanStyle(fontSize = 24.sp)), LinkInteractionListener { }), from, to)
        }.toAnnotatedString()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                focus = LocalFocusManager.current
                inputMode = LocalInputModeManager.current
                BasicText(source, Modifier.width(300.dp).focusRequester(requester).testTag("native"), TextStyle(fontSize = 18.sp), onTextLayout = { layout = it })
            }
        }
        fun sizes() = compose.runOnIdle { listOf(6, 18).map { start -> layout!!.layoutInput.text.spanStyles.last { it.start == start }.item.fontSize } }
        val firstAdvance = compose.runOnIdle { layout!!.getBoundingBox(8).width }
        compose.runOnIdle {
            assertTrue(inputMode.requestInputMode(InputMode.Keyboard))
            assertEquals(InputMode.Keyboard, inputMode.inputMode)
            assertTrue(requester.requestFocus())
        }
        assertEquals(listOf(24.sp, 18.sp), sizes())
        compose.runOnIdle { assertTrue(layout!!.getBoundingBox(8).width > firstAdvance) }
        compose.onNodeWithTag("native").performKeyInput { pressKey(Key.Tab) }
        assertEquals(listOf(18.sp, 24.sp), sizes())
        compose.runOnIdle { assertEquals(firstAdvance, layout!!.getBoundingBox(8).width, 0.01f) }
        compose.runOnIdle { focus.clearFocus() }
        assertEquals(listOf(18.sp, 18.sp), sizes())
    }
}
