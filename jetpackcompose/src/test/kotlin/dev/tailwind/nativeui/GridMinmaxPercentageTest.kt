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
class GridMinmaxPercentageTest {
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

    private data class Case(val track: TW.GridTrack, val column: Int, val cyclicColumn: Int, val row: Int, val cyclicRow: Int)
    private val cases = listOf(
        Case(TW.GridTrack.MinMax(TW.GridMinimum.Percent(25f), TW.GridMaximum.MaxContent),120,120,80,80),
        Case(TW.GridTrack.MinMax(TW.GridMinimum.MinContent,TW.GridMaximum.Percent(25f)),50,42,80,80),
        Case(TW.GridTrack.MinMax(TW.GridMinimum.Percent(25f),TW.GridMaximum.Percent(50f)),100,84,100,64),
        Case(TW.GridTrack.MinMax(TW.GridMinimum.Percent(125f),TW.GridMaximum.Percent(10f)),250,210,250,160),
        Case(TW.GridTrack.MinMax(0f,TW.GridMaximum.Percent(25f)),50,42,50,32),
        Case(TW.GridTrack.MinMax(TW.GridMinimum.Percent(25f),1f),152,120,152,80),
        Case(TW.GridTrack.MinMax(TW.GridMinimum.Percent(25f),TW.GridMaximum.Auto),152,120,152,80),
        Case(TW.GridTrack.MinMax(TW.GridMinimum.Percent(25f),TW.GridMaximum.Points(20f)),50,20,50,20),
        Case(TW.GridTrack.MinMax(TW.GridMinimum.Percent(0f),TW.GridMaximum.Percent(0f)),0,0,0,0))

    @Test fun independentPercentageBoundsAndCyclicColumnsKeepRtlAndContainerSize() {
        val selected = mutableStateOf(0); val width = mutableStateOf<Int?>(200); val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides if(rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier=(width.value?.let { Modifier.width(it.dp) } ?: Modifier.wrapContentWidth(unbounded=true)).testTag("grid"),
                    measurePolicy=TW.grid(listOf(cases[selected.value].track,TW.GridTrack.Points(40f)),listOf(TW.GridTrack.Points(20f),TW.GridTrack.Points(20f)),gapX=2),content={
                        Contract(Modifier.minW(0).gridItem(row=1,column=1))
                        Box(Modifier.wFull().hFull().gridItem(row=2,column=1).testTag("track"))
                        Box(Modifier.wFull().hFull().gridItem(row=2,column=2).testTag("next"))
                    })
            }
        }
        for(i in cases.indices) for(w in listOf(200,null)) for(r in listOf(false,true)) {
            compose.runOnIdle { selected.value=i; width.value=w; rtl.value=r }
            val t=compose.onNodeWithTag("track").getUnclippedBoundsInRoot();val n=compose.onNodeWithTag("next").getUnclippedBoundsInRoot()
            assertEquals((if(w==null) cases[i].cyclicColumn else cases[i].column).dp,t.right-t.left)
            val g=compose.onNodeWithTag("grid").getUnclippedBoundsInRoot();assertEquals((w?:if(i==7)68 else 168).dp,g.right-g.left)
            assertEquals(8.dp,if(r) t.left-n.right else n.left-t.right)
        }
    }

    @Test fun percentageRowsRetainLaidOutBlockMinimumAndCyclicReference() {
        val selected=mutableStateOf(0);val height=mutableStateOf<Int?>(200)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Layout(modifier=(height.value?.let { Modifier.height(it.dp) } ?: Modifier.wrapContentHeight(unbounded=true)).testTag("grid"),
                measurePolicy=TW.grid(listOf(TW.GridTrack.Points(120f),TW.GridTrack.Points(1f)),listOf(cases[selected.value].track,TW.GridTrack.Points(40f)),gapY=2),content={
                    Contract(Modifier.gridItem(row=1,column=1),maximumHeight=80)
                    Box(Modifier.wFull().hFull().gridItem(row=1,column=2).testTag("track"))
                })
        }}
        for(i in cases.indices) for(h in listOf(200,null)) {
            compose.runOnIdle {selected.value=i;height.value=h}
            val t=compose.onNodeWithTag("track").getUnclippedBoundsInRoot();assertEquals((if(h==null)cases[i].cyclicRow else cases[i].row).dp,t.bottom-t.top)
            val g=compose.onNodeWithTag("grid").getUnclippedBoundsInRoot();assertEquals((h?:if(i==7)68 else 128).dp,g.bottom-g.top)
        }
    }

    @Test fun implicitPercentageMinmaxAndSubgridKeepQueryOnlyResolution() {
        val nested=mutableStateOf(false);val width=mutableStateOf<Int?>(200)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Layout(modifier=(width.value?.let{Modifier.width(it.dp)}?:Modifier.wrapContentWidth(unbounded=true)).testTag("grid"),
                measurePolicy=TW.grid(listOf(TW.GridTrack.Points(40f)),listOf(TW.GridTrack.Points(20f),TW.GridTrack.Points(20f)),gapX=2,
                    autoColumns=listOf(TW.GridTrack.MinMax(TW.GridMinimum.Percent(25f),TW.GridMaximum.Percent(50f)))),content={
                    if(nested.value) { val state=rememberSubgridState(); Layout(modifier=Modifier.subgridColumns(state).gridItem(row=1,column=2),measurePolicy=TW.grid(columns=1,rows=listOf(TW.GridTrack.Points(20f)),subgridColumns=state),content={Contract(Modifier.minW(0).gridItem(column=1))}) }
                    else Contract(Modifier.minW(0).gridItem(row=1,column=2))
                    Box(Modifier.wFull().hFull().gridItem(row=2,column=2).testTag("track"))
                })
        }}
        for(n in listOf(false,true)) for(w in listOf(200,null)) {
            compose.runOnIdle {nested.value=n;width.value=w}
            val t=compose.onNodeWithTag("track").getUnclippedBoundsInRoot();assertEquals((if(w==null)84 else 100).dp,t.right-t.left)
            val g=compose.onNodeWithTag("grid").getUnclippedBoundsInRoot();assertEquals((w?:168).dp,g.right-g.left)
        }
    }

    @Test fun percentageBoundsRejectInvalidNumbersAndPermitOverflow() {
        for(value in listOf(Float.NaN,Float.POSITIVE_INFINITY,-1f)) {
            assertTrue(runCatching { TW.GridMinimum.Percent(value) }.isFailure)
            assertTrue(runCatching { TW.GridMaximum.Percent(value) }.isFailure)
        }
        assertEquals(125f,TW.GridMinimum.Percent(125f).value)
        assertEquals(0f,TW.GridMaximum.Percent(0f).value)
    }
    @Test fun changingPercentageMinmaxKeepsNativeImeSelectionAndComposition() {
        val track = mutableStateOf<TW.GridTrack>(TW.GridTrack.MinMax(TW.GridMinimum.Auto,1f))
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
        for (value in cases.map { it.track }) {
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
