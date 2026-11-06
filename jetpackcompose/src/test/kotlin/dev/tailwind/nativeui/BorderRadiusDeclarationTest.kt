package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.border as nativeBorder
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.foundation.clickable
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.click
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Constraints
import android.view.inputmethod.EditorInfo
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip as nativeClip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class BorderRadiusDeclarationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun pixels(): IntArray {
        val bounds = compose.onNodeWithTag("canvas").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                val width = bounds.width.roundToInt()
                IntArray(width * bounds.height.roundToInt()).also {
                    bitmap.getPixels(it, 0, width, bounds.left.roundToInt(), bounds.top.roundToInt(), width, bounds.height.roundToInt())
                }
            } finally { bitmap.recycle() }
        }
    }

    @Test fun zeroUtilityBorderReplacesEarlierPaintWhileNativeBordersKeepStacking() {
        val mode = mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val decoration = when (mode.value) {
                    0 -> Modifier.nativeBorder(2.dp, Color.Red).nativeBorder(4.dp, Color.Blue)
                    1 -> Modifier.border(Color.Red, 4f).border(Color.Blue, 0f)
                    else -> Modifier
                }
                Box(Modifier.size(40.dp).background(Color.White).testTag("canvas")) {
                    Box(Modifier.size(40.dp).then(decoration).background(Color.Green))
                }
            }
        }
        val nativeStack = pixels()
        assertEquals(android.graphics.Color.RED, nativeStack[20 * 40 + 1])
        assertEquals(android.graphics.Color.BLUE, nativeStack[20 * 40 + 3])
        assertEquals(android.graphics.Color.GREEN, nativeStack[20 * 40 + 20])
        compose.runOnIdle { mode.value = 2 }
        val noBorder = pixels()
        assertEquals(android.graphics.Color.GREEN, noBorder[20 * 40 + 1])
        compose.runOnIdle { mode.value = 1 }
        assertArrayEquals("The later zero-width utility declares no border", noBorder, pixels())
    }

    @Test fun noneUtilityRadiusReplacesEarlierClipWhileNativeClipsKeepIntersecting() {
        val mode = mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val clipping = when (mode.value) {
                    0 -> Modifier.nativeClip(CircleShape).nativeClip(RectangleShape)
                    1 -> Modifier.nativeClip(CircleShape)
                    2 -> Modifier.rounded(TW.Radius.Full).rounded(TW.Radius.None)
                    else -> Modifier.nativeClip(RectangleShape)
                }
                Box(Modifier.size(40.dp).background(Color.White).testTag("canvas")) {
                    Box(Modifier.size(40.dp).then(clipping).background(Color.Green))
                }
            }
        }
        val nativeIntersection = pixels()
        assertEquals(android.graphics.Color.WHITE, nativeIntersection[1 * 40 + 1])
        assertEquals(android.graphics.Color.GREEN, nativeIntersection[20 * 40 + 20])
        compose.runOnIdle { mode.value = 1 }
        assertArrayEquals("Native clip intersections remain native", pixels(), nativeIntersection)
        compose.runOnIdle { mode.value = 3 }
        val rectangle = pixels()
        assertEquals(android.graphics.Color.GREEN, rectangle[1 * 40 + 1])
        compose.runOnIdle { mode.value = 2 }
        assertArrayEquals("The later none utility declares square corners", rectangle, pixels())
    }
    @Test fun composedResetUpdatesAndRemovalReachTheOriginalNativePainter() {
        val mode = mutableStateOf(0)
        val active = mutableStateOf(false)
        val round = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val decoration = when (mode.value) {
                    0 -> Modifier.nativeBorder(4.dp, Color.Red).background(Color.Green)
                    1 -> Modifier.background(Color.Green)
                    2 -> Modifier.background(Color.Green, CircleShape)
                    3 -> Modifier.background(Color.Green, RectangleShape)
                    else -> if (round.value) Modifier.rounded(TW.Radius.Full).composed {
                        if (active.value) Modifier.rounded(TW.Radius.None) else Modifier
                    }.bg(Color.Green) else Modifier.border(Color.Red, 4f).composed {
                        if (active.value) Modifier.border(Color.Blue, 0f) else Modifier
                    }.bg(Color.Green)
                }
                Box(Modifier.size(40.dp).background(Color.White).testTag("canvas")) {
                    Box(Modifier.size(40.dp).then(decoration))
                }
            }
        }
        val reference = (0..3).map { value -> compose.runOnIdle { mode.value = value }; pixels() }
        for (radius in listOf(false, true)) {
            compose.runOnIdle { round.value = radius; active.value = false; mode.value = 4 }
            // Only the inner composed declaration reads active during this loop.
            for (reset in listOf(false, true, false, true, false)) {
                compose.runOnIdle { active.value = reset }
                assertArrayEquals("radius=$radius reset=$reset", reference[(if (radius) 2 else 0) + if (reset) 1 else 0], pixels())
            }
        }
    }

    @Test fun nativeFirstIntrinsicAndHitTestingFollowTheSelectedRadiusAndKeepForeignClips() {
        val mode = mutableStateOf(0)
        var clicks = 0
        var intrinsic = emptyList<Int>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val clipping = when (mode.value) {
                    0 -> Modifier.nativeClip(CircleShape)
                    1 -> Modifier.nativeClip(RectangleShape)
                    2 -> Modifier.rounded(TW.Radius.Full).rounded(TW.Radius.None)
                    else -> Modifier.nativeClip(CircleShape).rounded(TW.Radius.Full).rounded(TW.Radius.None)
                }
                Layout(content = {
                    Box(Modifier.testTag("hit").size(40.dp).then(clipping)
                        .border(Color.Red, 4f).border(Color.Blue, 0f).clickable { clicks++ }.background(Color.Green))
                }) { children, _ ->
                    val child = children.single()
                    intrinsic = listOf(child.minIntrinsicWidth(Constraints.Infinity), child.maxIntrinsicWidth(Constraints.Infinity),
                        child.minIntrinsicHeight(Constraints.Infinity), child.maxIntrinsicHeight(Constraints.Infinity))
                    val measured = child.measure(Constraints())
                    layout(measured.width, measured.height) { measured.place(0, 0) }
                }
            }
        }
        val cornerHits = mutableListOf<Int>()
        for (value in 0..3) {
            compose.runOnIdle { mode.value = value }
            compose.waitForIdle()
            compose.runOnIdle { assertEquals(listOf(40, 40, 40, 40), intrinsic) }
            val before = clicks
            compose.onNodeWithTag("hit").performTouchInput { click(Offset(1f, 1f)) }
            cornerHits.add(clicks - before)
            val centerBefore = clicks
            compose.onNodeWithTag("hit").performTouchInput { click(Offset(20f, 20f)) }
            compose.runOnIdle { assertEquals(centerBefore + 1, clicks) }
        }
        assertEquals("Utility reset follows the native Rectangle hit shape", cornerHits[1], cornerHits[2])
        assertEquals("Caller native clip still intersects", cornerHits[0], cornerHits[3])
    }

    @Test fun resetDeclarationsKeepNativeInputSelectionCompositionAndAccessibility() {
        val active = mutableStateOf(false)
        val partial = mutableStateOf(false)
        val line = mutableStateOf(TW.LineStyle.Solid)
        lateinit var state: TextFieldState
        var remembered: Any? = null
        var request: PlatformTextInputMethodRequest? = null
        var platform: android.view.View? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (partial.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                platform = LocalView.current
                state = rememberTextFieldState("Keep")
                remembered = remember { Any() }
                InterceptPlatformTextInput(interceptor) {
                    BasicTextField(state, Modifier.testTag("input").size(160.dp, 80.dp)
                        .border(Color.Red, 4f, style = line.value).rounded(TW.Radius.Full)
                        .then(if (partial.value) Modifier.borderS(Color.Magenta, 6f, line.value).borderL(Color.Yellow, 2f, line.value) else Modifier).composed {
                            if (active.value) {
                                if (partial.value) Modifier.border(Color.Blue, 0f).roundedSS(TW.Radius.None).roundedEE(2)
                                else Modifier.border(Color.Blue, 0f).rounded(TW.Radius.None)
                            } else Modifier
                        })
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val originalState = state
        val originalRemembered = remembered
        val originalId = compose.onNodeWithTag("input").fetchSemanticsNode().id
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        val composition = compose.runOnIdle { requireNotNull(state.composition) }
        val nativeClass = compose.runOnIdle {
            val node = requireNotNull(platform!!.accessibilityNodeProvider.createAccessibilityNodeInfo(originalId))
            assertTrue(node.isEditable)
            assertEquals("K仮p", node.text.toString())
            node.className.toString()
        }
        for (usePartial in listOf(false, true, false)) for (style in TW.LineStyle.entries) for (reset in listOf(true, false)) {
            compose.runOnIdle { active.value = reset; partial.value = usePartial; line.value = style }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K仮p")
            assertEquals(originalId, compose.onNodeWithTag("input").fetchSemanticsNode().id)
            compose.runOnIdle {
                assertSame(originalState, state)
                assertSame(originalRemembered, remembered)
                assertSame(originalRequest, request)
                assertEquals(composition, state.composition)
                assertEquals(TextRange(2), state.selection)
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals("p", connection.getTextAfterCursor(100, 0).toString())
                val node = requireNotNull(platform!!.accessibilityNodeProvider.createAccessibilityNodeInfo(originalId))
                assertTrue(node.isEditable)
                assertEquals(nativeClass, node.className.toString())
                assertEquals("K仮p", node.text.toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K変換p", state.text.toString()) }
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K確p")
    }

}
