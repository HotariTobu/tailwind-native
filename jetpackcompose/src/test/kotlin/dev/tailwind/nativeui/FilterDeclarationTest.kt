package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.ColorMatrixColorFilter
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.roundToInt

// Independent Android Paint layer; no library matrix/renderer helper is used.
private fun nativeFilterMatrix(values: FloatArray): Modifier = Modifier.drawWithCache {
    val paint = android.graphics.Paint().apply { colorFilter = ColorMatrixColorFilter(values) }
    onDrawWithContent {
        val canvas = drawContext.canvas.nativeCanvas
        val saved = canvas.saveLayer(null, paint)
        try { drawContent() } finally { canvas.restoreToCount(saved) }
    }
}
private fun nativeFilterBrightness(value: Float) = nativeFilterMatrix(floatArrayOf(
    value,0f,0f,0f,0f, 0f,value,0f,0f,0f, 0f,0f,value,0f,0f, 0f,0f,0f,1f,0f))
private fun nativeFilterContrast(value: Float): Modifier {
    val offset = 127.5f * (1f - value)
    return nativeFilterMatrix(floatArrayOf(value,0f,0f,0f,offset, 0f,value,0f,0f,offset,
        0f,0f,value,0f,offset, 0f,0f,0f,1f,0f))
}

