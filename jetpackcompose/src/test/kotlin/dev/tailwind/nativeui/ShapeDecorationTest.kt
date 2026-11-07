package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.Canvas as ComposeCanvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.RectangleShape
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
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertArrayEquals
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
class ShapeDecorationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeShapeFillsAndCenteredStrokesRespectDensityOrderRTLAndZeroWidth() {
        val scale = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        val reverseOrder = mutableStateOf(false)
        val circle = mutableStateOf(false)
        val width = mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val shape = if (circle.value) CircleShape else RectangleShape
                val paint = if (reverseOrder.value) Modifier.stroke(Color.Blue, width.value, shape).fill(Color.Red, shape)
                    else Modifier.fill(Color.Red, shape).stroke(Color.Blue, width.value, shape)
                Box(Modifier.size(80.dp).bg(Color.White)) {
                    Box(Modifier.offset(20.dp, 20.dp).size(40.dp).then(paint).testTag("shape"))
                }
            }
        }
        for (density in listOf(1f, 2f)) for (rightToLeft in listOf(false, true)) for (order in listOf(false, true))
            for (round in listOf(false, true)) for (strokeWidth in listOf(0, 4)) {
                compose.runOnIdle {
                    scale.value = density; rtl.value = rightToLeft; reverseOrder.value = order
                    circle.value = round; width.value = strokeWidth
                }
                compose.waitForIdle()
                val bounds = compose.onNodeWithTag("shape").fetchSemanticsNode().boundsInWindow
                compose.runOnIdle {
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        fun sample(x: Float, y: Float) = bitmap.getPixel((bounds.left + x * density).roundToInt(), (bounds.top + y * density).roundToInt())
                        val blue = android.graphics.Color.BLUE
                        val red = android.graphics.Color.RED
                        val white = android.graphics.Color.WHITE
                        assertEquals(red, sample(20f, 20f))
                        assertEquals(white, sample(-3f, 20f))
                        assertEquals(if (strokeWidth == 0) white else blue, sample(-1f, 20f))
                        assertEquals(if (strokeWidth == 0) red else blue, sample(1f, 20f))
                        assertEquals(red, sample(3f, 20f))
                        if (round) assertEquals(white, sample(1f, 1f))
                    } finally { bitmap.recycle() }
                }
            }
    }

    @Test fun arbitraryNativePathsReceiveTheLayoutDirection() {
        val rtl = mutableStateOf(false)
        val triangle = GenericShape { size, direction ->
            moveTo(0f, 0f); lineTo(size.width, 0f)
            lineTo(if (direction == LayoutDirection.Rtl) size.width else 0f, size.height)
            close()
        }
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Box(Modifier.size(80.dp).bg(Color.White)) {
                    Box(Modifier.offset(20.dp, 20.dp).size(40.dp).fill(Color.Red, triangle)
                        .stroke(Color.Blue, 4, triangle).testTag("shape"))
                }
            }
        }
        for (rightToLeft in listOf(false, true, false)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            val bounds = compose.onNodeWithTag("shape").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    fun sample(x: Int, y: Int) = bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y)
                    assertEquals(if (rightToLeft) android.graphics.Color.WHITE else android.graphics.Color.RED, sample(5, 30))
                    assertEquals(if (rightToLeft) android.graphics.Color.RED else android.graphics.Color.WHITE, sample(35, 30))
                    assertEquals(if (rightToLeft) android.graphics.Color.WHITE else android.graphics.Color.BLUE, sample(-1, 20))
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun nativeGradientBrushesMatchCanvasForFillAndStroke() {
        val scale = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        val index = mutableStateOf(0)
        val width = mutableStateOf(0)
        val reference = mutableStateOf(false)
        val brushes = listOf(Brush.horizontalGradient(listOf(Color.Red, Color.Blue)),
            Brush.radialGradient(listOf(Color.Red, Color.Blue)), Brush.sweepGradient(listOf(Color.Red, Color.Blue, Color.Red)))
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val brush = brushes[index.value]
                Box(Modifier.size(80.dp).bg(Color.White).testTag("painted")) {
                    if (reference.value) {
                        androidx.compose.foundation.Canvas(Modifier.offset(20.dp, 20.dp).size(40.dp)) {
                            val outline = CircleShape.createOutline(size, layoutDirection, this)
                            drawOutline(outline, brush)
                            if (width.value > 0) drawOutline(outline, brush, style = Stroke(width.value.dp.toPx(), miter = 4f))
                        }
                    } else {
                        Box(Modifier.offset(20.dp, 20.dp).size(40.dp).fill(brush, CircleShape).stroke(brush, width.value, CircleShape))
                    }
                }
            }
        }
        fun capture(): IntArray {
            val bounds = compose.onNodeWithTag("painted").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    val w = bounds.width.roundToInt(); val h = bounds.height.roundToInt()
                    IntArray(w * h).also { bitmap.getPixels(it, 0, w, bounds.left.roundToInt(), bounds.top.roundToInt(), w, h) }
                } finally { bitmap.recycle() }
            }
        }
        for (density in listOf(1f, 2f)) for (rightToLeft in listOf(false, true)) for (brush in brushes.indices)
            for (strokeWidth in listOf(0, 4)) {
                compose.runOnIdle {
                    scale.value = density; rtl.value = rightToLeft; index.value = brush; width.value = strokeWidth
                    reference.value = false
                }
                val actual = capture()
                compose.runOnIdle { reference.value = true }
                val expected = capture()
                assertArrayEquals("density=$density RTL=$rightToLeft brush=$brush stroke=$strokeWidth", expected, actual)
            }
    }

    @Test fun compoundFillRulesHandleNativePathsWithoutMutatingThem() {
        val scale = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        val nativeOdd = mutableStateOf(false)
        val rule = mutableStateOf<Boolean?>(null)
        val gradient = mutableStateOf(false)
        val suppliedPaths = mutableListOf<Pair<Path, PathFillType>>()
        val brush = Brush.horizontalGradient(listOf(Color.Red, Color.Blue))
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(scale.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val winding = if (nativeOdd.value) PathFillType.EvenOdd else PathFillType.NonZero
                val shape = remember(winding) { CompoundNativeTestShape(winding, suppliedPaths) }
                val explicit = rule.value
                val paint = if (explicit == null) {
                    if (gradient.value) Modifier.fill(brush, shape) else Modifier.fill(Color.Red, shape)
                } else {
                    if (gradient.value) Modifier.fill(brush, shape, evenOdd = explicit) else Modifier.fill(Color.Red, shape, evenOdd = explicit)
                }
                Box(Modifier.size(80.dp).bg(Color.White)) {
                    Box(Modifier.offset(20.dp, 20.dp).size(40.dp).then(paint).testTag("shape"))
                }
            }
        }
        for (density in listOf(1f, 2f)) for (rightToLeft in listOf(false, true)) for (sourceOdd in listOf(false, true))
            for (explicit in listOf(null, false, true)) for (useGradient in listOf(false, true)) {
                compose.runOnIdle {
                    scale.value = density; rtl.value = rightToLeft; nativeOdd.value = sourceOdd
                    rule.value = explicit; gradient.value = useGradient
                }
                val bounds = compose.onNodeWithTag("shape").fetchSemanticsNode().boundsInWindow
                compose.runOnIdle {
                    val view = compose.activity.window.decorView
                    val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                    try {
                        view.draw(Canvas(bitmap))
                        fun sample(x: Int, y: Int) = bitmap.getPixel((bounds.left + x * density).roundToInt(), (bounds.top + y * density).roundToInt())
                        assertEquals("density=$density RTL=$rightToLeft source=$sourceOdd explicit=$explicit gradient=$useGradient color=${sample(20, 20).toUInt().toString(16)} path=${suppliedPaths.lastOrNull()?.first?.fillType}",
                            explicit ?: sourceOdd, sample(20, 20) == android.graphics.Color.WHITE)
                        org.junit.Assert.assertNotEquals(android.graphics.Color.WHITE, sample(5, 20))
                        for ((path, original) in suppliedPaths) assertEquals(original, path.fillType)
                    } finally { bitmap.recycle() }
                }
            }
    }

    @Test fun compoundStrokeKeepsEveryContour() {
        val shape = CompoundNativeTestShape(PathFillType.NonZero)
        compose.setContent {
            Box(Modifier.size(80.dp).bg(Color.White)) {
                Box(Modifier.offset(20.dp, 20.dp).size(40.dp).stroke(Color.Blue, 4, shape).testTag("shape"))
            }
        }
        val bounds = compose.onNodeWithTag("shape").fetchSemanticsNode().boundsInWindow
        compose.runOnIdle {
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                fun sample(x: Int, y: Int) = bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y)
                assertEquals(android.graphics.Color.BLUE, sample(0, 20))
                assertEquals(android.graphics.Color.BLUE, sample(10, 20))
                assertEquals(android.graphics.Color.WHITE, sample(20, 20))
            } finally { bitmap.recycle() }
        }
    }

    @Test fun themeShapeColorsHonorLiveOverridesReplacementFallbackAndOpacity() {
        val colors = mutableStateOf(emptyMap<String, Color>())
        val replace = mutableStateOf(false)
        val reference = mutableStateOf(false)
        val fillToken = TW.ThemeColor("fill", Color.Green, opacityPercent = 50f)
        val strokeToken = TW.ThemeColor("stroke", Color.Blue)
        val shape = CompoundNativeTestShape(PathFillType.NonZero)
        var expectedFill = Color.Red
        var expectedStroke = Color.Red
        compose.setContent {
            TWTheme(colors = mapOf("fill" to Color.Red, "stroke" to Color.Red)) {
                TWTheme(colors = colors.value, replace = replace.value) {
                    Box(Modifier.size(80.dp).bg(Color.White).testTag("painted")) {
                        if (reference.value) {
                            androidx.compose.foundation.Canvas(Modifier.offset(20.dp, 20.dp).size(40.dp)) {
                                val path = Path().apply {
                                    addRect(Rect(0f, 0f, size.width, size.height))
                                    addRect(Rect(size.width / 4, size.height / 4, size.width * .75f, size.height * .75f))
                                    fillType = PathFillType.EvenOdd
                                    close()
                                }
                                drawPath(path, expectedFill.copy(alpha = expectedFill.alpha * .5f))
                                drawPath(path, expectedStroke, style = Stroke(4.dp.toPx(), miter = 4f))
                            }
                        } else {
                            Box(Modifier.offset(20.dp, 20.dp).size(40.dp).fill(fillToken, shape, evenOdd = true).stroke(strokeToken, 4, shape))
                        }
                    }
                }
            }
        }
        fun capture(): IntArray {
            val bounds = compose.onNodeWithTag("painted").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    val w = bounds.width.roundToInt(); val h = bounds.height.roundToInt()
                    IntArray(w * h).also { bitmap.getPixels(it, 0, w, bounds.left.roundToInt(), bounds.top.roundToInt(), w, h) }
                } finally { bitmap.recycle() }
            }
        }
        val cases = listOf(Triple(emptyMap<String, Color>(), false, Color.Red to Color.Red),
            Triple(mapOf("fill" to Color.Blue.copy(alpha = .5f)), false, Color.Blue.copy(alpha = .5f) to Color.Red),
            Triple(emptyMap(), true, Color.Green to Color.Blue),
            Triple(mapOf("stroke" to Color.Green), false, Color.Red to Color.Green),
            Triple(emptyMap(), false, Color.Red to Color.Red))
        for ((override, replacing, expected) in cases) {
            compose.runOnIdle { colors.value = override; replace.value = replacing; reference.value = false }
            val actual = capture()
            compose.runOnIdle { expectedFill = expected.first; expectedStroke = expected.second; reference.value = true }
            assertArrayEquals(capture(), actual)
        }
    }

    @Test fun themeShapeChangesPreserveTheNativeInputState() {
        val replacing = mutableStateOf(false)
        val colors = mutableStateOf(emptyMap<String, Color>())
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        val token = TW.ThemeColor("shape", Color.Green, opacityPercent = 50f)
        compose.setContent {
            TWTheme(colors = mapOf("shape" to Color.Red)) {
                TWTheme(colors = colors.value, replace = replacing.value) {
                    state = rememberTextFieldState("Kept")
                    BasicTextField(state, Modifier.width(160.dp).height(80.dp).fill(token, CircleShape)
                        .stroke(token, 4, CircleShape).testTag("input"), textStyle = TextStyle(fontSize = 16.sp))
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        for ((override, replace) in listOf(mapOf("shape" to Color.Blue) to false, emptyMap<String, Color>() to true, emptyMap<String, Color>() to false)) {
            compose.runOnIdle { colors.value = override; replacing.value = replace }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), state.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }

    @Test fun laterFillAndStrokeReplaceEarlierPaintAroundTheOriginalNativeContent() {
        val reference = mutableStateOf(true)
        val strokeWidth = mutableStateOf(0)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.size(64.dp, 48.dp).background(Color.White).testTag("same-element")) {
                    val box = Modifier.offset(12.dp, 12.dp).size(40.dp, 24.dp)
                    if (reference.value) {
                        ComposeCanvas(box) {
                            drawRect(Color.Blue.copy(alpha = .5f))
                            drawRect(Color.Black, Offset(6f, 6f), Size(4f, 4f))
                            if (strokeWidth.value > 0)
                                drawRect(Color.Green, style = Stroke(strokeWidth.value.toFloat(), miter = 4f))
                        }
                    } else {
                        Box(box.fill(Color.Red).stroke(Color.Yellow, 8).drawBehind {
                            drawRect(Color.Black, Offset(6f, 6f), Size(4f, 4f))
                        }.fill(Color.Blue.copy(alpha = .5f)).stroke(Color.Green, strokeWidth.value))
                    }
                }
            }
        }
        fun capture(): IntArray {
            val bounds = compose.onNodeWithTag("same-element").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    IntArray(64 * 48).also { bitmap.getPixels(it, 0, 64, bounds.left.toInt(), bounds.top.toInt(), 64, 48) }
                } finally { bitmap.recycle() }
            }
        }
        for (width in listOf(0, 2, 0)) {
            compose.runOnIdle { strokeWidth.value = width; reference.value = true }
            val expected = capture()
            assertEquals(android.graphics.Color.BLACK, expected[20 * 64 + 20])
            assertEquals(if (width == 0) android.graphics.Color.WHITE else android.graphics.Color.GREEN, expected[20 * 64 + 11])
            compose.runOnIdle { reference.value = false }
            assertArrayEquals("width=$width", expected, capture())
        }
    }

    @Test fun shapePaintChangesKeepTheNativeTextFieldFocusSelectionAndInput() {
        val enabled = mutableStateOf(false)
        lateinit var state: androidx.compose.foundation.text.input.TextFieldState
        val compound = CompoundNativeTestShape(PathFillType.NonZero)
        compose.setContent {
            state = rememberTextFieldState("Kept")
            BasicTextField(state, Modifier.width(160.dp).height(80.dp)
                .fill(if (enabled.value) Color.Red else Color.White, CircleShape)
                .variant(enabled.value) { fill(Brush.horizontalGradient(listOf(Color.Red, Color.Blue)), compound, evenOdd = true)
                    .stroke(Brush.radialGradient(listOf(Color.Red, Color.Blue)), 4, CircleShape) }.testTag("input"),
                textStyle = TextStyle(fontSize = 16.sp))
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        for (value in listOf(true, false, true)) {
            compose.runOnIdle { enabled.value = value }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), state.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
}

private class CompoundNativeTestShape(val winding: PathFillType, val supplied: MutableList<Pair<Path, PathFillType>>? = null) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline {
        val path = Path().apply {
            fillType = winding
            addRect(Rect(0f, 0f, size.width, size.height))
            addRect(Rect(size.width / 4, size.height / 4, size.width * .75f, size.height * .75f))
        }
        supplied?.add(path to winding)
        return Outline.Generic(path)
    }
}
