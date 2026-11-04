package dev.tailwind.nativeui

import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
class SubgridIntrinsicTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun descendantsSizeParentAutoColumnsIndividually() {
        val rtl = mutableStateOf(false)
        val second = mutableStateOf(70)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.wrapContentSize(unbounded = true).testTag("root"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Auto, TW.GridTrack.Auto),
                        rows = listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f)), gapX = 2), content = {
                        val state = rememberSubgridState()
                        Layout(modifier = Modifier.subgridColumns(state).gridItem(row = 1, columnSpan = 2),
                            measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(20f)), subgridColumns = state), content = {
                                Box(Modifier.size(30.dp, 20.dp).gridItem(column = 1).testTag("first"))
                                Box(Modifier.size(second.value.dp, 20.dp).gridItem(column = 2).testTag("second"))
                            })
                        Box(Modifier.size(60.dp, 20.dp).gridItem(row = 2, column = 1).testTag("peer"))
                    })
            }
        }
        for (direction in listOf(false, true)) for (width in listOf(70, 90, 70)) {
            compose.runOnIdle { rtl.value = direction; second.value = width }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            val peer = compose.onNodeWithTag("peer").getUnclippedBoundsInRoot()
            assertEquals((68 + width).dp, root.right - root.left)
            assertEquals(width.dp, child.right - child.left)
            assertEquals((if (direction) 0 else 68).dp, child.left - root.left)
            assertEquals(60.dp, peer.right - peer.left)
        }
    }

    @Test fun descendantsSizeParentAutoRowsIndividually() {
        val second = mutableStateOf(70)
        compose.setContent {
            Layout(modifier = Modifier.wrapContentSize(unbounded = true).testTag("root"),
                measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f)),
                    rows = listOf(TW.GridTrack.Auto, TW.GridTrack.Auto), gapY = 2), content = {
                    val state = rememberSubgridState()
                    Layout(modifier = Modifier.subgridRows(state).gridItem(column = 1, rowSpan = 2),
                        measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Points(20f)), rows = 1, subgridRows = state), content = {
                            Box(Modifier.size(20.dp, 30.dp).gridItem(row = 1).testTag("first"))
                            Box(Modifier.size(20.dp, second.value.dp).gridItem(row = 2).testTag("second"))
                        })
                    Box(Modifier.size(20.dp, 60.dp).gridItem(row = 1, column = 2).testTag("peer"))
                })
        }
        for (height in listOf(70, 90, 70)) {
            compose.runOnIdle { second.value = height }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            val peer = compose.onNodeWithTag("peer").getUnclippedBoundsInRoot()
            assertEquals((68 + height).dp, root.bottom - root.top)
            assertEquals(height.dp, child.bottom - child.top)
            assertEquals(68.dp, child.top - root.top)
            assertEquals(60.dp, peer.bottom - peer.top)
        }
    }

    @Test fun nestedContributionsUpdateBothAxes() {
        val second = mutableStateOf(70)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Layout(modifier = Modifier.wrapContentSize(unbounded = true).testTag("root"),
                    measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Auto, TW.GridTrack.Auto),
                        rows = listOf(TW.GridTrack.Auto, TW.GridTrack.Auto), gap = 2), content = {
                        val middle = rememberSubgridState()
                        Layout(modifier = Modifier.subgridColumns(middle).subgridRows(middle).gridItem(row = 1, column = 1, rowSpan = 2, columnSpan = 2),
                            measurePolicy = TW.grid(columns = 1, rows = 1, subgridColumns = middle, subgridRows = middle), content = {
                                val inner = rememberSubgridState()
                                Layout(modifier = Modifier.subgridColumns(inner).subgridRows(inner).gridItem(row = 1, column = 1, rowSpan = 2, columnSpan = 2),
                                    measurePolicy = TW.grid(columns = 1, rows = 1, subgridColumns = inner, subgridRows = inner), content = {
                                        Box(Modifier.size(30.dp).gridItem(row = 1, column = 1).testTag("first"))
                                        Box(Modifier.size(second.value.dp).gridItem(row = 2, column = 2).testTag("second"))
                                    })
                            })
                        Box(Modifier.size(60.dp).gridItem(row = 1, column = 1))
                    })
            }
        }
        for (direction in listOf(false, true)) for (size in listOf(70, 90, 70)) {
            compose.runOnIdle { rtl.value = direction; second.value = size }
            val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
            val child = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            assertEquals((68 + size).dp, root.right - root.left)
            assertEquals((68 + size).dp, root.bottom - root.top)
            assertEquals((if (direction) 0 else 68).dp, child.left - root.left)
            assertEquals(68.dp, child.top - root.top)
            assertEquals(size.dp, child.right - child.left)
            assertEquals(size.dp, child.bottom - child.top)
        }
    }

    @Test fun spanningContributionsFollowSingleTrackContributions() {
        compose.setContent {
            Layout(modifier = Modifier.wrapContentSize(unbounded = true).testTag("root"),
                measurePolicy = TW.grid(columns = listOf(TW.GridTrack.Auto, TW.GridTrack.Auto),
                    rows = listOf(TW.GridTrack.Points(40f), TW.GridTrack.Points(20f)), gapX = 2), content = {
                    val state = rememberSubgridState()
                    Layout(modifier = Modifier.subgridColumns(state).gridItem(row = 1, columnSpan = 2),
                        measurePolicy = TW.grid(columns = 1, rows = listOf(TW.GridTrack.Points(20f), TW.GridTrack.Points(20f)), subgridColumns = state), content = {
                            Box(Modifier.size(30.dp, 20.dp).gridItem(row = 1, column = 1))
                            Box(Modifier.size(70.dp, 20.dp).gridItem(row = 1, column = 2).testTag("second"))
                            Box(Modifier.size(146.dp, 20.dp).gridItem(row = 2, columnSpan = 2))
                        })
                    Box(Modifier.size(60.dp, 20.dp).gridItem(row = 2, column = 1))
                })
        }
        val root = compose.onNodeWithTag("root").getUnclippedBoundsInRoot()
        val child = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
        assertEquals(146.dp, root.right - root.left)
        assertEquals(72.dp, child.left - root.left)
    }
}
