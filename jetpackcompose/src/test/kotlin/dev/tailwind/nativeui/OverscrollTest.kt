package dev.tailwind.nativeui

import android.view.inputmethod.EditorInfo
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertSame
import android.graphics.Bitmap
import android.graphics.HardwareRenderer
import android.graphics.PixelFormat
import android.graphics.RenderNode
import android.media.ImageReader
import android.view.View
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.foundation.overscroll
import androidx.compose.foundation.LocalOverscrollFactory
import androidx.compose.foundation.OverscrollEffect
import androidx.compose.foundation.OverscrollFactory
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberPlatformOverscrollFactory
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.InternalComposeUiApi
import androidx.compose.ui.platform.ViewRootForTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.annotation.Implements
import kotlin.math.abs

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37], shadows = [OverscrollTest.NativeEdgeEffect::class])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class OverscrollTest {
    // Robolectric's default ShadowEdgeEffect disables edges. Run the real platform implementation.
    @Implements(android.widget.EdgeEffect::class)
    class NativeEdgeEffect

    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val behavior = mutableStateOf(OverscrollBehavior.Auto)
    private val active = mutableStateOf(true)
    private val parentEnabled = mutableStateOf(true)
    private lateinit var parent: ScrollState
    private lateinit var child: LazyListState
    private lateinit var profile: Overscroll
    private val trace = Trace()

    private class Trace { var scrollCalls = 0; var leftover = 0f; var flingCalls = 0 }
    private class TracingEffect(private val native: OverscrollEffect, private val trace: Trace) : OverscrollEffect {
        override val node: DelegatableNode get() = native.node
        override val isInProgress: Boolean get() = native.isInProgress
        override fun applyToScroll(delta: Offset, source: NestedScrollSource, performScroll: (Offset) -> Offset): Offset {
            trace.scrollCalls++
            val result = native.applyToScroll(delta, source) { available ->
                performScroll(available).also { trace.leftover += abs(available.y - it.y) }
            }
            return result
        }
        override suspend fun applyToFling(velocity: Velocity, performFling: suspend (Velocity) -> Velocity) {
            trace.flingCalls++
            native.applyToFling(velocity, performFling)
        }
    }
    private data class TracingFactory(val native: OverscrollFactory, val trace: Trace) : OverscrollFactory {
        override fun createOverscrollEffect(): OverscrollEffect = TracingEffect(native.createOverscrollEffect(), trace)
    }

    @Composable private fun Scene(effectOnly: Boolean = false) {
        val native = rememberPlatformOverscrollFactory()
        val factory = remember(native) { TracingFactory(native, trace) }
        CompositionLocalProvider(LocalOverscrollFactory provides factory) {
            val configuration = TW.overscroll(behavior.value, active.value)
            profile = configuration
            val parentState = rememberScrollState(initial = 300)
            parent = parentState
            val childState = rememberLazyListState()
            child = childState
            if (effectOnly) {
                val effect = configuration.effect
                Box(Modifier.size(200.dp, 120.dp).background(Color.White).then(configuration.modifier)
                    .then(if (effect == null) Modifier else Modifier.overscroll(effect)).testTag("child")) {
                    Column { repeat(3) { index -> Box(Modifier.size(200.dp, 40.dp).background(if (index % 2 == 0) Color.Red else Color.Blue)) } }
                }
                return@CompositionLocalProvider
            }
            Box(Modifier.size(220.dp, 280.dp).background(Color.White)) {
                Column(Modifier.fillMaxSize().verticalScroll(parentState, enabled = parentEnabled.value, overscrollEffect = null)) {
                    Spacer(Modifier.height(400.dp))
                    LazyColumn(state = childState, modifier = Modifier.size(200.dp, 120.dp)
                        .then(configuration.modifier).testTag("child"), overscrollEffect = configuration.effect) {
                        items(20) { index ->
                            Box(Modifier.size(200.dp, 40.dp).background(if (index % 2 == 0) Color.Red else Color.Blue))
                        }
                    }
                    Spacer(Modifier.height(600.dp))
                }
            }
        }
    }

    @Test fun nativeDragAndFlingChainOnlyInAutoAndRestoreWhenInactive() {
        compose.setContent { Scene() }
        for ((mode, enabled) in listOf(OverscrollBehavior.Auto to true, OverscrollBehavior.Contain to true,
            OverscrollBehavior.None to true, OverscrollBehavior.Contain to false, OverscrollBehavior.None to false)) {
            compose.runOnIdle {
                behavior.value = mode; active.value = enabled
                parent.dispatchRawDelta((300 - parent.value).toFloat())
                trace.scrollCalls = 0; trace.leftover = 0f; trace.flingCalls = 0
            }
            compose.onNodeWithTag("child").performTouchInput {
                down(Offset(100f, 20f))
                moveBy(Offset(0f, 25f), delayMillis = 16)
                moveBy(Offset(0f, 25f), delayMillis = 16)
                moveBy(Offset(0f, 25f), delayMillis = 16)
                up()
            }
            compose.runOnIdle {
                if (mode == OverscrollBehavior.Auto || !enabled) {
                    assertTrue("native parent must receive leftover drag/fling: $mode active=$enabled", parent.value < 300)
                } else assertEquals("contained scrolling must not move the native parent: $mode", 300, parent.value)
                assertEquals(0, child.firstVisibleItemIndex)
                assertEquals(0, child.firstVisibleItemScrollOffset)
                if (mode == OverscrollBehavior.None && enabled) {
                    assertNull(profile.effect)
                    assertEquals(0, trace.scrollCalls)
                } else {
                    assertNotNull(profile.effect)
                    assertTrue("the native edge effect receives real scroll events", trace.scrollCalls > 0)
                    assertTrue("the native edge effect receives the end-of-gesture fling", trace.flingCalls > 0)
                    if (mode == OverscrollBehavior.Contain && enabled) {
                        assertTrue("contain must retain native edge feedback instead of hiding leftover input", trace.leftover > 0)
                    }
                }
            }
        }
    }

    @Test fun modeChangesPreserveNativeEditorConnectionSelectionCompositionAndScrollState() {
        lateinit var input: TextFieldState
        lateinit var scroller: LazyListState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("native")
            scroller = rememberLazyListState()
            val configuration = TW.overscroll(behavior.value, active.value)
            InterceptPlatformTextInput(interceptor) {
                LazyColumn(state = scroller, modifier = Modifier.size(200.dp, 120.dp).then(configuration.modifier), overscrollEffect = configuration.effect) {
                    item { BasicTextField(input, Modifier.testTag("input")) }
                    items(20) { Spacer(Modifier.height(40.dp)) }
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(0, 1))
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        val originalState = scroller
        for ((mode, enabled) in listOf(OverscrollBehavior.Contain to true, OverscrollBehavior.None to true,
            OverscrollBehavior.None to false, OverscrollBehavior.Auto to true, OverscrollBehavior.Contain to true)) {
            compose.runOnIdle { behavior.value = mode; active.value = enabled }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused()
            assertNotNull(compose.onNodeWithTag("input").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange))
            compose.runOnIdle {
                assertSame(originalState, scroller)
                assertSame(originalRequest, request)
                assertEquals("仮ative", input.text.toString())
                assertEquals(TextRange(1), input.selection)
                assertEquals("仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals(0, scroller.firstVisibleItemIndex)
                assertEquals(0, scroller.firstVisibleItemScrollOffset)
            }
        }
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("確ative", input.text.toString()) }
    }

    @OptIn(InternalComposeUiApi::class)
    private fun invalidate(view: View) {
        (view as? ViewRootForTest)?.invalidateDescendants()
        if (view is ViewGroup) for (index in 0 until view.childCount) invalidate(view.getChildAt(index))
        view.invalidate()
    }
    private fun capture(): Bitmap {
        val view = compose.activity.window.decorView
        invalidate(view)
        val node = RenderNode("TailwindNative.overscroll.test")
        node.setPosition(0, 0, view.width, view.height)
        val canvas = node.beginRecording()
        assertTrue(canvas.isHardwareAccelerated)
        try { view.draw(canvas) } finally { node.endRecording() }
        val reader = ImageReader.newInstance(view.width, view.height, PixelFormat.RGBA_8888, 1)
        val renderer = HardwareRenderer()
        try {
            renderer.setSurface(reader.surface); renderer.setContentRoot(node)
            renderer.createRenderRequest().syncAndDraw()
            val image = requireNotNull(reader.acquireNextImage())
            try {
                val plane = image.planes[0]
                return Bitmap.createBitmap(plane.rowStride / plane.pixelStride, image.height, Bitmap.Config.ARGB_8888)
                    .also { it.copyPixelsFromBuffer(plane.buffer) }
            } finally { image.close() }
        } finally {
            renderer.setContentRoot(null); node.discardDisplayList(); renderer.destroy(); reader.close()
        }
    }

    // The identical plain LazyColumn held-pointer hardware fixture also spins in SDK37 native HWUI.
    // Box native-effect pixels and actual nested gestures are tested separately on both SDKs.
    @Config(sdk = [31])
    @Test fun containKeepsNativeStretchPixelsAndNoneRemovesThem() = checkStretchPixels(false)

    @Test fun configuredNativeEffectKeepsHardwareStretch() = checkStretchPixels(true)

    private fun checkStretchPixels(directPull: Boolean) {
        behavior.value = OverscrollBehavior.None
        compose.setContent { Scene(effectOnly = directPull) }
        compose.mainClock.autoAdvance = false
        val rendered = mutableMapOf<OverscrollBehavior, Pair<Boolean, Int>>()
        compose.runOnUiThread {
            val edge = android.widget.EdgeEffect(compose.activity)
            edge.setSize(200, 120)
            assertTrue("the real platform edge must be enabled", edge.onPullDistance(.5f, .5f) > 0)
            edge.finish()
        }
        for ((mode, enabled) in listOf(OverscrollBehavior.None to true, OverscrollBehavior.Contain to true, OverscrollBehavior.Auto to false)) {
            compose.runOnIdle { behavior.value = mode; parentEnabled.value = enabled; trace.scrollCalls = 0; trace.leftover = 0f }
            compose.mainClock.advanceTimeBy(48)
            compose.onNodeWithTag("child").fetchSemanticsNode()
            // The native Android edge learns its viewport during a hardware draw, not Robolectric software frames.
            compose.runOnUiThread { capture().recycle() }
            compose.mainClock.advanceTimeByFrame()
            compose.waitForIdle()
            var before: Bitmap? = null
            var holding = false
            try {
                compose.runOnUiThread { before = capture() }
                if (!directPull) compose.onNodeWithTag("child").performTouchInput {
                    down(Offset(100f, 15f))
                    moveBy(Offset(0f, 40f), delayMillis = 16)
                    moveBy(Offset(0f, 40f), delayMillis = 16)
                }
                holding = !directPull
                compose.runOnUiThread {
                    if (directPull) profile.effect?.applyToScroll(Offset(0f, 64f), NestedScrollSource.UserInput) { Offset.Zero }
                    val progress = profile.effect?.isInProgress == true
                    val after = capture()
                    try {
                        val original = requireNotNull(before)
                        var changes = 0
                        for (y in 0 until after.height) for (x in 0 until after.width) {
                            if (original.getPixel(x, y) != after.getPixel(x, y)) changes++
                        }
                        assertEquals(300, parent.value)
                        assertEquals(0, child.firstVisibleItemIndex)
                        assertEquals(0, child.firstVisibleItemScrollOffset)
                        if (mode == OverscrollBehavior.None) assertEquals("none must preserve un-stretched native pixels", 0, changes)
                        else rendered[mode] = progress to changes
                    } finally { after.recycle() }
                }
            } finally {
                before?.recycle()
                // Always release an injected pointer, even when a pixel assertion fails.
                if (holding) compose.onNodeWithTag("child").performTouchInput { cancel() }
                compose.runOnUiThread {
                    // Clear retained platform stretch before the next native renderer fixture.
                    profile.effect?.applyToScroll(Offset(-10_000f, -10_000f), NestedScrollSource.SideEffect) { it }
                    profile.effect?.applyToScroll(Offset(10_000f, 10_000f), NestedScrollSource.SideEffect) { it }
                }
                compose.mainClock.advanceTimeByFrame()
            }
        }
        assertTrue("native Auto reference must draw stretch: $rendered", rendered[OverscrollBehavior.Auto]?.second?.let { it > 0 } == true)
        assertTrue("contain must keep native stretch: $rendered", rendered[OverscrollBehavior.Contain]?.let { it.first && it.second > 0 } == true)
    }
}
