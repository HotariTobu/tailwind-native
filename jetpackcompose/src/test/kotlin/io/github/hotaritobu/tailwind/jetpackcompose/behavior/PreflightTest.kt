package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.width
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "w800dp-h1200dp-xhdpi")
class PreflightTest {
    @get:Rule
    val composeRule = createComposeRule()

    @Test
    fun preflightProvidesDarkThemeAndBaseTextDefaultsWithOverrideSupport() {
        var darkValue: Boolean? = null
        var defaultPreflight: TextStyle? = null
        var overriddenPreflight: TextStyle? = null
        var inheritedColorPreflight: TextStyle? = null

        composeRule.setContent {
            TWPreflight(dark = true) {
                darkValue = LocalTWDarkTheme.current
                defaultPreflight = TextStyle.Default.preflight()
                overriddenPreflight = TextStyle(fontSize = 22.sp, color = TW.Palette.indigo500).preflight()

                CompositionLocalProvider(
                    LocalTWTextStyle provides TextStyle(color = TW.Palette.rose500),
                ) {
                    TWPreflight {
                        inheritedColorPreflight = TextStyle.Default.preflight()
                    }
                }
            }
        }

        composeRule.waitForIdle()

        assertEquals(true, darkValue)
        assertEquals(16.sp, defaultPreflight?.fontSize)
        assertEquals(1.5.em, defaultPreflight?.lineHeight)
        assertEquals(22.sp, overriddenPreflight?.fontSize)
        assertEquals(TW.Palette.indigo500, overriddenPreflight?.color)
        assertEquals(TW.Palette.rose500, inheritedColorPreflight?.color)
        assertEquals(16.sp, inheritedColorPreflight?.fontSize)
    }

    @Test
    fun caretResolvesDirectThemedAndAutoColorsAndComposesWithTextField() {
        var themedCaret: SolidColor? = null
        val directCaret = TW.caret(TW.Palette.rose500) as SolidColor
        val autoStyled = TW.caretAuto(TextStyle(color = TW.Palette.indigo500)) as SolidColor
        val autoDefault = TW.caretAuto() as SolidColor

        assertEquals(TW.Palette.rose500, directCaret.value)
        assertEquals(TW.Palette.indigo500, autoStyled.value)
        assertEquals(Color.Black, autoDefault.value)

        composeRule.setContent {
            TWTheme(colors = mapOf("color-accent" to TW.Palette.emerald500)) {
                TWPreflight(dark = false) {
                    val accentBrush = TW.caret(TW.ThemeColor("color-accent", TW.Palette.slate500))
                    themedCaret = accentBrush as? SolidColor

                    Column {
                        BasicTextField(
                            value = "Caret field",
                            onValueChange = {},
                            textStyle = TextStyle.Default.preflight(),
                            cursorBrush = accentBrush,
                            modifier = Modifier
                                .width(180.dp)
                                .testTag("caret-field"),
                        )
                    }
                }
            }
        }

        composeRule.waitForIdle()
        assertEquals(TW.Palette.emerald500, themedCaret?.value)

        val bounds = composeRule.onNodeWithTag("caret-field").getUnclippedBoundsInRoot()
        assertEquals(180f, bounds.width.value, 1f)
        assertTrue("Expected positive text field height", bounds.bottom > bounds.top)
    }
}
