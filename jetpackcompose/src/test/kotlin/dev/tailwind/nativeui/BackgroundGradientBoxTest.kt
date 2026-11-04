package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class BackgroundGradientBoxTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val border = PaddingValues(start = 10.dp, top = 4.dp, end = 20.dp, bottom = 8.dp)
    private val padding = PaddingValues(start = 5.dp, top = 6.dp, end = 8.dp, bottom = 12.dp)

    private fun paint(kind: Int, interpolation: TW.GradientInterpolation,
                      origin: BackgroundBox = BackgroundBox.Padding, clip: BackgroundBox = BackgroundBox.Border,
                      border: PaddingValues = PaddingValues(0.dp), padding: PaddingValues = PaddingValues(0.dp),
                      shape: Shape = RectangleShape, opaque: Boolean = false): Modifier {
        val stops = if (opaque) listOf(0f to Color.Red, 1f to Color.Red)
            else listOf(0f to Color.Red.copy(alpha = .7f), 1f to Color.Blue.copy(alpha = .9f))
        return when (kind) {
            0 -> Modifier.bgLinear(stops, degrees = 90, interpolation = interpolation, origin = origin, clip = clip,
                border = border, padding = padding, clipShape = shape)
            1 -> Modifier.bgRadial(stops, center = Offset(.2f, .7f), interpolation = interpolation, origin = origin, clip = clip,
                border = border, padding = padding, clipShape = shape)
            else -> Modifier.bgConic(stops, center = Offset(.2f, .7f), degrees = 37, interpolation = interpolation,
                origin = origin, clip = clip, border = border, padding = padding, clipShape = shape)
        }
    }

    @Test fun gradientBoxesPreservePhysicalCoordinatesInterpolationAndForeground() {
        val kind = mutableStateOf(0)
        val interpolation = mutableStateOf(TW.GradientInterpolation.Oklab)
        val origin = mutableStateOf(BackgroundBox.Padding)
        val clip = mutableStateOf(BackgroundBox.Border)
        val rtl = mutableStateOf(false)
        compose.setContent {
            val direction = if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr
            val positioning = with(Density(1f)) { backgroundRect(Size(100f, 80f), origin.value, border, padding, direction) }
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides direction) {
                Column {
                    Box(Modifier.size(100.dp, 80.dp).background(Color.White)
                        .then(paint(kind.value, interpolation.value, origin.value, clip.value, border, padding)).testTag("actual")) {
                        Box(Modifier.size(8.dp).background(Color.Magenta))
                    }
                    Box(Modifier.size(positioning.width.dp, positioning.height.dp).background(Color.White)
                        .then(paint(kind.value, interpolation.value)).testTag("reference"))
                }
            }
        }
        for (rightToLeft in listOf(false, true)) for (geometry in 0..2) for (space in TW.GradientInterpolation.entries)
            for (originBox in BackgroundBox.entries) for (clipBox in BackgroundBox.entries) {
                compose.runOnIdle {
                    rtl.value = rightToLeft; kind.value = geometry; interpolation.value = space; origin.value = originBox; clip.value = clipBox
                }
                val actualBounds = compose.onNodeWithTag("actual").fetchSemanticsNode().boundsInWindow
                val referenceBounds = compose.onNodeWithTag("reference").fetchSemanticsNode().boundsInWindow
                compose.runOnIdle {
                    val direction = if (rightToLeft) LayoutDirection.Rtl else LayoutDirection.Ltr
                    val positioning = with(Density(1f)) { backgroundRect(Size(100f, 80f), originBox, border, padding, direction) }
                    val painting = with(Density(1f)) { backgroundRect(Size(100f, 80f), clipBox, border, padding, direction) }
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        fun colorAt(left: Float, top: Float, x: Int, y: Int) = Color(bitmap.getPixel((left + x).roundToInt(), (top + y).roundToInt()))
                        fun wrapped(value: Int, length: Int) = (value % length + length) % length
                        for (y in listOf(2, 12, 40, 65, 75)) for (x in listOf(2, 12, 22, 45, 75, 90, 98)) {
                            val foreground = y < 8 && if (rightToLeft) x >= 92 else x < 8
                            val expected = if (foreground) Color.Magenta else if (!painting.contains(Offset(x + .5f, y + .5f))) Color.White
                                else colorAt(referenceBounds.left, referenceBounds.top,
                                    wrapped(x - positioning.left.toInt(), positioning.width.toInt()),
                                    wrapped(y - positioning.top.toInt(), positioning.height.toInt()))
                            val actual = colorAt(actualBounds.left, actualBounds.top, x, y)
                            assertTrue("kind=$geometry space=$space origin=$originBox clip=$clipBox rtl=$rightToLeft x=$x y=$y actual=$actual expected=$expected",
                                abs(actual.red - expected.red) <= 2f/255 && abs(actual.green - expected.green) <= 2f/255 && abs(actual.blue - expected.blue) <= 2f/255)
                        }
                    } finally { bitmap.recycle() }
                }
            }
    }

    @Test fun logicalRoundedShapesClipOnlyBackgroundPaint() {
        val kind = mutableStateOf(0)
        val rtl = mutableStateOf(false)
        val solid = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val shape = TW.logicalRoundedShape(topStart = TW.Radius.Xl)
                val background = if (solid.value) Modifier.bg(Color.Red, BackgroundBox.Border, clipShape = shape)
                    else paint(kind.value, TW.GradientInterpolation.Srgb, shape = shape, opaque = true)
                Box(Modifier.size(60.dp, 40.dp).background(Color.White).then(background).testTag("actual")) {
                    Box(Modifier.size(5.dp).background(Color.Blue))
                }
            }
        }
        for (rightToLeft in listOf(false, true)) for (geometry in 0..2) for (colorOnly in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft; kind.value = geometry; solid.value = colorOnly }
            val bounds = compose.onNodeWithTag("actual").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    fun color(x: Int, y: Int) = Color(bitmap.getPixel((bounds.left + x).roundToInt(), (bounds.top + y).roundToInt()))
                    val x = if (rightToLeft) 59 else 0
                    assertEquals(Color.Blue, color(x, 0))
                    assertEquals(Color.White, color(x, 6))
                    assertEquals(Color.Red, color(if (rightToLeft) 0 else 59, 6))
                    assertEquals(Color.Red, color(30, 20))
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun gradientAndClipChangesPreserveStandardInputStateFocusAndSelection() {
        val kind = mutableStateOf(0)
        val box = mutableStateOf(BackgroundBox.Border)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            BasicTextField(input, Modifier.size(100.dp, 80.dp)
                .then(paint(kind.value, TW.GradientInterpolation.LinearRgb, box.value, box.value, border, padding)).testTag("input"))
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        val original = input
        for (geometry in 0..2) for (area in BackgroundBox.entries) {
            compose.runOnIdle { kind.value = geometry; box.value = area }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertSame(original, input); assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
}
