package dev.tailwind.nativeui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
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
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class ViewportSizingTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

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
