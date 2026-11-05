package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.View
import android.view.ViewGroup
import android.view.PointerIcon
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.InternalComposeUiApi
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertHeightIsEqualTo
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.assertWidthIsEqualTo
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.layout.layout
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@OptIn(ExperimentalComposeUiApi::class, InternalComposeUiApi::class)
class ResizeTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val density get() = compose.activity.resources.displayMetrics.density

    private val outerBounds = mutableMapOf<String, Rect>()
    private val firstSizes = mutableMapOf<String, IntSize>()
    private fun outer(tag: String) = Modifier.onGloballyPositioned {
        val bounds = it.boundsInRoot()
        outerBounds[tag] = bounds
        firstSizes.putIfAbsent(tag, it.size)
    }

    private fun drag(tag: String, x: Float, y: Float, rtl: Boolean = false) {
        val bounds = outerBounds[tag] ?: compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInRoot
        val start = Offset(if (rtl) bounds.left + 4 * density else bounds.right - 4 * density, bounds.bottom - 4 * density)
        compose.onRoot().performTouchInput {
            down(start)
            moveTo(start + Offset(x * density / 2, y * density / 2), delayMillis = 16)
            moveTo(start + Offset(x * density, y * density), delayMillis = 16)
            up()
        }
        compose.waitForIdle()
    }
    private fun size(tag: String, width: Int, height: Int) {
        val outer = outerBounds[tag]
        if (outer != null) {
            assertEquals(width.toFloat(), outer.width / density, .5f)
            assertEquals(height.toFloat(), outer.height / density, .5f)
        } else compose.onNodeWithTag(tag).assertWidthIsEqualTo(width.dp).assertHeightIsEqualTo(height.dp)
    }

    @Test fun theLastResizeDeclarationOverridesOnlyItsOwnLayoutAndRetainsUserSize() {
        val mode = mutableStateOf(TW.Resize.None)
        compose.setContent {
            Column(Modifier.fillMaxSize()) {
                for (hidden in listOf(false, true)) {
                    val tag = if (hidden) "composed" else "direct"
                    val previous = if (hidden) Modifier.composed {
                        Modifier.resize(TW.Resize.X, DpSize(500.dp, 500.dp))
                    } else Modifier.resize(TW.Resize.X, DpSize(500.dp, 500.dp))
                    Box(outer(tag).w(50).h(40).then(previous).resize(mode.value).testTag(tag)) {
                        BasicTextField("Child", {}, Modifier.w(25).h(20).resize().testTag("${tag}Child"))
                    }
                }
            }
        }
        for (tag in listOf("direct", "composed")) {
            size(tag, 200, 160)
            drag(tag, 30f, 20f); size(tag, 200, 160)
            drag("${tag}Child", 20f, 10f); size("${tag}Child", 120, 90)
        }
        compose.runOnIdle { mode.value = TW.Resize.Both }
        for (tag in listOf("direct", "composed")) {
            drag(tag, 20f, 30f); size(tag, 220, 190); size("${tag}Child", 120, 90)
        }
        compose.runOnIdle { mode.value = TW.Resize.None }
        for (tag in listOf("direct", "composed")) {
            drag(tag, 30f, 20f); size(tag, 220, 190); size("${tag}Child", 120, 90)
            assertTrue(compose.onNodeWithTag("${tag}Child").fetchSemanticsNode().config.getOrNull(SemanticsActions.SetText) != null)
        }
    }

    @Test fun noneAndUnresizedGeometryMatchNativePaddingAndLayoutAtEitherSideOfTheDeclaration() {
        val mode = mutableStateOf(TW.Resize.None)
        compose.setContent {
            Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
                val extraLayout = Modifier.layout { measurable, constraints ->
                    val child = measurable.measure(constraints)
                    layout(child.width + 12, child.height + 6) { child.place(0, 0) }
                }
                val references = listOf(
                    Modifier.padding(10.dp).w(25).h(20).minW(20).maxW(30),
                    Modifier.w(25).padding(10.dp).h(20).minW(20).maxW(30),
                    Modifier.padding(10.dp).w(25).padding(5.dp).h(20).minW(20).maxW(30),
                    Modifier.w(25).then(extraLayout).h(20).minW(20).maxW(30),
                    Modifier.padding(10.dp).w(50).h(20).maxW(30),
                    Modifier.width(90.dp).padding(10.dp).w(25).h(20),
                    Modifier.padding(10.dp).w(25).h(20))
                val resized = listOf(
                    Modifier.resize(mode.value).padding(10.dp).w(25).h(20).minW(20).maxW(30),
                    Modifier.w(25).resize(mode.value).padding(10.dp).h(20).minW(20).maxW(30),
                    Modifier.padding(10.dp).resize(mode.value).w(25).padding(5.dp).h(20).minW(20).maxW(30),
                    Modifier.w(25).resize(mode.value).then(extraLayout).h(20).minW(20).maxW(30),
                    Modifier.padding(10.dp).w(50).h(20).maxW(30).resize(mode.value),
                    Modifier.width(90.dp).padding(10.dp).w(25).h(20).resize(mode.value),
                    Modifier.padding(10.dp).w(25).h(20).resize(mode.value, DpSize(500.dp, 500.dp), DpSize(600.dp, 600.dp)))
                references.indices.forEach { index ->
                    Box(outer("reference$index").then(references[index]).testTag("reference$index"))
                    Box(outer("resized$index").then(resized[index]).testTag("resized$index"))
                }
            }
        }
        for (value in listOf(TW.Resize.None, TW.Resize.Both, TW.Resize.None)) {
            compose.runOnIdle { mode.value = value }
            for (index in 0..<7) {
                val native = compose.onNodeWithTag("reference$index").getUnclippedBoundsInRoot()
                val actual = compose.onNodeWithTag("resized$index").getUnclippedBoundsInRoot()
                assertTrue((native.right - native.left).value > 0 && (native.bottom - native.top).value > 0)
                assertEquals("mode=$value case=$index width", native.right - native.left, actual.right - actual.left)
                assertEquals("mode=$value case=$index height", native.bottom - native.top, actual.bottom - actual.top)
                assertEquals("first-pass case=$index", firstSizes.getValue("reference$index"), firstSizes.getValue("resized$index"))
            }
        }
    }

    @Test fun userResizeOverridesAuthorSizingAndRetainsOnlyChangedAxesAcrossModes() {
        val mode = mutableStateOf(TW.Resize.Both)
        val rtl = mutableStateOf(false)
        val authorWidth = mutableStateOf(25)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column(Modifier.fillMaxSize()) {
                    Box(Modifier.w(authorWidth.value).h(20).resize(mode.value, DpSize(80.dp, 40.dp), DpSize(160.dp, 140.dp)).testTag("before"))
                    Box(Modifier.w(25).h(20).resize(TW.Resize.X, DpSize(140.dp, 120.dp), DpSize(160.dp, 140.dp)).testTag("limits"))
                    Box(Modifier.resize(mode.value, DpSize(80.dp, 40.dp), DpSize(160.dp, 140.dp)).w(authorWidth.value).h(20).testTag("after"))
                }
            }
        }
        size("limits", 100, 80)
        drag("limits", 10f, 10f); size("limits", 140, 80)
        for (tag in listOf("before", "after")) { size(tag, 100, 80); drag(tag, 40f, 30f); size(tag, 140, 110) }
        compose.runOnIdle { authorWidth.value = 50 }
        for (tag in listOf("before", "after")) size(tag, 140, 110)
        compose.runOnIdle { mode.value = TW.Resize.X }
        for (tag in listOf("before", "after")) { drag(tag, -500f, 500f); size(tag, 80, 110) }
        compose.runOnIdle { mode.value = TW.Resize.Y }
        for (tag in listOf("before", "after")) { drag(tag, 500f, 500f); size(tag, 80, 140) }
        compose.runOnIdle { mode.value = TW.Resize.None }
        for (tag in listOf("before", "after")) { drag(tag, 30f, 30f); size(tag, 80, 140) }
        compose.runOnIdle { mode.value = TW.Resize.Inline; rtl.value = true }
        for (tag in listOf("before", "after")) { drag(tag, -30f, 40f, rtl = true); size(tag, 110, 140) }
        compose.runOnIdle { mode.value = TW.Resize.Block }
        for (tag in listOf("before", "after")) { drag(tag, 500f, -70f, rtl = true); size(tag, 110, 70) }
    }

    @Test fun actualDragKeepsTheNativeSizingReferenceBoxOnEitherSideOfPadding() {
        compose.setContent {
            Column(Modifier.fillMaxSize()) {
                Box(outer("outside").padding(10.dp).resize(TW.Resize.X).w(25).h(20).minW(20).maxW(30).testTag("outside"))
                Box(outer("inside").w(25).resize(TW.Resize.X).padding(10.dp).h(20).minW(20).maxW(30).testTag("inside"))
            }
        }
        size("outside", 120, 100); size("inside", 100, 80)
        drag("outside", 10f, 100f); drag("inside", 10f, 100f)
        size("outside", 130, 100); size("inside", 110, 80)
        drag("outside", 500f, 0f); drag("inside", 500f, 0f)
        size("outside", 140, 100); size("inside", 120, 80)
        drag("outside", -500f, 0f); drag("inside", -500f, 0f)
        size("outside", 100, 100); size("inside", 80, 80)
    }

    @Test fun resizeRetainsTheOriginalNativeInputConnectionCompositionAndSelection() {
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("Kept")
            Box(Modifier.fillMaxSize()) {
                InterceptPlatformTextInput(interceptor) {
                    BasicTextField(input, Modifier.w(25).h(20).resize().testTag("input"))
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val original = input
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        drag("input", 30f, 20f)
        size("input", 130, 100)
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K仮t")
        compose.onNodeWithTag("input").performMouseInput { enter(center) }
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_TEXT), icon())
        compose.onNodeWithTag("input").performMouseInput { moveTo(Offset(width - 4 * density, height - 4 * density)) }
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_TEXT), icon())
        compose.onNodeWithTag("input").performMouseInput { exit() }
        compose.runOnIdle {
            assertSame(original, input); assertSame(originalRequest, request)
            assertEquals(TextRange(2), input.selection)
        }
        val semantics = compose.onNodeWithTag("input").fetchSemanticsNode().config
        assertTrue(semantics.getOrNull(SemanticsProperties.TextCompositionRange) != null)
        assertTrue(semantics.getOrNull(SemanticsActions.SetText) != null)
        val actions = semantics[SemanticsActions.CustomActions]
        compose.runOnIdle { assertTrue(actions.single { it.label == "Increase width" }.action()) }
        size("input", 140, 100)
        compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K仮t")
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)); assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertTextEquals("K確t")
        compose.onNodeWithTag("input").performTouchInput { down(Offset(1f, 10 * density)); up() }
        compose.runOnIdle { assertTrue(input.selection.start <= 1) }
        compose.onNodeWithTag("input").performTextInput("X")
        assertTrue(compose.runOnIdle { input.text.contains('X') })
    }

    @Test fun reusableResizeModifiersKeepEachLocationIndependentAndHonorLateNativeRowBounds() {
        compose.setContent {
            val shared = Modifier.w(25).h(20).resize()
            Column(Modifier.fillMaxSize()) {
                Box(shared.testTag("first")); Box(shared.testTag("second"))
                Row {
                    Box(Modifier.weight(1f, fill = false).resize(TW.Resize.X).w(25).h(20).minW(20).maxW(45).testTag("weighted"))
                }
            }
        }
        drag("first", 20f, 10f); size("first", 120, 90); size("second", 100, 80)
        drag("weighted", -500f, 0f); size("weighted", 80, 80)
        drag("weighted", 500f, 0f); size("weighted", 180, 80)
    }

    @Test fun separatelyBuiltSizingModifiersStillConstrainNativeRowResize() {
        val authorWidth = mutableStateOf(25)
        val authorHeight = mutableStateOf(20)
        compose.setContent {
            Row(Modifier.fillMaxSize()) {
                Box(Modifier.weight(1f, fill = false).resize(TW.Resize.Both)
                    .then(Modifier.w(authorWidth.value).h(authorHeight.value).minW(20).maxW(45).minH(10).maxH(35)).testTag("weightedThen"))
            }
        }
        size("weightedThen", 100, 80)
        drag("weightedThen", -500f, -500f); size("weightedThen", 80, 40)
        compose.runOnIdle { authorWidth.value = 50; authorHeight.value = 50 }
        size("weightedThen", 80, 40)
        drag("weightedThen", 500f, 500f); size("weightedThen", 180, 140)
    }

    private fun composeView(view: View): View? {
        if (view is ViewRootForTest) return view.view
        if (view is ViewGroup) for (index in 0 until view.childCount) composeView(view.getChildAt(index))?.let { return it }
        return null
    }
    private fun icon(): PointerIcon? = compose.runOnIdle { requireNotNull(composeView(compose.activity.window.decorView)).pointerIcon }
    private fun pixel(position: Offset): Color = compose.runOnIdle {
        val view = compose.activity.window.decorView
        val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
        try { view.draw(Canvas(bitmap)); Color(bitmap.getPixel(position.x.toInt(), position.y.toInt())) }
        finally { bitmap.recycle() }
    }
    @Test fun theGripPreservesNativeAncestorAndChildCursorsAndNoneRemovesItsPaint() {
        val mode = mutableStateOf(TW.Resize.Both)
        val rtl = mutableStateOf(false)
        val childCursor = mutableStateOf(true)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.fillMaxSize().cursor(TW.Cursor.Pointer)) {
                    val cursor = if (childCursor.value) Modifier.cursor(TW.Cursor.Crosshair) else Modifier
                    Box(Modifier.w(25).h(20).background(Color.White).then(cursor).resize(mode.value).testTag("target"))
                }
            }
        }
        fun moveCorner() {
            val bounds = compose.onNodeWithTag("target").fetchSemanticsNode().boundsInRoot
            compose.onRoot().performMouseInput { moveTo(Offset(if (rtl.value) bounds.left + 4 * density else bounds.right - 4 * density, bounds.bottom - 4 * density)) }
        }
        val bounds = compose.onNodeWithTag("target").fetchSemanticsNode().boundsInRoot
        compose.onRoot().performMouseInput { enter(bounds.center) }
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_CROSSHAIR), icon())
        moveCorner()
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_CROSSHAIR), icon())
        val paintBounds = compose.onNodeWithTag("target").fetchSemanticsNode().boundsInWindow
        val gripPixel = Offset(paintBounds.right - 5 * density, paintBounds.bottom - 6 * density)
        assertTrue(pixel(gripPixel).red < .9f)
        compose.runOnIdle { mode.value = TW.Resize.None }
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_CROSSHAIR), icon())
        assertTrue(pixel(gripPixel).red > .95f)
        compose.runOnIdle { childCursor.value = false }
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_HAND), icon())
        compose.runOnIdle { mode.value = TW.Resize.Both; rtl.value = true }
        moveCorner()
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_HAND), icon())
        val mirrored = compose.onNodeWithTag("target").fetchSemanticsNode().boundsInWindow
        assertTrue(pixel(Offset(mirrored.left + 4 * density, mirrored.bottom - 6 * density)).red < .9f)
        assertTrue(pixel(Offset(mirrored.right - 5 * density, mirrored.bottom - 6 * density)).red > .95f)
    }
}
