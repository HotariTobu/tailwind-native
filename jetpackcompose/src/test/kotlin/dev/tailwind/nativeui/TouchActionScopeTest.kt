package dev.tailwind.nativeui

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.rememberScrollable2DState
import androidx.compose.foundation.gestures.scrollable2D
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31,37])
class TouchActionScopeTest {
    @get:Rule val compose = createComposeRule()
    private fun exercise(owner: TouchAction, descendant: TouchAction?, outside: TouchAction? = null,
                         changePolicy: Boolean = false, sameElement: Boolean = false): Pair<Int,Int> {
        lateinit var state: ScrollState
        var longPresses = 0
        val policy = mutableStateOf(descendant ?: TouchAction.Auto)
        compose.setContent {
            val scroll = rememberScrollState(200)
            SideEffect { state = scroll }
            Box(if (outside == null) Modifier else Modifier.touchAction(outside)) {
                val viewport = Modifier.size(150.dp).testTag("scope").horizontalScroll(scroll, touchAction = owner)
                Box(if (sameElement) viewport.touchAction(policy.value) else viewport) {
                    val content = if (descendant != null && !sameElement) Modifier.touchAction(policy.value) else Modifier
                    Box(Modifier.size(700.dp).then(content).pointerInput(Unit) {
                        detectTapGestures(onLongPress = { longPresses++ })
                    })
                }
            }
        }
        compose.mainClock.autoAdvance = false
        compose.onNodeWithTag("scope").performTouchInput {
            down(center); advanceEventTime(20); moveBy(Offset(-60f,0f))
        }
        compose.mainClock.advanceTimeByFrame()
        val first = compose.runOnIdle { state.value }
        if (changePolicy) { compose.runOnIdle { policy.value = TouchAction.None }; compose.mainClock.advanceTimeByFrame() }
        compose.onNodeWithTag("scope").performTouchInput {
            advanceEventTime(20); moveBy(Offset(-30f,0f)); advanceEventTime(700)
        }
        compose.mainClock.advanceTimeBy(700)
        val result = compose.runOnIdle { state.value to longPresses }
        if (changePolicy) assertTrue(result.first > first)
        compose.onNodeWithTag("scope").performTouchInput { cancel() }
        if (changePolicy) {
            compose.onNodeWithTag("scope").performTouchInput {
                down(center); advanceEventTime(20); moveBy(Offset(-60f,0f)); advanceEventTime(700)
            }
            compose.mainClock.advanceTimeBy(700)
            compose.runOnIdle { assertEquals("Next gesture observes the changed policy",result.first,state.value);assertEquals(1,longPresses) }
            compose.onNodeWithTag("scope").performTouchInput { cancel() }
        }
        compose.mainClock.autoAdvance = true
        return result
    }
    @Test fun descendantNoneKeepsChildGesture() { assertEquals(200 to 1, exercise(TouchAction.Auto,TouchAction.None)) }
    @Test fun perpendicularIntersectionKeepsChildGesture() { assertEquals(200 to 1,exercise(TouchAction.PanX,TouchAction.PanY)) }
    @Test fun oppositeDirectionalIntersectionIsEmpty() { assertEquals(200 to 1,exercise(TouchAction.PanLeft,TouchAction.PanRight)) }
    @Test fun allowedDescendantDirectionUsesNativePan() { val r=exercise(TouchAction.PanX,TouchAction.PanRight); assertTrue(r.first>200);assertEquals(0,r.second) }
    @Test fun policyAboveViewportDoesNotRestrictItsGesture() { val r=exercise(TouchAction.Auto,null,outside=TouchAction.None);assertTrue(r.first>200);assertEquals(0,r.second) }
    @Test fun sameElementInnerPolicyParticipates() { assertEquals(200 to 1,exercise(TouchAction.Auto,TouchAction.None,sameElement=true)) }
    @Test fun descendantPolicyChangeDoesNotAffectActiveGesture() { val r=exercise(TouchAction.Auto,TouchAction.PanRight,changePolicy=true);assertTrue(r.first>200);assertEquals(0,r.second) }
    @Test fun nearerViewportStopsAncestorPolicyIntersection() {
        lateinit var inner:ScrollState
        lateinit var outer:ScrollState
        compose.setContent {
            val x=rememberScrollState(200);val y=rememberScrollState(200)
            SideEffect { outer=x;inner=y }
            Box(Modifier.size(180.dp).horizontalScroll(x,touchAction=TouchAction.Auto)) {
                Box(Modifier.touchAction(TouchAction.None)) {
                    Box(Modifier.size(150.dp).testTag("inner").verticalScroll(y,touchAction=TouchAction.Auto)) {Box(Modifier.size(700.dp))}
                }
            }
        }
        compose.mainClock.autoAdvance=false
        val originalOuter = compose.runOnIdle { outer.value }
        compose.onNodeWithTag("inner").performTouchInput {down(center);advanceEventTime(20);moveBy(Offset(0f,-60f))}
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle {assertTrue(inner.value>200);assertEquals(originalOuter,outer.value)}
        compose.onNodeWithTag("inner").performTouchInput {cancel()}
        compose.mainClock.autoAdvance=true
    }
    @Test fun twoDimensionalOwnerIntersectsToNativeHardAxis() {
        var position=Offset.Zero
        compose.setContent {
            val state=rememberScrollable2DState {position+=it;it}
            Box(Modifier.size(150.dp).testTag("two").scrollable2D(state,touchAction=TouchAction.Auto)) {
                Box(Modifier.size(150.dp).touchAction(TouchAction.PanRight))
            }
        }
        compose.mainClock.autoAdvance=false
        compose.onNodeWithTag("two").performTouchInput {down(center);advanceEventTime(20);moveBy(Offset(-60f,-20f))}
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle {assertTrue(position.x<0);assertEquals(0f,position.y)}
        compose.onNodeWithTag("two").performTouchInput {cancel()}
        compose.mainClock.autoAdvance=true
    }
    @Test fun onlyHitDescendantPolicyParticipates() {
        lateinit var state:ScrollState
        compose.setContent {
            val scroll=rememberScrollState()
            SideEffect {state=scroll}
            Box(Modifier.size(150.dp).testTag("siblings").horizontalScroll(scroll,touchAction=TouchAction.Auto)) {
                Row {
                    Box(Modifier.size(75.dp).touchAction(TouchAction.None))
                    Box(Modifier.size(625.dp).touchAction(TouchAction.Auto))
                }
            }
        }
        compose.mainClock.autoAdvance=false
        compose.onNodeWithTag("siblings").performTouchInput {down(Offset(30f,30f));advanceEventTime(20);moveBy(Offset(-60f,0f))}
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle {assertEquals(0,state.value)}
        compose.onNodeWithTag("siblings").performTouchInput {cancel()}
        compose.onNodeWithTag("siblings").performTouchInput {down(Offset(110f,30f));advanceEventTime(20);moveBy(Offset(-60f,0f))}
        compose.mainClock.advanceTimeByFrame()
        compose.runOnIdle {assertTrue(state.value>0)}
        compose.onNodeWithTag("siblings").performTouchInput {cancel()}
        compose.mainClock.autoAdvance=true
    }
}
