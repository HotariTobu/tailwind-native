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
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.unit.IntSize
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
class GridMinmaxIntrinsicTest {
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

    @Test fun intrinsicMinimumsRemainDistinctWithFrMaximumAndExplicitZero() {
        val minimum = mutableStateOf<TW.GridMinimum>(TW.GridMinimum.Auto)
        val width = mutableStateOf(40)
        val zero = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier = Modifier.width(width.value.dp),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.MinMax(minimum.value, 1f), TW.GridTrack.Points(40f)),
                        listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f)), gapX = 2), content = {
                        Contract((if (zero.value) Modifier.minW(0) else Modifier).gridItem(row = 1, column = 1))
                        Box(Modifier.wFull().hFull().gridItem(row = 2, column = 1).testTag("track"))
                    })
            }
        }
        for (available in listOf(40,200)) for (value in listOf(TW.GridMinimum.Auto,TW.GridMinimum.MinContent,TW.GridMinimum.MaxContent)) for (explicit in listOf(false,true)) {
            compose.runOnIdle { width.value = available; minimum.value = value; zero.value = explicit }
            val track = compose.onNodeWithTag("track").getUnclippedBoundsInRoot()
            val expected = if (available == 200) 152 else if (value == TW.GridMinimum.Auto && explicit) 0 else if (value == TW.GridMinimum.MaxContent) 120 else 20
            assertEquals(expected.dp,track.right-track.left)
        }
    }

    @Test fun maximumFunctionsGrowIndependentlyAndOnlyAutoStretchesWithRtl() {
        val maximum = mutableStateOf<TW.GridMaximum>(TW.GridMaximum.MinContent)
        val width = mutableStateOf<Int?>(40)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = (width.value?.let { Modifier.width(it.dp) } ?: Modifier.wrapContentWidth(unbounded = true)).testTag("grid"),
                    measurePolicy = TW.grid(listOf(TW.GridTrack.MinMax(20f, maximum.value), TW.GridTrack.Points(40f)),
                        listOf(TW.GridTrack.Points(20f),TW.GridTrack.Points(20f)), gapX = 2), content = {
                        Contract(Modifier.gridItem(row = 1,column = 1))
                        Box(Modifier.wFull().hFull().gridItem(row = 2,column = 1).testTag("track"))
                        Box(Modifier.wFull().hFull().gridItem(row = 2,column = 2).testTag("next"))
                    })
            }
        }
        for (available in listOf(40,200,null)) for (value in listOf(TW.GridMaximum.MinContent,TW.GridMaximum.MaxContent,TW.GridMaximum.Auto)) for (rightToLeft in listOf(false,true)) {
            compose.runOnIdle { width.value=available; maximum.value=value; rtl.value=rightToLeft }
            val grid=compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            val track=compose.onNodeWithTag("track").getUnclippedBoundsInRoot()
            val next=compose.onNodeWithTag("next").getUnclippedBoundsInRoot()
            val expected=if(available==40 || value==TW.GridMaximum.MinContent) 20 else if(available==null || value==TW.GridMaximum.MaxContent) 120 else 152
            assertEquals(expected.dp,track.right-track.left)
            assertEquals((available ?: (expected+48)).dp,grid.right-grid.left)
            assertEquals(8.dp,if(rightToLeft) track.left-next.right else next.left-track.right)
        }
    }

    @Test fun autoMinimumFixedMaximumRespectsExplicitMinimumAndPreferredWidth() {
        val minimum=mutableStateOf<Int?>(null)
        val preferred=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier=Modifier.width(200.dp),
                    measurePolicy=TW.grid(listOf(TW.GridTrack.MinMax(TW.GridMinimum.Auto,TW.GridMaximum.Points(10f))),listOf(TW.GridTrack.Points(20f),TW.GridTrack.Points(20f))),content={
                        val sized=if(preferred.value) Modifier.w(15) else Modifier
                        Contract((minimum.value?.let { sized.minW(it) } ?: sized).gridItem(row=1,column=1))
                        Box(Modifier.wFull().hFull().gridItem(row=2,column=1).testTag("track"))
                    })
            }
        }
        for(fixed in listOf(false,true)) for(explicit in listOf(null,0,20)) {
            compose.runOnIdle{ preferred.value=fixed; minimum.value=explicit }
            val track=compose.onNodeWithTag("track").getUnclippedBoundsInRoot()
            assertEquals((if(explicit==20)80 else if(fixed)60 else 10).dp,track.right-track.left)
        }
    }

    @Test fun rowMinimumsUseLaidOutBlockHeightUnlessAuthorSetsAnAutomaticMinimum() {
        val minimum=mutableStateOf<TW.GridMinimum>(TW.GridMinimum.Auto)
        val height=mutableStateOf<Int?>(40)
        val explicit=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier=(height.value?.let { Modifier.height(it.dp) } ?: Modifier.wrapContentHeight(unbounded=true)).width(81.dp).testTag("grid"),
                    measurePolicy=TW.grid(listOf(TW.GridTrack.Points(80f),TW.GridTrack.Points(1f)),listOf(TW.GridTrack.MinMax(minimum.value,1f),TW.GridTrack.Points(40f)),gapY=2),content={
                        Contract((if(explicit.value)Modifier.minH(5) else Modifier).gridItem(row=1,column=1),minimumHeight=20,maximumHeight=80)
                        Box(Modifier.wFull().hFull().gridItem(row=1,column=2).testTag("track"))
                    })
            }
        }
        for(available in listOf(40,200,null)) for(value in listOf(TW.GridMinimum.Auto,TW.GridMinimum.MinContent,TW.GridMinimum.MaxContent)) for(author in listOf(false,true)) {
            compose.runOnIdle{ height.value=available; minimum.value=value; explicit.value=author }
            val grid=compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            val track=compose.onNodeWithTag("track").getUnclippedBoundsInRoot()
            val expected=if(available==200)152 else if(available==null)80 else if(author&&value==TW.GridMinimum.Auto)20 else 80
            assertEquals(expected.dp,track.bottom-track.top)
            assertEquals((available?:128).dp,grid.bottom-grid.top)
        }
    }

    @Test fun flexibleSpanMinimumsKeepTheirSourceThroughSubgrid() {
        val minimum=mutableStateOf<TW.GridMinimum>(TW.GridMinimum.Auto)
        val nested=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier=Modifier.width(8.dp),measurePolicy=TW.grid(listOf(TW.GridTrack.MinMax(minimum.value,1f),TW.GridTrack.MinMax(minimum.value,2f)),listOf(TW.GridTrack.Points(20f),TW.GridTrack.Points(20f)),gapX=2),content={
                    if(nested.value) {
                        val state=rememberSubgridState()
                        Layout(modifier=Modifier.subgridColumns(state).gridItem(row=1,column=1,columnSpan=2),
                            measurePolicy=TW.grid(columns=2,rows=listOf(TW.GridTrack.Points(20f)),subgridColumns=state),content={ Contract(Modifier.gridItem(columnSpan=2)) })
                    } else Contract(Modifier.gridItem(row=1,column=1,columnSpan=2))
                    Box(Modifier.wFull().hFull().gridItem(row=2,column=1).testTag("first"))
                    Box(Modifier.wFull().hFull().gridItem(row=2,column=2).testTag("second"))
                })
            }
        }
        for(subgrid in listOf(false,true)) for(value in listOf(TW.GridMinimum.Auto,TW.GridMinimum.MinContent,TW.GridMinimum.MaxContent)) {
            compose.runOnIdle { nested.value=subgrid; minimum.value=value }
            val first=compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val second=compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            val a=if(value==TW.GridMinimum.Auto)0 else if(value==TW.GridMinimum.MinContent)4 else 37
            val b=if(value==TW.GridMinimum.Auto)0 else if(value==TW.GridMinimum.MinContent)8 else 75
            assertEquals(a.dp,first.right-first.left);assertEquals(b.dp,second.right-second.left)
        }
    }

    @Test fun flexibleIntrinsicFloorDistributionIsContinuousAndOrderIndependent() {
        for((factors,expected) in listOf(listOf(1f,2f) to listOf(100f/3,200f/3),listOf(.2f,.3f) to listOf(45f,55f),listOf(0f,0f) to listOf(50f,50f))) {
            val bases=mutableListOf(0f,0f)
            gridGrowFlexibleMinimums(bases,listOf(true,true),factors,listOf((0..1) to 100f),0f)
            bases.zip(expected).forEach { (actual,wanted)->assertEquals(wanted,actual,.0001f) }
        }
        val values=listOf((0..1) to 120f,(1..2) to 90f)
        for(contributions in listOf(values,values.reversed())) {
            val bases=mutableListOf(0f,0f,0f)
            gridGrowFlexibleMinimums(bases,listOf(true,true,true),listOf(1f,2f,1f),contributions,0f)
            assertEquals(listOf(40f,80f,30f),bases)
        }
    }

    @Test fun finiteGrowthLimitsStayFrozenBeforeLargerColumnAndRowSpans() {
        val track=mutableStateOf<TW.GridTrack>(TW.GridTrack.MinMax(0f,TW.GridMaximum.MaxContent))
        val vertical=mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier=Modifier.wrapContentWidth(unbounded=true).wrapContentHeight(unbounded=true).testTag("grid"),
                    measurePolicy=TW.grid(if(vertical.value)listOf(TW.GridTrack.Points(10f),TW.GridTrack.Points(10f)) else listOf(track.value,track.value),
                        if(vertical.value)listOf(track.value,track.value) else listOf(TW.GridTrack.Points(10f),TW.GridTrack.Points(10f))),content={
                        Contract(Modifier.gridItem(row=1,column=1).testTag("first"),minimum=10,maximum=10,minimumHeight=10,maximumHeight=10)
                        if(vertical.value) Contract(Modifier.gridItem(row=1,rowSpan=2,column=2),minimum=10,maximum=10,minimumHeight=100,maximumHeight=100)
                        else Contract(Modifier.gridItem(row=2,column=1,columnSpan=2),minimum=30,maximum=100,minimumHeight=10,maximumHeight=10)
                    })
            }
        }
        for(axis in listOf(false,true)) for(value in listOf(TW.GridTrack.MinMax(0f,TW.GridMaximum.MaxContent),TW.GridTrack.Auto,TW.GridTrack.MinMax(TW.GridMinimum.MinContent,TW.GridMaximum.MaxContent))) {
            compose.runOnIdle { vertical.value=axis;track.value=value }
            val grid=compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            val first=compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            assertEquals(100.dp,if(axis)grid.bottom-grid.top else grid.right-grid.left)
            assertEquals(10.dp,if(axis)first.bottom-first.top else first.right-first.left)
        }
    }

    @Test fun subunitFractionsResolveTracksAfterMeasuringTheContainer() {
        val width=mutableStateOf<Int?>(null)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Layout(modifier=(width.value?.let { Modifier.width(it.dp) } ?: Modifier.wrapContentWidth(unbounded=true)).testTag("grid"),
                    measurePolicy=TW.grid(listOf(TW.GridTrack.MinMax(TW.GridMinimum.MinContent,.2f),TW.GridTrack.MinMax(TW.GridMinimum.MinContent,.3f)),
                        listOf(TW.GridTrack.Points(20f),TW.GridTrack.Points(20f)),gapX=2),content={
                        Contract(Modifier.gridItem(row=1,column=1,columnSpan=2))
                        Box(Modifier.wFull().hFull().gridItem(row=2,column=1).testTag("first"))
                        Box(Modifier.wFull().hFull().gridItem(row=2,column=2).testTag("second"))
                    })
            }
        }
        for(available in listOf(null,200,64,null)) {
            compose.runOnIdle{ width.value=available }
            val grid=compose.onNodeWithTag("grid").getUnclippedBoundsInRoot()
            val first=compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val second=compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            assertEquals((available?:64).dp,grid.right-grid.left)
            assertEquals((if(available==200)38 else 11).dp,first.right-first.left)
            assertEquals((if(available==200)58 else 17).dp,second.right-second.left)
            assertEquals(8.dp,second.left-first.right)
        }
    }

    @Test fun viewportPreferredSizesRemainDefiniteForAutomaticFlexibleMinimums() {
        val vertical = mutableStateOf(false)
        val viewport = mutableStateOf(200)
        val info = object : WindowInfo {
            override val isWindowFocused = true
            override val containerSize: IntSize get() = IntSize(viewport.value, viewport.value)
        }
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f), LocalWindowInfo provides info) {
                val flexible = listOf(TW.GridTrack.MinMax(TW.GridMinimum.Auto, 1f), TW.GridTrack.MinMax(TW.GridMinimum.Auto, 2f))
                val fixed = listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f))
                Layout(modifier = Modifier.width((if (vertical.value) 40 else 8).dp).height((if (vertical.value) 8 else 40).dp),
                    measurePolicy = TW.grid(if (vertical.value) fixed else flexible, if (vertical.value) flexible else fixed,
                        gapX = if (vertical.value) 0 else 2, gapY = if (vertical.value) 2 else 0), content = {
                        val preferred = if (vertical.value) Modifier.hViewport(.5f) else Modifier.wViewport(.5f)
                        Contract(preferred.gridItem(row = 1, column = 1, rowSpan = if (vertical.value) 2 else 1,
                            columnSpan = if (vertical.value) 1 else 2).testTag("preferred"))
                        Box(Modifier.wFull().hFull().gridItem(row = if (vertical.value) 1 else 2,
                            column = if (vertical.value) 2 else 1).testTag("first"))
                        Box(Modifier.wFull().hFull().gridItem(row = 2, column = 2).testTag("second"))
                    })
            }
        }
        val actual = mutableListOf<Pair<Float, Float>>()
        for (axis in listOf(false, true)) for (size in listOf(200, 240)) {
            compose.runOnIdle { vertical.value = axis; viewport.value = size }
            val preferred = compose.onNodeWithTag("preferred").getUnclippedBoundsInRoot()
            assertEquals((size / 2).dp, if (axis) preferred.bottom - preferred.top else preferred.right - preferred.left)
            val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val second = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            actual += (if (axis) first.bottom - first.top else first.right - first.left).value to
                (if (axis) second.bottom - second.top else second.right - second.left).value
        }
        assertEquals(listOf(31f to 61f, 37f to 75f, 31f to 61f, 37f to 75f), actual)
    }

    @Test fun changingIntrinsicMinmaxKeepsNativeImeSelectionAndComposition() {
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
        for (value in listOf(TW.GridTrack.MinMax(TW.GridMinimum.Auto, 1f), TW.GridTrack.MinMax(TW.GridMinimum.MinContent, 1f),
            TW.GridTrack.MinMax(TW.GridMinimum.MaxContent, 1f), TW.GridTrack.MinMax(20f, TW.GridMaximum.MinContent),
            TW.GridTrack.MinMax(20f, TW.GridMaximum.MaxContent), TW.GridTrack.MinMax(20f, TW.GridMaximum.Auto))) {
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
