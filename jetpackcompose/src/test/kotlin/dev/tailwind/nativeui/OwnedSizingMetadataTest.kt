package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.node.LayoutModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.LayoutDirection
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private class SizingMetadataTrace { val reads = mutableListOf<TWOwnedSizingDeclarations>() }
private data class SizingMetadataReader(val trace: SizingMetadataTrace) : ModifierNodeElement<SizingMetadataReaderNode>() {
    override fun create() = SizingMetadataReaderNode(trace)
    override fun update(node: SizingMetadataReaderNode) = Unit
}
private class SizingMetadataReaderNode(val trace: SizingMetadataTrace) : Modifier.Node(), LayoutModifierNode {
    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        trace.reads.add(ownedSizingDeclarations())
        val native = measurable.measure(constraints)
        return layout(native.width, native.height) { native.placeRelative(0, 0) }
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class OwnedSizingMetadataTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @Test fun realPublicSizesStayOnTheirNativeOwnerThroughColdReuseAndReorder() {
        val trace = SizingMetadataTrace()
        val reader = Modifier.then(SizingMetadataReader(trace))
        val changed = mutableStateOf(false)
        val order = mutableStateOf(listOf("A", "B"))
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (changed.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column(Modifier.w(70)) {
                    Row(Modifier.width(300.dp).minW(50)) {
                        for (name in order.value) key(name) {
                            val first = name == "A"
                            val width = if (first) if (changed.value) 12 else 10 else 15
                            val maximum = if (first) if (changed.value) 30 else 20 else 25
                            Box(Modifier.weight(1f, fill = false).testTag("owner$name").w(width).then(Modifier.h(10))
                                .padding(3.dp).then(reader).graphicsLayer { translationX = if (changed.value) 7f else 0f }
                                .padding(2.dp).then(Modifier.minW(2).maxW(maximum)).then(Modifier.minH(3).maxH(25))) {
                                Box(Modifier.fillMaxWidth().height(1.dp).testTag("allocation$name"))
                                BasicTextField(name, {}, Modifier.w(125).testTag(name))
                            }
                        }
                    }
                }
            }
        }
        fun expected(width: Int, maximum: Int) = TWOwnedSizingDeclarations(
            before = listOf(TWSizingDeclaration(width = (width * 4).dp, widthKind = TWSizeKind.Fixed),
                TWSizingDeclaration(height = 40.dp, heightKind = TWSizeKind.Fixed)),
            after = listOf(TWSizingDeclaration(minWidth = 8.dp, maxWidth = (maximum * 4).dp),
                TWSizingDeclaration(minHeight = 12.dp, maxHeight = 100.dp)))
        fun verify(values: Set<TWOwnedSizingDeclarations>) {
            compose.runOnIdle {
                assertTrue("The actual public size nodes must be readable before child measurement", trace.reads.isNotEmpty())
                assertEquals(values, trace.reads.toSet())
                println("OWNED_REAL_SIZING ${trace.reads}")
            }
        }
        verify(setOf(expected(10, 20), expected(15, 25)))
        val a = compose.onNodeWithTag("A").getUnclippedBoundsInRoot()
        val b = compose.onNodeWithTag("B").getUnclippedBoundsInRoot()
        assertEquals(500f, a.right.value - a.left.value, 0.01f)
        val fillA=compose.onNodeWithTag("allocationA").getUnclippedBoundsInRoot()
        assertEquals(fillA.left.value, a.left.value, 0.01f)
        assertTrue(a.right > fillA.right)
        assertEquals(30f, compose.onNodeWithTag("allocationA").getUnclippedBoundsInRoot().let { (it.right-it.left).value }, 0.01f)
        assertEquals(40f, compose.onNodeWithTag("ownerA").getUnclippedBoundsInRoot().let { (it.right-it.left).value }, 0.01f)
        assertEquals(500f, b.right.value - b.left.value, 0.01f)
        assertEquals(50f, compose.onNodeWithTag("allocationB").getUnclippedBoundsInRoot().let { (it.right-it.left).value }, 0.01f)
        assertEquals(60f, compose.onNodeWithTag("ownerB").getUnclippedBoundsInRoot().let { (it.right-it.left).value }, 0.01f)
        compose.runOnIdle { trace.reads.clear(); changed.value = true; order.value = listOf("B", "A") }
        verify(setOf(expected(12, 30), expected(15, 25)))
        val updated = compose.onNodeWithTag("A").getUnclippedBoundsInRoot()
        assertEquals(500f, updated.right.value - updated.left.value, 0.01f)
        val updatedFill=compose.onNodeWithTag("allocationA").getUnclippedBoundsInRoot()
        assertEquals(updatedFill.right.value, updated.right.value, 0.01f)
        assertTrue(updated.left < updatedFill.left)
        assertEquals(38f, compose.onNodeWithTag("allocationA").getUnclippedBoundsInRoot().let { (it.right-it.left).value }, 0.01f)
        assertEquals(48f, compose.onNodeWithTag("ownerA").getUnclippedBoundsInRoot().let { (it.right-it.left).value }, 0.01f)
        compose.runOnIdle { trace.reads.clear(); order.value = listOf("A") }
        verify(setOf(expected(12, 30)))
        compose.runOnIdle { trace.reads.clear(); order.value = listOf("A", "B") }
        verify(setOf(expected(12, 30), expected(15, 25)))
    }

    @Test fun intrinsicAndFractionKindsDoNotExportAllocationContexts() {
        val trace = SizingMetadataTrace()
        val reader = Modifier.then(SizingMetadataReader(trace))
        val changed = mutableStateOf(false)
        compose.setContent {
            Column {
                val before = if (changed.value) Modifier.wMax() else Modifier.wFraction(0.5f)
                val after = if (changed.value) Modifier.wMin(null) else Modifier.hMax()
                Box(before.then(reader).then(after)) { BasicTextField("Kinds", {}) }
            }
        }
        compose.runOnIdle {
            assertTrue(trace.reads.isNotEmpty())
            assertTrue(trace.reads.all {
                it.before == listOf(TWSizingDeclaration(widthKind = TWSizeKind.Fraction)) &&
                    it.after == listOf(TWSizingDeclaration(heightKind = TWSizeKind.MaxContent))
            })
        }
        compose.runOnIdle { trace.reads.clear(); changed.value = true }
        compose.runOnIdle {
            assertTrue(trace.reads.isNotEmpty())
            assertTrue(trace.reads.all {
                it.before == listOf(TWSizingDeclaration(widthKind = TWSizeKind.MaxContent)) &&
                    it.after == listOf(TWSizingDeclaration(widthKind = TWSizeKind.MinContent))
            })
        }
    }
}
