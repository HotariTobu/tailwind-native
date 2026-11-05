package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ParagraphColumnFactoryInkTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun actualAndroidViewInteropDoesNotClipNativeInkComparedWithStandardBasicText() {
        androidx.test.platform.app.InstrumentationRegistry.getInstrumentation().setInTouchMode(true)
        val owned = mutableStateOf(true)
        var reference: androidx.compose.ui.text.TextLayoutResult? = null
        val style = mutableStateOf(TextStyle(fontSize = 48.sp, lineHeight = 20.sp, fontFamily = FontFamily.Serif,
            fontStyle = FontStyle.Italic, color = Color.Black, textAlign = TextAlign.Right))
        val text = AnnotatedString("ffff")
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Box(Modifier.requiredSize(300.dp, 200.dp).background(Color.White).padding(60.dp)) {
                    if (owned.value) TW.Columns(text, Modifier.width(100.dp), style.value, count = 1)
                    else BasicText(text, Modifier.width(100.dp), style.value, onTextLayout = { reference = it })
                }
            }
        }
        fun capture(): Bitmap = compose.runOnIdle {
            val root = compose.activity.window.decorView
            Bitmap.createBitmap(root.width, root.height, Bitmap.Config.ARGB_8888).also { root.draw(Canvas(it)) }
        }
        val base = style.value
        for (value in listOf(base, base.copy(shadow = Shadow(Color.Red, Offset(12f, 18f), 8f)), base.copy(drawStyle = Stroke(10f)))) {
            compose.runOnIdle { style.value = value; owned.value = true }
            fun locate(view: android.view.View): TWNativeParagraphColumnView? = if (view is TWNativeParagraphColumnView) view else
                (view as? android.view.ViewGroup)?.let { group -> (0 until group.childCount).firstNotNullOfOrNull { locate(group.getChildAt(it)) } }
            val native = compose.runOnIdle { locate(compose.activity.window.decorView)!! }
            compose.runOnIdle {
                println("actual interop size=${native.width}x${native.height} layout=${native.flow.layout.size} focus=${native.isFocused} touch=${native.isInTouchMode} clipParents=" + generateSequence(native.parent) { it.parent }.filterIsInstance<android.view.ViewGroup>().map { it.clipChildren }.toList())
            }
            val actual = capture()
            compose.runOnIdle { owned.value = false }
            val expected = capture()
            var ink = 0
            var differences = 0
            for (y in 0 until actual.height) for (x in 0 until actual.width) {
                if (expected.getPixel(x, y) != android.graphics.Color.WHITE && y in 30..200 && x in 30..230) ink++
                if (expected.getPixel(x, y) != actual.getPixel(x, y)) differences++
            }
            assertTrue(ink > 100)
            println("reference native layout=${reference!!.size} difference=$differences")
            if (differences != 0) {
                java.io.File("/tmp/tailwind-native-paragraph-factory-actual.png").outputStream().use { actual.compress(Bitmap.CompressFormat.PNG, 100, it) }
                java.io.File("/tmp/tailwind-native-paragraph-factory-reference.png").outputStream().use { expected.compress(Bitmap.CompressFormat.PNG, 100, it) }
            }
            assertEquals("actual interop foreground/overflow must match native BasicText", 0, differences)
            actual.recycle(); expected.recycle()
        }
    }
}
