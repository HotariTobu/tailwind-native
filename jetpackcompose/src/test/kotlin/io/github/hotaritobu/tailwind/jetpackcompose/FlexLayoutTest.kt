package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.height
import androidx.compose.ui.unit.width
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37], qualifiers = "w4096dp-h4096dp-mdpi")
class FlexLayoutTest {
    @get:Rule
    val rule = createComposeRule()

    @Test
    fun flexWrapRowInsideColumnInGridKeepsFollowingSiblingsVisible() {
        rule.setContent {
            Layout(
                content = {
                    Column {
                        Layout(
                            content = {
                                repeat(4) {
                                    Box(modifier = Modifier.size(70.dp, 24.dp))
                                }
                            },
                            modifier = Modifier.testTag("flex"),
                            measurePolicy = TW.flexLayout(
                                direction = TW.FlexDirection.Row,
                                wrap = TW.FlexWrap.Wrap,
                                gap = 2,
                            ),
                        )
                        Box(modifier = Modifier.testTag("sibling").size(100.dp, 32.dp))
                    }
                    Box(modifier = Modifier.size(100.dp, 200.dp))
                },
                modifier = Modifier.width(360.dp),
                measurePolicy = TW.grid(columns = 2, gap = 4),
            )
        }

        val flexBounds = rule.onNodeWithTag("flex").getUnclippedBoundsInRoot()
        val sibling = rule.onNodeWithTag("sibling")
        sibling.assertIsDisplayed()
        val siblingBounds = sibling.getUnclippedBoundsInRoot()

        assertEquals(56f, flexBounds.height.value, 1f)
        assertTrue("Expected following sibling to have non-zero height, got ${siblingBounds.height}", siblingBounds.height >= 31.dp)
        assertEquals(32f, siblingBounds.height.value, 1f)
    }

    @Test
    fun flexRowWithFixedHeightPreservesDefiniteCrossSize() {
        rule.setContent {
            Layout(
                content = {
                    Box(modifier = Modifier.size(50.dp, 24.dp))
                },
                modifier = Modifier.width(200.dp).height(120.dp).testTag("fixedFlex"),
                measurePolicy = TW.flexLayout(
                    direction = TW.FlexDirection.Row,
                    wrap = TW.FlexWrap.Wrap,
                    gap = 2,
                ),
            )
        }

        val bounds = rule.onNodeWithTag("fixedFlex").getUnclippedBoundsInRoot()
        assertEquals(120f, bounds.height.value, 1f)
    }

    @Test
    fun flexWrapColumnInsideRowKeepsFollowingSiblingVisible() {
        rule.setContent {
            Row(modifier = Modifier.size(300.dp, 120.dp)) {
                Layout(
                    content = {
                        repeat(3) {
                            Box(modifier = Modifier.size(40.dp, 50.dp))
                        }
                    },
                    modifier = Modifier.testTag("colFlex"),
                    measurePolicy = TW.flexLayout(
                        direction = TW.FlexDirection.Column,
                        wrap = TW.FlexWrap.Wrap,
                        gap = 2,
                    ),
                )
                Box(modifier = Modifier.testTag("rowSibling").size(60.dp, 40.dp))
            }
        }

        val flexBounds = rule.onNodeWithTag("colFlex").getUnclippedBoundsInRoot()
        val sibling = rule.onNodeWithTag("rowSibling")
        sibling.assertIsDisplayed()
        val siblingBounds = sibling.getUnclippedBoundsInRoot()

        assertEquals(88f, flexBounds.width.value, 1f)
        assertEquals(60f, siblingBounds.width.value, 1f)
    }
}