// Independent native F16 storage policy: each literal ColorMatrix is rasterized
// separately, followed by explicit premultiplied channel clamp. This is distinct
// from Android's 8-bit saveLayer quantization above; neither calls product code.
private fun nativeF16Stages(vararg matrices: FloatArray): Modifier = Modifier.drawWithCache {
    onDrawWithContent {
        fun image()=Bitmap.createBitmap(size.width.roundToInt(),size.height.roundToInt(),Bitmap.Config.RGBA_F16,
            true,android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.EXTENDED_SRGB))
        var current=image()
        val original=drawContext.canvas
        try {
            drawContext.canvas=androidx.compose.ui.graphics.Canvas(Canvas(current))
            try { drawContent() } finally { drawContext.canvas=original }
            for(matrix in matrices) {
                val next=image()
                Canvas(next).drawBitmap(current,0f,0f,android.graphics.Paint().apply {colorFilter=ColorMatrixColorFilter(matrix)})
                current.recycle();current=next
                val bytes=java.nio.ByteBuffer.allocateDirect(current.byteCount).order(java.nio.ByteOrder.nativeOrder())
                current.copyPixelsToBuffer(bytes)
                for(y in 0 until current.height) for(x in 0 until current.width) {
                    val offset=y*current.rowBytes+x*8
                    val alpha=android.util.Half.toFloat(bytes.getShort(offset+6))
                    for(channel in 0..2) {
                        val value=android.util.Half.toFloat(bytes.getShort(offset+channel*2))
                        bytes.putShort(offset+channel*2,android.util.Half.toHalf(value.coerceIn(0f,alpha)))
                    }
                }
                bytes.rewind();current.copyPixelsFromBuffer(bytes)
            }
            original.nativeCanvas.drawBitmap(current,0f,0f,null)
        } finally { drawContext.canvas=original;current.recycle() }
    }
}
private fun literalBrightness(value:Float)=floatArrayOf(value,0f,0f,0f,0f,0f,value,0f,0f,0f,0f,0f,value,0f,0f,0f,0f,0f,1f,0f)
private fun literalContrast(value:Float):FloatArray {
    val offset=127.5f*(1-value)
    return floatArrayOf(value,0f,0f,0f,offset,0f,value,0f,0f,offset,0f,0f,value,0f,offset,0f,0f,0f,1f,0f)
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class FilterDeclarationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Composable private fun Tile(tag: String, filters: Modifier = Modifier, square: Boolean = false) {
        Box(Modifier.size(40.dp).testTag(tag).drawWithContent {
            clipRect { this@drawWithContent.drawContent() }
        }.then(filters)) {
            if (square) Box(Modifier.size(10.dp).background(Color(0.2f, 0.8f, 0.4f)))
            else Row {
                Box(Modifier.size(20.dp, 40.dp).background(Color(0.3f, 0.5f, 0.7f)))
                Box(Modifier.size(20.dp, 40.dp).background(Color(0.8f, 0.2f, 0.4f)))
            }
        }
    }
    private fun capture(vararg tags: String): Map<String, IntArray> {
        compose.waitForIdle()
        val bounds = tags.associateWith { compose.onNodeWithTag(it).fetchSemanticsNode().boundsInWindow }
        return compose.runOnIdle {
            val view = compose.activity.window.decorView
            val image = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(image))
                bounds.mapValues { (_, rect) ->
                    val pixels = IntArray(40 * 40)
                    image.getPixels(pixels, 0, 40, rect.left.roundToInt(), rect.top.roundToInt(), 40, 40)
                    pixels
                }
            } finally { image.recycle() }
        }
    }
    @Test fun latestBrightnessRestoresTheIndependentNativeIdentity() {
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Row(Modifier.background(Color.White)) {
                Tile("actual", Modifier.brightnessPercent(50).brightnessPercent(100))
                Tile("native")
            }
        } }
        val pixels = capture("actual", "native")
        assertArrayEquals(pixels.getValue("native"), pixels.getValue("actual"))
    }
    @Test fun blurNoneRestoresTheOriginalSharpNativePattern() {
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Row(Modifier.background(Color.White)) {
                Tile("actual", Modifier.blur(TW.Blur.Lg).blur(TW.Blur.None))
                Tile("native")
            }
        } }
        val pixels = capture("actual", "native")
        assertArrayEquals(pixels.getValue("native"), pixels.getValue("actual"))
    }
    @Test fun eachFilterComponentCanResetItsEarlierDeclaration() {
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column(Modifier.background(Color.White)) {
                Row { Tile("contrast", Modifier.contrastPercent(50).contrastPercent(100)); Tile("native") }
                Row { Tile("gray", Modifier.grayscalePercent(100).grayscalePercent(0)); Tile("hue", Modifier.hueRotate(90).hueRotate(0)) }
                Row { Tile("invert", Modifier.invert(100).invert(0)); Tile("saturate", Modifier.saturate(0).saturate(100)) }
                Tile("sepia", Modifier.sepia(100).sepia(0))
            }
        } }
        val names = arrayOf("native", "contrast", "gray", "hue", "invert", "saturate", "sepia")
        val pixels = capture(*names)
        for (name in names.drop(1)) assertArrayEquals(name, pixels.getValue("native"), pixels.getValue(name))
    }
    @Test fun canonicalFilterOrderMatchesIndependentNativeNoncommutingLayers() {
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Row(Modifier.background(Color.White)) {
                Tile("actual", Modifier.contrastPercent(125).brightnessPercent(75))
                // Modifier draw order is outer-to-inner: contrast wraps brightness.
                Tile("native", nativeF16Stages(literalBrightness(.75f),literalContrast(1.25f)))
                Tile("native-8bit", nativeFilterContrast(1.25f).then(nativeFilterBrightness(.75f)))
                Tile("reversed", nativeF16Stages(literalContrast(1.25f),literalBrightness(.75f)))
            }
        } }
        val pixels = capture("actual", "native", "native-8bit", "reversed")
        assertFalse("Native F16 and 8-bit intermediate quantization must be distinguished",pixels.getValue("native").contentEquals(pixels.getValue("native-8bit")))
        assertFalse("Independent native order must visibly differ", pixels.getValue("native").contentEquals(pixels.getValue("reversed")))
        assertArrayEquals(pixels.getValue("native"), pixels.getValue("actual"))
    }
    @Test fun firstAuthoredFilterSlotRetainsCallerNativeBackgroundScopeEvenFromZero() {
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column(Modifier.background(Color.White)) {
                Row {
                    Tile("actual", Modifier.background(Color.Red).then(Modifier.brightnessPercent(50)).brightnessPercent(75), true)
                    Tile("native", Modifier.background(Color.Red).then(nativeFilterBrightness(.75f)), true)
                    Tile("wrong", nativeFilterBrightness(.75f).then(Modifier.background(Color.Red)), true)
                }
                Tile("zero", Modifier.background(Color.Red).then(Modifier.blur(TW.Blur.None)).brightnessPercent(75), true)
            }
        } }
        val pixels = capture("actual", "native", "wrong", "zero")
        assertFalse("Native background boundaries must independently differ", pixels.getValue("native").contentEquals(pixels.getValue("wrong")))
        assertArrayEquals(pixels.getValue("native"), pixels.getValue("actual"))
        assertArrayEquals(pixels.getValue("native"), pixels.getValue("zero"))
    }
    @Test fun callerNativeFilterLayersSurviveBeforeBetweenAndAfterUtilityResets() {
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column(Modifier.background(Color.White)) {
                Tile("native", nativeFilterContrast(1.25f))
                Tile("plain")
                Tile("before", nativeFilterContrast(1.25f).brightnessPercent(50).brightnessPercent(100))
                Tile("between", Modifier.brightnessPercent(50).then(nativeFilterContrast(1.25f)).brightnessPercent(100))
                Tile("after", Modifier.brightnessPercent(50).brightnessPercent(100).then(nativeFilterContrast(1.25f)))
            }
        } }
        val pixels = capture("native", "plain", "before", "between", "after")
        assertFalse("Independent native caller filter must affect its content", pixels.getValue("native").contentEquals(pixels.getValue("plain")))
        for (name in listOf("before", "between", "after")) assertArrayEquals(name, pixels.getValue("native"), pixels.getValue(name))
    }
    @Test fun conditionalThenFragmentRestoresLatestBrightnessWithoutLosingItsSlot() {
        val value = mutableStateOf(100)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Row(Modifier.background(Color.White)) {
                Tile("actual", Modifier.brightnessPercent(50).then(Modifier.brightnessPercent(value.value)))
                Tile("native", if(value.value==100) Modifier else nativeF16Stages(literalBrightness(value.value/100f)))
                Tile("native-8bit",nativeFilterBrightness(value.value/100f))
            }
        } }
        for (next in listOf(100, 75, 100, 25, 100)) {
            compose.runOnIdle { value.value = next }
            val pixels = capture("actual", "native", "native-8bit")
            if(next==25) assertFalse("Independent F16 and 8-bit brightness rasterization must be distinguished",
                pixels.getValue("native").contentEquals(pixels.getValue("native-8bit")))
            assertArrayEquals("latest=$next", pixels.getValue("native"), pixels.getValue("actual"))
        }
    }
    @Test fun dropShadowNoneResetsTheEarlierFilterComponent() {
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Row(Modifier.background(Color.White)) {
                Tile("actual", Modifier.dropShadow(TW.DropShadow.Lg).dropShadow(TW.DropShadow.None), true)
                Tile("native", square = true)
            }
        } }
        val pixels = capture("actual", "native")
        assertArrayEquals(pixels.getValue("native"), pixels.getValue("actual"))
    }
}
