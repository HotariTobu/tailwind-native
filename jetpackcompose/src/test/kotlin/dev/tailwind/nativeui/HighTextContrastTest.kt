package dev.tailwind.nativeui

import android.app.UiModeManager
import android.view.accessibility.AccessibilityManager
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.concurrent.Executor
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import org.robolectric.shadow.api.Shadow
import org.robolectric.shadows.ShadowAccessibilityManager

/** Supplies the API 36 preference and callback missing from Robolectric's platform shadow. */
@Implements(AccessibilityManager::class)
class HighTextContrastManagerShadow : ShadowAccessibilityManager() {
    private val listeners = linkedMapOf<AccessibilityManager.HighContrastTextStateChangeListener, Executor>()
    private var highTextContrast = false
    val utilityListenerCount: Int get() = listeners.keys.count {
        it.javaClass.name.startsWith("dev.tailwind.nativeui.VariantsKt")
    }
    val listenerNames: String get() = listeners.keys.joinToString { it.javaClass.name }
    @Implementation(minSdk = 36)
    fun isHighContrastTextEnabled(): Boolean = highTextContrast
    @Implementation(minSdk = 36)
    fun addHighContrastTextStateChangeListener(executor: Executor, listener: AccessibilityManager.HighContrastTextStateChangeListener) {
        listeners[listener] = executor
    }
    @Implementation(minSdk = 36)
    fun removeHighContrastTextStateChangeListener(listener: AccessibilityManager.HighContrastTextStateChangeListener) {
        listeners.remove(listener)
    }
    fun setHighTextContrast(enabled: Boolean) {
        highTextContrast = enabled
        listeners.toMap().forEach { (listener, executor) -> executor.execute { listener.onHighContrastTextStateChanged(enabled) } }
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37], shadows = [HighTextContrastManagerShadow::class])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class HighTextContrastTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun highTextContrastTakesPrecedenceOverLowerGeneralContrastAndPreservesNativeInput() {
        val manager: HighTextContrastManagerShadow = Shadow.extract(compose.activity.getSystemService(AccessibilityManager::class.java))
        val colorContrast = shadowOf(compose.activity.getSystemService(UiModeManager::class.java))
        colorContrast.setContrast(-.5f)
        val shown = mutableStateOf(true)
        lateinit var state: TextFieldState
        var layout: (() -> TextLayoutResult?)? = null
        compose.setContent {
            if (shown.value) {
                state = rememberTextFieldState("Kept")
                BasicTextField(state, Modifier.width(160.dp).height(50.dp).testTag("input")
                    .contrastMore { this }.contrastLess { this },
                    textStyle = TextStyle(color = Color.Blue, fontSize = 20.sp)
                        .contrastLess { copy(color = Color.Red) }.contrastMore { copy(color = Color.Green) },
                    onTextLayout = { layout = it })
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        val original = state
        fun check(expected: Color) {
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
            compose.runOnIdle {
                assertSame(original, state)
                assertEquals(TextRange(1, 3), state.selection)
                assertEquals(expected, requireNotNull(layout?.invoke()).layoutInput.style.color)
                assertTrue("Utility registers its preference observers: ${manager.listenerNames}", manager.utilityListenerCount > 0)
            }
        }
        check(Color.Red)
        compose.runOnIdle { manager.setHighTextContrast(true) }
        check(Color.Green)
        compose.runOnIdle { manager.setHighTextContrast(false) }
        check(Color.Red)
        compose.runOnIdle { colorContrast.setContrast(0f) }
        check(Color.Blue)
        compose.runOnIdle { manager.setHighTextContrast(true) }
        check(Color.Green)
        compose.runOnIdle { manager.setHighTextContrast(false); colorContrast.setContrast(1f) }
        check(Color.Green)
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
        compose.runOnIdle { shown.value = false }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("Only the utility observers must be removed; Compose retains its own observer: ${manager.listenerNames}", 0, manager.utilityListenerCount) }
    }
}
