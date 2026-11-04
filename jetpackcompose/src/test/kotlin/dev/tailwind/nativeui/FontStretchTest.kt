package dev.tailwind.nativeui

import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.fonts.Font as NativeFont
import android.graphics.fonts.FontFamily as NativeFontFamily
import android.text.StaticLayout
import android.text.TextPaint
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File
import java.nio.ByteBuffer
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

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class, androidx.compose.ui.text.ExperimentalTextApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class FontStretchTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val word = "កខគឃង"
    private fun bytes(name: String): ByteArray = requireNotNull(javaClass.classLoader!!.getResourceAsStream("fonts/$name")) {
        "Use the existing Robolectric native-runtime font fixture $name"
    }.use { it.readBytes() }
    private fun native(name: String, settings: String? = null, weight: Int = 700): NativeFont {
        val bytes = bytes(name)
        val buffer = ByteBuffer.allocateDirect(bytes.size).apply { put(bytes); flip() }
        return NativeFont.Builder(buffer).setFontVariationSettings(settings).setWeight(weight).build()
    }
    private fun face(font: NativeFont): Typeface = Typeface.CustomFallbackBuilder(NativeFontFamily.Builder(font).build())
        .setStyle(font.style).build()
    private fun paint(font: NativeFont): TextPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = face(font); textSize = 20f
    }
    private fun fixtureFile(): File = File(compose.activity.cacheDir, "font-stretch-native-fixture.ttf").apply {
        writeBytes(bytes("NotoSansKhmer-VF.ttf"))
    }

    @Test fun realNativeWidthChangesPreserveOtherAxesSourceAndStyleWithoutSyntheticScaling() {
        val source = native("NotoSansKhmer-VF.ttf", "'wght' 140, 'wdth' 85")
        val narrow = source.fontStretch(FontStretch.Condensed)
        assertEquals(source.ttcIndex, narrow.ttcIndex)
        assertEquals(source.buffer, narrow.buffer)
        assertEquals(source.localeList, narrow.localeList)
        assertEquals(source.style.weight, narrow.style.weight)
        assertEquals(source.style.slant, narrow.style.slant)
        assertEquals(140f, requireNotNull(narrow.axes).single { it.tag == "wght" }.styleValue)
        assertEquals(75f, requireNotNull(narrow.axes).single { it.tag == "wdth" }.styleValue)
        assertSame(source, source.fontStretch(75, false))
        val advances = FontStretch.entries.map { paint(source.fontStretch(it)).measureText(word) }
        assertTrue(advances[2] > advances[1])
        assertTrue(advances[3] > advances[2])
        assertTrue(advances[4] > advances[3])
        assertEquals("Below the real axis range uses its closest design", advances[0], advances[1], .01f)
        assertEquals("Above the real axis range uses its closest design", advances[4], advances.last(), .01f)
        val custom = source.fontStretch(82.25f)
        assertEquals(82.25f, requireNotNull(custom.axes).single { it.tag == "wdth" }.styleValue)
        assertTrue(paint(custom).measureText(word) > paint(narrow).measureText(word))
        assertTrue(paint(custom).measureText(word) < paint(source.fontStretch(87.5)).measureText(word))
        val normal = source.fontStretch(FontStretch.Normal)
        val narrowPaint = paint(narrow); val normalPaint = paint(normal)
        val twoWords = "$word $word"
        val width = ((narrowPaint.measureText(twoWords) + normalPaint.measureText(twoWords)) / 2).toInt()
        val text = "$twoWords $twoWords"
        val narrowLines = StaticLayout.Builder.obtain(text, 0, text.length, narrowPaint, width).build().lineCount
        val normalLines = StaticLayout.Builder.obtain(text, 0, text.length, normalPaint, width).build().lineCount
        assertTrue("Real shaping advances change native line wrapping", narrowLines < normalLines)
        val fixed = native("Roboto-Regular.ttf")
        assertEquals(paint(fixed).measureText("HHHH"), paint(fixed.fontStretch(50)).measureText("HHHH"), .001f)
        assertEquals(1f, paint(fixed.fontStretch(50)).textScaleX)
        assertSame(fixed, fixed.fontStretch(50))
    }

    @Test fun nativeFamiliesSelectRealWidthFacesBeforeStyleAndWeightMatching() {
        val regular = native("Roboto-Regular.ttf", weight = 400)
        val bold = native("Roboto-Bold.ttf", weight = 700)
        val narrowRegular = native("RobotoCondensed-Regular.ttf", weight = 400)
        val narrowBold = native("RobotoCondensed-Bold.ttf", weight = 700)
        val source = NativeFontFamily.Builder(regular).addFont(bold).build()
        val alternatives = mapOf<Number, List<NativeFont>>(75 to listOf(narrowRegular, narrowBold))
        assertSame(source, source.fontStretch(75, false, alternatives))
        // CSS searches narrower widths first below 100, even when normal is numerically nearer.
        for (width in listOf(50, 75, 90)) {
            val selected = source.fontStretch(width, alternatives = alternatives)
            assertEquals(2, selected.size)
            assertEquals(setOf(400, 700), (0 until selected.size).map { selected.getFont(it).style.weight }.toSet())
            assertEquals(narrowRegular.buffer, selected.getFont(0).buffer)
            assertEquals(narrowBold.buffer, selected.getFont(1).buffer)
            val narrowPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = Typeface.CustomFallbackBuilder(selected).build(); textSize = 20f
            }
            val regularPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = Typeface.CustomFallbackBuilder(source).build(); textSize = 20f
            }
            assertTrue(narrowPaint.measureText("HHHH HHHH") < regularPaint.measureText("HHHH HHHH"))
            assertEquals(1f, narrowPaint.textScaleX)
        }
        val closestWide = source.fontStretch(125, alternatives = alternatives)
        assertEquals(regular.buffer, closestWide.getFont(0).buffer)
        assertEquals(bold.buffer, closestWide.getFont(1).buffer)
        val widthBeforeWeight = source.fontStretch(75, alternatives = mapOf(75 to listOf(narrowBold)))
        assertEquals(1, widthBeforeWeight.size)
        assertEquals(narrowBold.buffer, widthBeforeWeight.getFont(0).buffer)
    }

    @Test fun standardComposeFontSettingsUseRealWidthsAndKeepNativeFontScale() {
        val file = fixtureFile()
        val original = FontVariation.Settings(FontVariation.weight(140), FontVariation.width(85f), FontVariation.opticalSizing(20.sp))
        assertSame(original, original.fontStretch(75, false))
        val modified = original.fontStretch(75)
        assertSame(original.settings.single { it.axisName == "opsz" }, modified.settings.single { it.axisName == "opsz" })
        assertSame(original.settings.single { it.axisName == "wght" }, modified.settings.single { it.axisName == "wght" })
        assertEquals(1, modified.settings.count { it.axisName == "wdth" })
        val width = mutableStateOf(75f)
        val scale = mutableStateOf(1f)
        var layout: TextLayoutResult? = null
        var reference: TextLayoutResult? = null
        compose.setContent {
            val family = remember(width.value) { FontFamily(Font(file, variationSettings = original.fontStretch(width.value))) }
            val nativeReference = remember(width.value) {
                FontFamily(Font(file, variationSettings = FontVariation.Settings(FontVariation.weight(140),
                    FontVariation.width(width.value), FontVariation.opticalSizing(20.sp))))
            }
            CompositionLocalProvider(LocalDensity provides Density(1f, scale.value)) {
                Column {
                    BasicText("$word $word $word $word", Modifier.width(160.dp).testTag("text"),
                        style = TextStyle(fontFamily = family, fontSize = 20.sp, fontFeatureSettings = "'liga' 0"),
                        onTextLayout = { layout = it })
                    BasicText("$word $word $word $word", Modifier.width(160.dp).testTag("reference"),
                        style = TextStyle(fontFamily = nativeReference, fontSize = 20.sp, fontFeatureSettings = "'liga' 0"),
                        onTextLayout = { reference = it })
                }
            }
        }
        compose.waitForIdle()
        var narrowWidth = 0f
        compose.runOnIdle {
            narrowWidth = requireNotNull(layout).getBoundingBox(0).width
            assertEquals("'liga' 0", requireNotNull(layout).layoutInput.style.fontFeatureSettings)
        }
        compose.runOnIdle { width.value = 100f }
        compose.waitForIdle()
        var normalWidth = 0f
        compose.runOnIdle {
            normalWidth = requireNotNull(layout).getBoundingBox(0).width
            assertTrue(normalWidth > narrowWidth)
        }
        compose.runOnIdle { scale.value = 1.5f }
        compose.waitForIdle()
        compose.runOnIdle {
            assertEquals(1.5f, requireNotNull(layout).layoutInput.density.fontScale)
            assertTrue(requireNotNull(layout).getBoundingBox(0).width > normalWidth)
            assertEquals(requireNotNull(reference).getBoundingBox(0).width,
                requireNotNull(layout).getBoundingBox(0).width, .001f)
            assertEquals(requireNotNull(reference).lineCount, requireNotNull(layout).lineCount)
            assertEquals(20.sp, requireNotNull(layout).layoutInput.style.fontSize)
        }
        file.delete()
    }

    @Test fun widthVariantsKeepTheStandardInputStateFocusSelectionAndNativeIMEComposition() = checkNativeComposition(false)

    @Test fun nativeFamilyWidthVariantsKeepTheStandardInputStateFocusSelectionAndNativeIMEComposition() = checkNativeComposition(true)

    private fun checkNativeComposition(useNativeFamily: Boolean) {
        val file = fixtureFile()
        val nativeSource = if (useNativeFamily)
            NativeFontFamily.Builder(native("NotoSansKhmer-VF.ttf", "'wght' 140, 'wdth' 85")).build() else null
        val width = mutableStateOf(75f)
        val active = mutableStateOf(true)
        val original = FontVariation.Settings(FontVariation.weight(140), FontVariation.width(85f))
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        var result: (() -> TextLayoutResult?)? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("K${word}t$word")
            val family = remember(width.value, active.value) {
                if (nativeSource != null) FontFamily(Typeface.CustomFallbackBuilder(
                    nativeSource.fontStretch(width.value, active.value)).setStyle(nativeSource.getFont(0).style).build())
                else FontFamily(Font(file, variationSettings = original.fontStretch(width.value, active.value)))
            }
            InterceptPlatformTextInput(interceptor) {
                BasicTextField(input, Modifier.width(220.dp).testTag("input"),
                    textStyle = TextStyle(fontFamily = family, fontSize = 20.sp, fontFeatureSettings = "'liga' 0",
                        fontWeight = if (useNativeFamily) FontWeight.Bold else FontWeight.Normal),
                    onTextLayout = { result = it })
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 1 + word.length))
        val state = input
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        val advances = mutableListOf<Float>()
        for ((value, enabled) in listOf(70f to true, 100f to true, 75f to false, 75f to true)) {
            compose.runOnIdle { width.value = value; active.value = enabled }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("K仮t$word")
            assertTrue(compose.onNodeWithTag("input").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle {
                assertSame(state, input)
                assertEquals(TextRange(2), input.selection)
                assertEquals("K仮", connection.getTextBeforeCursor(100, 0).toString())
                assertEquals("t$word", connection.getTextAfterCursor(100, 0).toString())
                val nativeLayout = requireNotNull(result?.invoke())
                assertEquals("'liga' 0", nativeLayout.layoutInput.style.fontFeatureSettings)
                advances.add(nativeLayout.getBoundingBox(3).width)
            }
        }
        assertTrue("Focused native glyphs still use the requested widths during composition", advances[0] < advances[1])
        assertTrue(advances[3] < advances[2] && advances[2] < advances[1])
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertTextEquals("K変換t$word")
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertTextEquals("K確t$word").assertIsFocused()
        file.delete()
    }
}
