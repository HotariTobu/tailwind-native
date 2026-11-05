package dev.tailwind.nativeui

import androidx.compose.foundation.LocalOverscrollFactory
import androidx.compose.foundation.OverscrollEffect
import androidx.compose.foundation.OverscrollFactory
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberPlatformOverscrollFactory
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.node.DelegatableNode
import androidx.compose.ui.node.DelegatingNode
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class TouchActionNativeRoutesTest {
    @get:Rule val compose = createComposeRule()

    @Test fun nativeKeyboardPageDownStillScrollsExactlyOnceWhenTouchPanIsDenied() {
        val focus = List(2) { FocusRequester() }
        val states = mutableListOf<ScrollState>()
        compose.setContent {
            val first = rememberScrollState()
            val second = rememberScrollState()
            SideEffect { states.clear(); states.addAll(listOf(first, second)) }
            Row {
                for ((index, state) in listOf(first, second).withIndex()) {
                    Box(Modifier.size(150.dp).testTag("viewport$index").then(if (index == 0)
                        Modifier.verticalScroll(state) else Modifier.verticalScroll(state, touchAction = TouchAction.None))) {
                        Box(Modifier.size(600.dp).focusRequester(focus[index]).focusable())
                    }
                }
            }
        }
        compose.mainClock.autoAdvance = false
        for (index in 0..1) {
            compose.runOnIdle { focus[index].requestFocus() }
            compose.mainClock.advanceTimeByFrame()
            compose.onNodeWithTag("viewport$index").performKeyInput { pressKey(Key.PageDown) }
            compose.mainClock.advanceTimeBy(1000)
        }
        compose.runOnIdle {
            assertTrue("Standard keyboard route must actually scroll", states[0].value > 0)
            assertEquals(states[0].value, states[1].value)
        }
        compose.mainClock.autoAdvance = true
    }

    private class Trace { var creations = 0; var attachments = 0; var scrollCalls = 0 }
    private class NativeEffect(private val native: OverscrollEffect, private val trace: Trace) : OverscrollEffect {
        override val node: DelegatableNode = object : DelegatingNode() {
            init { delegate(native.node) }
            override fun onAttach() { trace.attachments++ }
        }
        override val isInProgress get() = native.isInProgress
        override fun applyToScroll(delta: Offset, source: NestedScrollSource, performScroll: (Offset) -> Offset): Offset {
            trace.scrollCalls++
            return native.applyToScroll(delta, source, performScroll)
        }
        override suspend fun applyToFling(velocity: Velocity, performFling: suspend (Velocity) -> Velocity) {
            native.applyToFling(velocity, performFling)
        }
    }
    private data class Factory(val native: OverscrollFactory, val trace: Trace) : OverscrollFactory {
        override fun createOverscrollEffect(): OverscrollEffect {
            trace.creations++
            return NativeEffect(native.createOverscrollEffect(), trace)
        }
    }

    @Test fun nativeOverscrollEffectHasOneRealNodeAttachmentAndReceivesTheSamePan() {
        val traces = List(2) { Trace() }
        compose.setContent {
            val platform = rememberPlatformOverscrollFactory()
            Row {
                for (index in 0..1) {
                    val factory = remember(platform) { Factory(platform, traces[index]) }
                    CompositionLocalProvider(LocalOverscrollFactory provides factory) {
                        val state = rememberScrollState()
                        Box(Modifier.size(150.dp).testTag("edge$index").then(if (index == 0)
                            Modifier.verticalScroll(state) else Modifier.verticalScroll(state, touchAction = TouchAction.PanY))) {
                            Box(Modifier.size(600.dp))
                        }
                    }
                }
            }
        }
        compose.mainClock.autoAdvance = false
        for (index in 0..1) {
            compose.onNodeWithTag("edge$index").performTouchInput {
                down(center); advanceEventTime(20); moveBy(Offset(0f, 60f))
            }
            compose.mainClock.advanceTimeByFrame()
            compose.onNodeWithTag("edge$index").performTouchInput { cancel() }
            compose.mainClock.advanceTimeByFrame()
        }
        compose.runOnIdle {
            for (trace in traces) {
                assertEquals(1, trace.creations)
                assertEquals(1, trace.attachments)
                assertTrue("Native edge effect must receive actual drag", trace.scrollCalls > 0)
            }
            assertEquals(traces[0].scrollCalls, traces[1].scrollCalls)
        }
        compose.mainClock.autoAdvance = true
    }
}
