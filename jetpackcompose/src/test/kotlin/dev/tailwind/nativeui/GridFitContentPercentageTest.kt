package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import android.view.inputmethod.EditorInfo
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertSame
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.GraphicsMode
import org.robolectric.annotation.Config

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class GridFitContentPercentageTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    // Native inline intrinsic widths are explicit; compressible height is not a CSS block content minimum.
    @Composable private fun Contract(modifier: Modifier = Modifier, minimum: Int = 20, maximum: Int = 120,
                                     minimumHeight: Int = 20, maximumHeight: Int = 20) {
        val policy = remember(minimum, maximum, minimumHeight, maximumHeight) {
            object : MeasurePolicy {
                override fun MeasureScope.measure(measurables: List<Measurable>, constraints: Constraints): MeasureResult =
                    layout(constraints.constrainWidth(maximum), constraints.constrainHeight(maximumHeight)) {}
                override fun IntrinsicMeasureScope.minIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int) = minimum
                override fun IntrinsicMeasureScope.maxIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int) = maximum
                override fun IntrinsicMeasureScope.minIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int) = minimumHeight
                override fun IntrinsicMeasureScope.maxIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int) = maximumHeight
            }
        }
        Layout(content = {}, modifier = modifier, measurePolicy = policy)
    }

    @Test fun intrinsicFractionQueriesRestoreNestedValuesAndNeverPublishProvisionalState() {
        val context = TWFractionContext()
        context.resolve(false, 8)
        var writes = 0
        androidx.compose.runtime.snapshots.Snapshot.observe(null, { writes++ }) {
            val outer = context.beginQuery()
            try {
                context.resolve(false, 120)
                assertEquals(TWFractionResolution(false, 120), context.resolution)
                try {
                    val inner = context.beginQuery()
                    try {
                        context.clear()
                        assertEquals(null, context.resolution)
                        context.resolve(true, 80)
                        assertEquals(TWFractionResolution(true, 80), context.resolution)
                        throw IllegalStateException("Query failure")
                    } finally { inner.close() }
                } catch (_: IllegalStateException) { }
                assertEquals(TWFractionResolution(false, 120), context.resolution)
            } finally { outer.close() }
            assertEquals(TWFractionResolution(false, 8), context.resolution)
            assertEquals(0, writes)
            context.resolve(false, 16)
            assertEquals(TWFractionResolution(false, 16), context.resolution)
            assertEquals(1, writes)
        }
    }

    @Test fun columnCapsUseContainerBeforeGapsAndResolveCyclicPlacement() {
        val percent = mutableStateOf(25f)
        val definite = mutableStateOf(true)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = (if (definite.value) Modifier.width(200.dp) else Modifier.wrapContentWidth(unbounded = true)).testTag("grid"),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.FitContentPercent(percent.value), TW.GridTrack.Points(40f)),
                        listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f)), gapX = 2), content = {
                        Contract(Modifier.gridItem(row = 1, column = 1))
                        Box(Modifier.wFull().hFull().gridItem(row = 2, column = 1).testTag("track"))
                        Box(Modifier.wFull().hFull().gridItem(row = 2, column = 2).testTag("next"))
                    })
            }
        }
        for (bounded in listOf(true,false)) for (rightToLeft in listOf(false,true)) for (percentage in listOf(0f,25f,150f)) {
            compose.runOnIdle { definite.value = bounded; rtl.value = rightToLeft; percent.value = percentage }
            val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            val track = compose.onNodeWithTag("track").getUnclippedBoundsInRoot()
            val next = compose.onNodeWithTag("next").getUnclippedBoundsInRoot()
            val expected = if (percentage == 0f) 20 else if (percentage == 150f) 120 else if (bounded) 50 else 42
            assertEquals((if (bounded) 200 else 168).dp, grid.right-grid.left)
            assertEquals(expected.dp, track.right-track.left)
            assertEquals(8.dp, if (rightToLeft) track.left-next.right else next.left-track.right)
        }
    }

    @Test fun rowCapsPreserveBlockMinimumAndUseIntrinsicContainerReference() {
        val percent = mutableStateOf(25f)
        val definite = mutableStateOf(true)
        val explicit = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier = (if (definite.value) Modifier.height(200.dp) else Modifier.wrapContentHeight(unbounded = true)).width(81.dp).testTag("grid"),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.Points(80f), TW.GridTrack.Points(1f)),
                        listOf(TW.GridTrack.FitContentPercent(percent.value), TW.GridTrack.Points(40f)), gapY = 2), content = {
                        Contract((if (explicit.value) Modifier.minH(5) else Modifier).gridItem(row = 1, column = 1), minimumHeight = 20, maximumHeight = 80)
                        Box(Modifier.wFull().hFull().gridItem(row = 1, column = 2).testTag("track"))
                    })
            }
        }
        for (bounded in listOf(true,false)) for (minimum in listOf(false,true)) for (percentage in listOf(0f,25f,150f)) {
            compose.runOnIdle { definite.value = bounded; explicit.value = minimum; percent.value = percentage }
            val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            val track = compose.onNodeWithTag("track").getUnclippedBoundsInRoot()
            val expected = if (!minimum || percentage == 150f) 80 else if (percentage == 0f) 20 else if (bounded) 50 else 32
            assertEquals((if (bounded) 200 else 128).dp, grid.bottom-grid.top)
            assertEquals(expected.dp, track.bottom-track.top)
        }
    }

    @Test fun percentageCapsPreserveSubgridMinimumAndDoNotStretch() {
        val nested = mutableStateOf(false)
        val definite = mutableStateOf(true)
        val fit = mutableStateOf(true)
        var nestedState: SubgridState? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier = (if (definite.value) Modifier.width(200.dp) else Modifier.wrapContentWidth(unbounded = true)).testTag("grid"),
                    measurePolicy = TW.grid(listOf(if (fit.value) TW.GridTrack.FitContentPercent(5f) else TW.GridTrack.Percent(5f), TW.GridTrack.Points(40f)),
                        listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f)), gapX = 2), content = {
                        if (nested.value) {
                            val state = rememberSubgridState()
                            nestedState = state
                            Layout(modifier = Modifier.subgridColumns(state).gridItem(row = 1, column = 1),
                                measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(20f)), subgridColumns = state),
                                content = { Contract(Modifier.minW(0)) })
                        } else Contract(Modifier.minW(0).gridItem(row = 1, column = 1))
                        Box(Modifier.wFull().hFull().gridItem(row = 2, column = 1).testTag("track"))
                    })
            }
        }
        for (bounded in listOf(true,false)) for (subgrid in listOf(false,true)) for (capped in listOf(true,false)) {
            compose.runOnIdle { definite.value = bounded; nested.value = subgrid; fit.value = capped }
            val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            val track = compose.onNodeWithTag("track").getUnclippedBoundsInRoot()
            assertEquals((if (bounded) 200 else 168).dp, grid.right-grid.left)
            assertEquals((if (bounded) 10 else 8).dp, track.right-track.left)
            if (subgrid) compose.runOnIdle {
                assertEquals(listOf(if (bounded) 10 else 8), requireNotNull(nestedState).columnsConfiguration?.sizes)
                assertEquals(null, requireNotNull(nestedState).columnQuery)
            }
        }
    }

    @Test fun percentageLimitsResolveForImplicitRowsAndColumns() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier = Modifier.width(200.dp).height(200.dp),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.Points(40f)), listOf(TW.GridTrack.Points(40f)), gap = 2,
                        autoColumns = listOf(TW.GridTrack.FitContentPercent(25f)), autoRows = listOf(TW.GridTrack.FitContentPercent(25f))), content = {
                        Contract(Modifier.minH(5).gridItem(row = 2, column = 2), maximumHeight = 80)
                        Box(Modifier.wFull().hFull().gridItem(row = 2, column = 2).testTag("track"))
                    })
            }
        }
        val track = compose.onNodeWithTag("track").getUnclippedBoundsInRoot()
        assertEquals(50.dp, track.right-track.left)
        assertEquals(50.dp, track.bottom-track.top)
    }

    @Test fun changingPercentageCapsKeepsNativeImeSelectionAndComposition() {
        val track = mutableStateOf<TW.GridTrack>(TW.GridTrack.FitContentPercent(80f))
        val focus = FocusRequester()
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                input = rememberTextFieldState("Kept")
                InterceptPlatformTextInput(interceptor) {
                    Layout(modifier = Modifier.width(200.dp).height(40.dp),
                        measurePolicy = TW.grid(listOf(track.value, TW.GridTrack.Fr(1f)), listOf(TW.GridTrack.FitContentPercent(8f))), content = {
                            BasicTextField(input, Modifier.minW(5).minH(5).gridItem(stretchWidth = true).focusRequester(focus).testTag("input"))
                            Box(Modifier.fillMaxSize())
                        })
                }
            }
        }
        compose.runOnIdle { focus.requestFocus() }
        compose.onNodeWithTag("input").performTextInputSelection(TextRange(0, 1))
        val originalRequest = compose.runOnIdle { requireNotNull(request) }
        val originalState = input
        val connection = compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        for (value in listOf(TW.GridTrack.FitContentPercent(0f), TW.GridTrack.FitContentPercent(40f), TW.GridTrack.FitContentPercent(150f),
            TW.GridTrack.FitContentPercent(80f), TW.GridTrack.FitContentPercent(25f))) {
            compose.runOnIdle { track.value = value }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused()
            assertNotNull(compose.onNodeWithTag("input").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange))
            compose.runOnIdle {
                assertSame(originalState, input)
                assertSame(originalRequest, request)
                assertEquals("仮ept", input.text.toString())
                assertEquals(TextRange(1), input.selection)
                assertEquals("仮", connection.getTextBeforeCursor(100, 0).toString())
            }
        }
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.runOnIdle { assertEquals("確ept", input.text.toString()) }
    }

}
