package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import kotlin.math.abs
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w800dp-h1200dp-xhdpi")
class ScrollbarTest {
    @get:Rule val composeRule = createComposeRule()

    private fun countMatchingPixels(tag: String, target: Color): Int {
        val pixels = composeRule.onNodeWithTag(tag).captureToImage().toPixelMap()
        var count = 0
        for (y in 0 until pixels.height) {
            for (x in 0 until pixels.width) {
                val c = pixels[x, y]
                if (
                    abs(c.red - target.red) < 0.05f &&
                        abs(c.green - target.green) < 0.05f &&
                        abs(c.blue - target.blue) < 0.05f &&
                        c.alpha > 0.9f
                ) {
                    count++
                }
            }
        }
        return count
    }

    private fun averageYOfMatchingPixels(tag: String, target: Color): Double {
        val pixels = composeRule.onNodeWithTag(tag).captureToImage().toPixelMap()
        var sum = 0L
        var count = 0
        for (y in 0 until pixels.height) {
            for (x in 0 until pixels.width) {
                val c = pixels[x, y]
                if (
                    abs(c.red - target.red) < 0.05f &&
                        abs(c.green - target.green) < 0.05f &&
                        abs(c.blue - target.blue) < 0.05f &&
                        c.alpha > 0.9f
                ) {
                    sum += y
                    count++
                }
            }
        }
        return if (count == 0) -1.0 else sum.toDouble() / count
    }

    @Test
    fun scrollbarNoneDrawsNoThumbOrTrack() {
        composeRule.setContent {
            val state = rememberScrollState()
            Box(
                modifier =
                    Modifier.size(120.dp)
                        .background(Color.White)
                        .scrollbar(
                            state = state,
                            orientation = Orientation.Vertical,
                            width = TW.ScrollbarWidth.None,
                            thumb = Color.Red,
                            track = Color.Blue,
                        )
                        .verticalScroll(state)
                        .testTag("viewport"),
            ) {
                Column {
                    Box(Modifier.size(width = 120.dp, height = 400.dp).background(Color.White))
                }
            }
        }

        composeRule.waitForIdle()
        assertEquals(0, countMatchingPixels("viewport", Color.Red))
        assertEquals(0, countMatchingPixels("viewport", Color.Blue))
    }

    @Test
    fun scrollbarAutoDrawsCustomThumbAndTrackAndMovesOnScroll() {
        lateinit var scrollState: ScrollState

        composeRule.setContent {
            scrollState = rememberScrollState()
            Box(
                modifier =
                    Modifier.size(120.dp)
                        .background(Color.White)
                        .scrollbar(
                            state = scrollState,
                            orientation = Orientation.Vertical,
                            width = TW.ScrollbarWidth.Auto,
                            thumb = Color.Red,
                            track = Color.Blue,
                        )
                        .verticalScroll(scrollState)
                        .testTag("viewport"),
            ) {
                Column {
                    Box(Modifier.size(width = 120.dp, height = 400.dp).background(Color.White))
                }
            }
        }

        composeRule.waitForIdle()
        val thumbPixels = countMatchingPixels("viewport", Color.Red)
        val trackPixels = countMatchingPixels("viewport", Color.Blue)
        assertTrue("Expected custom red thumb pixels, got $thumbPixels", thumbPixels > 0)
        assertTrue("Expected custom blue track pixels, got $trackPixels", trackPixels > 0)

        val initialY = averageYOfMatchingPixels("viewport", Color.Red)
        runBlocking { scrollState.scrollTo(scrollState.maxValue) }
        composeRule.waitForIdle()
        val scrolledY = averageYOfMatchingPixels("viewport", Color.Red)

        assertTrue(
            "Expected thumb to move downward after scrolling (initial=$initialY, scrolled=$scrolledY)",
            scrolledY > initialY + 20.0,
        )
    }

    @Test
    fun scrollbarThinIsNarrowerThanAuto() {
        composeRule.setContent {
            val autoState = rememberScrollState()
            val thinState = rememberScrollState()
            Row {
                Box(
                    modifier =
                        Modifier.size(120.dp)
                            .background(Color.White)
                            .scrollbar(
                                state = autoState,
                                orientation = Orientation.Vertical,
                                width = TW.ScrollbarWidth.Auto,
                                thumb = Color.Red,
                                track = Color.Blue,
                            )
                            .verticalScroll(autoState)
                            .testTag("auto"),
                ) {
                    Box(Modifier.size(width = 120.dp, height = 400.dp).background(Color.White))
                }
                Box(
                    modifier =
                        Modifier.size(120.dp)
                            .background(Color.White)
                            .scrollbar(
                                state = thinState,
                                orientation = Orientation.Vertical,
                                width = TW.ScrollbarWidth.Thin,
                                thumb = Color.Red,
                                track = Color.Blue,
                            )
                            .verticalScroll(thinState)
                            .testTag("thin"),
                ) {
                    Box(Modifier.size(width = 120.dp, height = 400.dp).background(Color.White))
                }
            }
        }

        composeRule.waitForIdle()
        val autoTotal =
            countMatchingPixels("auto", Color.Red) + countMatchingPixels("auto", Color.Blue)
        val thinTotal =
            countMatchingPixels("thin", Color.Red) + countMatchingPixels("thin", Color.Blue)
        assertTrue(
            "Expected thin scrollbar ($thinTotal px) to be narrower than auto ($autoTotal px)",
            thinTotal in 1 until autoTotal,
        )
    }

    @Test
    fun horizontalScrollbarDrawsWhenContentOverflows() {
        composeRule.setContent {
            val state = rememberScrollState()
            Box(
                modifier =
                    Modifier.size(120.dp)
                        .background(Color.White)
                        .scrollbar(
                            state = state,
                            orientation = Orientation.Horizontal,
                            width = TW.ScrollbarWidth.Auto,
                            thumb = Color.Green,
                            track = Color.Blue,
                        )
                        .horizontalScroll(state)
                        .testTag("h-viewport"),
            ) {
                Box(Modifier.width(400.dp).height(120.dp).background(Color.White))
            }
        }

        composeRule.waitForIdle()
        assertTrue(countMatchingPixels("h-viewport", Color.Green) > 0)
        assertTrue(countMatchingPixels("h-viewport", Color.Blue) > 0)
    }
}
