package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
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
class StackingTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeOverlapDrawingAndPhysicalHitsFollowSignedAndRepeatedZValues() {
        val order = mutableStateOf(1)
        var firstClicks = 0
        var secondClicks = 0
        compose.setContent {
            Box(Modifier.size(80.dp).testTag("stack")) {
                Box(Modifier.size(80.dp).z(100).background(Color.Red).z(order.value)
                    .clickable { firstClicks++ }.testTag("first"))
                Box(Modifier.size(80.dp).background(Color.Blue).clickable { secondClicks++ }.testTag("second"))
            }
        }
        for (z in listOf(1, -1, 0, 50, -50)) {
            compose.runOnIdle { order.value = z }
            val bounds = compose.onNodeWithTag("stack").fetchSemanticsNode().boundsInWindow
            val expected = if (z > 0) android.graphics.Color.RED else android.graphics.Color.BLUE
            compose.runOnIdle {
                val view = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    assertEquals(expected, bitmap.getPixel(bounds.center.x.roundToInt(), bounds.center.y.roundToInt()))
                } finally { bitmap.recycle() }
            }
            val beforeFirst = firstClicks
            val beforeSecond = secondClicks
            compose.onNodeWithTag("stack").performTouchInput { click(center) }
            compose.runOnIdle {
                assertEquals(beforeFirst + if (z > 0) 1 else 0, firstClicks)
                assertEquals(beforeSecond + if (z > 0) 0 else 1, secondClicks)
            }
        }
    }

    @Test fun zChangesKeepTheStandardInputStateFocusSelectionAndEditBehavior() {
        val order = mutableStateOf(1)
        lateinit var current: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            current = rememberTextFieldState("Kept")
            Box(Modifier.size(200.dp, 80.dp)) {
                BasicTextField(current, Modifier.size(200.dp, 80.dp).z(order.value).testTag("input"))
                Box(Modifier.size(1.dp).zAuto())
            }
        }
        compose.onNodeWithTag("input").performClick()
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(1, 3))
        val original = current
        for (z in listOf(-10, 0, 20, -1, 1)) {
            compose.runOnIdle { order.value = z }
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle { assertSame(original, current); assertEquals(TextRange(1, 3), current.selection) }
        }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
}
