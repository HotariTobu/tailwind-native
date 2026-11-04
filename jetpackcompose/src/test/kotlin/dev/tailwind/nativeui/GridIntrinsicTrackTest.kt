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
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.layout.Column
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
class GridIntrinsicTrackTest {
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

    @Test fun indefiniteMinAndFitTracksHonorNativeIntrinsicContracts() {
        val track = mutableStateOf<TW.GridTrack>(TW.GridTrack.MinContent)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(content = { Contract(Modifier.testTag("item")) }, modifier = Modifier.wrapContentWidth(unbounded = true).testTag("grid"),
                    measurePolicy = TW.grid(listOf(track.value), listOf(TW.GridTrack.Points(20f))))
            }
        }
        for ((value, expected) in listOf(TW.GridTrack.MinContent to 20, TW.GridTrack.FitContent(0f) to 20,
            TW.GridTrack.FitContent(50f) to 50, TW.GridTrack.FitContent(200f) to 120, TW.GridTrack.MaxContent to 120)) {
            compose.runOnIdle { track.value = value }
            assertEquals(expected.dp, compose.onNodeWithTag("grid").getUnclippedBoundsInRoot().let { it.right - it.left })
            assertEquals(expected.dp, compose.onNodeWithTag("item").getUnclippedBoundsInRoot().let { it.right - it.left })
        }
    }

    @Test fun explicitInlineMinimumIsSeparateFromMinContentThroughSubgrid() {
        val nested = mutableStateOf(false)
        val fixed = mutableStateOf(false)
        val track = mutableStateOf<TW.GridTrack>(TW.GridTrack.FitContent(10f))
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier = Modifier.wrapContentWidth(unbounded = true),
                    measurePolicy = TW.grid(listOf(track.value), listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f))), content = {
                        if (nested.value) {
                            val state = rememberSubgridState()
                            Layout(modifier = Modifier.subgridColumns(state).gridItem(row = 1, column = 1),
                                measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(20f)), subgridColumns = state), content = {
                                    Contract(Modifier.minW(0))
                                })
                        } else {
                            Contract((if (fixed.value) Modifier.w(15) else Modifier).minW(0).gridItem(row = 1, column = 1))
                        }
                        Box(Modifier.fillMaxSize().gridItem(row = 2, column = 1).testTag("track"))
                    })
            }
        }
        for (subgrid in listOf(false, true)) for ((value, expected) in listOf(TW.GridTrack.FitContent(10f) to 10, TW.GridTrack.MinContent to 20)) {
            compose.runOnIdle { nested.value = subgrid; track.value = value }
            assertEquals(expected.dp, compose.onNodeWithTag("track").getUnclippedBoundsInRoot().let { it.right - it.left })
        }
        compose.runOnIdle { nested.value = false; fixed.value = true; track.value = TW.GridTrack.FitContent(10f) }
        assertEquals(60.dp, compose.onNodeWithTag("track").getUnclippedBoundsInRoot().let { it.right - it.left })
    }

    @Test fun subgridMinimumContributionKeepsItsGapAndWritingDirectionMapping() {
        val state = SubgridState(true)
        state.configureColumns(listOf(0, 0, 0), gap = 8f, rtl = true, intrinsic = true)
        state.reportColumns(listOf(SubgridContribution(0..0, 20f, 120f, 0f)), gap = 0f, rtl = false)
        val value = state.columnContributions.single()
        assertEquals(2..2, value.range)
        assertEquals(16f, value.minimum, 0f)
        assertEquals(116f, value.maximum, 0f)
        assertEquals(-4f, requireNotNull(value.minimumContribution), 0f)
    }

    @Test fun boundedFitTracksRespectAvailableSpaceCapAndNativeMinimum() {
        val width = mutableStateOf(10)
        val minimum = mutableStateOf(20)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(content = { Contract(Modifier.testTag("item"), minimum = minimum.value) },
                    modifier = Modifier.width(width.value.dp),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.FitContent(50f)), listOf(TW.GridTrack.Points(20f))))
            }
        }
        for ((offered, expected) in listOf(10 to 20, 30 to 30, 80 to 50, 200 to 50)) {
            compose.runOnIdle { width.value = offered }
            assertEquals(expected.dp, compose.onNodeWithTag("item").getUnclippedBoundsInRoot().let { it.right - it.left })
        }
        compose.runOnIdle { minimum.value = 80 }
        assertEquals(80.dp, compose.onNodeWithTag("item").getUnclippedBoundsInRoot().let { it.right - it.left })
    }

    @Test fun spanningAutoMinimaAndMaximaMatchIndependentCssDefiniteAndIndefiniteFixtures() {
        val minimum = mutableStateOf(20)
        val bounded = mutableStateOf(true)
        val bothFit = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier = if (bounded.value) Modifier.width(100.dp) else Modifier.wrapContentWidth(unbounded = true),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.FitContent(20f), if (bothFit.value) TW.GridTrack.FitContent(30f) else TW.GridTrack.Auto),
                        listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f)), justifyContent = TW.Justify.Start), content = {
                        Contract(Modifier.gridItem(row = 1, column = 1, columnSpan = 2), minimum.value, 100)
                        Box(Modifier.fillMaxSize().gridItem(row = 2, column = 1).testTag("first"))
                        Box(Modifier.fillMaxSize().gridItem(row = 2, column = 2).testTag("second"))
                    })
            }
        }
        for (definite in listOf(true, false)) for (min in listOf(20, 100)) {
            compose.runOnIdle { bounded.value = definite; minimum.value = min }
            assertEquals((if (min == 100) 50 else 20).dp, compose.onNodeWithTag("first").getUnclippedBoundsInRoot().let { it.right - it.left })
            assertEquals((if (min == 100) 50 else 80).dp, compose.onNodeWithTag("second").getUnclippedBoundsInRoot().let { it.right - it.left })
        }
        compose.runOnIdle { bothFit.value = true; minimum.value = 100 }
        assertEquals(50.dp, compose.onNodeWithTag("first").getUnclippedBoundsInRoot().let { it.right - it.left })
        assertEquals(50.dp, compose.onNodeWithTag("second").getUnclippedBoundsInRoot().let { it.right - it.left })
    }

    @Test fun intrinsicRowLimitsKeepBlockContentAndHonorExplicitMinimums() {
        val track = mutableStateOf<TW.GridTrack>(TW.GridTrack.MinContent)
        val explicit = mutableStateOf(false)
        val outside = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier = Modifier.wrapContentHeight(unbounded = true).testTag("grid"),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.Points(20f)), listOf(track.value)), content = {
                        Contract(if (explicit.value) {
                            if (outside.value) Modifier.testTag("item").gridItem().minH(5) else Modifier.testTag("item").minH(5).gridItem()
                        } else Modifier.testTag("item"), minimumHeight = 20, maximumHeight = 80)
                    })
            }
        }
        for (minimum in listOf(false, true)) for (outer in listOf(false, true)) {
            for ((value, expected) in listOf(TW.GridTrack.MinContent to 80, TW.GridTrack.FitContent(50f) to if (minimum) 50 else 80,
                TW.GridTrack.FitContent(10f) to if (minimum) 20 else 80, TW.GridTrack.MaxContent to 80, TW.GridTrack.Auto to 80)) {
                compose.runOnIdle { track.value = value; explicit.value = minimum; outside.value = outer }
                assertEquals(expected.dp, compose.onNodeWithTag("grid").getUnclippedBoundsInRoot().let { it.bottom - it.top })
                assertEquals(expected.dp, compose.onNodeWithTag("item").getUnclippedBoundsInRoot().let { it.bottom - it.top })
            }
        }
    }

    @Test fun spanningRowsUseTheirDeclaredNativeBlockMinimumAndMaximum() {
        val minimum = mutableStateOf(20)
        val bounded = mutableStateOf(true)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier = if (bounded.value) Modifier.height(100.dp) else Modifier.wrapContentHeight(unbounded = true),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f)),
                        listOf(TW.GridTrack.FitContent(20f), TW.GridTrack.Auto), alignContent = TW.Justify.Start), content = {
                        Contract(Modifier.minH(minimum.value / 4).gridItem(row = 1, column = 1, rowSpan = 2), minimum = 20, maximum = 20,
                            minimumHeight = minimum.value, maximumHeight = 100)
                        Box(Modifier.fillMaxSize().gridItem(row = 1, column = 2).testTag("first"))
                        Box(Modifier.fillMaxSize().gridItem(row = 2, column = 2).testTag("second"))
                    })
            }
        }
        for (definite in listOf(true, false)) for (min in listOf(20, 100)) {
            compose.runOnIdle { bounded.value = definite; minimum.value = min }
            assertEquals((if (min == 100) 50 else 20).dp, compose.onNodeWithTag("first").getUnclippedBoundsInRoot().let { it.bottom - it.top })
            assertEquals((if (min == 100) 50 else 80).dp, compose.onNodeWithTag("second").getUnclippedBoundsInRoot().let { it.bottom - it.top })
        }
    }

    @Test fun ordinaryNativeTextKeepsItsFullBlockFloorInNarrowRows() {
        val track = mutableStateOf<TW.GridTrack>(TW.GridTrack.Auto)
        val text = "Alpha beta gamma delta"
        val style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 20.sp, lineHeight = 24.sp)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    BasicText(text, Modifier.width(80.dp).testTag("reference"), style = style)
                    Layout(modifier = Modifier.width(81.dp).height(20.dp),
                        measurePolicy = TW.grid(listOf(TW.GridTrack.Points(80f), TW.GridTrack.Points(1f)), listOf(track.value), alignContent = TW.Justify.Start), content = {
                            BasicText(text, Modifier.gridItem(row = 1, column = 1), style = style)
                            Box(Modifier.fillMaxSize().gridItem(row = 1, column = 2).testTag("row"))
                        })
                }
            }
        }
        for (value in listOf(TW.GridTrack.Auto, TW.GridTrack.MinContent, TW.GridTrack.FitContent(20f))) {
            compose.runOnIdle { track.value = value }
            val reference = compose.onNodeWithTag("reference").getUnclippedBoundsInRoot()
            val row = compose.onNodeWithTag("row").getUnclippedBoundsInRoot()
            assertEquals(reference.bottom - reference.top, row.bottom - row.top)
        }
    }

    @Test fun intrinsicColumnsKeepLogicalPlacementInRtl() {
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.width(160.dp).testTag("grid"),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.FitContent(40f), TW.GridTrack.MinContent), listOf(TW.GridTrack.Points(20f)), justifyContent = TW.Justify.Start), content = {
                        Contract(Modifier.testTag("first"))
                        Contract(Modifier.testTag("second"), minimum = 30, maximum = 90)
                    })
            }
        }
        for (rightToLeft in listOf(false, true)) {
            compose.runOnIdle { rtl.value = rightToLeft }
            val grid = compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val second = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            assertEquals(40.dp, first.right - first.left); assertEquals(30.dp, second.right - second.left)
            assertEquals((if (rightToLeft) 120 else 0).dp, first.left - grid.left)
            assertEquals((if (rightToLeft) 90 else 40).dp, second.left - grid.left)
        }
    }

    @Test fun changingIntrinsicTracksKeepsNativeImeSelectionAndComposition() {
        val track = mutableStateOf<TW.GridTrack>(TW.GridTrack.FitContent(80f))
        val focus = FocusRequester()
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                input = rememberTextFieldState("Kept")
                InterceptPlatformTextInput(interceptor) {
                    Layout(modifier = Modifier.width(200.dp).height(40.dp),
                        measurePolicy = TW.grid(listOf(track.value, TW.GridTrack.Fr(1f)), listOf(TW.GridTrack.FitContent(8f))), content = {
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
        for (value in listOf(TW.GridTrack.FitContent(0f), TW.GridTrack.FitContent(40f), TW.GridTrack.MinContent,
            TW.GridTrack.FitContent(80f), TW.GridTrack.MaxContent)) {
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

    @Test fun cappedSpanningGrowthFreezesAndRedistributesWithoutItemOrderDependence() {
        val contributions = listOf((0..2) to 150f, (1..2) to 110f)
        for (values in listOf(contributions, contributions.reversed())) {
            val bases = mutableListOf(10f, 10f, 10f)
            gridGrowIntrinsic(bases, listOf(true, true, true), values, 8f, listOf(20f, 30f, Float.POSITIVE_INFINITY))
            assertEquals(listOf(20f, 30f, 84f), bases)
        }
    }
}
