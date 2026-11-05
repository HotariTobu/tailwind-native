package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class ScrollMarginRevealTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun nativeRequestHonorsSignedMarginsWithoutSnapOrLayoutChanges() {
        val margin = mutableStateOf(3)
        val request = BringIntoViewRequester()
        lateinit var state: ScrollState
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                state = rememberScrollState(); scope = rememberCoroutineScope()
                Column(Modifier.size(100.dp).verticalScroll(state).testTag("viewport")) {
                    Spacer(Modifier.height(200.dp))
                    BasicTextField("日本語", {}, Modifier.size(40.dp).testTag("target")
                        .scrollMargin(TW.scrollMargin(bottom = margin.value)).bringIntoViewRequester(request))
                    Spacer(Modifier.height(200.dp))
                }
            }
        }
        val original = state
        for (value in listOf(3, -2, 0)) {
            compose.runOnIdle { margin.value = value; scope.launch { state.scrollTo(0) } }
            compose.waitForIdle()
            compose.runOnIdle { scope.launch { request.bringIntoView() } }
            compose.waitForIdle()
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val target = compose.onNodeWithTag("target").getUnclippedBoundsInRoot()
            assertSame(original, state)
            assertEquals(40f, target.height.value, .01f)
            assertEquals(60f - value * 4, (target.top - viewport.top).value, 1f)
        }
    }

    @Test fun nativeRequestResolvesLogicalMarginsInTheTargetsDirection() {
        val direction = mutableStateOf(LayoutDirection.Ltr)
        val request = BringIntoViewRequester()
        lateinit var state: ScrollState
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides LayoutDirection.Ltr) {
                state = rememberScrollState(); scope = rememberCoroutineScope()
                Row(Modifier.size(100.dp).horizontalScroll(state).testTag("viewport")) {
                    Spacer(Modifier.width(200.dp))
                    CompositionLocalProvider(LocalLayoutDirection provides direction.value) {
                        Box(Modifier.size(40.dp).testTag("target").scrollMargin(TW.scrollMargin(start = 3, end = 1))
                            .bringIntoViewRequester(request))
                    }
                    Spacer(Modifier.width(200.dp))
                }
            }
        }
        for (rtl in listOf(false, true)) {
            compose.runOnIdle { direction.value = if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr; scope.launch { state.scrollTo(0) } }
            compose.waitForIdle()
            compose.runOnIdle { scope.launch { request.bringIntoView() } }
            compose.waitForIdle()
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val target = compose.onNodeWithTag("target").getUnclippedBoundsInRoot()
            assertEquals(if (rtl) 48f else 56f, (target.left - viewport.left).value, 1f)
            assertEquals(40f, target.width.value, .01f)
        }
    }
    @Test fun ancestorMarginDoesNotCompoundAChildsNativeRevealArea() = nestedReveal(true)
    @Test fun ancestorMarginDoesNotAffectAnUnstyledChildsNativeRevealArea() = nestedReveal(false)

    private fun nestedReveal(hasMargin: Boolean) {
        val styled = mutableStateOf(hasMargin)
        val request = BringIntoViewRequester()
        lateinit var state: ScrollState
        lateinit var scope: CoroutineScope
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                state = rememberScrollState(); scope = rememberCoroutineScope()
                Column(Modifier.size(100.dp).verticalScroll(state).testTag("viewport")) {
                    Column(Modifier.scrollMargin(TW.scrollMargin(bottom = 8))) {
                        Spacer(Modifier.height(200.dp))
                        val margin = if (styled.value) Modifier.scrollMargin(TW.scrollMargin(bottom = 2)) else Modifier
                        Box(Modifier.size(40.dp).testTag("target").then(margin).bringIntoViewRequester(request))
                        Spacer(Modifier.height(200.dp))
                    }
                }
            }
        }
        run {
            compose.runOnIdle { scope.launch { state.scrollTo(0) } }
            compose.waitForIdle()
            compose.runOnIdle { scope.launch { request.bringIntoView() } }
            compose.waitForIdle()
            val viewport = compose.onNodeWithTag("viewport").getUnclippedBoundsInRoot()
            val target = compose.onNodeWithTag("target").getUnclippedBoundsInRoot()
            assertEquals("styled=$hasMargin: only the requested target contributes margin",
                if (hasMargin) 52f else 60f, (target.top - viewport.top).value, 1f)
        }
    }

}
