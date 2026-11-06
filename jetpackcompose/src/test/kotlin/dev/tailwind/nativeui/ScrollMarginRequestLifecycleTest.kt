package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.requireLayoutCoordinates
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.relocation.BringIntoViewModifierNode
import androidx.compose.ui.relocation.bringIntoView
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.*
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

private class RevealGate {
    val release = CompletableDeferred<Unit>()
    var initial: Rect? = null
    var later: Rect? = null
    var entered = false
    var completed = false
}

private data class RevealGateElement(val gate: RevealGate) : ModifierNodeElement<RevealGateNode>() {
    override fun create() = RevealGateNode(gate)
    override fun update(node: RevealGateNode) { node.gate = gate }
    override fun InspectorInfo.inspectableProperties() { name = "testRevealGate" }
}

private class RevealGateNode(var gate: RevealGate) : Modifier.Node(), BringIntoViewModifierNode {
    override suspend fun bringIntoView(childCoordinates: LayoutCoordinates, boundsProvider: () -> Rect?) {
        gate.initial = boundsProvider()
        gate.entered = true
        gate.release.await()
        gate.later = boundsProvider()
        gate.completed = true
    }
}

private class NativeRevealTrace { var calls = 0; var samples = 0 }
private data class NativeRevealTraceElement(val trace: NativeRevealTrace) : ModifierNodeElement<NativeRevealTraceNode>() {
    override fun create() = NativeRevealTraceNode(trace)
    override fun update(node: NativeRevealTraceNode) { node.trace = trace }
    override fun InspectorInfo.inspectableProperties() { name = "testNativeRevealTrace" }
}
private class NativeRevealTraceNode(var trace: NativeRevealTrace) : Modifier.Node(), BringIntoViewModifierNode {
    override suspend fun bringIntoView(childCoordinates: LayoutCoordinates, boundsProvider: () -> Rect?) {
        trace.calls++
        bringIntoView {
            trace.samples++
            val rect = boundsProvider()
            if (rect == null || !childCoordinates.isAttached) null else {
                val own = requireLayoutCoordinates()
                val points = listOf(rect.topLeft, rect.topRight, rect.bottomLeft, rect.bottomRight)
                    .map { own.localPositionOf(childCoordinates, it) }
                Rect(points.minOf { it.x }, points.minOf { it.y }, points.maxOf { it.x }, points.maxOf { it.y })
            }
        }
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class ScrollMarginRequestLifecycleTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeExplicitNullRequestsTheWholeLiveTarget() = disappearance(false, false)
    @Test fun marginExplicitNullStillRequestsTheWholeLiveTarget() = disappearance(true, false)
    @Test fun nativeDetachedChildProviderBecomesUnavailable() = disappearance(false, true)
    @Test fun marginDetachedChildDoesNotRevealItsStillMountedParent() = disappearance(true, true)

    @Test fun callerCancellationPropagatesWithoutBecomingNormalCompletion() {
        val gate = RevealGate()
        val request = BringIntoViewRequester()
        lateinit var scope: CoroutineScope
        lateinit var job: Job
        var returned = false
        compose.setContent {
            scope = rememberCoroutineScope()
            Box(Modifier.then(RevealGateElement(gate))) {
                Box(Modifier.size(40.dp).scrollMargin(TW.scrollMargin(3)).bringIntoViewRequester(request))
            }
        }
        compose.runOnIdle { job = scope.launch { request.bringIntoView(); returned = true } }
        compose.waitForIdle()
        compose.runOnIdle { assertTrue(gate.entered); job.cancel(CancellationException("caller cancelled")) }
        compose.waitForIdle()
        compose.runOnIdle { assertTrue(job.isCancelled); assertFalse(returned); assertFalse(gate.completed) }
    }

    @Test fun detachingDuringNativeScrollKeepsTheSameScrollStateUsable() {
        val shown = mutableStateOf(true)
        val trace = NativeRevealTrace()
        val request = BringIntoViewRequester()
        lateinit var state: ScrollState
        lateinit var scope: CoroutineScope
        lateinit var job: Job
        var returned = false
        compose.setContent {
            state = rememberScrollState(); scope = rememberCoroutineScope()
            Column(Modifier.size(100.dp).verticalScroll(state).then(NativeRevealTraceElement(trace))) {
                Column(Modifier.scrollMargin(TW.scrollMargin(bottom = 3))) {
                    Spacer(Modifier.height(600.dp))
                    if (shown.value) Box(Modifier.size(40.dp).bringIntoViewRequester(request))
                    else Spacer(Modifier.height(40.dp))
                    Spacer(Modifier.height(400.dp))
                }
            }
        }
        val original = state
        compose.mainClock.autoAdvance = false
        compose.runOnIdle { job = scope.launch { request.bringIntoView(); returned = true } }
        compose.mainClock.advanceTimeBy(48)
        compose.runOnIdle {
            assertTrue("Require actual native reveal animation before removing target", state.isScrollInProgress)
            assertTrue(state.value > 0)
            shown.value = false
        }
        compose.mainClock.advanceTimeBy(48)
        compose.mainClock.autoAdvance = true
        compose.waitForIdle()
        compose.runOnIdle {
            assertSame(original, state)
            assertTrue(job.isCompleted)
            assertTrue(returned)
            assertFalse(job.isCancelled)
            assertFalse(state.isScrollInProgress)
            scope.launch { state.scrollTo(25) }
        }
        compose.waitForIdle()
        val samplesAtCompletion = compose.runOnIdle {
            assertEquals(25, state.value)
            assertSame(original, state)
            assertEquals("No unintended additional reveal request", 1, trace.calls)
            trace.samples
        }
        compose.mainClock.advanceTimeBy(64)
        compose.waitForIdle()
        compose.runOnIdle {
            assertEquals("No provider sampling survives its completed request", samplesAtCompletion, trace.samples)
            assertEquals(25, state.value)
            assertTrue(job.isCompleted)
        }
    }

    @Test fun plainNativeOverlappingRequestSurvivesOtherTargetDisappearance() = overlapping(false)
    @Test fun marginNativeOverlappingRequestSurvivesOtherTargetDisappearance() = overlapping(true)

    private fun overlapping(margin: Boolean) {
        val shown = mutableStateOf(true)
        val first = BringIntoViewRequester()
        val second = BringIntoViewRequester()
        lateinit var state: ScrollState
        lateinit var scope: CoroutineScope
        lateinit var secondJob: Job
        var secondReturned = false
        compose.setContent {
            state = rememberScrollState(); scope = rememberCoroutineScope()
            Column(Modifier.size(100.dp).verticalScroll(state)) {
                val outsets = if (margin) Modifier.scrollMargin(TW.scrollMargin(3)) else Modifier
                Column(outsets) {
                    Spacer(Modifier.height(600.dp))
                    Box(Modifier.size(40.dp)) {
                        if (shown.value) Box(Modifier.size(40.dp).bringIntoViewRequester(first))
                        Box(Modifier.size(40.dp).bringIntoViewRequester(second))
                    }
                    Spacer(Modifier.height(400.dp))
                }
            }
        }
        compose.mainClock.autoAdvance = false
        compose.runOnIdle {
            scope.launch { first.bringIntoView() }
            secondJob = scope.launch { second.bringIntoView(); secondReturned = true }
        }
        compose.mainClock.advanceTimeBy(48)
        compose.runOnIdle {
            assertTrue("Require actual shared native animation", state.isScrollInProgress)
            assertTrue(state.value > 0)
            assertFalse(secondJob.isCompleted)
            shown.value = false
        }
        compose.mainClock.advanceTimeBy(48)
        compose.mainClock.autoAdvance = true
        compose.waitForIdle()
        compose.runOnIdle {
            assertTrue("The surviving original native request must finish normally", secondReturned)
            assertFalse(secondJob.isCancelled)
            assertTrue(secondJob.isCompleted)
            assertFalse(state.isScrollInProgress)
            val density = compose.activity.resources.displayMetrics.density
            assertEquals(540f * density, state.value.toFloat(), 1f)
        }
    }

    private fun disappearance(margin: Boolean, detach: Boolean) {
        val gate = RevealGate()
        val shown = mutableStateOf(true)
        val request = BringIntoViewRequester()
        lateinit var scope: CoroutineScope
        lateinit var job: Job
        var returned = false
        compose.setContent {
            scope = rememberCoroutineScope()
            Column(Modifier.then(RevealGateElement(gate))) {
                val outsets = if (margin) Modifier.scrollMargin(TW.scrollMargin(bottom = 3)) else Modifier
                Column(Modifier.size(100.dp).then(outsets)) {
                    if (shown.value) Box(Modifier.size(40.dp).bringIntoViewRequester(request))
                }
            }
        }
        compose.runOnIdle { job = scope.launch { request.bringIntoView(null); returned = true } }
        compose.waitForIdle()
        compose.runOnIdle { assertTrue(gate.entered); assertNotNull(gate.initial) }
        if (detach) {
            compose.runOnIdle { shown.value = false }
            compose.waitForIdle()
        }
        compose.runOnIdle { gate.release.complete(Unit) }
        compose.waitForIdle()
        compose.runOnIdle {
            assertTrue(returned)
            assertFalse(job.isCancelled)
            if (detach) {
                if (margin) {
                    // The adapter cancels only its scoped request. An already executing provider
                    // sample returns the last actual child rectangle, never its 100dp parent.
                    assertEquals(gate.initial, gate.later)
                } else {
                    assertNull(gate.later)
                    assertTrue(gate.completed)
                }
            } else {
                assertTrue(gate.completed)
                assertNotNull(gate.later)
                assertTrue(gate.later!!.width > 0f && gate.later!!.height > 0f)
            }
        }
    }
}
