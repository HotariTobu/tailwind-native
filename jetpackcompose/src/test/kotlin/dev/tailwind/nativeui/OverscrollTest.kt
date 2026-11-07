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
import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.gestures.ScrollScope
import androidx.compose.foundation.gestures.Scrollable2DState
import androidx.compose.foundation.gestures.rememberScrollable2DState
import androidx.compose.foundation.gestures.scrollable2D
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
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
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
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
import org.junit.Assert.assertNotSame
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

    private class Trace {
        var scrollCalls = 0
        var leftover = 0f
        var flingCalls = 0
        val scrollInput = mutableListOf<Offset>()
        val scrollRemainder = mutableListOf<Offset>()
        val flingInput = mutableListOf<Velocity>()
        val flingRemainder = mutableListOf<Velocity>()
    }
    private class TracingEffect(private val native: OverscrollEffect, private val trace: Trace) : OverscrollEffect {
        override val node: DelegatableNode get() = native.node
        override val isInProgress: Boolean get() = native.isInProgress
        override fun applyToScroll(delta: Offset, source: NestedScrollSource, performScroll: (Offset) -> Offset): Offset {
            trace.scrollCalls++
            trace.scrollInput += delta
            return native.applyToScroll(delta, source) { available ->
                performScroll(available).also {
                    val remainder = available - it
                    trace.leftover += abs(remainder.y)
                    trace.scrollRemainder += remainder
                }
            }
        }
        override suspend fun applyToFling(velocity: Velocity, performFling: suspend (Velocity) -> Velocity) {
            trace.flingCalls++
            trace.flingInput += velocity
            native.applyToFling(velocity) { available ->
                performFling(available).also { trace.flingRemainder += available - it }
            }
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

    @Test fun nativeDiagonalScrollChainsAndFeedsBackPerAxisWithoutReplacingItsState() {
        val horizontal = mutableStateOf(OverscrollBehavior.Auto)
        val vertical = mutableStateOf(OverscrollBehavior.Contain)
        lateinit var nativeChild: Scrollable2DState
        lateinit var nativeParent: Scrollable2DState
        var childPosition = Offset(300f, 300f)
        var parentPosition = Offset.Zero
        val parentFling = mutableListOf<Velocity>()
        val parentObserver = object : NestedScrollConnection {
            override suspend fun onPostFling(consumed: Velocity, available: Velocity): Velocity {
                parentFling += available
                return Velocity.Zero
            }
        }
        val passFling = object : FlingBehavior {
            override suspend fun ScrollScope.performFling(initialVelocity: Float): Float = initialVelocity
        }
        val consumeFling = object : FlingBehavior {
            override suspend fun ScrollScope.performFling(initialVelocity: Float): Float = 0f
        }
        compose.setContent {
            val native = rememberPlatformOverscrollFactory()
            CompositionLocalProvider(LocalOverscrollFactory provides remember(native) { TracingFactory(native, trace) }) {
                val config = TW.overscroll(horizontal.value, vertical.value, active.value)
                SideEffect { profile = config }
                nativeParent = rememberScrollable2DState { delta -> parentPosition += delta; delta }
                nativeChild = rememberScrollable2DState { delta ->
                    val next = Offset((childPosition.x + delta.x).coerceIn(0f, 300f), (childPosition.y + delta.y).coerceIn(0f, 300f))
                    (next - childPosition).also { childPosition = next }
                }
                Box(Modifier.size(220.dp).scrollable2D(nativeParent, flingBehavior = consumeFling).nestedScroll(parentObserver)) {
                    Box(Modifier.size(160.dp).then(config.modifier).testTag("axisChild")
                        .scrollable2D(nativeChild, overscrollEffect = config.effect, flingBehavior = passFling))
                }
            }
        }
        val first = compose.runOnIdle { nativeChild to nativeParent }
        data class Case(val x: OverscrollBehavior, val y: OverscrollBehavior, val enabled: Boolean = true)
        var previousMask: Pair<Boolean, Boolean>? = null
        var previousNode: DelegatableNode? = null
        for (case in listOf(Case(OverscrollBehavior.Auto, OverscrollBehavior.Contain),
            Case(OverscrollBehavior.Contain, OverscrollBehavior.Auto), Case(OverscrollBehavior.None, OverscrollBehavior.Auto), Case(OverscrollBehavior.Contain, OverscrollBehavior.None),
            Case(OverscrollBehavior.None, OverscrollBehavior.Contain), Case(OverscrollBehavior.None, OverscrollBehavior.None, false))) {
            compose.runOnIdle {
                horizontal.value = case.x; vertical.value = case.y; active.value = case.enabled
                parentPosition = Offset.Zero
                parentFling.clear(); trace.scrollInput.clear(); trace.scrollRemainder.clear()
                trace.flingInput.clear(); trace.flingRemainder.clear()
            }
            compose.onNodeWithTag("axisChild").performTouchInput {
                down(Offset(18f, 18f))
                repeat(3) { moveBy(Offset(22f, 22f), delayMillis = 16) }
                up()
            }
            compose.runOnIdle {
                assertSame(first.first, nativeChild)
                assertSame(first.second, nativeParent)
                assertEquals(Offset(300f, 300f), childPosition)
                val x = if (case.enabled) case.x else OverscrollBehavior.Auto
                val y = if (case.enabled) case.y else OverscrollBehavior.Auto
                val mask = (x != OverscrollBehavior.None) to (y != OverscrollBehavior.None)
                val node = requireNotNull(profile.effect).node
                previousMask?.let {
                    if (it == mask) assertSame("Keep native feedback with the same allowed edges", previousNode, node)
                    else assertNotSame("Replace native feedback when the allowed edges change", previousNode, node)
                }
                previousMask = mask
                previousNode = node
                assertEquals("Parent drag x: $case", x == OverscrollBehavior.Auto, parentPosition.x > 0f)
                assertEquals("Parent drag y: $case", y == OverscrollBehavior.Auto, parentPosition.y > 0f)
                assertTrue("Native fling must reach the ancestor observer: $case", parentFling.isNotEmpty())
                assertEquals("Parent fling x: $case", x == OverscrollBehavior.Auto, parentFling.any { it.x > 0f })
                assertEquals("Parent fling y: $case", y == OverscrollBehavior.Auto, parentFling.any { it.y > 0f })
                assertEquals("Effect input x: $case", x != OverscrollBehavior.None, trace.scrollInput.any { it.x > 0f })
                assertEquals("Effect input y: $case", y != OverscrollBehavior.None, trace.scrollInput.any { it.y > 0f })
                assertEquals("Effect pull x: $case", x == OverscrollBehavior.Contain, trace.scrollRemainder.any { it.x > 0f })
                assertEquals("Effect pull y: $case", y == OverscrollBehavior.Contain, trace.scrollRemainder.any { it.y > 0f })
                assertEquals("Effect velocity x: $case", x != OverscrollBehavior.None, trace.flingInput.any { it.x > 0f })
                assertEquals("Effect velocity y: $case", y != OverscrollBehavior.None, trace.flingInput.any { it.y > 0f })
                assertEquals("Effect remaining velocity x: $case", x == OverscrollBehavior.Contain, trace.flingRemainder.any { it.x > 0f })
                assertEquals("Effect remaining velocity y: $case", y == OverscrollBehavior.Contain, trace.flingRemainder.any { it.y > 0f })
            }
        }
    }

    @Test fun nativeDefaultDecayContinuesOnTheInteriorAxisAtADiagonalBoundary() {
        val horizontal = mutableStateOf<OverscrollBehavior?>(null)
        lateinit var nativeChild: Scrollable2DState
        lateinit var nativeParent: Scrollable2DState
        val start = Offset(300f, 100f)
        var childPosition = start
        var parentPosition = Offset.Zero
        // This test observes actual native decay and nested deltas, not the HWUI stretch pass.
        compose.runOnUiThread { compose.activity.window.decorView.setLayerType(View.LAYER_TYPE_SOFTWARE, null) }
        compose.setContent {
            val native = rememberPlatformOverscrollFactory()
            CompositionLocalProvider(LocalOverscrollFactory provides remember(native) { TracingFactory(native, trace) }) {
                val mode = horizontal.value
                val configuration = mode?.let { TW.overscroll(it, OverscrollBehavior.Auto) }
                val bare = remember(native) { native.createOverscrollEffect() }
                nativeParent = rememberScrollable2DState { delta -> parentPosition += delta; delta }
                nativeChild = rememberScrollable2DState { delta ->
                    val requested = childPosition + delta
                    val next = Offset(requested.x.coerceIn(0f, 300f), requested.y.coerceIn(0f, 10_000f))
                    // Return the incoming axis delta when unclamped to avoid subtractive cancellation.
                    Offset(
                        if (next.x == requested.x) delta.x else next.x - childPosition.x,
                        if (next.y == requested.y) delta.y else next.y - childPosition.y,
                    ).also { childPosition = next }
                }
                Box(Modifier.size(230.dp).scrollable2D(nativeParent)) {
                    Box(Modifier.size(180.dp).then(configuration?.modifier ?: Modifier)
                        .testTag("mixed-decay")
                        .scrollable2D(nativeChild, overscrollEffect = if (mode == null) bare else configuration?.effect))
                }
            }
        }
        val node = compose.onNodeWithTag("mixed-decay")
        val id = node.fetchSemanticsNode().id
        val (child, parent) = compose.runOnIdle { nativeChild to nativeParent }
        for (mode in listOf(null, OverscrollBehavior.Auto, OverscrollBehavior.Contain, OverscrollBehavior.None)) {
            compose.runOnIdle {
                horizontal.value = mode
                childPosition = start
                parentPosition = Offset.Zero
                trace.flingInput.clear()
            }
            node.performTouchInput {
                down(Offset(20f, 20f))
                repeat(3) { moveBy(Offset(24f, 21f), delayMillis = 16) }
            }
            val (heldChild, heldParent) = compose.runOnIdle { childPosition to parentPosition }
            node.performTouchInput { up() }
            compose.waitForIdle()
            compose.runOnIdle {
                val permitsChain = mode == null || mode == OverscrollBehavior.Auto
                println("OVERSCROLL_DEFAULT_DECAY mode=$mode heldChild=$heldChild releasedChild=$childPosition " +
                    "heldParent=$heldParent releasedParent=$parentPosition velocity=${trace.flingInput}")
                assertSame(child, nativeChild)
                assertSame(parent, nativeParent)
                assertEquals(300f, heldChild.x, 0f)
                assertEquals(300f, childPosition.x, 0f)
                assertTrue("The real child consumes interior Y during diagonal drag", heldChild.y > start.y)
                assertTrue("Default native Y decay continues after release for $mode", childPosition.y > heldChild.y)
                assertEquals(permitsChain, heldParent.x > 0f)
                assertEquals(permitsChain, parentPosition.x > 0f)
                assertEquals(0f, parentPosition.y, 0f)
                if (mode != null) {
                    assertTrue("The actual default fling reaches the native effect", trace.flingInput.any { it.y > 0f })
                    assertEquals("None suppresses only boundary X feedback",
                        mode != OverscrollBehavior.None, trace.flingInput.any { it.x > 0f })
                }
            }
            assertEquals(id, node.fetchSemanticsNode().id)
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

    // The identical unwrapped native effect also stalls SDK 37 HWUI with this hardware scene.
    // The native diagonal gesture and effect ownership test above runs on both SDKs.
    @Config(sdk = [31])
    @Test fun horizontalNoneKeepsVerticalNativeStretchPixels() = checkAxisStretchPixels(allowX = false)

    @Config(sdk = [31])
    @Test fun verticalNoneKeepsHorizontalNativeStretchPixels() = checkAxisStretchPixels(allowX = true)

    private fun checkAxisStretchPixels(allowX: Boolean) {
        compose.setContent {
            val configuration = TW.overscroll(
                horizontal = if (allowX) OverscrollBehavior.Contain else OverscrollBehavior.None,
                vertical = if (allowX) OverscrollBehavior.None else OverscrollBehavior.Contain,
            )
            profile = configuration
            Box(Modifier.size(200.dp, 120.dp).background(Color.White).then(configuration.modifier)
                .overscroll(requireNotNull(configuration.effect)).testTag("axisPixels")) {
                Column {
                    Row {
                        Box(Modifier.size(60.dp, 30.dp).background(Color.Red))
                        Box(Modifier.size(80.dp, 30.dp).background(Color.Blue))
                    }
                    Box(Modifier.size(130.dp, 30.dp).background(Color.Green))
                }
            }
        }
        compose.onNodeWithTag("axisPixels").fetchSemanticsNode()
        compose.mainClock.autoAdvance = false
        compose.runOnUiThread { capture().recycle() }
        compose.mainClock.advanceTimeByFrame()
        compose.runOnUiThread {
            val baseline = capture()
            val effect = requireNotNull(profile.effect)
            val allowed = if (allowX) Offset(65f, 0f) else Offset(0f, 65f)
            val forbidden = if (allowX) Offset(0f, 65f) else Offset(65f, 0f)
            try {
                var dispatched = Offset.Zero
                effect.applyToScroll(forbidden, NestedScrollSource.UserInput) { dispatched = it; Offset.Zero }
                assertEquals(forbidden, dispatched)
                assertTrue("Forbidden edge must have no stretch", !effect.isInProgress)
                val clean = capture()
                try { assertTrue("Forbidden native stretch must leave pixels identical", baseline.sameAs(clean)) }
                finally { clean.recycle() }
                effect.applyToScroll(allowed, NestedScrollSource.UserInput) { Offset.Zero }
                assertTrue("Permitted native edge must stretch", effect.isInProgress)
                val stretched = capture()
                try { assertTrue("Permitted stretch must change the real pixels", !baseline.sameAs(stretched)) }
                finally { stretched.recycle() }
            } finally {
                baseline.recycle()
                effect.applyToScroll(-allowed * 100f, NestedScrollSource.SideEffect) { it }
            }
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
