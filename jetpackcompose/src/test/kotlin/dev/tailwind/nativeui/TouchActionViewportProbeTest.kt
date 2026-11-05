package dev.tailwind.nativeui

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.DragInteraction
import androidx.compose.foundation.interaction.Interaction
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

/** Explicit native viewport assembly only; no arbitrary ancestor interception. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class TouchActionViewportProbeTest {
    @get:Rule val compose = createComposeRule()

    private fun compare(horizontal: Boolean, rtl: Boolean, reverse: Boolean) {
        lateinit var reference: ScrollState
        lateinit var adapted: ScrollState
        val interactions = List(2) { mutableListOf<Interaction>() }
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val first = rememberScrollState(100)
                val second = rememberScrollState(100)
                SideEffect { reference = first; adapted = second }
                LaunchedEffect(first) { first.interactionSource.interactions.collect { interactions[0].add(it) } }
                LaunchedEffect(second) { second.interactionSource.interactions.collect { interactions[1].add(it) } }
                Row {
                    Box(Modifier.size(150.dp).testTag("reference").then(
                        if (horizontal) Modifier.horizontalScroll(first, overscrollEffect = null, reverseScrolling = reverse)
                        else Modifier.verticalScroll(first, overscrollEffect = null, reverseScrolling = reverse))) {
                        Box(Modifier.size(600.dp))
                    }
                    Box(Modifier.size(150.dp).testTag("adapted").then(
                        if (horizontal) Modifier.horizontalScroll(second, touchAction = TouchAction.PanX, reverseScrolling = reverse)
                        else Modifier.verticalScroll(second, touchAction = TouchAction.PanY, reverseScrolling = reverse))) {
                        Box(Modifier.size(600.dp))
                    }
                }
            }
        }
        compose.mainClock.autoAdvance = false
        val delta = if (horizontal) Offset(-60f, 0f) else Offset(0f, -60f)
        val values = mutableListOf<Int>()
        for (tag in listOf("reference", "adapted")) {
            compose.onNodeWithTag(tag).performTouchInput {
                down(center)
                advanceEventTime(20)
                moveBy(delta)
            }
            compose.mainClock.advanceTimeByFrame()
            values += compose.runOnIdle { if (tag == "reference") reference.value else adapted.value }
            compose.onNodeWithTag(tag).performTouchInput { cancel() }
            compose.mainClock.advanceTimeByFrame()
        }
        compose.runOnIdle {
            assertNotEquals("Native pan must be a positive control", 100, values.first())
            assertEquals(values.first(), values.last())
            assertEquals(reference.maxValue, adapted.maxValue)
            assertEquals(reference.viewportSize, adapted.viewportSize)
            assertEquals(1, interactions[0].count { it is DragInteraction.Start })
            assertEquals(1, interactions[1].count { it is DragInteraction.Start })
            assertEquals(1, interactions[0].count { it is DragInteraction.Cancel })
            assertEquals(1, interactions[1].count { it is DragInteraction.Cancel })
        }
        compose.mainClock.autoAdvance = true
    }

    @Test fun verticalDefaultMatchesNative() = compare(false, false, false)
    @Test fun verticalReverseMatchesNative() = compare(false, false, true)
    @Test fun horizontalLTRMatchesNative() = compare(true, false, false)
    @Test fun horizontalRTLMatchesNative() = compare(true, true, false)
    @Test fun horizontalReverseLTRMatchesNative() = compare(true, false, true)
    @Test fun horizontalReverseRTLMatchesNative() = compare(true, true, true)

    @Test fun explicitViewportDoesNotDoubleNativeBringIntoView() {
        val requests = List(2) { BringIntoViewRequester() }
        val states = mutableListOf<ScrollState>()
        lateinit var scope: CoroutineScope
        compose.setContent {
            scope = rememberCoroutineScope()
            val first = rememberScrollState()
            val second = rememberScrollState()
            SideEffect { states.clear(); states.addAll(listOf(first, second)) }
            Row {
                for ((index, state) in listOf(first, second).withIndex()) {
                    Column(Modifier.size(150.dp).then(if (index == 0)
                        Modifier.verticalScroll(state, overscrollEffect = null)
                        else Modifier.verticalScroll(state, touchAction = TouchAction.None))) {
                        Box(Modifier.height(450.dp))
                        Box(Modifier.size(50.dp).bringIntoViewRequester(requests[index]))
                    }
                }
            }
        }
        compose.mainClock.autoAdvance = false
        for (request in requests) {
            compose.runOnIdle { scope.launch { request.bringIntoView() } }
            compose.mainClock.advanceTimeBy(2000)
        }
        compose.runOnIdle {
            assertNotEquals("Native relocation is a required positive", 0, states[0].value)
            assertEquals(states[0].value, states[1].value)
        }
        compose.mainClock.autoAdvance = true
    }
}
