package dev.tailwind.nativeui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertHeightIsEqualTo
import androidx.compose.ui.test.assertWidthIsEqualTo
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.util.concurrent.atomic.AtomicInteger

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class ViewportSizingTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun unmarkedViewportVariantsReadTheMountedNativeWindow() {
        var nativeSize = IntSize.Zero
        compose.setContent {
            nativeSize = LocalWindowInfo.current.containerSize
            Box(Modifier.fillMaxSize()) {
                Box(Modifier.w(12).h(6).at(minWidth = 1f) { w(20) }
                    .portrait { h(10) }.landscape { h(12) }.testTag("nativeViewportVariant"))
            }
        }
        val native = compose.runOnIdle { nativeSize }
        assertTrue(native.width > 0 && native.height > 0)
        compose.onNodeWithTag("nativeViewportVariant").assertWidthIsEqualTo(80.dp)
            .assertHeightIsEqualTo(if (native.height >= native.width) 40.dp else 48.dp)
    }

    @Test fun liveViewportVariantsKeepOriginalInputAndRespectTheScopedViewportFromFirstMount() {
        val size = mutableStateOf(IntSize(1536, 1800))
        val scopedNativeMatches = AtomicInteger()
        lateinit var input: TextFieldState
        val info = object : WindowInfo {
            override val isWindowFocused = true
            override val containerSize: IntSize get() = size.value
        }
        compose.setContent {
            CompositionLocalProvider(LocalWindowInfo provides info, LocalDensity provides Density(2f)) {
                Column {
                    input = rememberTextFieldState("Kept")
                    BasicTextField(input, Modifier.w(20).h(8)
                        .at(TW.Breakpoint.Md, until = TW.Breakpoint.Lg) { w(30) }
                        .below(TW.Breakpoint.Md) { w(25) }
                        .portrait { h(12) }.landscape { h(16) }.testTag("liveViewportInput"))
                    Box(Modifier.size(140.dp, 80.dp).queryViewport()) {
                        Box(Modifier.w(8).h(6)
                            .at(TW.Breakpoint.Md) { scopedNativeMatches.incrementAndGet(); w(14) }
                            .at(minWidth = 100f, maxWidth = 200f) { w(12) }
                            .landscape { h(8) }.testTag("scopedViewportVariant"))
                    }
                }
            }
        }
        val field = compose.onNodeWithTag("liveViewportInput")
        field.performClick().performTextInputSelection(TextRange(1, 3))
        val original = compose.runOnIdle { input }
        val fieldId = field.fetchSemanticsNode().id
        val cases = listOf(Triple(IntSize(1536, 1800), 120, 48), Triple(IntSize(1534, 1200), 100, 64),
            Triple(IntSize(2046, 1800), 120, 64), Triple(IntSize(2048, 2048), 80, 48))
        for ((pixels, width, height) in cases) {
            compose.runOnIdle { size.value = pixels }
            field.assertWidthIsEqualTo(width.dp).assertHeightIsEqualTo(height.dp)
                .assertIsFocused().assertTextEquals("Kept")
            assertEquals(fieldId, field.fetchSemanticsNode().id)
            compose.runOnIdle {
                assertSame(original, input)
                assertEquals(TextRange(1, 3), input.selection)
                assertEquals(0, scopedNativeMatches.get())
            }
            compose.onNodeWithTag("scopedViewportVariant").assertWidthIsEqualTo(48.dp).assertHeightIsEqualTo(32.dp)
        }
        field.performTextInput("XX")
        field.assertTextEquals("KXXt")
    }

    @Test fun viewportSizeUpdatesWithoutReplacingTheNativeInput() {
        val size = mutableStateOf(IntSize(200, 120))
        val text = mutableStateOf("Kept")
        val info = object : WindowInfo {
            override val isWindowFocused = true
            override val containerSize: IntSize get() = size.value
        }
        compose.setContent {
            CompositionLocalProvider(LocalWindowInfo provides info) {
                Box(Modifier.fillMaxSize()) {
                    BasicTextField(text.value, { text.value = it },
                        Modifier.wViewport(0.5f).hViewport(0.25f).testTag("input"))
                    Box(Modifier.wViewport(0.5f).minW(20).maxW(40).testTag("bounded"))
                    Box(Modifier.minW(20).maxW(40).wViewport(0.5f).testTag("boundedBefore"))
                    Box(Modifier.wScreen().hScreen().testTag("screen"))
                    Box(Modifier.wViewport(0.5f).w(8).testTag("fixed"))
                    Box(Modifier.w(8).wViewport(0.5f).testTag("viewport"))
                }
            }
        }
        compose.onNodeWithTag("input").performClick()
        for (dimensions in listOf(IntSize(200, 120), IntSize(240, 240), IntSize(100, 80))) {
            compose.runOnIdle { size.value = dimensions }
            compose.waitForIdle()
            // WindowInfo is expressed in physical pixels; utilities return native dp sizes.
            var density = 1f
            compose.runOnIdle { density = compose.activity.resources.displayMetrics.density }
            compose.onNodeWithTag("input").assertWidthIsEqualTo((dimensions.width * 0.5f / density).dp)
                .assertHeightIsEqualTo((dimensions.height * 0.25f / density).dp).assertIsFocused()
            compose.onNodeWithTag("screen").assertWidthIsEqualTo((dimensions.width / density).dp)
                .assertHeightIsEqualTo((dimensions.height / density).dp)
            val bounded = (dimensions.width * 0.5f / density).coerceIn(80f, 160f).dp
            compose.onNodeWithTag("bounded").assertWidthIsEqualTo(bounded)
            compose.onNodeWithTag("boundedBefore").assertWidthIsEqualTo(bounded)
            compose.onNodeWithTag("fixed").assertWidthIsEqualTo(32.dp)
            compose.onNodeWithTag("viewport").assertWidthIsEqualTo((dimensions.width * 0.5f / density).dp)
            compose.onNodeWithTag("input").performTextInput("!")
        }
        compose.onNodeWithTag("input").assertTextEquals("Kept!!!")
    }
    @Test fun viewportDimensionsCanOverflowANarrowParent() {
        val info = object : WindowInfo {
            override val isWindowFocused = true
            override val containerSize = IntSize(200, 120)
        }
        compose.setContent {
            CompositionLocalProvider(LocalWindowInfo provides info) {
                Box(Modifier.size(12.dp)) {
                    Box(Modifier.wViewport(0.5f).hViewport(0.5f).testTag("overflow"))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        compose.onNodeWithTag("overflow").assertWidthIsEqualTo((100f / density).dp)
            .assertHeightIsEqualTo((60f / density).dp)
    }

    @Test fun viewportDimensionsKeepTheirReferenceInFlexAndGrid() {
        val info = object : WindowInfo {
            override val isWindowFocused = true
            override val containerSize = IntSize(200, 120)
        }
        compose.setContent {
            CompositionLocalProvider(LocalWindowInfo provides info) {
                Column {
                    androidx.compose.ui.layout.Layout(
                        content = { Box(Modifier.wViewport(0.5f).hViewport(0.5f)
                            .flexItem(shrink = 0.0).testTag("noShrink")) },
                        modifier = Modifier.size(48.dp),
                        measurePolicy = TW.flexLayout(items = TW.Align.Start))
                    androidx.compose.ui.layout.Layout(
                        content = { Box(Modifier.wViewport(0.5f).hViewport(0.5f).testTag("shrink")) },
                        modifier = Modifier.size(48.dp),
                        measurePolicy = TW.flexLayout(items = TW.Align.Start))
                    androidx.compose.ui.layout.Layout(
                        content = { Box(Modifier.wViewport(0.5f).hViewport(0.5f).testTag("grid")) },
                        modifier = Modifier.size(48.dp),
                        measurePolicy = TW.grid(listOf(TW.GridTrack.Points(12f)), listOf(TW.GridTrack.Points(12f))))
                }
            }
        }
        val density = compose.activity.resources.displayMetrics.density
        compose.onNodeWithTag("noShrink").assertWidthIsEqualTo((100f / density).dp)
            .assertHeightIsEqualTo((60f / density).dp)
        compose.onNodeWithTag("shrink").assertWidthIsEqualTo(minOf(48f, 100f / density).dp)
            .assertHeightIsEqualTo((60f / density).dp)
        compose.onNodeWithTag("grid").assertWidthIsEqualTo((100f / density).dp)
            .assertHeightIsEqualTo((60f / density).dp)
    }

    @Test fun viewportBoundsResizeBothAxesAndPreserveNativeSelection() {
        val size = mutableStateOf(IntSize(200, 120))
        val value = mutableStateOf(TextFieldValue("Kept"))
        val info = object : WindowInfo {
            override val isWindowFocused = true
            override val containerSize: IntSize get() = size.value
        }
        compose.setContent {
            CompositionLocalProvider(LocalWindowInfo provides info) {
                Box(Modifier.fillMaxSize()) {
                    BasicTextField(value.value, { value.value = it },
                        Modifier.w(40).minWViewport(0.25f).maxWViewport(0.5f)
                            .h(10).minHViewport(0.25f).maxHViewport(0.5f).testTag("boundedInput"))
                    Box(Modifier.w(20).minWViewport(0.5f).maxWViewport(0.75f).h(2).testTag("widthLow"))
                    Box(Modifier.minWViewport(0.5f).maxWViewport(0.75f).w(60).h(2).testTag("widthHigh"))
                    Box(Modifier.w(20).maxWViewport(0.5f).minWViewport(0.75f).h(2).testTag("widthConflict"))
                    Box(Modifier.h(10).minHViewport(0.5f).maxHViewport(0.75f).w(2).testTag("heightLow"))
                    Box(Modifier.minHViewport(0.5f).maxHViewport(0.75f).h(40).w(2).testTag("heightHigh"))
                    Box(Modifier.h(10).maxHViewport(0.5f).minHViewport(0.75f).w(2).testTag("heightConflict"))
                    Box(Modifier.w(1).minWScreen().testTag("widthScreenMin"))
                    Box(Modifier.w(200).maxWScreen().testTag("widthScreenMax"))
                    Box(Modifier.h(1).minHScreen().testTag("heightScreenMin"))
                    Box(Modifier.h(200).maxHScreen().testTag("heightScreenMax"))
                }
            }
        }
        compose.onNodeWithTag("boundedInput").performClick().performTextInputSelection(TextRange(1, 3))
        val density = compose.activity.resources.displayMetrics.density
        for (dimensions in listOf(IntSize(200, 120), IntSize(240, 240), IntSize(100, 80))) {
            compose.runOnIdle { size.value = dimensions }
            val width = dimensions.width / density
            val height = dimensions.height / density
            fun clamp(number: Float, total: Float) = number.coerceIn(total * 0.5f, total * 0.75f).dp
            compose.onNodeWithTag("widthLow").assertWidthIsEqualTo(clamp(80f, width))
            compose.onNodeWithTag("widthHigh").assertWidthIsEqualTo(clamp(240f, width))
            compose.onNodeWithTag("widthConflict").assertWidthIsEqualTo((width * 0.75f).dp)
            compose.onNodeWithTag("heightLow").assertHeightIsEqualTo(clamp(40f, height))
            compose.onNodeWithTag("heightHigh").assertHeightIsEqualTo(clamp(160f, height))
            compose.onNodeWithTag("heightConflict").assertHeightIsEqualTo((height * 0.75f).dp)
            compose.onNodeWithTag("widthScreenMin").assertWidthIsEqualTo(width.dp)
            compose.onNodeWithTag("widthScreenMax").assertWidthIsEqualTo(width.dp)
            compose.onNodeWithTag("heightScreenMin").assertHeightIsEqualTo(height.dp)
            compose.onNodeWithTag("heightScreenMax").assertHeightIsEqualTo(height.dp)
            compose.onNodeWithTag("boundedInput").assertIsFocused()
                .assertWidthIsEqualTo(160f.coerceIn(width * 0.25f, width * 0.5f).dp)
                .assertHeightIsEqualTo(40f.coerceIn(height * 0.25f, height * 0.5f).dp)
            compose.runOnIdle { assertEquals(TextRange(1, 3), value.value.selection) }
        }
        compose.onNodeWithTag("boundedInput").performTextInput("XX")
        compose.onNodeWithTag("boundedInput").assertTextEquals("KXXt")
    }

}
