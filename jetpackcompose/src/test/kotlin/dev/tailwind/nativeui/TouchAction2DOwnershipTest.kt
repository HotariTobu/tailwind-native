package dev.tailwind.nativeui

import androidx.compose.foundation.gestures.FlingBehavior
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.ScrollScope
import androidx.compose.foundation.gestures.rememberScrollable2DState
import androidx.compose.foundation.gestures.rememberScrollableState
import androidx.compose.foundation.gestures.scrollable
import androidx.compose.foundation.gestures.scrollable2D
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalView
import android.view.View
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sign

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TouchAction2DOwnershipTest {
    @get:Rule val compose = createComposeRule()
    private class Capture { var node: Modifier.Node? = null; var creations = 0 }
    private data class RecordingElement(val original: ModifierNodeElement<*>, val capture: Capture) : ModifierNodeElement<Modifier.Node>() {
        override fun create() = original.create().also { capture.node = it; capture.creations++ }
        @Suppress("UNCHECKED_CAST")
        override fun update(node: Modifier.Node) { (original as ModifierNodeElement<Modifier.Node>).update(node) }
        override fun InspectorInfo.inspectableProperties() { name = "recordActualNativeOwner" }
    }
    private fun record(modifier: Modifier, capture: Capture): Modifier = modifier.foldIn<Modifier>(Modifier) { chain, element ->
        check(element is ModifierNodeElement<*>)
        chain.then(RecordingElement(element, capture))
    }
    @Test fun public2DUpdatesKeepAllNativeNodesAndRouteToTheNewOriginalState() {
        val capture = Capture()
        var action by mutableStateOf(TouchAction.Auto)
        var enabled by mutableStateOf(true)
        var second by mutableStateOf(false)
        val positions = List(2) { mutableStateOf(Offset.Zero) }
        compose.setContent {
            val firstState = rememberScrollable2DState { positions[0].value += it; it }
            val secondState = rememberScrollable2DState { positions[1].value += it; it }
            val state = if (second) secondState else firstState
            Box(Modifier.size(180.dp).testTag("viewport").then(record(
                Modifier.scrollable2D(state, touchAction = action, enabled = enabled), capture))) {
                Box(Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).size(500.dp))
            }
        }
        val owner = compose.runOnIdle { capture.node as TWTouch2DNode }
        val originals = listOf(owner.native2D, owner.nativeX, owner.nativeY)
        for (mode in listOf(TouchAction.None, TouchAction.PanX, TouchAction.PanY, TouchAction.Auto)) {
            compose.runOnIdle { action = mode }
            compose.waitForIdle()
            compose.runOnIdle {
                assertSame(owner, capture.node)
                assertEquals(1, capture.creations)
                assertSame(originals[0], owner.native2D); assertSame(originals[1], owner.nativeX); assertSame(originals[2], owner.nativeY)
            }
        }
        compose.runOnIdle { enabled = false }
        compose.waitForIdle()
        assertNull(compose.onNodeWithTag("viewport").fetchSemanticsNode().config.getOrNull(SemanticsActions.ScrollBy))
        compose.runOnIdle { enabled = true; second = true; action = TouchAction.PanX }
        compose.waitForIdle()
        assertNotNull(compose.onNodeWithTag("viewport").fetchSemanticsNode().config.getOrNull(SemanticsActions.ScrollBy))
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("viewport").performTouchInput { down(center); advanceEventTime(20); moveBy(Offset(-70f, -40f)) }
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle {
            assertEquals(Offset.Zero, positions[0].value)
            assertTrue(abs(positions[1].value.x) > 0f)
            assertEquals(0f, positions[1].value.y)
            assertSame(owner, capture.node)
            assertSame(originals[0], owner.native2D); assertSame(originals[1], owner.nativeX); assertSame(originals[2], owner.nativeY)
            assertEquals(1, capture.creations)
        }
        compose.onNodeWithTag("viewport").performTouchInput { cancel() }
        compose.mainClock.autoAdvance = true
    }
    @Test fun aPolicyUpdateDoesNotSwitchNativeHandlersDuringTheActiveGesture() {
        var action by mutableStateOf(TouchAction.PanX)
        var position by mutableStateOf(Offset.Zero)
        compose.setContent {
            val state = rememberScrollable2DState { position += it; it }
            Box(Modifier.size(180.dp).testTag("viewport").scrollable2D(state, touchAction = action)) {
                Box(Modifier.size(500.dp))
            }
        }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("viewport").performTouchInput { down(center); advanceEventTime(20); moveBy(Offset(-70f, 0f)) }
        compose.mainClock.advanceTimeByFrame()
        val started = compose.runOnIdle { position }
        assertTrue(abs(started.x) > 0f)
        compose.runOnIdle { action = TouchAction.PanY }
        compose.mainClock.advanceTimeByFrame()
        compose.onNodeWithTag("viewport").performTouchInput { advanceEventTime(20); moveBy(Offset(0f, -50f)) }
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle { assertEquals(started, position) }
        compose.onNodeWithTag("viewport").performTouchInput { advanceEventTime(20); moveBy(Offset(-30f, 0f)) }
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle { assertTrue(position.x < started.x); assertEquals(0f, position.y) }
        compose.onNodeWithTag("viewport").performTouchInput { cancel() }
        compose.mainClock.autoAdvance = true
    }

    private fun nativeFling(direction: Float, requestedPixels: Float = 40f, residual: Float = 0f) {
        val postFling = List(4) { mutableListOf<Velocity>() }
        val positions = List(4) { mutableStateOf(Offset.Zero) }
        val velocities = List(4) { mutableListOf<Float>() }
        val flingDeltas = List(4) { mutableListOf<Offset>() }
        val consumedValues = List(4) { mutableListOf<Float>() }
        val stateDeltas = List(4) { mutableListOf<Offset>() }
        val flingStateDeltas = List(4) { mutableListOf<Offset>() }
        var active by mutableStateOf(0)
        var platform: View? = null
        compose.setContent {
            platform = LocalView.current
            Row {
                for (index in listOf(active) + (0..3).filter { it != active }) key(index) {
                    val state = rememberScrollable2DState { stateDeltas[index].add(it); positions[index].value += it; it }
                    val nativeAxis = rememberScrollableState {
                        val delta = Offset(it, 0f)
                        stateDeltas[index].add(delta); positions[index].value += delta; it
                    }
                    val fling = remember {
                        object : FlingBehavior {
                            override suspend fun ScrollScope.performFling(initialVelocity: Float): Float {
                                velocities[index].add(initialVelocity)
                                val before = positions[index].value
                                val beforeCount = stateDeltas[index].size
                                consumedValues[index].add(scrollBy(if (index == 3) abs(requestedPixels) * sign(initialVelocity) else requestedPixels))
                                flingStateDeltas[index].addAll(stateDeltas[index].drop(beforeCount))
                                flingDeltas[index].add(positions[index].value - before)
                                return if (index == 3) abs(residual) * sign(initialVelocity) else residual
                            }
                        }
                    }
                    val modifier = when (index) {
                        0, 1 -> Modifier.scrollable2D(state, flingBehavior = fling)
                        2 -> Modifier.scrollable2D(state, touchAction = TouchAction.PanX, flingBehavior = fling)
                        else -> Modifier.scrollable(nativeAxis, Orientation.Horizontal, flingBehavior = fling)
                    }
                    val observer = remember { object : NestedScrollConnection {
                        override suspend fun onPostFling(consumed: Velocity, available: Velocity): Velocity {
                            postFling[index].add(available)
                            return Velocity.Zero
                        }
                    } }
                    Box(Modifier.size(150.dp).clipToBounds().testTag("fling$index").nestedScroll(observer).then(modifier)) {
                        Box(Modifier.offset { IntOffset(positions[index].value.x.roundToInt(), positions[index].value.y.roundToInt()) }
                            .wrapContentSize(Alignment.TopStart, unbounded = true).size(500.dp))
                    }
                }
            }
        }
        val expectedBounds = compose.onNodeWithTag("fling0").fetchSemanticsNode().boundsInRoot
        val expectedHost = IntArray(2).also { compose.runOnIdle { requireNotNull(platform).getLocationOnScreen(it) } }
        compose.mainClock.autoAdvance = false
        for (index in 0..3) {
            compose.mainClock.autoAdvance = true
            compose.runOnIdle { active = index }
            compose.waitForIdle()
            compose.mainClock.autoAdvance = false
            assertEquals("Every native/adapter control must occupy the same physical input frame", expectedBounds,
                compose.onNodeWithTag("fling$index").fetchSemanticsNode().boundsInRoot)
            compose.runOnIdle {
                val host = IntArray(2); requireNotNull(platform).getLocationOnScreen(host)
                assertArrayEquals(expectedHost, host)
            }
            compose.onNodeWithTag("fling$index").performTouchInput {
                down(center); advanceEventTime(20); moveBy(Offset(direction * 40f, 0f))
                advanceEventTime(20); moveBy(Offset(direction * 30f, 0f)); advanceEventTime(10); up()
            }
            compose.mainClock.advanceTimeBy(1000)
        }
        compose.runOnIdle {
            println("NATIVE_FLING_SAME_ORIGIN direction=$direction bounds=$expectedBounds host=${expectedHost.toList()} velocities=$velocities deltas=$flingDeltas")
            println("NATIVE_FLING_RAW consumed=$consumedValues aggregate=${flingDeltas.map { values -> values.map { listOf(it.x, it.y, it.x.toRawBits(), it.y.toRawBits()) } }} callback=${flingStateDeltas.map { values -> values.map { listOf(it.x, it.y, it.x.toRawBits(), it.y.toRawBits()) } }}")
            for (index in 0..2) { assertEquals(1, velocities[index].size); assertTrue(velocities[index].single() > 0f) }
            assertEquals("Independent native-native positive at the same global origin", velocities[0], velocities[1])
            assertEquals(velocities[0], velocities[2])
            assertEquals(velocities[0].map { it * direction }, velocities[3])
            assertEquals(listOf(abs(requestedPixels)), consumedValues[0])
            assertEquals(consumedValues[0], consumedValues[1])
            assertEquals(consumedValues[0], consumedValues[2])
            assertEquals(listOf(direction * abs(requestedPixels)), consumedValues[3])
            // Native full-2D decomposes magnitude using its measured velocity angle and may
            // include an orthogonal component. PanX instead retains native 1D hard-axis output.
            assertEquals(flingDeltas[0], flingDeltas[1])
            assertEquals(listOf(Offset(direction * abs(requestedPixels), 0f)), flingDeltas[3])
            assertEquals(flingDeltas[3], flingDeltas[2])
            assertEquals(flingDeltas[0].single().x, flingDeltas[2].single().x)
            assertEquals(0f, flingDeltas[2].single().y)
            assertEquals(flingStateDeltas[0], flingStateDeltas[1])
            assertEquals(flingStateDeltas[3], flingStateDeltas[2])
            println("NATIVE_RESIDUAL requested=$requestedPixels residual=$residual direction=$direction post=$postFling")
            assertEquals(1, postFling[0].size)
            assertEquals(postFling[0], postFling[1])
            assertEquals(postFling[0].single().x, postFling[2].single().x)
            assertEquals(listOf(Velocity(direction * abs(residual), 0f)), postFling[2])
            assertEquals(postFling[3], postFling[2])
        }
        compose.mainClock.autoAdvance = true
    }
    @Test fun nativeNegativePixelsAndResidualKeepNativeMagnitudeForNegativeDirection() = nativeFling(-1f, -40f, -25f)
    @Test fun nativeNegativePixelsAndResidualKeepNativeMagnitudeForPositiveDirection() = nativeFling(1f, -40f, -25f)
    @Test fun nativeCustom2DFlingMagnitudeAndScopeAreKeptForNegativeDirection() = nativeFling(-1f)
    @Test fun nativeCustom2DFlingMagnitudeAndScopeAreKeptForPositiveDirection() = nativeFling(1f)
}
