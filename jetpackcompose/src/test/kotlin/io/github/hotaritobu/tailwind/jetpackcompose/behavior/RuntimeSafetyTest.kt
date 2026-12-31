package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertNotNull
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class RuntimeSafetyTest {
    @get:Rule val rule = createComposeRule()

    @Test
    fun subcomposeChildrenDoNotCrashInFlexOrAbsolute() {
        rule.setContent {
            Layout(
                modifier = Modifier.size(200.dp, 200.dp),
                measurePolicy = TW.flexLayout(),
                content = {
                    BoxWithConstraints(modifier = Modifier.size(80.dp, 40.dp)) {
                        BasicText("bwc:${maxWidth.value.toInt()}")
                    }
                    LazyColumn(modifier = Modifier.size(80.dp, 80.dp)) {
                        item { BasicText("row-1") }
                    }
                    BoxWithConstraints(
                        modifier = Modifier.absolute(top = 2, left = 2).size(60.dp, 30.dp),
                    ) {
                        BasicText("abs")
                    }
                },
            )
        }
        rule.waitForIdle()
    }

    @Test
    fun fixedInUnboundedBoxDoesNotCrash() {
        rule.setContent {
            Box(modifier = Modifier.wrapContentSize(Alignment.TopStart, unbounded = true)) {
                Box(modifier = Modifier.fixed(this, top = 2, left = 2).size(40.dp, 20.dp))
            }
        }
        rule.waitForIdle()
    }

    @Test
    fun zeroSizedFilteredElementDoesNotCrash() {
        rule.setContent {
            Box(modifier = Modifier.size(0.dp).bg(Color.Blue).blur(TW.Blur.Md))
        }
        rule.waitForIdle()
    }

    @Test
    fun genericShapeOutlineAndRingDoNotCrash() {
        val triangle =
            Outline.Generic(
                Path().apply {
                    moveTo(24f, 0f)
                    lineTo(48f, 48f)
                    lineTo(0f, 48f)
                    close()
                },
            )
        val density = Density(1f)
        val box = Size(48f, 48f)
        val outlinePaint =
            with(density) {
                elementOutlinePainter(
                    TWElementDecorationOperation.Outline(
                        color = Color.Blue,
                        width = 2f,
                        offset = 0f,
                        style = TW.LineStyle.Solid,
                        radius = null,
                    ),
                    triangle,
                    box,
                )
            }
        val ringPaint =
            with(density) {
                elementRingPainter(
                    TWElementDecorationOperation.Ring(
                        color = Color.Red,
                        width = 2f,
                        inset = false,
                        radius = null,
                    ),
                    triangle,
                    box,
                )
            }
        assertNotNull(outlinePaint)
        assertNotNull(ringPaint)
    }
}
