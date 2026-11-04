package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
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

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class GridSafeAlignmentTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun gridItemSafeAxesKeepNativeEditingAndRespectSizingOrder() = verify(false)
    @Test fun standardWrapContentUsesTheSameSafeNativeAlignment() = verify(true)
    @Test fun gridMinimumSizesMayOverflowWithoutLosingSafeAlignmentOrEditing() = verify(false, true)

    private fun verify(native: Boolean, minimum: Boolean = false) {
        val rtl = mutableStateOf(false)
        val end = mutableStateOf(false)
        val safeX = mutableStateOf(false)
        val safeY = mutableStateOf(false)
        val size = mutableStateOf(40)
        val before = mutableStateOf(false)
        val focus = FocusRequester()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                input = rememberTextFieldState("Kept")
                val alignment = if (end.value) Alignment.BottomEnd else Alignment.Center
                if (native) {
                    Box(Modifier.size(size.value.dp).testTag("parent")) {
                        BasicTextField(input, Modifier.matchParentSize()
                            .wrapContentSize(alignment.safe(safeX.value, safeY.value), unbounded = true)
                            .size(80.dp).focusRequester(focus).testTag("input"))
                    }
                } else {
                    val item = Modifier.gridItem(alignment = alignment, justifySafe = safeX.value, alignSafe = safeY.value)
                    val sizing = if (minimum) Modifier.minW(20).minH(20) else Modifier.w(20).h(20)
                    Layout(content = {
                        BasicTextField(input, (if (before.value) item.then(sizing) else sizing.then(item))
                            .focusRequester(focus).testTag("input"))
                    }, modifier = Modifier.size(size.value.dp).testTag("parent"),
                        measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(size.value.toFloat())),
                            rows = listOf(TW.GridTrack.Points(size.value.toFloat()))))
                }
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        for (rightToLeft in listOf(false, true)) for (atEnd in listOf(false, true)) for (horizontal in listOf(false, true))
            for (vertical in listOf(false, true)) for (available in if (minimum) listOf(40) else listOf(40, 120)) for (metadataFirst in listOf(false, true)) {
                compose.runOnIdle { rtl.value = rightToLeft; end.value = atEnd; safeX.value = horizontal
                    safeY.value = vertical; size.value = available; before.value = metadataFirst }
                val free = available - 80
                val wanted = if (atEnd) free else free / 2
                var x = if (horizontal && free < 0) 0 else wanted
                val y = if (vertical && free < 0) 0 else wanted
                if (rightToLeft) x = available - x - 80
                val parent = compose.onNodeWithTag("parent").getUnclippedBoundsInRoot()
                val field = compose.onNodeWithTag("input").getUnclippedBoundsInRoot()
                assertEquals(80.dp, field.right - field.left)
                assertEquals(80.dp, field.bottom - field.top)
                assertEquals(x.dp, field.left - parent.left)
                assertEquals(y.dp, field.top - parent.top)
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
                compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
            }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
}
