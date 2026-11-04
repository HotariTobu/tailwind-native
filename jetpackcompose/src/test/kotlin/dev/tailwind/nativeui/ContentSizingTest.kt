package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertHeightIsEqualTo
import androidx.compose.ui.test.assertWidthIsEqualTo
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ContentSizingTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun maxContentSizesUseNativeTextAndRespectOtherSizeDeclarations() {
        val value = "alpha beta gamma delta"
        val style = TextStyle.Default.text(TW.TextSize.Base)
        compose.setContent {
            Column {
                BasicText(value, Modifier.testTag("ideal"), style)
                BasicText(value, Modifier.width(80.dp).testTag("wrapped"), style)
                Box(Modifier.size(12.dp)) { BasicText(value, Modifier.wMax().hMax().testTag("max"), style) }
                Box(Modifier.size(12.dp)) { BasicText(value, Modifier.w(5).wMax().hMax().testTag("afterFixed"), style) }
                Box(Modifier.size(12.dp)) { BasicText(value, Modifier.wFraction(0.25f).wMax().hMax().testTag("afterFraction"), style) }
                BasicText(value, Modifier.wMax().w(20).testTag("fixed"), style)
                BasicText(value, Modifier.wMax().maxW(20).testTag("bounded"), style)
                BasicText(value, Modifier.maxW(20).wMax().testTag("boundedBefore"), style)
                Box(Modifier.width(80.dp).height(8.dp)) {
                    BasicText(value, Modifier.w(20).h(2).hMax().testTag("fullHeight"), style)
                }
            }
        }
        val ideal = compose.onNodeWithTag("ideal").getUnclippedBoundsInRoot()
        val wrapped = compose.onNodeWithTag("wrapped").getUnclippedBoundsInRoot()
        for (tag in listOf("max", "afterFixed", "afterFraction")) {
            compose.onNodeWithTag(tag).assertWidthIsEqualTo(ideal.right - ideal.left)
                .assertHeightIsEqualTo(ideal.bottom - ideal.top)
        }
        for (tag in listOf("fixed", "bounded", "boundedBefore", "fullHeight")) {
            compose.onNodeWithTag(tag).assertWidthIsEqualTo(80.dp)
                .assertHeightIsEqualTo(wrapped.bottom - wrapped.top)
        }
    }

    @Test fun intrinsicSizesKeepNativeInputFocusAndSelectionAcrossBoundsChanges() {
        val active = mutableStateOf(false)
        val value = mutableStateOf(TextFieldValue("Kept"))
        compose.setContent {
            BasicTextField(value.value, { value.value = it }, Modifier.wMax().hMax()
                .maxW(if (active.value) 32 else 48).minH(if (active.value) 8 else 6).testTag("input"))
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        for (changed in listOf(true, false, true)) {
            compose.runOnIdle { active.value = changed }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertEquals(TextRange(1, 3), value.value.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
    @Test fun contentSizesAcceptFlexAllocationAndPreventGridStretch() {
        val text = "alpha beta gamma delta"
        val style = TextStyle.Default.text(TW.TextSize.Base)
        compose.setContent {
            Column {
                BasicText(text, Modifier.testTag("ideal"), style)
                BasicText(text, Modifier.width(80.dp).testTag("wrapped"), style)
                androidx.compose.ui.layout.Layout(
                    content = { BasicText(text, Modifier.wMax().hMax().testTag("flex"), style) },
                    modifier = Modifier.width(80.dp).height(20.dp),
                    measurePolicy = TW.flexLayout(items = TW.Align.Start))
                androidx.compose.ui.layout.Layout(
                    content = { BasicText(text, Modifier.wMax().hMax()
                        .gridItem(stretchWidth = true, stretchHeight = true).testTag("grid"), style) },
                    modifier = Modifier.width(260.dp).height(100.dp),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.Points(260f)), listOf(TW.GridTrack.Points(100f))))
            }
        }
        val ideal = compose.onNodeWithTag("ideal").getUnclippedBoundsInRoot()
        val wrapped = compose.onNodeWithTag("wrapped").getUnclippedBoundsInRoot()
        compose.onNodeWithTag("flex").assertWidthIsEqualTo(80.dp)
            .assertHeightIsEqualTo(wrapped.bottom - wrapped.top)
        compose.onNodeWithTag("grid").assertWidthIsEqualTo(ideal.right - ideal.left)
            .assertHeightIsEqualTo(ideal.bottom - ideal.top)
    }

    @Test fun reusedContentModifiersKeepEachParentsAllocationSeparate() {
        val text = "alpha beta gamma delta"
        val style = TextStyle.Default.text(TW.TextSize.Base)
        val shared = Modifier.wMax().hMax()
        compose.setContent {
            Column {
                BasicText(text, Modifier.testTag("ideal"), style)
                for ((tag, modifier) in listOf("flex" to shared,
                    "flexBefore" to Modifier.flexItem().then(shared), "flexAfter" to shared.flexItem())) {
                    androidx.compose.ui.layout.Layout(
                        content = { BasicText(text, modifier.testTag(tag), style) },
                        modifier = Modifier.width(80.dp).height(20.dp),
                        measurePolicy = TW.flexLayout(items = TW.Align.Start))
                }
                Box(Modifier.size(12.dp)) { BasicText(text, shared.testTag("independent"), style) }
            }
        }
        val ideal = compose.onNodeWithTag("ideal").getUnclippedBoundsInRoot()
        compose.onNodeWithTag("independent").assertWidthIsEqualTo(ideal.right - ideal.left)
            .assertHeightIsEqualTo(ideal.bottom - ideal.top)
        for (tag in listOf("flex", "flexBefore", "flexAfter")) {
            compose.onNodeWithTag(tag).assertWidthIsEqualTo(80.dp)
        }
    }

    @Test fun reusedFractionModifiersKeepEachParentsAllocationSeparate() {
        val text = "alpha beta gamma delta"
        val style = TextStyle.Default.text(TW.TextSize.Base)
        val shared = Modifier.wFraction(0.5f).h(2)
        compose.setContent {
            Column {
                androidx.compose.ui.layout.Layout(
                    content = { BasicText(text, shared.testTag("flexFraction"), style) },
                    modifier = Modifier.width(80.dp).height(20.dp),
                    measurePolicy = TW.flexLayout(items = TW.Align.Start))
                Box(Modifier.width(80.dp)) { BasicText(text, shared.testTag("independentFraction"), style) }
            }
        }
        compose.onNodeWithTag("flexFraction").assertWidthIsEqualTo(40.dp)
        compose.onNodeWithTag("independentFraction").assertWidthIsEqualTo(40.dp)
    }

}
