package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertIsNotFocused
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.click
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.roundToInt

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31,37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class VisibilityDeclarationTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun laterVisibleDeclarationRestoresOriginalNativeInputAndAccessibility() {
        val latestHidden = mutableStateOf(false)
        lateinit var state: TextFieldState
        compose.setContent {
            Column {
                BasicTextField(rememberTextFieldState("control"),Modifier.size(180.dp,40.dp).testTag("control"))
                state = rememberTextFieldState("native")
                BasicTextField(state, Modifier.size(180.dp,40.dp).invisible(true)
                    .invisible(latestHidden.value).testTag("field"))
            }
        }
        // Match the independent native reference's actual single-tap timing.
        compose.onNodeWithTag("control").performTouchInput {advanceEventTime(android.view.ViewConfiguration.getDoubleTapTimeout().toLong()+1);click(center)}
        compose.onNodeWithTag("control").assertIsFocused()
            .assert(SemanticsMatcher.keyNotDefined(SemanticsProperties.HideFromAccessibility))
        val original = state
        for (hidden in listOf(false,true,false)) {
            compose.runOnIdle { latestHidden.value = hidden }
            compose.waitForIdle()
            compose.runOnIdle { assertSame(original,state); assertEquals("native",state.text.toString()) }
            val field = compose.onNodeWithTag("field",useUnmergedTree=true)
            if (hidden) field.assertIsNotFocused()
            else {
                field.performTouchInput { advanceEventTime(android.view.ViewConfiguration.getDoubleTapTimeout().toLong()+1);click(center) }
                field.assertIsFocused()
                    .assert(SemanticsMatcher.keyNotDefined(SemanticsProperties.HideFromAccessibility))
            }
        }
    }

    @Test fun visibleOverrideDoesNotRemoveCallerFocusAccessibilityOrDisabledRestrictions() {
        val before=FocusRequester();val after=FocusRequester();val disabled=FocusRequester()
        compose.setContent {
            Column {
                BasicTextField(rememberTextFieldState("native disabled"),Modifier.testTag("nativeDisabled"),enabled=false)
                BasicTextField(rememberTextFieldState("before"),Modifier.focusProperties {canFocus=false}
                    .semantics {hideFromAccessibility()}.invisible(true).invisible(false).focusRequester(before).testTag("before"))
                BasicTextField(rememberTextFieldState("after"),Modifier.invisible(true).invisible(false)
                    .focusProperties {canFocus=false}.semantics {hideFromAccessibility()}.focusRequester(after).testTag("after"))
                BasicTextField(rememberTextFieldState("disabled"),Modifier.invisible(true).invisible(false)
                    .focusRequester(disabled).testTag("disabled"),enabled=false)
            }
        }
        compose.runOnIdle {before.requestFocus();after.requestFocus();disabled.requestFocus()}
        for(tag in listOf("before","after"))compose.onNodeWithTag(tag).assertIsNotFocused()
        for(tag in listOf("nativeDisabled","disabled"))compose.onNodeWithTag(tag).assertIsNotEnabled()
            .assert(SemanticsMatcher("No native focused target") {it.config.getOrNull(SemanticsProperties.Focused)!=true})
        for(tag in listOf("before","after"))compose.onNodeWithTag(tag,useUnmergedTree=true)
            .assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.HideFromAccessibility))
    }

    @Test fun latestOpacityDeclarationReplacesOnlyUtilityGroupAlpha() {
        val latest=mutableStateOf(100)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Row(Modifier.bg(Color.White)) {
                    Box(Modifier.size(40.dp).graphicsLayer {alpha=.5f}.testTag("native").bg(Color.Black))
                    Box(Modifier.size(40.dp).opacityPercent(50).graphicsLayer {alpha=.5f}
                        .opacityPercent(latest.value).testTag("utility").bg(Color.Black))
                }
            }
        }
        for(percent in listOf(100,25,100)) {
            compose.runOnIdle {latest.value=percent}
            compose.waitForIdle()
            val reference=compose.onNodeWithTag("native").fetchSemanticsNode().boundsInWindow
            val target=compose.onNodeWithTag("utility").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val view=compose.activity.window.decorView
                val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    val native=bitmap.getPixel(reference.center.x.roundToInt(),reference.center.y.roundToInt())
                    val actual=bitmap.getPixel(target.center.x.roundToInt(),target.center.y.roundToInt())
                    assertTrue("Independent native alpha must paint a translucent black pixel",android.graphics.Color.red(native) in 1..254)
                    if(percent==100)assertEquals("Caller native alpha remains exactly once",native,actual)
                    else assertTrue(android.graphics.Color.red(actual)>android.graphics.Color.red(native))
                } finally {bitmap.recycle()}
            }
        }
    }

    @Test fun insertingAndRemovingLaterDeclarationsRefreshesTheOriginalOwner() {
        val override = mutableStateOf(false)
        val request = FocusRequester()
        lateinit var state: TextFieldState
        compose.setContent {
            state=rememberTextFieldState("kept")
            BasicTextField(state,Modifier.invisible(true)
                .then(if(override.value)Modifier.invisible(false)else Modifier)
                .focusRequester(request).testTag("conditional"))
        }
        val original=state
        for(visible in listOf(false,true,false,true)) {
            compose.runOnIdle {override.value=visible}
            compose.waitForIdle()
            compose.runOnIdle {assertSame(original,state);request.requestFocus()}
            val field=compose.onNodeWithTag("conditional",useUnmergedTree=true)
            if(visible)field.assertIsFocused().assert(SemanticsMatcher.keyNotDefined(SemanticsProperties.HideFromAccessibility))
            else field.assertIsNotFocused().assert(SemanticsMatcher.keyIsDefined(SemanticsProperties.HideFromAccessibility))
        }
        compose.onNodeWithTag("conditional").performTextInputSelection(TextRange(1,3))
        compose.onNodeWithTag("conditional").performTextInput("X")
        compose.onNodeWithTag("conditional").assertTextEquals("kXt")
    }

    @Test fun opacityOwnersDoNotMergeAcrossNativeChildLayouts() {
        val override=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Row(Modifier.bg(Color.White)) {
                    Box(Modifier.size(40.dp).graphicsLayer {alpha=.5f}.bg(Color.Black).testTag("reference"))
                    Box(Modifier.size(40.dp).opacityPercent(50)) {
                        Box(Modifier.size(40.dp).opacityPercent(100).bg(Color.Black).testTag("child"))
                    }
                    Box(Modifier.size(40.dp).opacityPercent(50)
                        .then(if(override.value)Modifier.opacityPercent(100)else Modifier).bg(Color.Black).testTag("conditionalAlpha"))
                }
            }
        }
        for(full in listOf(false,true,false)) {
            compose.runOnIdle {override.value=full}
            compose.waitForIdle()
            val bounds=listOf("reference","child","conditionalAlpha").map {compose.onNodeWithTag(it).fetchSemanticsNode().boundsInWindow}
            compose.runOnIdle {
                val view=compose.activity.window.decorView
                val bitmap=Bitmap.createBitmap(view.width,view.height,Bitmap.Config.ARGB_8888)
                try {
                    view.draw(Canvas(bitmap))
                    val pixels=bounds.map {bitmap.getPixel(it.center.x.roundToInt(),it.center.y.roundToInt())}
                    assertTrue(android.graphics.Color.red(pixels[0]) in 1..254)
                    assertEquals("Child alpha100 cannot undo its parent's alpha50",pixels[0],pixels[1])
                    assertEquals(if(full)android.graphics.Color.BLACK else pixels[0],pixels[2])
                } finally {bitmap.recycle()}
            }
        }
    }
}
