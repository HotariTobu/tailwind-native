package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextInputSelection
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TableTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun intrinsicTableWidthsRetainTheCellBordersWhenTheContentMaximumIsZero() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                Column {
                    for ((tag, intrinsic) in listOf("minimum" to IntrinsicSize.Min, "maximum" to IntrinsicSize.Max)) {
                        val table = TW.table(1, borderModel = TWTableBorderModel.Separate)
                        Layout(content = {
                            Box(Modifier.height(8.dp).maxW(0).tableCell(borders = TWTableCellBorders(
                                start = TWTableBorder(width = 9f), end = TWTableBorder(width = 11f))))
                        }, modifier = Modifier.width(intrinsic).testTag(tag), measurePolicy = table)
                        Row(Modifier.width(intrinsic).testTag("native-$tag")) {
                            Box(Modifier.padding(start = 9.dp, end = 11.dp).height(8.dp))
                        }
                    }
                }
            }
        }
        fun width(tag: String) = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot().let { it.right - it.left }
        for (tag in listOf("minimum", "maximum")) {
            assertEquals(20.dp, width("native-$tag"))
            assertEquals(width("native-$tag"), width(tag))
        }
    }

    @Test fun autoTracksUseEveryRowAndFixedTracksIgnoreLaterRowsAndRespectExplicitColumns() {
        val fixed = mutableStateOf(false)
        compose.setContent {
            Column {
                val table = TW.table(2, width = if (fixed.value) 200f else null,
                    columnWidths = if (fixed.value) listOf(TWTableColumn.Points(40f)) else emptyList()).tableFixed(fixed.value)
                Layout(content = {
                    Box(Modifier.width(20.dp).height(10.dp).tableCell().testTag("a"))
                    Box(Modifier.width(40.dp).height(10.dp).tableCell().testTag("b"))
                    Box(Modifier.width(80.dp).height(10.dp).tableCell().testTag("c"))
                    Box(Modifier.width(10.dp).height(10.dp).tableCell().testTag("d"))
                }, modifier = Modifier.tableBorders(table).testTag("table"), measurePolicy = table)
            }
        }
        fun width(tag: String) = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot().let { it.right - it.left }
        assertEquals(80.dp, width("a")); assertEquals(40.dp, width("b")); assertEquals(120.dp, width("table"))
        val parentInfo = compose.onNodeWithTag("table").fetchSemanticsNode().config[SemanticsProperties.CollectionInfo]
        assertEquals(2, parentInfo.rowCount); assertEquals(2, parentInfo.columnCount)
        val automatic = compose.onNodeWithTag("c").fetchSemanticsNode().config[SemanticsProperties.CollectionItemInfo]
        assertEquals(1, automatic.rowIndex); assertEquals(0, automatic.columnIndex)
        compose.runOnIdle { fixed.value = true }
        assertEquals(40.dp, width("a")); assertEquals(160.dp, width("b")); assertEquals(200.dp, width("table"))
        compose.runOnIdle { fixed.value = false }
        assertEquals(80.dp, width("c")); assertEquals(40.dp, width("d"))
    }

    @Test fun fixedFirstRowSpansDivideWidthAndRowspansReserveRowsWithoutDuplicatingChildren() {
        compose.setContent {
            Column {
                val fixed = TW.table(3, mode = TWTableLayoutMode.Fixed, width = 240f)
                Layout(content = {
                    Box(Modifier.height(10.dp).tableCell(row = 1, column = 1, columnSpan = 2, width = 120f).testTag("span"))
                    Box(Modifier.height(10.dp).tableCell(row = 1, column = 3).testTag("last"))
                    Box(Modifier.height(10.dp).tableCell(row = 2, column = 1, width = 500f).testTag("later"))
                }, measurePolicy = fixed)
                val auto = TW.table(2)
                Layout(content = {
                    Box(Modifier.width(20.dp).height(50.dp).tableCell(row = 1, column = 1, rowSpan = 2).testTag("tall"))
                    Box(Modifier.width(20.dp).height(10.dp).tableCell(row = 1, column = 2).testTag("upper"))
                    Box(Modifier.width(20.dp).height(20.dp).tableCell(row = 2, column = 2).testTag("lower"))
                }, modifier = Modifier.testTag("rowspanTable"), measurePolicy = auto)
            }
        }
        val span = compose.onNodeWithTag("span").getUnclippedBoundsInRoot()
        val last = compose.onNodeWithTag("last").getUnclippedBoundsInRoot()
        val later = compose.onNodeWithTag("later").getUnclippedBoundsInRoot()
        assertEquals(120.dp, span.right - span.left); assertEquals(120.dp, last.right - last.left)
        assertEquals(60.dp, later.right - later.left)
        val table = compose.onNodeWithTag("rowspanTable").getUnclippedBoundsInRoot()
        val upper = compose.onNodeWithTag("upper").getUnclippedBoundsInRoot()
        val lower = compose.onNodeWithTag("lower").getUnclippedBoundsInRoot()
        assertEquals(50.dp, table.bottom - table.top)
        assertEquals(20.dp, lower.top - upper.top)
    }

    @Test fun separateSpacingIncludesThePerimeterAndCollapseDisablesBothAxesOfSpacing() {
        val separate = mutableStateOf(true)
        val density = mutableStateOf(1f)
        val rtl = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(density.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val table = TW.table(2).borderSeparate(separate.value).borderSpacing(x = 4, y = 2)
                Layout(content = {
                    repeat(4) { index -> Box(Modifier.width(20.dp).height(20.dp).tableCell().testTag("cell$index")) }
                }, modifier = Modifier.tableBorders(table).testTag("table"), measurePolicy = table)
            }
        }
        for (scale in listOf(1f, 2f)) for (rightToLeft in listOf(false, true)) for (spaced in listOf(false, true)) {
            compose.runOnIdle { density.value = scale; rtl.value = rightToLeft; separate.value = spaced }
            val table = compose.onNodeWithTag("table").getUnclippedBoundsInRoot()
            val first = compose.onNodeWithTag("cell0").getUnclippedBoundsInRoot()
            val second = compose.onNodeWithTag("cell1").getUnclippedBoundsInRoot()
            assertEquals(if (spaced) 88.dp else 40.dp, table.right - table.left)
            assertEquals(if (spaced) 64.dp else 40.dp, table.bottom - table.top)
            if (rightToLeft) assertTrue(first.left > second.left) else assertTrue(first.left < second.left)
            assertEquals(if (spaced) 16.dp else 0.dp, if (rightToLeft) table.right - first.right else first.left - table.left)
        }
    }

    @Test fun collapsedBordersPaintTheWinningSharedEdgeOnceAndHiddenSuppressesIt() {
        val profile = mutableStateOf(0)
        val rtl = mutableStateOf(false)
        var table: TWTableLayout? = null
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val policy = TW.table(2, mode = TWTableLayoutMode.Fixed, width = 120f)
                table = policy
                val red = TWTableBorder(2f, Color.Red)
                val blue = TWTableBorder(if (profile.value >= 2) 2f else 6f, Color.Blue)
                val invisible = TWTableBorder(1f, Color.Magenta, TWTableBorderStyle.Hidden)
                Layout(content = {
                    Box(Modifier.height(20.dp).bg(Color.Green).tableCell(borders = TWTableCellBorders(red).copy(end = when (profile.value) { 1 -> invisible; 3 -> red.copy(style = TWTableBorderStyle.Dashed); else -> red })))
                    Box(Modifier.height(20.dp).bg(Color.Green).tableCell(borders = TWTableCellBorders(red).copy(start = blue)))
                }, modifier = Modifier.bg(Color.White).tableBorders(policy).testTag("table"), measurePolicy = policy)
            }
        }
        for (rightToLeft in listOf(false, true)) for (styleProfile in 0..3) {
            val suppressed = styleProfile == 1
            val leftWins = styleProfile == 2
            compose.runOnIdle { rtl.value = rightToLeft; profile.value = styleProfile }
            compose.waitForIdle()
            val bounds = compose.onNodeWithTag("table").fetchSemanticsNode().boundsInWindow
            compose.runOnIdle {
                val decor = compose.activity.window.decorView
                val bitmap = Bitmap.createBitmap(decor.width, decor.height, Bitmap.Config.ARGB_8888)
                try {
                    decor.draw(Canvas(bitmap))
                    val center = (bounds.left + bounds.width / 2).roundToInt()
                    val y = (bounds.top + bounds.height / 2).roundToInt()
                    val expected = if (suppressed) android.graphics.Color.GREEN else if (leftWins) android.graphics.Color.RED else android.graphics.Color.BLUE
                    assertEquals(expected, bitmap.getPixel(center, y))
                    val blueStrokes = requireNotNull(table).drawing.strokes.count { it.border.color == Color.Blue }
                    assertEquals(if (suppressed || leftWins) 0 else 1, blueStrokes)
                    if (styleProfile == 0) {
                        for (offset in -2..2) assertEquals(android.graphics.Color.BLUE, bitmap.getPixel(center + offset, y))
                        assertEquals(android.graphics.Color.GREEN, bitmap.getPixel(center - 4, y))
                        assertEquals(android.graphics.Color.GREEN, bitmap.getPixel(center + 4, y))
                    }
                } finally { bitmap.recycle() }
            }
        }
    }

    @Test fun translucentCollapsedCornersAndCrossingsCompositeOnlyOnce() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val table = TW.table(2, mode = TWTableLayoutMode.Fixed, width = 120f)
                Layout(content = {
                    repeat(4) { Box(Modifier.height(20.dp).tableCell(borders = TWTableCellBorders(TWTableBorder(4f, Color.Red.copy(alpha = .5f))))) }
                }, modifier = Modifier.bg(Color.White).tableBorders(table).testTag("table"), measurePolicy = table)
            }
        }
        val bounds = compose.onNodeWithTag("table").fetchSemanticsNode().boundsInWindow
        compose.runOnIdle {
            val decor = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(decor.width, decor.height, Bitmap.Config.ARGB_8888)
            try {
                decor.draw(Canvas(bitmap))
                fun pixel(x: Int, y: Int) = bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y)
                val edge = pixel(10, 2)
                assertEquals(255, android.graphics.Color.red(edge))
                assertTrue(android.graphics.Color.green(edge) in 127..128)
                assertEquals(edge, pixel(2, 2))
                assertEquals(edge, pixel(118, 2))
                assertEquals(edge, pixel(60, 26))
                assertEquals(edge, pixel(2, 50))
                assertEquals(edge, pixel(118, 50))
                assertEquals(edge, pixel(0, 0))
                assertEquals(edge, pixel(119, 0))
                assertEquals(edge, pixel(0, 51))
                assertEquals(edge, pixel(119, 51))
            } finally { bitmap.recycle() }
        }
    }

    @Test fun separatedCellCornerPaintingDoesNotLeakIntoTheSpacing() {
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val table = TW.table(1, mode = TWTableLayoutMode.Fixed, width = 80f,
                    borderModel = TWTableBorderModel.Separate, borderSpacing = 1)
                Layout(content = {
                    Box(Modifier.height(20.dp).tableCell(borders = TWTableCellBorders(TWTableBorder(4f, Color.Red))))
                }, modifier = Modifier.bg(Color.White).tableBorders(table).testTag("table"), measurePolicy = table)
            }
        }
        val bounds = compose.onNodeWithTag("table").fetchSemanticsNode().boundsInWindow
        compose.runOnIdle {
            val decor = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(decor.width, decor.height, Bitmap.Config.ARGB_8888)
            try {
                decor.draw(Canvas(bitmap))
                fun pixel(x: Int, y: Int) = bitmap.getPixel(bounds.left.roundToInt() + x, bounds.top.roundToInt() + y)
                for ((x, y) in listOf(3 to 6, 6 to 3, 76 to 6, 6 to 32)) assertEquals(android.graphics.Color.WHITE, pixel(x, y))
                for ((x, y) in listOf(4 to 4, 75 to 4, 4 to 31, 75 to 31)) assertEquals(android.graphics.Color.RED, pixel(x, y))
            } finally { bitmap.recycle() }
        }
    }

    @Test fun changingAlgorithmsBordersDensityAndRTLRetainsNativeIMECompositionFocusSelectionAndState() {
        val fixed = mutableStateOf(true)
        val separate = mutableStateOf(false)
        val rtl = mutableStateOf(false)
        val density = mutableStateOf(1f)
        lateinit var input: TextFieldState
        var request: PlatformTextInputMethodRequest? = null
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; awaitCancellation() }
        compose.setContent {
            input = rememberTextFieldState("abc")
            CompositionLocalProvider(LocalDensity provides Density(density.value),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                val table = TW.table(2, mode = if (fixed.value) TWTableLayoutMode.Fixed else TWTableLayoutMode.Auto,
                    width = 240f, borderModel = if (separate.value) TWTableBorderModel.Separate else TWTableBorderModel.Collapse,
                    borderSpacing = 2)
                InterceptPlatformTextInput(interceptor) {
                    Layout(content = {
                        BasicTextField(input, Modifier.tableCell(row = 1, column = 1,
                            borders = TWTableCellBorders(TWTableBorder(2f, Color.Blue)))
                            .w(if (fixed.value) 20 else 10).minW(15).maxW(18).testTag("input"))
                        BasicText("Label", Modifier.tableCell(row = 1, column = 2))
                    }, modifier = Modifier.tableBorders(table), measurePolicy = table)
                }
            }
        }
        compose.onNodeWithTag("input").performClick().performTextInputSelection(TextRange(1, 2))
        val original = input
        val connection = compose.runOnIdle { requireNotNull(request).createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setComposingText("仮", 1)) }
        compose.waitForIdle()
        for (index in 0 until 8) {
            compose.runOnIdle {
                fixed.value = index % 2 == 0; separate.value = index % 3 == 0
                rtl.value = index % 2 != 0; density.value = if (index % 3 == 0) 1.5f else 1f
            }
            compose.waitForIdle()
            compose.onNodeWithTag("input").assertIsFocused().assertTextEquals("a仮c")
            assertTrue(compose.onNodeWithTag("input").fetchSemanticsNode().config.getOrNull(SemanticsProperties.TextCompositionRange) != null)
            compose.runOnIdle { assertSame(original, input); assertEquals(TextRange(2), input.selection) }
        }
        compose.runOnIdle { assertTrue(connection.setComposingText("変換", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertTextEquals("a変換c")
        compose.runOnIdle { assertTrue(connection.commitText("確", 1)) }
        compose.waitForIdle()
        compose.onNodeWithTag("input").assertTextEquals("a確c")
    }

    @Test fun sizingMetadataAndNativeRowWeightSurviveBothTableCellModifierOrders() {
        val reversed = mutableStateOf(false)
        compose.setContent {
            Column {
                val table = TW.table(2, mode = TWTableLayoutMode.Fixed, width = 200f)
                Layout(content = {
                    val cell = if (reversed.value) Modifier.tableCell().w(10) else Modifier.w(10).tableCell()
                    BasicText("Native", cell.testTag("sized"))
                    BasicText("Other", Modifier.tableCell().testTag("remainder"))
                }, measurePolicy = table)
                Row(Modifier.width(200.dp)) {
                    val first = if (reversed.value) Modifier.tableCell().weight(1f) else Modifier.weight(1f).tableCell()
                    val second = if (reversed.value) Modifier.tableCell().weight(3f) else Modifier.weight(3f).tableCell()
                    Box(first.height(10.dp).testTag("weighted1"))
                    Box(second.height(10.dp).testTag("weighted2"))
                }
            }
        }
        for (order in listOf(false, true, false)) {
            compose.runOnIdle { reversed.value = order }
            fun width(tag: String) = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot().let { it.right - it.left }
            assertEquals(40.dp, width("sized")); assertEquals(160.dp, width("remainder"))
            assertEquals(50.dp, width("weighted1")); assertEquals(150.dp, width("weighted2"))
        }
    }

    @Test fun nativeWidthMinimumAndMaximumMetadataUseTheSameBoundsInEitherCellModifierOrder() {
        val outside = mutableStateOf(false)
        val profile = mutableStateOf(0)
        compose.setContent {
            val table = TW.table(2, mode = TWTableLayoutMode.Fixed, width = 120f)
            Layout(content = {
                val width = if (profile.value >= 2) 30 else 10
                val minimum = when (profile.value) { 1 -> 15; 3 -> 20; else -> 0 }
                val maximum = if (profile.value == 3) 10 else 20
                val sized = if (outside.value) Modifier.tableCell(row = 1, column = 1, width = if (profile.value == 4) 80f else null)
                    .w(if (profile.value == 4) 10 else width).minW(minimum).maxW(maximum)
                else Modifier.w(if (profile.value == 4) 10 else width).minW(minimum).maxW(maximum)
                    .tableCell(row = 1, column = 1, width = if (profile.value == 4) 80f else null)
                Box(sized.height(10.dp).testTag("sized"))
                Box(Modifier.height(10.dp).tableCell(row = 1, column = 2).testTag("other"))
            }, measurePolicy = table)
        }
        for (order in listOf(false, true)) for (case in 0..4) {
            compose.runOnIdle { outside.value = order; profile.value = case }
            val expected = when (case) { 0 -> 40; 1 -> 60; 4 -> if (order) 40 else 80; else -> 80 }
            val first = compose.onNodeWithTag("sized").getUnclippedBoundsInRoot()
            val other = compose.onNodeWithTag("other").getUnclippedBoundsInRoot()
            assertEquals(expected.dp, first.right - first.left)
            assertEquals((120 - expected).dp, other.right - other.left)
        }
    }

    @Test fun standaloneWidthBoundsAffectAutoTracksAndKeepNativeFixedCellContentBounded() {
        val outside = mutableStateOf(false)
        val profile = mutableStateOf(0)
        compose.setContent {
            val table = TW.table(2, mode = if (profile.value == 2) TWTableLayoutMode.Fixed else TWTableLayoutMode.Auto,
                width = if (profile.value == 2) 120f else null)
            Layout(content = {
                val native = if (profile.value == 1) Modifier.width(100.dp) else Modifier
                val sized = if (outside.value) {
                    val cell = native.tableCell()
                    if (profile.value == 0) cell.minW(15) else cell.maxW(if (profile.value == 2) 10 else 20)
                } else {
                    val bounded = if (profile.value == 0) native.minW(15) else native.maxW(if (profile.value == 2) 10 else 20)
                    bounded.tableCell()
                }
                Box(sized.height(10.dp).testTag("first"))
                Box((if (profile.value == 2) Modifier else Modifier.w(10)).height(10.dp).tableCell().testTag("second"))
            }, modifier = Modifier.tableBorders(table).testTag("table"), measurePolicy = table)
        }
        for (order in listOf(false, true)) for (case in 0..2) {
            compose.runOnIdle { outside.value = order; profile.value = case }
            val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val table = compose.onNodeWithTag("table").getUnclippedBoundsInRoot()
            val expected = when (case) { 0 -> 60; 1 -> 80; else -> 40 }
            assertEquals(expected.dp, first.right - first.left)
            assertEquals(if (case == 0) 100.dp else 120.dp, table.right - table.left)
        }
    }

    @Test fun fixedLayoutSupportsNativeSubcomposedCellsWithoutQueryingTheirIntrinsics() {
        compose.setContent {
            val table = TW.table(2, mode = TWTableLayoutMode.Fixed, width = 200f)
            Layout(content = {
                BoxWithConstraints(Modifier.height(20.dp).tableCell(width = 60f).testTag("subcomposed")) {
                    BasicText(maxWidth.value.toString(), Modifier.testTag("constraint"))
                }
                Box(Modifier.height(20.dp).tableCell().testTag("remainder"))
            }, modifier = Modifier.width(IntrinsicSize.Min), measurePolicy = table)
        }
        val first = compose.onNodeWithTag("subcomposed").getUnclippedBoundsInRoot()
        val second = compose.onNodeWithTag("remainder").getUnclippedBoundsInRoot()
        assertEquals(60.dp, first.right - first.left)
        assertEquals(140.dp, second.right - second.left)
        compose.onNodeWithTag("constraint").assertTextEquals("60.0")
    }

    @Test fun declaredCellWidthsIncludeBordersAsRequiredByPreflightBorderBox() {
        val separate = mutableStateOf(false)
        val utility = mutableStateOf(false)
        val reversed = mutableStateOf(false)
        val zero = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val table = TW.table(2, mode = TWTableLayoutMode.Fixed, width = 120f,
                    borderModel = if (separate.value) TWTableBorderModel.Separate else TWTableBorderModel.Collapse)
                Layout(content = {
                    val cell = Modifier.tableCell(width = if (utility.value) null else if (zero.value) 0f else 40f,
                        borders = TWTableCellBorders(TWTableBorder(2f, Color.Blue)))
                    val sized = if (!utility.value) cell else if (reversed.value) cell.w(if (zero.value) 0 else 10) else Modifier.w(if (zero.value) 0 else 10).then(cell)
                    Box(Modifier.height(10.dp).then(sized).testTag("first"))
                    Box(Modifier.height(10.dp).tableCell(borders = TWTableCellBorders(TWTableBorder(2f, Color.Blue))).testTag("second"))
                }, modifier = Modifier.tableBorders(table).testTag("table"), measurePolicy = table)
            }
        }
        for (model in listOf(false, true)) for (sizing in listOf(false, true)) for (order in listOf(false, true)) for (zeroWidth in listOf(false, true)) {
            compose.runOnIdle { separate.value = model; utility.value = sizing; reversed.value = order; zero.value = zeroWidth }
            val first = compose.onNodeWithTag("first").getUnclippedBoundsInRoot()
            val table = compose.onNodeWithTag("table").getUnclippedBoundsInRoot()
            assertEquals(if (zeroWidth) 0.dp else if (model) 36.dp else 38.dp, first.right - first.left)
            val second = compose.onNodeWithTag("second").getUnclippedBoundsInRoot()
            assertEquals(if (zeroWidth) if (model) 6.dp else 4.dp else if (model) 42.dp else 42.dp, second.left - table.left)
            assertEquals(120.dp, table.right - table.left)
        }
    }

    @Test fun percentageColumnsUseAssignableWidthAndIndefiniteFixedFallsBackToAuto() {
        val definite = mutableStateOf(false)
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                val table = TW.table(2, mode = TWTableLayoutMode.Fixed, width = if (definite.value) 200f else null,
                    columnWidths = listOf(TWTableColumn.Percent(25f)), borderModel = TWTableBorderModel.Separate, borderSpacing = 1)
                Layout(content = {
                    Box(Modifier.width(20.dp).height(10.dp).tableCell().testTag("percent"))
                    Box(Modifier.width(40.dp).height(10.dp).tableCell().testTag("other"))
                }, modifier = Modifier.tableBorders(table).testTag("table"), measurePolicy = table)
            }
        }
        fun width(tag: String) = compose.onNodeWithTag(tag).getUnclippedBoundsInRoot().let { it.right - it.left }
        assertEquals(20.dp, width("percent")); assertEquals(40.dp, width("other")); assertEquals(72.dp, width("table"))
        compose.runOnIdle { definite.value = true }
        assertEquals(47.dp, width("percent")); assertEquals(141.dp, width("other")); assertEquals(200.dp, width("table"))
    }

    @Test fun explicitCellsReserveTheirSlotsBeforeAutomaticPlacementRegardlessOfSourceOrder() {
        fun cell(row: Int = 0, column: Int = 0, rowSpan: Int = 1, columnSpan: Int = 1) =
            TWTableCellData(row, column, rowSpan, columnSpan, null, androidx.compose.ui.Alignment.TopStart, TWTableCellBorders())
        val automatic = cell()
        val explicit = cell(row = 1, column = 1, rowSpan = 2)
        val result = placeTableCells(listOf(automatic, explicit, automatic), 2)
        assertEquals(0, result[0].row); assertEquals(1, result[0].column)
        assertEquals(0, result[1].row); assertEquals(0, result[1].column)
        assertEquals(1, result[2].row); assertEquals(1, result[2].column)
        val rowLocked = placeTableCells(listOf(automatic, cell(row = 1), automatic), 2)
        assertEquals(listOf(0 to 1, 0 to 0, 1 to 0), rowLocked.map { it.row to it.column })
        val columnLocked = placeTableCells(listOf(cell(column = 2), cell(column = 1)), 2)
        assertEquals(listOf(0 to 1, 1 to 0), columnLocked.map { it.row to it.column })
        val reordered = placeTableCells(listOf(explicit, automatic, automatic), 2)
        assertEquals(result.map { it.row to it.column }.sortedWith(compareBy({ it.first }, { it.second })),
            reordered.map { it.row to it.column }.sortedWith(compareBy({ it.first }, { it.second })))
    }

    @Test fun trackDistributionPreservesMinimaAndSpecifiedFixedTracks() {
        assertArrayEquals(floatArrayOf(40f, 160f), fixedTableTracks(arrayOf(40f, null), 200f), .001f)
        assertArrayEquals(floatArrayOf(140f, 60f), fixedTableTracks(arrayOf(140f, 60f), 100f), .001f)
        assertArrayEquals(floatArrayOf(60f, 90f), autoTableTracks(floatArrayOf(20f, 30f), floatArrayOf(100f, 150f), 150f), .001f)
        assertArrayEquals(floatArrayOf(120f, 180f), autoTableTracks(floatArrayOf(20f, 30f), floatArrayOf(100f, 150f), 300f), .001f)
        assertArrayEquals(floatArrayOf(100f, 100f), autoTableTracks(floatArrayOf(20f, 20f), floatArrayOf(20f, 20f), 200f, arrayOf(100f, null)), .001f)
        assertArrayEquals(floatArrayOf(10f, 40f), autoTableTracks(floatArrayOf(0f, 40f), floatArrayOf(0f, 40f), 50f, arrayOf(25f, null)), .001f)
    }
}
