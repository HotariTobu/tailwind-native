package dev.tailwind.nativeui

import android.view.View
import android.view.ViewGroup
import android.view.PointerIcon
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.InternalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@OptIn(InternalComposeUiApi::class)
class PointerTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun composeView(view: View): View? {
        if (view is ViewRootForTest) return view.view
        if (view is ViewGroup) for (index in 0 until view.childCount) {
            composeView(view.getChildAt(index))?.let { return it }
        }
        return null
    }

    private fun pointerIcon(): PointerIcon? = compose.runOnIdle {
        requireNotNull(composeView(compose.activity.window.decorView)).pointerIcon
    }

    @Test fun cursorChangesUpdateTheNativePointerWhileHovered() {
        val style = mutableStateOf(TW.Cursor.Default)
        compose.setContent { Box(Modifier.size(120.dp, 60.dp).cursor(style.value).testTag("target")) }
        compose.onNodeWithTag("target").performMouseInput { enter(center) }
        val cases = listOf(TW.Cursor.Default to PointerIcon.TYPE_ARROW, TW.Cursor.Pointer to PointerIcon.TYPE_HAND,
            TW.Cursor.Text to PointerIcon.TYPE_TEXT, TW.Cursor.VerticalText to PointerIcon.TYPE_VERTICAL_TEXT,
            TW.Cursor.Crosshair to PointerIcon.TYPE_CROSSHAIR, TW.Cursor.Grab to PointerIcon.TYPE_GRAB,
            TW.Cursor.Grabbing to PointerIcon.TYPE_GRABBING, TW.Cursor.ZoomIn to PointerIcon.TYPE_ZOOM_IN,
            TW.Cursor.ZoomOut to PointerIcon.TYPE_ZOOM_OUT, TW.Cursor.ColResize to PointerIcon.TYPE_HORIZONTAL_DOUBLE_ARROW,
            TW.Cursor.RowResize to PointerIcon.TYPE_VERTICAL_DOUBLE_ARROW, TW.Cursor.None to PointerIcon.TYPE_NULL,
            TW.Cursor.ContextMenu to PointerIcon.TYPE_CONTEXT_MENU, TW.Cursor.Alias to PointerIcon.TYPE_ALIAS,
            TW.Cursor.Copy to PointerIcon.TYPE_COPY, TW.Cursor.NoDrop to PointerIcon.TYPE_NO_DROP,
            TW.Cursor.NotAllowed to PointerIcon.TYPE_NO_DROP,
            TW.Cursor.NResize to PointerIcon.TYPE_VERTICAL_DOUBLE_ARROW, TW.Cursor.SResize to PointerIcon.TYPE_VERTICAL_DOUBLE_ARROW,
            TW.Cursor.EResize to PointerIcon.TYPE_HORIZONTAL_DOUBLE_ARROW, TW.Cursor.WResize to PointerIcon.TYPE_HORIZONTAL_DOUBLE_ARROW,
            TW.Cursor.NeResize to PointerIcon.TYPE_TOP_RIGHT_DIAGONAL_DOUBLE_ARROW, TW.Cursor.SwResize to PointerIcon.TYPE_TOP_RIGHT_DIAGONAL_DOUBLE_ARROW,
            TW.Cursor.NwResize to PointerIcon.TYPE_TOP_LEFT_DIAGONAL_DOUBLE_ARROW, TW.Cursor.SeResize to PointerIcon.TYPE_TOP_LEFT_DIAGONAL_DOUBLE_ARROW,
            TW.Cursor.NsResize to PointerIcon.TYPE_VERTICAL_DOUBLE_ARROW, TW.Cursor.EwResize to PointerIcon.TYPE_HORIZONTAL_DOUBLE_ARROW,
            TW.Cursor.NeswResize to PointerIcon.TYPE_TOP_RIGHT_DIAGONAL_DOUBLE_ARROW, TW.Cursor.NwseResize to PointerIcon.TYPE_TOP_LEFT_DIAGONAL_DOUBLE_ARROW)
        for ((value, expected) in cases) {
            compose.runOnIdle { style.value = value }
            assertEquals(value.toString(), PointerIcon.getSystemIcon(compose.activity, expected), pointerIcon())
        }
        compose.onNodeWithTag("target").performMouseInput { exit() }
    }

    @Test fun forcedCursorUpdatesPreserveNativeTextInputFocusAndSelection() {
        val style = mutableStateOf(TW.Cursor.Pointer)
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            input = rememberTextFieldState()
            BasicTextField(input, Modifier.size(200.dp, 40.dp).cursor(style.value, overrideDescendants = true).testTag("input"))
        }
        compose.onNodeWithTag("input").performClick().performTextInput("Kott")
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        compose.onNodeWithTag("input").performMouseInput { enter(center) }
        for ((value, expected) in listOf(TW.Cursor.Pointer to PointerIcon.TYPE_HAND,
            TW.Cursor.Text to PointerIcon.TYPE_TEXT, TW.Cursor.None to PointerIcon.TYPE_NULL,
            TW.Cursor.Copy to PointerIcon.TYPE_COPY, TW.Cursor.NotAllowed to PointerIcon.TYPE_NO_DROP,
            TW.Cursor.NeResize to PointerIcon.TYPE_TOP_RIGHT_DIAGONAL_DOUBLE_ARROW)) {
            compose.runOnIdle { style.value = value }
            assertEquals(PointerIcon.getSystemIcon(compose.activity, expected), pointerIcon())
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kott")
            compose.runOnIdle { assertEquals(TextRange(1, 3), input.selection) }
        }
        compose.onNodeWithTag("input").performMouseInput { exit() }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
    @Test fun childCursorStylesWinUnlessTheParentExplicitlyOverridesThem() {
        val force = mutableStateOf(false)
        compose.setContent {
            Box(Modifier.size(120.dp, 60.dp).cursor(TW.Cursor.Pointer, force.value).testTag("parent")) {
                Box(Modifier.size(60.dp).cursor(TW.Cursor.Text).testTag("child"))
            }
        }
        compose.onNodeWithTag("parent").performMouseInput {
            enter(androidx.compose.ui.geometry.Offset(width * .75f, height * .5f))
        }
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_HAND), pointerIcon())
        compose.onNodeWithTag("child").performMouseInput { moveTo(center) }
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_TEXT), pointerIcon())
        compose.runOnIdle { force.value = true }
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_HAND), pointerIcon())
        compose.runOnIdle { force.value = false }
        assertEquals(PointerIcon.getSystemIcon(compose.activity, PointerIcon.TYPE_TEXT), pointerIcon())
        compose.onNodeWithTag("parent").performMouseInput { exit() }
    }

}
