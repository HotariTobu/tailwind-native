package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Widths use the independent CSS browser baseline, not a native padding-order oracle. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ElementScopeGeometryTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Composable private fun Probe(modifier: Modifier, report: (IntSize) -> Unit) {
        Layout(content = {
            Box(Modifier.onSizeChanged(report).then(modifier)) { Box(Modifier.size(10.dp, 6.dp)) }
        }) { children, _ ->
            val child = children.single().measure(Constraints())
            layout(child.width, child.height) { child.place(0, 0) }
        }
    }

    @Test fun unstyledNativeReferencesValidateMeasurementFixture() {
        val actual = arrayOf(IntSize.Zero, IntSize.Zero)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column {
                Probe(Modifier) { actual[0] = it }
                Probe(Modifier.padding(3.dp)) { actual[1] = it }
            }
        } }
        compose.runOnIdle {
            assertEquals(IntSize(10, 6), actual[0])
            assertEquals(IntSize(16, 12), actual[1])
        }
    }

    @Test fun ownWidthAndPaddingShareDefaultBorderBoxInBothOrders() {
        val actual = arrayOf(IntSize.Zero, IntSize.Zero)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column {
                Probe(Modifier.w(20).p(4)) { actual[0] = it }
                Probe(Modifier.p(4).w(20)) { actual[1] = it }
            }
        } }
        compose.runOnIdle { actual.forEach { assertEquals(IntSize(80, 38), it) } }
    }

    @Test fun explicitContentBoxAddsPaddingInEveryOwnOrder() {
        val actual = arrayOf(IntSize.Zero, IntSize.Zero, IntSize.Zero)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column {
                Probe(Modifier.boxContent().w(20).p(4)) { actual[0] = it }
                Probe(Modifier.p(4).w(20).boxContent()) { actual[1] = it }
                Probe(Modifier.w(20).boxContent().p(4)) { actual[2] = it }
            }
        } }
        compose.runOnIdle { actual.forEach { assertEquals(IntSize(112, 38), it) } }
    }

    @Test fun paddingFloorKeepsContentNonnegative() {
        val actual = arrayOf(IntSize.Zero, IntSize.Zero)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column {
                Probe(Modifier.w(2.5).p(4)) { actual[0] = it }
                Probe(Modifier.p(4).w(2.5)) { actual[1] = it }
            }
        } }
        compose.runOnIdle { actual.forEach { assertEquals(32, it.width) } }
    }
}
