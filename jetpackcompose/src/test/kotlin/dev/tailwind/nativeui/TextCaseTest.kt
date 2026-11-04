package dev.tailwind.nativeui

import android.content.res.Configuration
import android.os.LocaleList
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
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
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.sp
import java.util.Locale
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
class TextCaseTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeTextCaseTracksLocaleConditionsAndFontScaleWithoutReplacingInput() {
        val active = mutableStateOf(false)
        val fontScale = mutableStateOf(1f)
        val source = "istanbul Straße Iİ"
        val layouts = mutableMapOf<String, TextLayoutResult>()
        lateinit var input: androidx.compose.foundation.text.input.TextFieldState
        compose.setContent {
            val density = LocalDensity.current.density
            CompositionLocalProvider(LocalDensity provides Density(density, fontScale.value)) {
                input = rememberTextFieldState("Kept")
                Column {
                    BasicText(TW.uppercase(source, active.value), Modifier.testTag("upper"),
                        TextStyle(fontSize = 16.sp), onTextLayout = { layouts["upper"] = it })
                    BasicText(TW.lowercase(source, active.value), Modifier.testTag("lower"),
                        TextStyle(fontSize = 16.sp), onTextLayout = { layouts["lower"] = it })
                    BasicTextField(input, Modifier.testTag("input"))
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 3))
        for (locale in listOf("en-US", "tr-TR", "de-DE")) for (enabled in listOf(false, true, false))
            for (scale in listOf(1f, 2f)) {
                val nativeLocale = Locale.forLanguageTag(locale)
                compose.runOnIdle {
                    val configuration = Configuration(compose.activity.resources.configuration).apply {
                        setLocales(LocaleList(nativeLocale))
                    }
                    compose.activity.window.decorView.dispatchConfigurationChanged(configuration)
                    active.value = enabled
                    fontScale.value = scale
                }
                val upper = if (enabled) source.uppercase(nativeLocale) else source
                val lower = if (enabled) source.lowercase(nativeLocale) else source
                compose.onNodeWithTag("upper").assertTextEquals(upper)
                compose.onNodeWithTag("lower").assertTextEquals(lower)
                compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("Kept")
                compose.runOnIdle {
                    assertEquals(upper, requireNotNull(layouts["upper"]).layoutInput.text.text)
                    assertEquals(lower, requireNotNull(layouts["lower"]).layoutInput.text.text)
                    assertEquals(scale, requireNotNull(layouts["upper"]).layoutInput.density.fontScale, .001f)
                    assertEquals(TextRange(1, 3), input.selection)
                }
            }
        compose.onNodeWithTag("input").performTextInput("XX")
        compose.onNodeWithTag("input").assertTextEquals("KXXt")
    }
}
