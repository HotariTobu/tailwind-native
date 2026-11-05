package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.TextFieldDecorator
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.LayoutDirection
import org.junit.Assert.assertTrue
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.ceil

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class FieldSizingTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun nativeFieldContentProposalSuppressesOnlyItsPreferredDefaultWidth() {
        val measured = mutableStateOf<TextLayoutResult?>(null)
        val value = mutableStateOf("i")
        compose.setContent {
            Column {
                BasicTextField(value.value, {}, Modifier.testTag("original"),
                    textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp))
                BasicTextField(value.value, {}, Modifier.fieldSizingContent(measured.value).testTag("content"), textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                    onTextLayout = { measured.value = it })
            }
        }
        for (text in listOf("i", "Longer text", "", "漢字")) {
            compose.runOnIdle { value.value = text }
            val original = compose.onNodeWithTag("original").getUnclippedBoundsInRoot()
            val content = compose.onNodeWithTag("content").getUnclippedBoundsInRoot()
            println("FIELD_PROPOSAL text=[$text] original=$original content=$content source=${measured.value?.multiParagraph?.maxIntrinsicWidth}")
            assertEquals(ceil(measured.value!!.multiParagraph.maxIntrinsicWidth).coerceAtLeast(1f), content.right.value - content.left.value, 0.01f)
        }
    }
    @Test fun nativeDecorationMeasuresPlaceholderAndPaddingOutsideOriginalEditorSizing() {
        val measured = mutableStateOf<TextLayoutResult?>(null)
        val value = mutableStateOf("i")
        compose.setContent {
            BasicTextField(value.value, {}, Modifier.testTag("decorated"),
                textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                onTextLayout = { measured.value = it }, decorationBox = { nativeEditor ->
                    Box(Modifier.padding(10.dp)) {
                        if (value.value.isEmpty()) BasicText("A long placeholder",
                            style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp))
                        Box(Modifier.fieldSizingContent(measured.value)) { nativeEditor() }
                    }
                })
        }
        for (text in listOf("i", "Longer text", "", "漢字")) {
            compose.runOnIdle { value.value = text }
            val bounds = compose.onNodeWithTag("decorated").getUnclippedBoundsInRoot()
            println("FIELD_DECORATED text=[$text] native=$bounds source=${measured.value?.multiParagraph?.maxIntrinsicWidth}")
            if (text.isNotEmpty()) assertEquals(ceil(measured.value!!.multiParagraph.maxIntrinsicWidth) + 20f, bounds.right.value - bounds.left.value, 0.01f)
            else assertEquals(200f, bounds.right.value - bounds.left.value, 0.01f)
        }
    }
    @Test fun nativeStatefulDecorationPreservesTypingWhileMeasuringActualSourceAndPlaceholder() {
        val measured = mutableStateOf<TextLayoutResult?>(null)
        val value = TextFieldState("i")
        compose.setContent {
            BasicTextField(value, Modifier.testTag("stateful"),
                textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                onTextLayout = { getResult -> measured.value = getResult() },
                decorator = TextFieldDecorator { nativeEditor ->
                    Box(Modifier.padding(10.dp)) {
                        if (value.text.isEmpty()) BasicText("A long placeholder",
                            style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp))
                        Box(Modifier.fieldSizingContent(measured.value)) { nativeEditor() }
                    }
                })
        }
        compose.onNodeWithTag("stateful").performClick().performTextInput("漢")
        compose.onNodeWithTag("stateful").assertIsFocused()
        compose.runOnIdle { assertTrue(value.text.contains("漢")) }
        for (text in listOf("i", "Longer text", "", "漢字")) {
            compose.runOnIdle { value.edit { replace(0, length, text) } }
            val bounds = compose.onNodeWithTag("stateful").getUnclippedBoundsInRoot()
            println("FIELD_STATEFUL_DECORATED text=[$text] native=$bounds source=${measured.value?.multiParagraph?.maxIntrinsicWidth}")
            compose.onNodeWithTag("stateful").assertIsFocused()
            if (text.isNotEmpty()) assertEquals(ceil(measured.value!!.multiParagraph.maxIntrinsicWidth) + 20f, bounds.right.value - bounds.left.value, 0.01f)
            else assertEquals(200f, bounds.right.value - bounds.left.value, 0.01f)
        }
    }
    @Test fun declaredWidthsAndBoundsWinInBothModifierOrders() {
        val results = List(6) { mutableStateOf<TextLayoutResult?>(null) }
        compose.setContent {
            Column {
                for (index in results.indices) {
                    val source = results[index].value
                    val modifier = when (index) {
                        0 -> Modifier.w(17.5).fieldSizingContent(source)
                        1 -> Modifier.fieldSizingContent(source).w(17.5)
                        2 -> Modifier.minW(10).fieldSizingContent(source)
                        3 -> Modifier.fieldSizingContent(source).minW(10)
                        4 -> Modifier.maxW(1.25).fieldSizingContent(source)
                        else -> Modifier.fieldSizingContent(source).maxW(1.25)
                    }
                    BasicTextField("i", {}, modifier.testTag("width$index"),
                        textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                        onTextLayout = { results[index].value = it })
                }
            }
        }
        for ((index, expected) in listOf(70f, 70f, 40f, 40f, 5f, 5f).withIndex()) {
            val bounds = compose.onNodeWithTag("width$index").getUnclippedBoundsInRoot()
            assertEquals("modifier order $index", expected, bounds.right.value - bounds.left.value, 0.01f)
        }
    }
    @Test fun fixedInactiveAndContentKeepTheSameNativeEditingSession() {
        val result = mutableStateOf<TextLayoutResult?>(null)
        val mode = mutableStateOf(TWFieldSizing.Content)
        val active = mutableStateOf(true)
        val value = mutableStateOf(TextFieldValue("i"))
        compose.setContent {
            BasicTextField(value.value, { value.value = it },
                Modifier.fieldSizing(mode.value, result.value, active.value).testTag("session"),
                textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                onTextLayout = { result.value = it })
        }
        compose.onNodeWithTag("session").performClick().performTextInput("漢")
        compose.onNodeWithTag("session").performTextInputSelection(TextRange(0, 1))
        compose.runOnIdle { value.value = value.value.copy(composition = TextRange(0, 1)) }
        for ((sizing, enabled) in listOf(TWFieldSizing.Fixed to true, TWFieldSizing.Content to false, TWFieldSizing.Content to true)) {
            compose.runOnIdle { mode.value = sizing; active.value = enabled }
            compose.onNodeWithTag("session").assertIsFocused()
            compose.runOnIdle {
                assertTrue(value.value.text.contains("漢"))
                assertEquals(TextRange(0, 1), value.value.selection)
                assertEquals(TextRange(0, 1), value.value.composition)
            }
            val bounds = compose.onNodeWithTag("session").getUnclippedBoundsInRoot()
            val expected = if (sizing == TWFieldSizing.Content && enabled) ceil(result.value!!.multiParagraph.maxIntrinsicWidth) else 100f
            assertEquals(expected, bounds.right.value - bounds.left.value, 0.01f)
        }
    }
    @Test fun nativeRowWeightDoesNotEraseExplicitSizingPriority() {
        val first = mutableStateOf<TextLayoutResult?>(null)
        val second = mutableStateOf<TextLayoutResult?>(null)
        compose.setContent {
            Row {
                BasicTextField("i", {}, Modifier.weight(1f, fill = false).fieldSizingContent(first.value).w(17.5).testTag("rowFirst"),
                    textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp), onTextLayout = { first.value = it })
                BasicTextField("i", {}, Modifier.weight(1f, fill = false).w(17.5).fieldSizingContent(second.value).testTag("rowSecond"),
                    textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp), onTextLayout = { second.value = it })
            }
        }
        for (name in listOf("rowFirst", "rowSecond")) {
            val bounds = compose.onNodeWithTag(name).getUnclippedBoundsInRoot()
            assertEquals(70f, bounds.right.value - bounds.left.value, 0.01f)
        }
    }
    @Test fun cssContentPreferenceOverflowsAvailableSpaceButExplicitMaxWidthWrapsNativeEditor() {
        val results = List(4) { mutableStateOf<TextLayoutResult?>(null) }
        val direction = mutableStateOf(LayoutDirection.Ltr)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides direction.value) {
            Column {
                for (index in results.indices) Box(Modifier.width(100.dp).testTag("available$index")) {
                    val text = if (index == 2) "Alpha beta gamma delta" else "W".repeat(40)
                    val modifier = Modifier.fieldSizingContent(results[index].value)
                        .then(if (index == 3) Modifier.maxW(20) else Modifier).testTag("overflow$index")
                    BasicTextField(text, {}, modifier, singleLine = index == 0,
                        textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                        onTextLayout = { results[index].value = it })
                }
            }
            }
        }
        val failures = mutableListOf<AssertionError>()
        fun check(block: () -> Unit) { try { block() } catch (failure: AssertionError) { failures.add(failure) } }
        for (layoutDirection in listOf(LayoutDirection.Ltr, LayoutDirection.Rtl)) {
            compose.runOnIdle { direction.value = layoutDirection }
            for (index in results.indices) {
                val result = results[index].value!!
                val expected = when (index) { 2 -> 100f; 3 -> 80f; else -> ceil(result.multiParagraph.maxIntrinsicWidth) }
                val bounds = compose.onNodeWithTag("overflow$index").getUnclippedBoundsInRoot()
                val parent = compose.onNodeWithTag("available$index").getUnclippedBoundsInRoot()
                println("FIELD_OVERFLOW direction=$layoutDirection index=$index softWrap=${result.layoutInput.softWrap} expected=$expected parent=$parent actual=$bounds")
                check { assertEquals("$layoutDirection width $index", expected, bounds.right.value - bounds.left.value, 0.01f) }
                check {
                    if (layoutDirection == LayoutDirection.Ltr) assertEquals("LTR leading $index", parent.left.value, bounds.left.value, 0.01f)
                    else assertEquals("RTL leading $index", parent.right.value, bounds.right.value, 0.01f)
                }
                if (index == 3) check { assertTrue("Explicit maximum must wrap actual native content", result.lineCount > 1) }
            }
        }
        if (failures.isNotEmpty()) throw AssertionError(failures.joinToString("\n") { it.message.orEmpty() })
    }
    @Test fun intrinsicWidthDeclarationsConsumeUpdatedContentInBothOrders() {
        val results = List(4) { mutableStateOf<TextLayoutResult?>(null) }
        compose.setContent {
            Column {
                for (index in results.indices) {
                    val source = results[index].value
                    val modifier = when (index) {
                        0 -> Modifier.wMax().fieldSizingContent(source)
                        1 -> Modifier.fieldSizingContent(source).wMax()
                        2 -> Modifier.wMin(source).fieldSizingContent(source)
                        else -> Modifier.fieldSizingContent(source).wMin(source)
                    }
                    BasicTextField("i", {}, modifier.testTag("intrinsic$index"), singleLine = true,
                        textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                        onTextLayout = { results[index].value = it })
                }
            }
        }
        for (index in results.indices) {
            val bounds = compose.onNodeWithTag("intrinsic$index").getUnclippedBoundsInRoot()
            val expected = ceil(results[index].value!!.multiParagraph.maxIntrinsicWidth)
            assertEquals("intrinsic width declaration $index", expected, bounds.right.value - bounds.left.value, 0.01f)
        }
    }
    @Test fun intrinsicHeightUsesNativeResolvedWidthAndSourceInBothOrders() {
        val value = mutableStateOf("Alpha\nbeta gamma delta")
        val results = List(3) { mutableStateOf<TextLayoutResult?>(null) }
        compose.setContent {
            Column {
                for (index in results.indices) {
                    val source = results[index].value
                    val modifier = when (index) {
                        0 -> Modifier.width(80.dp)
                        1 -> Modifier.w(20).hMax().fieldSizingContent(source)
                        else -> Modifier.fieldSizingContent(source).w(20).hMax()
                    }
                    BasicTextField(value.value, {}, modifier.testTag("height$index"),
                        textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                        onTextLayout = { results[index].value = it })
                }
            }
        }
        for (text in listOf("Alpha\nbeta gamma delta", "長い実際の日本語入力", "", "a\n")) {
            compose.runOnIdle { value.value = text }
            val native = compose.onNodeWithTag("height0").getUnclippedBoundsInRoot()
            for (index in 1..2) {
                val bounds = compose.onNodeWithTag("height$index").getUnclippedBoundsInRoot()
                assertEquals("Authored width $index [$text]", native.right.value - native.left.value, bounds.right.value - bounds.left.value, 0.01f)
                assertEquals("Full native height $index [$text]", native.bottom.value - native.top.value, bounds.bottom.value - bounds.top.value, 0.01f)
                assertEquals("Original native lines $index [$text]", results[0].value!!.lineCount, results[index].value!!.lineCount)
            }
        }
    }
    @Test fun nativeSingleLinePolicyChangesRefreshTheActualSourcePreference() {
        val result = mutableStateOf<TextLayoutResult?>(null)
        val singleLine = mutableStateOf(true)
        compose.setContent {
            Box(Modifier.width(100.dp)) {
                BasicTextField("Alpha beta gamma delta", {}, Modifier.fieldSizingContent(result.value).testTag("policy"),
                    singleLine = singleLine.value, textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp),
                    onTextLayout = { result.value = it })
            }
        }
        for (single in listOf(true, false, true)) {
            compose.runOnIdle { singleLine.value = single }
            val bounds = compose.onNodeWithTag("policy").getUnclippedBoundsInRoot()
            val expected = if (single) ceil(result.value!!.multiParagraph.maxIntrinsicWidth) else 100f
            assertEquals(expected, bounds.right.value - bounds.left.value, 0.01f)
        }
    }
    @Test fun inactiveLaterUtilityRetainsEarlierContentPreference() {
        val result = mutableStateOf<TextLayoutResult?>(null)
        compose.setContent {
            BasicTextField("i", {}, Modifier.fieldSizingContent(result.value).fieldSizingFixed(false).testTag("cascade"),
                textStyle = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 16.sp), onTextLayout = { result.value = it })
        }
        val bounds = compose.onNodeWithTag("cascade").getUnclippedBoundsInRoot()
        assertEquals(ceil(result.value!!.multiParagraph.maxIntrinsicWidth), bounds.right.value - bounds.left.value, 0.01f)
    }
}
