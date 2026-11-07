package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk=[31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class FilterNativeConstraintTest {
    @get:Rule val compose=createAndroidComposeRule<ComponentActivity>()
    @Test fun paintOnlyEntryPreservesTheOriginalNativeMinimumAndInnerSize() {
        val amount=mutableStateOf(100)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column {
                Row {
                    Box(Modifier.widthIn(min=100.dp).brightnessPercent(amount.value).size(40.dp).testTag("actual-width").background(Color.Blue))
                    Box(Modifier.widthIn(min=100.dp).size(40.dp).testTag("native-width").background(Color.Blue))
                }
                Row {
                    Box(Modifier.heightIn(min=100.dp).brightnessPercent(amount.value).size(40.dp).testTag("actual-height").background(Color.Blue))
                    Box(Modifier.heightIn(min=100.dp).size(40.dp).testTag("native-height").background(Color.Blue))
                }
            }
        } }
        for(value in listOf(100,75,50,100)) {
            compose.runOnIdle { amount.value=value };compose.waitForIdle()
            for(axis in listOf("width","height")) {
                val native=compose.onNodeWithTag("native-$axis").fetchSemanticsNode().boundsInWindow
                val actual=compose.onNodeWithTag("actual-$axis").fetchSemanticsNode().boundsInWindow
                assertEquals("Independent native $axis minimum positive",100f,if(axis=="width") native.width else native.height,0f)
                assertEquals("Paint-only scope must preserve native $axis width at$value",native.width,actual.width,0f)
                assertEquals("Paint-only scope must preserve native $axis height at$value",native.height,actual.height,0f)
            }
        }
    }
}
