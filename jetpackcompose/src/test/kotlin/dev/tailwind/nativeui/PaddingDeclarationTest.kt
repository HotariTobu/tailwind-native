package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.platform.InspectorInfo
import android.view.inputmethod.EditorInfo
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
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
class PaddingDeclarationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun laterSidesReplaceEarlierUtilityPaddingAcrossNativeLayers() {
        var actual = IntSize.Zero
        var native = IntSize.Zero
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    Layout(content = { Box(Modifier.onSizeChanged { actual = it }.p(4).padding(3.dp).px(2)) {
                        Box(Modifier.size(10.dp).testTag("actual"))
                    } }) { children, _ ->
                        val child = children.single().measure(Constraints())
                        layout(child.width, child.height) { child.place(0, 0) }
                    }
                    Layout(content = { Box(Modifier.onSizeChanged { native = it }.padding(horizontal = 8.dp, vertical = 16.dp).padding(3.dp)) {
                        Box(Modifier.size(10.dp).testTag("native"))
                    } }) { children, _ ->
                        val child = children.single().measure(Constraints())
                        layout(child.width, child.height) { child.place(0, 0) }
                    }
                }
            }
        }
        compose.runOnIdle { assertEquals(IntSize(32, 48), native); assertEquals(native, actual) }
        val a = compose.onNodeWithTag("actual").fetchSemanticsNode().boundsInRoot
        val n = compose.onNodeWithTag("native").fetchSemanticsNode().boundsInRoot
        assertEquals(11f, a.left); assertEquals(n.left, a.left)
    }

    @Test fun conditionalMaterializedDeclarationsUseCurrentLogicalSideAndDoNotLeakToChildren() {
        val active = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        var outer = IntSize.Zero
        var inner = IntSize.Zero
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(content = {
                    Box(Modifier.onSizeChanged { outer = it }.p(4).composed {
                        if (active.value) Modifier.ps(0) else Modifier
                    }) {
                        Box(Modifier.onSizeChanged { inner = it }.testTag("inner").p(1)) { Box(Modifier.size(10.dp)) }
                    }
                }) { children, _ ->
                    val child = children.single().measure(Constraints())
                    layout(child.width, child.height) { child.place(0, 0) }
                }
            }
        }
        for (direction in listOf(false, true, false)) for (value in listOf(false, true, false)) {
            compose.runOnIdle { rtl.value = direction; active.value = value }
            compose.waitForIdle()
            compose.runOnIdle {
                assertEquals(IntSize(18, 18), inner)
                assertEquals(IntSize(if (value) 34 else 50, 50), outer)
            }
            val bounds = compose.onNodeWithTag("inner").fetchSemanticsNode().boundsInRoot
            assertEquals(if (value && !direction) 0f else 16f, bounds.left)
        }
    }
    @Test fun firstIntrinsicQueriesAndLaterOnlyComposedUpdatesKeepDeclarationsCurrent() {
        val active = mutableStateOf(false)
        val start = mutableStateOf(0)
        var intrinsic = emptyList<Int>()
        var size = IntSize.Zero
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(content = {
                    Box(Modifier.p(4).px(2).composed {
                        if (active.value) Modifier.ps(start.value) else Modifier
                    }) { Box(Modifier.size(10.dp)) }
                }) { children, _ ->
                    val child = children.single()
                    // These are the first native queries, before measure/place.
                    intrinsic = listOf(child.minIntrinsicWidth(Constraints.Infinity), child.maxIntrinsicWidth(Constraints.Infinity),
                        child.minIntrinsicHeight(Constraints.Infinity), child.maxIntrinsicHeight(Constraints.Infinity))
                    val measured = child.measure(Constraints())
                    size = IntSize(measured.width, measured.height)
                    layout(measured.width, measured.height) { measured.place(0, 0) }
                }
            }
        }
        for ((enabled, side, width) in listOf(Triple(false, 0, 26), Triple(true, 0, 18),
                Triple(true, 3, 30), Triple(true, 1, 22), Triple(false, 0, 26))) {
            compose.runOnIdle { active.value = enabled; start.value = side }
            compose.waitForIdle()
            compose.runOnIdle {
                assertEquals(listOf(width, width, 42, 42), intrinsic)
                assertEquals(IntSize(width, 42), size)
            }
        }
    }

    @Test fun physicalAndLogicalDeclarationsUseActualOrderInBothDirections() {
        val rtl = mutableStateOf(false)
        val reverse = mutableStateOf(false)
        var size = IntSize.Zero
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val padding = if (reverse.value) Modifier.p(4).pl(2).ps(0) else Modifier.p(4).ps(0).pl(2)
                Layout(content = { Box(Modifier.onSizeChanged { size = it }.then(padding)) {
                    Box(Modifier.size(10.dp).testTag("physical"))
                } }) { children, _ ->
                    val child = children.single().measure(Constraints())
                    layout(child.width, child.height) { child.place(0, 0) }
                }
            }
        }
        for (direction in listOf(false, true, false)) for (order in listOf(false, true, false)) {
            compose.runOnIdle { rtl.value = direction; reverse.value = order }
            compose.waitForIdle()
            val left = if (!direction && order) 0 else 8
            val right = if (direction) 0 else 16
            compose.runOnIdle { assertEquals(IntSize(10 + left + right, 42), size) }
            assertEquals(left.toFloat(), compose.onNodeWithTag("physical").fetchSemanticsNode().boundsInRoot.left)
        }
    }

    @Test fun paddingVariantsKeepTheOriginalFieldProducerFocusSelectionAndNativeComposition() {
        val active = mutableStateOf(false)
        val side = mutableStateOf(0)
        val rtl = mutableStateOf(false)
        val producer = PaddingProducer()
        lateinit var state: TextFieldState
        var remembered: Any? = null
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                state = rememberTextFieldState("Keep")
                remembered = remember { Any() }
                InterceptPlatformTextInput(interceptor) {
                    BasicTextField(state, Modifier.testTag("field").p(4)
                        .composed { if (active.value) Modifier.ps(side.value) else Modifier }
                        .variant(false) { px(100) }
                        .then(PaddingProducerElement(producer)))
                }
            }
        }
        compose.onNodeWithTag("field").performClick().performTextInputSelection(TextRange(1, 3))
        val originalState = state
        val originalRemembered = remembered
        val originalId = compose.onNodeWithTag("field").fetchSemanticsNode().id
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        val originalComposition = compose.runOnIdle { requireNotNull(state.composition) }
        for (value in listOf(true, false, true, false)) {
            compose.runOnIdle { active.value = value; side.value = if (value) 0 else 2; rtl.value = value }
            compose.waitForIdle()
            compose.onNodeWithTag("field").assertIsFocused().assertTextEquals("K仮p")
            assertEquals(originalId, compose.onNodeWithTag("field").fetchSemanticsNode().id)
            compose.runOnIdle {
                assertSame(originalState, state)
                assertSame(originalRemembered, remembered)
                assertSame(originalRequest, request)
                assertEquals(originalComposition, state.composition)
                assertEquals(TextRange(2), state.selection)
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals("p", connection.getTextAfterCursor(100, 0).toString())
                assertEquals(1, producer.creates)
                assertEquals(1, producer.attaches)
                assertEquals(0, producer.detaches)
            }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("K変換p", state.text.toString()) }
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("field").assertIsFocused().assertTextEquals("K確p")
    }

}

private class PaddingProducer { var creates = 0; var attaches = 0; var detaches = 0 }
private data class PaddingProducerElement(val producer: PaddingProducer) : ModifierNodeElement<PaddingProducerNode>() {
    override fun create(): PaddingProducerNode { producer.creates++; return PaddingProducerNode(producer) }
    override fun update(node: PaddingProducerNode) = Unit
    override fun InspectorInfo.inspectableProperties() { name = "paddingOriginalProducer" }
}
private class PaddingProducerNode(val producer: PaddingProducer) : Modifier.Node() {
    override fun onAttach() { producer.attaches++ }
    override fun onDetach() { producer.detaches++ }
}
