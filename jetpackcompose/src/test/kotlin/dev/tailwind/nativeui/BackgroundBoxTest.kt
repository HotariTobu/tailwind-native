package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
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
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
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
class BackgroundBoxTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val border = PaddingValues(start = 10.dp, top = 4.dp, end = 20.dp, bottom = 8.dp)
    private val padding = PaddingValues(start = 5.dp, top = 6.dp, end = 8.dp, bottom = 12.dp)
    private fun redImage() = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888).apply {
        eraseColor(android.graphics.Color.RED)
    }.asImageBitmap()

    @Test fun originAndClipIndependentlyControlBackgroundWithoutClippingForeground() {
        val solid = mutableStateOf(false)
        val origin = mutableStateOf(BackgroundBox.Padding)
        val clip = mutableStateOf(BackgroundBox.Border)
        val rtl = mutableStateOf(false)
        val image = redImage()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val paint = if (solid.value) Modifier.bg(Color.Red, clip.value, border, padding)
                    else Modifier.bgImage(image, size = TW.BackgroundSize.Fraction(width = 1f, height = 1f),
                        repeat = TW.BackgroundRepeat.NoRepeat, filterQuality = FilterQuality.None,
                        origin = origin.value, clip = clip.value, border = border, padding = padding)
                Box(Modifier.size(100.dp, 80.dp).background(Color.White).then(paint).testTag("box")) {
                    Box(Modifier.size(8.dp).background(Color.Magenta))
                }
            }
        }
        for (solidColor in listOf(false, true)) for (rightToLeft in listOf(false, true)) for (originBox in BackgroundBox.entries) for (clipBox in BackgroundBox.entries) {
            compose.runOnIdle { solid.value = solidColor; rtl.value = rightToLeft; origin.value = originBox; clip.value = clipBox }
            val bounds = compose.onNodeWithTag("box").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val direction = if (rightToLeft) LayoutDirection.Rtl else LayoutDirection.Ltr
                val originRect = with(Density(1f)) { backgroundRect(Size(100f, 80f), originBox, border, padding, direction) }
                val clipRect = with(Density(1f)) { backgroundRect(Size(100f, 80f), clipBox, border, padding, direction) }
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    for (y in listOf(2, 6, 12, 40, 65, 75)) for (x in listOf(2, 6, 12, 22, 40, 75, 90, 98)) {
                        val point = Offset(x + .5f, y + .5f)
                        val foreground = y < 8 && if (rightToLeft) x >= 92 else x < 8
                        val expected = if (foreground) Color.Magenta else if ((solidColor || originRect.contains(point)) && clipRect.contains(point)) Color.Red else Color.White
                        assertEquals("origin=$originBox clip=$clipBox rtl=$rightToLeft point=$point", expected,
                            Color(bitmap.getPixel((bounds.left + x).roundToInt(), (bounds.top + y).roundToInt())))
                    }
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun changingBackgroundBoxesKeepsStandardInputStateAndFocus() {
        val clip = mutableStateOf(BackgroundBox.Border)
        val image = redImage()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            BasicTextField(input, Modifier.size(100.dp, 80.dp).bgImage(image,
                origin = clip.value, clip = clip.value, border = border, padding = padding).testTag("input"))
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        val original = input
        for (box in BackgroundBox.entries + BackgroundBox.Border) {
            compose.runOnIdle { clip.value = box }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle {
                org.junit.Assert.assertSame(original, input)
                assertEquals(TextRange(1, 3), input.selection)
            }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
    @Test fun mixedRepeatAxesContinueThroughThePaintingBoxOutsideTheOrigin() {
        val horizontal = mutableStateOf(true)
        val rtl = mutableStateOf(false)
        val repeated = mutableStateOf(TW.BackgroundAxisRepeat.Repeat)
        val image = redImage()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides
                if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.size(100.dp, 80.dp).background(Color.White).bgImage(image,
                    size = TW.BackgroundSize.Points(width = 16f, height = 16f),
                    repeatX = if (horizontal.value) repeated.value else TW.BackgroundAxisRepeat.Space,
                    repeatY = if (horizontal.value) TW.BackgroundAxisRepeat.Space else repeated.value,
                    filterQuality = FilterQuality.None, origin = BackgroundBox.Content,
                    clip = BackgroundBox.Border, border = border, padding = padding).testTag("box"))
            }
        }
        for (rightToLeft in listOf(false, true)) for (repeat in listOf(TW.BackgroundAxisRepeat.Repeat, TW.BackgroundAxisRepeat.Round)) for (alongX in listOf(true, false)) {
            compose.runOnIdle { rtl.value = rightToLeft; repeated.value = repeat; horizontal.value = alongX }
            val bounds = compose.onNodeWithTag("box").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val direction = if (rightToLeft) LayoutDirection.Rtl else LayoutDirection.Ltr
                val content = with(Density(1f)) { backgroundRect(Size(100f, 80f), BackgroundBox.Content, border, padding, direction) }
                val samples = if (alongX) listOf(2 to 12, 98 to 12) else listOf(content.left.toInt() + 2 to 2, content.left.toInt() + 2 to 78)
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    for ((x, y) in samples) assertEquals("repeat=$repeat horizontal=$alongX rtl=$rightToLeft point=$x,$y", Color.Red,
                        Color(bitmap.getPixel((bounds.left + x).roundToInt(), (bounds.top + y).roundToInt())))
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun collapsedOriginStillRepeatsAnIntrinsicImageButNotZeroPercentageSize() {
        val intrinsic = mutableStateOf(false)
        val image = redImage()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(100.dp, 80.dp).background(Color.White).bgImage(image,
                    size = if (intrinsic.value) TW.BackgroundSize.Auto else TW.BackgroundSize.Fraction(width = 1f, height = 1f),
                    origin = BackgroundBox.Content, clip = BackgroundBox.Border,
                    border = PaddingValues(horizontal = 50.dp, vertical = 40.dp), filterQuality = FilterQuality.None).testTag("box"))
            }
        }
        for (natural in listOf(false, true, false)) {
            compose.runOnIdle { intrinsic.value = natural }
            val bounds = compose.onNodeWithTag("box").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    for ((x, y) in listOf(2 to 2, 50 to 40, 98 to 78)) assertEquals(if (natural) Color.Red else Color.White,
                        Color(bitmap.getPixel((bounds.left + x).roundToInt(), (bounds.top + y).roundToInt())))
                } finally { bitmap.recycle() }
            }
        }
    }

}
