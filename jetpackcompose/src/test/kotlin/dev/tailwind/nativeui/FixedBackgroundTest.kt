package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class FixedBackgroundTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun stripes() = Bitmap.createBitmap(8, 4, Bitmap.Config.ARGB_8888).apply {
        val colors = intArrayOf(android.graphics.Color.RED, android.graphics.Color.GREEN, android.graphics.Color.BLUE, android.graphics.Color.YELLOW)
        for (y in 0..3) for (x in 0..7) setPixel(x, y, colors[x / 2])
    }.asImageBitmap()

    private fun colorAt(x: Int, y: Int): Color {
        val bounds = compose.onNodeWithTag("viewport").fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                Color(bitmap.getPixel((bounds.left + x).roundToInt(), (bounds.top + y).roundToInt()))
            } finally { bitmap.recycle() }
        }
    }

    @Test fun fixedBackgroundStaysAtTheViewportWhileNativeContentScrolls() {
        val image = stripes()
        val fixed = mutableStateOf(false)
        lateinit var scroll: ScrollState
        compose.setContent {
            scroll = rememberScrollState()
            Row(Modifier.width(100.dp).height(100.dp).testTag("viewport").queryViewport().horizontalScroll(scroll)) {
                Box(Modifier.width(200.dp).height(100.dp)
                    .bgImage(image, size = TW.BackgroundSize.Points(width = 40f, height = 20f), filterQuality = FilterQuality.None,
                        attachment = if (fixed.value) TW.BackgroundAttachment.Fixed else TW.BackgroundAttachment.Scroll))
            }
        }
        for (mode in listOf(false, true, false)) for (amount in listOf(0, 25, 0)) {
            compose.runOnIdle { fixed.value = mode; runBlocking { scroll.scrollTo(amount) } }
            assertEquals(if (mode || amount == 0) Color.Red else Color.Yellow, colorAt(5, 5))
        }
    }

    @Test fun fixedPercentageSizesUseTheViewportInsteadOfTheContentBox() {
        val image = stripes()
        val fixed = mutableStateOf(false)
        compose.setContent {
            val scroll = rememberScrollState()
            Row(Modifier.width(100.dp).height(100.dp).testTag("viewport").queryViewport().horizontalScroll(scroll)) {
                Box(Modifier.width(200.dp).height(100.dp)
                    .bgImage(image, size = TW.BackgroundSize.Fraction(width = 1f, height = 1f),
                        repeat = TW.BackgroundRepeat.NoRepeat, filterQuality = FilterQuality.None,
                        attachment = if (fixed.value) TW.BackgroundAttachment.Fixed else TW.BackgroundAttachment.Scroll))
            }
        }
        for (mode in listOf(false, true, false)) {
            compose.runOnIdle { fixed.value = mode }
            assertEquals(if (mode) Color.Green else Color.Red, colorAt(35, 5))
        }
    }

    @Test fun fixedBackgroundUsesWindowPhaseAndExplicitViewportTakesPrecedence() {
        val image = stripes()
        val attachment = mutableStateOf(TW.BackgroundAttachment.Scroll)
        val explicit = mutableStateOf(false)
        lateinit var scroll: ScrollState
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                scroll = rememberScrollState()
                Box(Modifier.background(Color.White).padding(start = 17.dp)) {
                    val reference = if (explicit.value) Modifier.queryViewport() else Modifier
                    Row(Modifier.width(100.dp).height(60.dp).testTag("viewport")
                        .then(reference).horizontalScroll(scroll)) {
                        Box(Modifier.width(200.dp).height(60.dp).bgImage(image,
                            size = TW.BackgroundSize.Points(width = 40f, height = 20f),
                            filterQuality = FilterQuality.None, attachment = attachment.value,
                            clip = BackgroundBox.Content, padding = PaddingValues(top = 4.dp)))
                    }
                }
            }
        }

        assertEquals(17, compose.onNodeWithTag("viewport").fetchSemanticsNode().boundsInWindow.left.roundToInt())
        for ((mode, queried, colors) in listOf(
            Triple(TW.BackgroundAttachment.Scroll, false, listOf(Color.Red, Color.Yellow, Color.Red)),
            Triple(TW.BackgroundAttachment.Fixed, false, List(3) { Color.Blue }),
            Triple(TW.BackgroundAttachment.Fixed, true, List(3) { Color.Red }),
            Triple(TW.BackgroundAttachment.Fixed, false, List(3) { Color.Blue }),
        )) {
            for ((amount, expected) in listOf(0, 25, 0).zip(colors)) {
                compose.runOnIdle {
                    attachment.value = mode
                    explicit.value = queried
                    runBlocking { scroll.scrollTo(amount) }
                }
                assertEquals("$mode explicit=$queried offset=$amount", expected, colorAt(5, 5))
                assertEquals(Color.White, colorAt(5, 2))
            }
        }
    }

    @Test fun fixedPercentageSizesUseNativeWindowPixelsWithoutAnExplicitViewport() {
        val image = stripes()
        val explicit = mutableStateOf(false)
        var windowWidth = 0
        lateinit var scroll: ScrollState
        compose.setContent {
            windowWidth = LocalWindowInfo.current.containerSize.width
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                scroll = rememberScrollState()
                Box(Modifier.padding(start = 17.dp)) {
                    val reference = if (explicit.value) Modifier.queryViewport() else Modifier
                    Row(Modifier.width(100.dp).height(60.dp).testTag("viewport")
                        .then(reference).horizontalScroll(scroll)) {
                        Box(Modifier.width(200.dp).height(60.dp).bgImage(image,
                            size = TW.BackgroundSize.Fraction(width = 1f, height = 1f),
                            repeat = TW.BackgroundRepeat.NoRepeat, filterQuality = FilterQuality.None,
                            attachment = TW.BackgroundAttachment.Fixed))
                    }
                }
            }
        }

        val sampleX = 60
        val bounds = compose.onNodeWithTag("viewport").fetchSemanticsNode().boundsInWindow
        val nativeWidth = compose.runOnIdle { windowWidth }
        val windowBand = ((bounds.left.roundToInt() + sampleX + 0.5f) * 4 / nativeWidth).toInt()
        val windowColor = listOf(Color.Red, Color.Green, Color.Blue, Color.Yellow)[windowBand]
        assertNotEquals(Color.Blue, windowColor)
        for (queried in listOf(false, true, false)) for (amount in listOf(0, 25)) {
            compose.runOnIdle { explicit.value = queried; runBlocking { scroll.scrollTo(amount) } }
            assertEquals("explicit=$queried offset=$amount",
                if (queried) Color.Blue else windowColor, colorAt(sampleX, 5))
        }
    }

    @Test fun fixedSpaceAndRoundUseViewportTiling() {
        val image = stripes()
        val repetition = mutableStateOf(TW.BackgroundAxisRepeat.Space)
        lateinit var scroll: ScrollState
        compose.setContent {
            scroll = rememberScrollState()
            Row(Modifier.width(100.dp).height(100.dp).testTag("viewport").queryViewport().horizontalScroll(scroll)) {
                Box(Modifier.width(200.dp).height(100.dp)
                    .bgImage(image, size = TW.BackgroundSize.Points(width = 16f, height = 16f),
                        repeatX = repetition.value, repeatY = TW.BackgroundAxisRepeat.NoRepeat,
                        filterQuality = FilterQuality.None, attachment = TW.BackgroundAttachment.Fixed))
            }
        }
        for (mode in listOf(TW.BackgroundAxisRepeat.Space, TW.BackgroundAxisRepeat.Round)) for (amount in listOf(0, 25)) {
            compose.runOnIdle { repetition.value = mode; runBlocking { scroll.scrollTo(amount) } }
            assertEquals(Color.Green, colorAt(5, 5))
        }
    }

    @Test fun changingAttachmentKeepsNativeInputFocusAndSelection() {
        val image = stripes()
        val fixed = mutableStateOf(false)
        val explicit = mutableStateOf(true)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            val reference = if (explicit.value) Modifier.queryViewport() else Modifier
            Box(Modifier.width(100.dp).height(100.dp).then(reference)) {
                BasicTextField(input, Modifier.width(80.dp).height(20.dp)
                    .bgImage(image, size = TW.BackgroundSize.Fraction(width = .5f), filterQuality = FilterQuality.None,
                        attachment = if (fixed.value) TW.BackgroundAttachment.Fixed else TW.BackgroundAttachment.Scroll)
                    .testTag("input"))
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for ((mode, queried) in listOf(true to true, true to false, false to false, true to false, false to true)) {
            compose.runOnIdle { fixed.value = mode; explicit.value = queried }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

}
