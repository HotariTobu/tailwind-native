package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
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
class ElementNativeMinimumTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Composable private fun Probe(modifier:Modifier, outer:(IntSize)->Unit, source:(IntSize)->Unit,
        input:Boolean=false) {
        CompositionLocalProvider(LocalDensity provides Density(1f)) {
        Layout(content={
            val observed=Modifier.onSizeChanged(outer).then(modifier).onSizeChanged(source)
            if(input) BasicTextField("",{},observed) else Box(observed)
        }) { children, _ ->
            val child=children.single().measure(Constraints())
            layout(child.width,child.height) { child.place(0,0) }
        }
        }
    }
    private fun nativeBounds()=Modifier.widthIn(min=80.dp,max=100.dp).heightIn(min=30.dp,max=50.dp)

    @Test fun unchangedNativeEmptyBoxValidatesMinimumReference() {
        var outer=IntSize.Zero;var source=IntSize.Zero
        compose.setContent { Probe(nativeBounds(),{outer=it},{source=it}) }
        compose.runOnIdle { assertEquals(IntSize(80,30),outer);assertEquals(outer,source) }
    }
    @Test fun neutralOwnerPreservesNativeMinimumOnBothSides() {
        val before=Array(2){IntSize.Zero};val after=Array(2){IntSize.Zero}
        compose.setContent {
            Probe(nativeBounds().boxBorder(),{before[0]=it},{before[1]=it})
            Probe(Modifier.boxBorder().then(nativeBounds()),{after[0]=it},{after[1]=it})
        }
        compose.runOnIdle {
            assertEquals("native outer minimum",IntSize(80,30),before[0])
            assertEquals("original source minimum after neutral owner",IntSize(80,30),before[1])
            assertEquals("native inner minimum",IntSize(80,30),after[0])
            assertEquals(after[0],after[1])
        }
    }
    @Test fun ownMinMaxMeasuresOriginalContentAtItsActualContentBounds() {
        var outer=IntSize.Zero;var source=IntSize.Zero
        compose.setContent { Probe(Modifier.minW(20).maxW(25).minH(7.5).maxH(12.5),{outer=it},{source=it}) }
        compose.runOnIdle { assertEquals(IntSize(80,30),outer);assertEquals(outer,source) }
    }
    @Test fun neutralOwnerPreservesOriginalNativeInputBoundsDuringUpdates() {
        val neutral=mutableStateOf(false)
        var outer=IntSize.Zero;var source=IntSize.Zero;var reference=IntSize.Zero
        compose.setContent {
            Probe(nativeBounds(),{}, {reference=it},input=true)
            Probe(if(neutral.value) nativeBounds().boxBorder() else nativeBounds(),{outer=it},{source=it},input=true)
        }
        for(value in listOf(false,true,false,true)) {
            compose.runOnIdle { neutral.value=value }
            compose.runOnIdle { assertEquals(reference,outer);assertEquals(reference,source) }
        }
    }
    @Test fun ownAutoMaximumConstrainsOriginalInputAndNoneRestoresItsIntrinsicSize() {
        val bounded=mutableStateOf(true)
        var reference=IntSize.Zero;var outer=IntSize.Zero;var source=IntSize.Zero
        compose.setContent {
            Probe(Modifier.heightIn(min=30.dp,max=50.dp),{}, {reference=it},input=true)
            val own=Modifier.minW(20).minH(7.5).maxH(12.5)
                .then(if(bounded.value) Modifier.maxW(25) else Modifier.maxWNone())
            Probe(own,{outer=it},{source=it},input=true)
        }
        for(value in listOf(true,false,true,false)) {
            compose.runOnIdle { bounded.value=value }
            compose.runOnIdle {
                val expected=if(value) IntSize(100,30) else reference
                assertEquals(expected,outer);assertEquals(expected,source)
            }
        }
    }

}
