package dev.tailwind.nativeui

import android.content.Context
import android.graphics.Typeface
import android.graphics.Paint
import android.os.Build
import android.graphics.text.TextRunShaper
import android.text.TextPaint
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
import androidx.compose.ui.text.style.TextGeometricTransform
import androidx.compose.ui.text.style.TextMotion
import androidx.compose.ui.text.intl.LocaleList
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

    @Test fun defaultBreakPoliciesDistinguishAsciiSpacesNbspAndMandatoryLines() {
        val fixtures = listOf(
            "ascii" to ("Alpha   " to "Alpha"),
            "nbsp" to ("Alpha\u00a0" to "Alpha\u00a0"),
            "mandatory" to ("Alpha\nbeta" to "Alpha"),
            "shyMandatory" to ("con\u00ad\na" to "con"),
            "shySpace" to ("con\u00ad a" to "con"),
        )
        val results = mutableMapOf<String, TextLayoutResult>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Monospace, hyphens = Hyphens.Auto)
                    BasicText("con\u00adabcdef", Modifier.width(50.dp), style,
                        onTextLayout = { results["shySpace-hyphen"] = it })
                    for ((name, pair) in fixtures) {
                        BasicText(pair.first, style = style, onTextLayout = { results[name] = it })
                        BasicText(pair.second, style = style, onTextLayout = { results["$name-reference"] = it })
                    }
                }
            }
        }
        compose.runOnIdle {
            val mismatches = mutableListOf<String>()
            for ((name, pair) in fixtures) {
                val input = results.getValue(name).layoutInput
                val hyphenReference = results.getValue("shySpace-hyphen")
                assertEquals(4, hyphenReference.getLineEnd(0))
                val expected = if (name == "shySpace") ceil(hyphenReference.getLineRight(0) - hyphenReference.getLineLeft(0)).toInt()
                    else ceil(width(results.getValue("$name-reference"))).toInt()
                val actual = sourceMinimumWidth(input, normal, manual)
                println("SOURCE_DEFAULT_EDGE $name expected=$expected manual=$actual none=${sourceMinimumWidth(input, normal, TWTextIntrinsicHyphens.None)} nowrap=${sourceMinimumWidth(input, TWTextIntrinsicWrap.NoWrap, manual)} nativeLines=${results.getValue(name).lineCount}")
                if (expected != actual) mismatches.add("Normal/$name expected=$expected actual=$actual")
                val none = sourceMinimumWidth(input, normal, TWTextIntrinsicHyphens.None)
                val noneExpected = ceil(width(results.getValue("$name-reference"))).toInt()
                if (noneExpected != none) mismatches.add("None/$name expected=$noneExpected actual=$none")
                // The wrapping-only contract preserves native source whitespace and
                // mandatory newlines; NoWrap equals the actual native unwrapped ideal.
                val nowrapExpected = ceil(width(results.getValue(name))).toInt()
                val nowrap = sourceMinimumWidth(input, TWTextIntrinsicWrap.NoWrap, manual)
                if (nowrapExpected != nowrap) mismatches.add("NoWrap/$name expected=$nowrapExpected actual=$nowrap")
                assertEquals(pair.first, input.text.text)
            }
            assertTrue(mismatches.joinToString("; "), mismatches.isEmpty())
        }
    }

    @Test fun shortProportionalSoftHyphenCannotSilentlyUseAnEmergencyBreakWithoutItsGlyph() {
        var source: TextLayoutResult? = null
        val nativeWidths = mutableListOf<Pair<Int, TextLayoutResult>>()
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val measurer = rememberTextMeasurer()
                val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Serif, hyphens = Hyphens.Auto)
                // Width probes retain the exact source and the actual renderer's resolver.
                BasicText("i\u00adl", style = style, onTextLayout = { source = it })
                val whole = measurer.measure("i\u00adl", style, softWrap = false)
                for (proposal in 0..ceil(width(whole)).toInt()) {
                    nativeWidths.add(proposal to measurer.measure("i\u00adl", style,
                        constraints = androidx.compose.ui.unit.Constraints(maxWidth = proposal)))
                }
            }
        }
        compose.runOnIdle {
            val input = source!!.layoutInput
            val whole = width(source!!)
            val actual = sourceMinimumWidth(input, normal, manual)
            val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG).apply {
                typeface = input.fontFamilyResolver.resolve(input.style.fontFamily,
                    input.style.fontWeight ?: FontWeight.Normal, input.style.fontStyle ?: FontStyle.Normal,
                    input.style.fontSynthesis ?: androidx.compose.ui.text.font.FontSynthesis.All).value as Typeface
                textSize = with(input.density) { input.style.fontSize.toPx() }
            }
            val chars = input.text.text.toCharArray()
            val nativePrefix = paint.getTextRunAdvances(chars, 0, 2, 0, chars.size, false, null, 0)
            paint.endHyphenEdit = Paint.END_HYPHEN_EDIT_INSERT_HYPHEN
            val nativeEdited = paint.getTextRunAdvances(chars, 0, 2, 0, chars.size, false, null, 0)
            println("SOURCE_SHORT_NATIVE_PAINT prefix=$nativePrefix edited=$nativeEdited resolverTypeface=${paint.typeface.javaClass.name}")
            val candidates = nativeWidths.filter { it.second.getLineEnd(0) == 2 && it.second.lineCount > 1 }
            println("SOURCE_SHORT_SHY whole=$whole manual=$actual candidates=${candidates.map { (proposal, layout) -> proposal to (layout.getLineRight(0) - layout.getLineLeft(0)) }}")
            assertTrue("The native edit must add a real glyph advance", nativeEdited > nativePrefix)
            assertEquals("Do not accept an emergency break as the native conditional edit",
                ceil(nativeEdited).toInt(), actual)
            assertEquals(ceil(whole).toInt(), sourceMinimumWidth(input, TWTextIntrinsicWrap.NoWrap, manual))
            assertEquals("i\u00adl", input.text.text)
        }
    }

    @Test fun shyRunStylesUseActualNativeEditAndKeepMaxContentAtLeastMinContent() {
        val source = buildAnnotatedString {
            append("i\u00ad")
            pushStyle(SpanStyle(fontSize = 1.sp))
            append("l")
            pop()
        }
        var nativeHyphen: TextLayoutResult? = null
        var expectedWidth = 0
        val captured = mutableStateOf<TextLayoutResult?>(null)
        val publish: (TextLayoutResult) -> Unit = { captured.value = it }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Serif, hyphens = Hyphens.Auto)
                    BasicText(source, Modifier.wMax().textIntrinsic(captured.value).testTag("hyphenMax"), style,
                        onTextLayout = publish)
                    // Native same-font iSHY + a long suffix admits an actual edited line.
                    BasicText("i\u00adabcdefgh", Modifier.width(13.dp), style,
                        onTextLayout = { nativeHyphen = it })
                }
            }
        }
        compose.runOnIdle {
            val result = captured.value!!
            val reference = nativeHyphen!!
            assertEquals(2, reference.getLineEnd(0))
            val edited = ceil(reference.getLineRight(0) - reference.getLineLeft(0)).toInt()
            expectedWidth = edited
            val whole = ceil(width(result)).toInt()
            assertTrue("Native SHY prefix edit must exceed the actual small-suffix whole word", edited > whole)
            assertEquals(edited, sourceMinimumWidth(result.layoutInput, normal, manual))
            assertEquals(whole, sourceMinimumWidth(result.layoutInput, TWTextIntrinsicWrap.NoWrap, manual))
            assertEquals(source, result.layoutInput.text)
        }
        assertEquals(expectedWidth.toFloat(), compose.onNodeWithTag("hyphenMax").getUnclippedBoundsInRoot().let { (it.right - it.left).value }, 0.01f)
    }

    @Test fun explicitWrapPolicyDoesNotSilentlyInferFromNativeSoftWrapMetadata() {
        var captured: TextLayoutResult? = null
        var reference: TextLayoutResult? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Monospace)
                    BasicText("Alpha beta", softWrap = false, style = style, onTextLayout = { captured = it })
                    BasicText("Alpha", style = style, onTextLayout = { reference = it })
                }
            }
        }
        compose.runOnIdle {
            assertEquals(false, captured!!.layoutInput.softWrap)
            val input = captured!!.layoutInput
            val normalMetric = sourceMinimumWidth(input, normal, manual)
            val nowrapMetric = sourceMinimumWidth(input, TWTextIntrinsicWrap.NoWrap, manual)
            println("SOURCE_NATIVE_NOWRAP softWrap=${input.softWrap} maxLines=${input.maxLines} normal=$normalMetric nowrap=$nowrapMetric native=${width(captured!!)}")
            assertEquals(ceil(width(reference!!)).toInt(), normalMetric)
            assertEquals(ceil(width(captured!!)).toInt(), nowrapMetric)
        }
    }

    @Test fun nativeHyphenEditKeepsActualFinalRunFontSpacingTransformAndDensity() {
        val source = buildAnnotatedString {
            append("con")
            pushStyle(SpanStyle(fontSize = 40.sp, fontFamily = FontFamily.Serif,
                fontWeight = FontWeight.Bold, fontFeatureSettings = "kern",
                letterSpacing = 2.sp, textGeometricTransform = TextGeometricTransform(1.25f, 0.2f),
                localeList = LocaleList("en")))
            append("con\u00ad")
            pop()
            append("abcdef")
        }
        var captured: TextLayoutResult? = null
        val probes = mutableListOf<TextLayoutResult>()
        var prefix = 0f
        var standaloneRun: TextLayoutResult? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f, 1.25f)) {
                val measurer = rememberTextMeasurer()
                val style = TextStyle(fontSize = 20.sp, fontFamily = FontFamily.Monospace,
                    hyphens = Hyphens.Auto, textMotion = TextMotion.Animated)
                BasicText(source, style = style, onTextLayout = { captured = it })
                val whole = measurer.measure(source, style, softWrap = false)
                standaloneRun = measurer.measure(source.subSequence(3, 7), style, softWrap = false)
                prefix = width(measurer.measure(source.subSequence(0, 7), style, softWrap = false))
                for (proposal in 1..ceil(width(whole)).toInt()) {
                    probes.add(measurer.measure(source, style,
                        constraints = androidx.compose.ui.unit.Constraints(maxWidth = proposal)))
                }
            }
        }
        compose.runOnIdle {
            val edited = probes.filter { it.lineCount > 1 && it.getLineEnd(0) == 7 }
                .maxOf { it.getLineRight(0) - it.getLineLeft(0) }
            val input = captured!!.layoutInput
            val finalStyle = source.spanStyles.single().item
            val paint = TextPaint(Paint.ANTI_ALIAS_FLAG or Paint.SUBPIXEL_TEXT_FLAG or Paint.LINEAR_TEXT_FLAG).apply {
                hinting = Paint.HINTING_OFF
                typeface = input.fontFamilyResolver.resolve(finalStyle.fontFamily, finalStyle.fontWeight!!,
                    FontStyle.Normal, androidx.compose.ui.text.font.FontSynthesis.All).value as Typeface
                textSize = with(input.density) { finalStyle.fontSize.toPx() }
                textScaleX = finalStyle.textGeometricTransform!!.scaleX
                textSkewX = finalStyle.textGeometricTransform!!.skewX
                letterSpacing = with(input.density) { finalStyle.letterSpacing.toPx() } / (textSize * textScaleX)
                fontFeatureSettings = finalStyle.fontFeatureSettings
                textLocale = java.util.Locale.forLanguageTag(finalStyle.localeList!![0].toLanguageTag())
            }
            if (Build.VERSION.SDK_INT >= 35) paint.flags = paint.flags or Paint.TEXT_RUN_FLAG_RIGHT_EDGE
            // Public glyph shaping is independent of the paragraph engine's choice
            // to take this break. It produces the actual conditional glyph positions.
            val calibrationPaint = TextPaint(paint)
            if (Build.VERSION.SDK_INT >= 35) calibrationPaint.flags = calibrationPaint.flags or Paint.TEXT_RUN_FLAG_LEFT_EDGE
            val calibrationGlyphs = TextRunShaper.shapeTextRun(source.text, 3, 4, 3, 4, 0f, 0f, false, calibrationPaint)
            val nativeRun = standaloneRun!!
            val nativeRunCaret = nativeRun.getHorizontalPosition(4, true) - nativeRun.getHorizontalPosition(0, true)
            println("SOURCE_RICH_SHY_CALIBRATION glyphAdvance=${calibrationGlyphs.advance} nativeCaret=$nativeRunCaret")
            assertEquals(nativeRunCaret, calibrationGlyphs.advance, 0.01f)
            val rawGlyphs = TextRunShaper.shapeTextRun(source.text, 3, 4, 3, 4, 0f, 0f, false, paint)
            paint.endHyphenEdit = Paint.END_HYPHEN_EDIT_INSERT_HYPHEN
            val editedGlyphs = TextRunShaper.shapeTextRun(source.text, 3, 4, 3, 4, 0f, 0f, false, paint)
            assertTrue("The native edit must increase the actual shaped advance", editedGlyphs.advance > rawGlyphs.advance)
            val baseAdvance = captured!!.getHorizontalPosition(3, true) - captured!!.getHorizontalPosition(0, true)
            val expected = ceil(baseAdvance + editedGlyphs.advance).toInt()
            val actual = sourceMinimumWidth(input, normal, manual)
            println("SOURCE_RICH_SHY_NATIVE prefix=$prefix wrapped=$edited rawGlyphs=${rawGlyphs.advance} editedGlyphs=${editedGlyphs.advance} base=$baseAdvance expected=$expected sourceMinimum=$actual")
            assertEquals(expected, actual)
            assertEquals(source, captured!!.layoutInput.text)
            assertEquals(1.25f, captured!!.layoutInput.density.fontScale, 0f)
        }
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
