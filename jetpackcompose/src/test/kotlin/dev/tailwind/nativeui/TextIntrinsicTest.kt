package dev.tailwind.nativeui

import android.content.Context
import android.graphics.Typeface
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFontFamilyResolver
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.AndroidFont
import androidx.compose.ui.text.font.FontLoadingStrategy
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.Hyphens
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.ceil
import kotlinx.coroutines.CompletableDeferred

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TextIntrinsicTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val normal = TWTextIntrinsicWrap.Normal
    private val manual = TWTextIntrinsicHyphens.Manual

    @Test fun allIcuUnitsUseActualRichSourceRatherThanTenLongestStrings() {
        val prefix = List(12) { "aaaaaaaaaa" }.joinToString(" ") + " "
        val source = buildAnnotatedString {
            append(prefix)
            pushStyle(SpanStyle(fontSize = 100.sp, fontFamily = FontFamily.Monospace))
            append("WW")
            pop()
        }
        val results = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    val base = TextStyle(fontSize = 5.sp, fontFamily = FontFamily.Monospace)
                    BasicText(source, style = base, onTextLayout = { results["source"] = it })
                    BasicText(source.subSequence(prefix.length, source.length), style = base,
                        onTextLayout = { results["reference"] = it })
                }
            }
        }
        compose.runOnIdle {
            val input = results.getValue("source").layoutInput
            assertEquals(ceil(width(results.getValue("reference"))).toInt(), sourceMinimumWidth(input, normal, manual))
            println("SOURCE_NATIVE_RICH reference=${width(results.getValue("reference"))} sourceMinimum=${sourceMinimumWidth(input, normal, manual)} nativeMinimum=${results.getValue("source").multiParagraph.minIntrinsicWidth}")
            assertEquals(source, input.text)
            assertTrue(input.text.spanStyles.isNotEmpty())
        }
    }

    @Test fun nativeIcuHandlesBreakSpacesNbspCjkZwspAndFontFallback() {
        val fixtures = listOf(
            "space" to ("Alpha beta" to listOf("Alpha", "beta")),
            "nbsp" to ("Alpha\u00a0beta" to listOf("Alpha\u00a0beta")),
            "zwsp" to ("Alpha\u200bbeta" to listOf("Alpha", "beta")),
            "cjk" to ("漢字かな" to listOf("漢", "字", "か", "な")),
            "combining" to ("a\u0301bcd ef" to listOf("a\u0301bcd", "ef")),
            "fallback" to ("Alpha 漢字" to listOf("Alpha", "漢", "字")),
        )
        val results = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Monospace)
                    for ((name, texts) in fixtures) {
                        BasicText(texts.first, style = style, onTextLayout = { results[name] = it })
                        texts.second.forEachIndexed { index, text ->
                            BasicText(text, style = style, onTextLayout = { results["$name-$index"] = it })
                        }
                    }
                }
            }
        }
        compose.runOnIdle {
            for ((name, texts) in fixtures) {
                val expected = texts.second.indices.maxOf { width(results.getValue("$name-$it")) }
                assertEquals(name, ceil(expected).toInt(), sourceMinimumWidth(results.getValue(name).layoutInput, normal, manual))
                assertEquals(texts.first, results.getValue(name).layoutInput.text.text)
            }
        }
    }

    @Test fun noWrapRetainsWholeNativeParagraphAndPlaceholderRangesRemainAtomic() {
        var source: TextLayoutResult? = null
        var reference: TextLayoutResult? = null
        compose.setContent {
            val measurer = rememberTextMeasurer()
            val text = AnnotatedString("ab cd ef")
            val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Monospace)
            val placeholders = listOf(AnnotatedString.Range(
                Placeholder(100.sp, 20.sp, PlaceholderVerticalAlign.Center), 1, 7))
            source = measurer.measure(text, style, placeholders = placeholders)
            reference = measurer.measure(text, style, placeholders = placeholders)
            BasicText("Native placeholders")
        }
        compose.runOnIdle {
            val input = source!!.layoutInput
            assertEquals(ceil(width(reference!!)).toInt(), sourceMinimumWidth(input, normal, manual))
            assertEquals(ceil(width(reference!!)).toInt(), sourceMinimumWidth(input, TWTextIntrinsicWrap.NoWrap, manual))
            assertEquals(1, input.placeholders.size)
            assertEquals("ab cd ef", input.text.text)
        }
    }

    @Test fun softHyphenUsesConfirmedNativeWrappedLineAdvance() {
        var source: TextLayoutResult? = null
        var broken: TextLayoutResult? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Monospace, hyphens = Hyphens.Auto)
                    BasicText("Alpha\u00adbeta", style = style, onTextLayout = { source = it })
                    BasicText("Alpha\u00adbeta", modifier = Modifier.width(75.dp), style = style,
                        onTextLayout = { broken = it })
                }
            }
        }
        compose.runOnIdle {
            assertEquals(6, broken!!.getLineEnd(0))
            val expected = ceil(broken!!.getLineRight(0) - broken!!.getLineLeft(0)).toInt()
            val actual = sourceMinimumWidth(source!!.layoutInput, normal, manual)
            assertNotNull("Native SHY line must be confirmed", actual)
            assertEquals(expected, actual)
            assertEquals(ceil(width(source!!)).toInt(), sourceMinimumWidth(source!!.layoutInput, normal, TWTextIntrinsicHyphens.None))
            assertEquals("Alpha\u00adbeta", source!!.layoutInput.text.text)
        }
    }

    @Test fun nativeFieldRetainsFocusSelectionAndInputAcrossNullSourceAndPolicyChanges() {
        val result = mutableStateOf<TextLayoutResult?>(null)
        val active = mutableStateOf(true)
        val expose = mutableStateOf(true)
        val wrap = mutableStateOf(normal)
        val value = mutableStateOf(TextFieldValue("Alpha beta"))
        val fontScale = mutableStateOf(1f)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, fontScale.value)) {
            BasicTextField(value.value, { value.value = it },
                modifier = Modifier.wMin(if (expose.value) result.value else null,
                    wrapping = wrap.value, active = active.value).testTag("field"),
                onTextLayout = { result.value = it })
            }
        }
        compose.onNodeWithTag("field").performClick().performTextInputSelection(TextRange(1, 4))
        compose.runOnIdle { value.value = value.value.copy(composition = TextRange(0, 1)) }
        for (step in 0..3) {
            compose.runOnIdle {
                active.value = step % 2 == 0
                fontScale.value = if (step % 2 == 0) 1f else 1.25f
                expose.value = step % 2 != 0
                wrap.value = if (step % 2 == 0) normal else TWTextIntrinsicWrap.NoWrap
            }
            compose.onNodeWithTag("field").assertIsFocused().assertTextEquals("Alpha beta")
            compose.runOnIdle {
                assertEquals(TextRange(1, 4), value.value.selection)
                assertEquals(TextRange(0, 1), value.value.composition)
            }
        }
        compose.onNodeWithTag("field").performTextInput("XX")
        compose.onNodeWithTag("field").assertTextEquals("AXXa beta")
    }

    @Test fun wMinUsesSourceCallbackWithoutReplacingNativeBasicText() {
        val result = mutableStateOf<TextLayoutResult?>(null)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Monospace)
                    BasicText("Alpha", Modifier.testTag("reference"), style)
                    BasicText("Alpha beta", Modifier.wMin(result.value).testTag("minimum"), style,
                        onTextLayout = { result.value = it })
                }
            }
        }
        val expected = compose.onNodeWithTag("reference").getUnclippedBoundsInRoot()
        val actual = compose.onNodeWithTag("minimum").getUnclippedBoundsInRoot()
        assertEquals((expected.right - expected.left).value, (actual.right - actual.left).value, 0.01f)
        compose.onNodeWithTag("minimum").assertTextEquals("Alpha beta")
    }


    @Test fun coldNativeCallbackAloneConvergesFromNullAndTracksSourceAndFontScale() {
        val result = mutableStateOf<TextLayoutResult?>(null)
        val word = mutableStateOf("WW")
        val fontScale = mutableStateOf(1f)
        val callbacks = mutableListOf<TextLayoutResult>()
        assertEquals(null, result.value)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, fontScale.value)) {
                val source = buildAnnotatedString {
                    append(List(12) { "aaaaaaaaaa" }.joinToString(" ") + " ")
                    pushStyle(SpanStyle(fontSize = 100.sp, fontFamily = FontFamily.Monospace))
                    append(word.value)
                    pop()
                }
                // This is the only native text: no separate measurer or warmup reference.
                BasicText(source, Modifier.wMin(result.value).testTag("cold"),
                    TextStyle(fontSize = 5.sp, fontFamily = FontFamily.Monospace),
                    onTextLayout = { callbacks.add(it); result.value = it })
            }
        }
        compose.runOnIdle {
            assertTrue("Cold null source must first use native intrinsic width", callbacks.first().layoutInput.constraints.maxWidth < 120)
            assertEquals(120, callbacks.last().layoutInput.constraints.maxWidth)
            assertEquals(120f, width(callbacks.last()), 0.01f)
        }
        for ((nextWord, nextScale) in listOf("WWW" to 1f, "WW" to 1.25f, "WW" to 1f)) {
            compose.runOnIdle { word.value = nextWord; fontScale.value = nextScale }
            compose.runOnIdle {
                val current = callbacks.last()
                assertTrue(current.layoutInput.text.text.endsWith(nextWord))
                assertEquals(nextScale, current.layoutInput.density.fontScale, 0f)
                assertEquals(ceil(width(current)).toInt(), current.layoutInput.constraints.maxWidth)
                assertEquals(current.layoutInput.text, result.value!!.layoutInput.text)
            }
        }
        compose.onNodeWithTag("cold").assertTextEquals(result.value!!.layoutInput.text.text)
    }

    @Test fun inactiveWMinRestoresNativeIdealAndKeepsItsModifierNodes() {
        val result = mutableStateOf<TextLayoutResult?>(null)
        val active = mutableStateOf(true)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Monospace)
                    BasicText("Alpha beta", Modifier.testTag("idealInactive"), style)
                    BasicText("Alpha beta", Modifier.wMin(result.value, active = active.value).testTag("toggle"), style,
                        onTextLayout = { result.value = it })
                }
            }
        }
        val initial = compose.onNodeWithTag("toggle").getUnclippedBoundsInRoot().let { it.right - it.left }
        repeat(2) {
            compose.runOnIdle { active.value = false }
            val ideal = compose.onNodeWithTag("idealInactive").getUnclippedBoundsInRoot().let { it.right - it.left }
            assertEquals(ideal.value, compose.onNodeWithTag("toggle").getUnclippedBoundsInRoot().let { it.right - it.left }.value, 0.01f)
            compose.runOnIdle { active.value = true }
            assertEquals(initial.value, compose.onNodeWithTag("toggle").getUnclippedBoundsInRoot().let { it.right - it.left }.value, 0.01f)
        }
    }

    @Test fun nativeAsyncFontInvalidatesMetricsEvenWhenCapturedLayoutDoesNotChange() {
        val frozen = mutableStateOf<TextLayoutResult?>(null)
        val pending = CompletableDeferred<Typeface>()
        var platformResolver: FontFamily.Resolver? = null
        compose.setContent {
            platformResolver = LocalFontFamilyResolver.current
            val family = remember { FontFamily(ControlledAsyncFont(pending)) }
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    val style = TextStyle(fontSize = 50.sp, fontFamily = family)
                    BasicText("WW a", Modifier.wMin(frozen.value).testTag("asyncSubject"), style,
                        onTextLayout = { if (frozen.value == null) frozen.value = it })
                    BasicText("WW", Modifier.testTag("asyncReference"), style)
                }
            }
        }
        var captured: TextLayoutResult? = null
        compose.runOnIdle {
            captured = frozen.value
            assertNotNull(captured)
            assertTrue(captured!!.layoutInput.fontFamilyResolver === platformResolver)
        }
        val before = compose.onNodeWithTag("asyncSubject").getUnclippedBoundsInRoot().let { it.right - it.left }.value
        // Complete a genuine asynchronous AndroidFont loaded by the platform resolver.
        // BasicText may publish newer native layouts, but the adapter retains the old one.
        compose.runOnIdle { pending.complete(Typeface.MONOSPACE) }
        compose.waitUntil(timeoutMillis = 5_000) {
            compose.onNodeWithTag("asyncReference").getUnclippedBoundsInRoot().let { it.right - it.left }.value != before
        }
        val expected = compose.onNodeWithTag("asyncReference").getUnclippedBoundsInRoot().let { it.right - it.left }.value
        val actual = compose.onNodeWithTag("asyncSubject").getUnclippedBoundsInRoot().let { it.right - it.left }.value
        assertTrue("Real native asynchronous font must change the fixture advance", expected != before)
        assertEquals(expected, actual, 0.01f)
        assertTrue("This tests resolver observation without a new captured layout", captured === frozen.value)
    }

    private class ControlledAsyncFont(pending: CompletableDeferred<Typeface>) : AndroidFont(
        FontLoadingStrategy.Async,
        object : AndroidFont.TypefaceLoader {
            override fun loadBlocking(context: Context, font: AndroidFont): Typeface? = null
            override suspend fun awaitLoad(context: Context, font: AndroidFont): Typeface = pending.await()
        },
    ) {
        override val weight = FontWeight.Normal
        override val style = FontStyle.Normal
    }

    private fun width(result: TextLayoutResult): Float = (0 until result.lineCount).maxOf {
        result.getLineRight(it) - result.getLineLeft(it)
    }
}
