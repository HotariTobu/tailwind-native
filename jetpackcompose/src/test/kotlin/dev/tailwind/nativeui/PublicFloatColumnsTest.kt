package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Typeface
import android.text.SpannableString
import android.text.Spanned
import android.text.SpannedString
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.StyleSpan
import android.text.style.URLSpan
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.BaseInputConnection
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PublicFloatColumnsTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun View.descendants(): Sequence<View> = sequence {
        yield(this@descendants)
        val group = this@descendants as? ViewGroup ?: return@sequence
        for (index in 0 until group.childCount) yieldAll(group.getChildAt(index).descendants())
    }

    @Test fun clearedBlockUsesTheLogicalStartOfItsColumn() {
        val rtl = mutableStateOf(false)
        val source = SpannedString("paragraph")
        val paint = TextPaint().apply { textSize = 16f }
        var columnOrigin = Offset.Zero
        var block = Offset.Zero
        var referenceOrigin = Offset.Zero
        var reference = Offset.Zero
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                Column {
                    TW.Float(source, paint, Modifier.requiredSize(250.dp, 120.dp)
                        .onGloballyPositioned { columnOrigin = it.positionInRoot() },
                        count = 2, columnGap = 10.dp, fill = TWColumnFill.Auto) {
                        Box(Modifier.requiredSize(20.dp, 24.dp).floatStart())
                        Box(Modifier.requiredSize(32.dp, 20.dp).clearBoth()
                            .onGloballyPositioned { block = it.positionInRoot() })
                    }
                    Box(Modifier.requiredSize(120.dp, 20.dp)
                        .onGloballyPositioned { referenceOrigin = it.positionInRoot() }) {
                        Box(Modifier.requiredSize(32.dp, 20.dp)
                            .onGloballyPositioned { reference = it.positionInRoot() })
                    }
                }
            }
        }
        for (mirrored in listOf(false, true, false)) {
            compose.runOnIdle { rtl.value = mirrored }
            compose.runOnIdle {
                val columnLeft = if (mirrored) 130f else 0f
                assertEquals(columnLeft + reference.x - referenceOrigin.x, block.x - columnOrigin.x, 0f)
                assertEquals(24f, block.y - columnOrigin.y, 0f)
            }
        }
    }

    @Test fun publicFloatUsesOriginalNativeOwnersForPlacementSelectionLinksAndComposingInput() {
        val raw = "aa bb cc dd ee ff gg hh ii jj"
        val authored = SpannableString(raw)
        var openedBy: View? = null
        val link = object : URLSpan("https://example.com/original-float") {
            override fun onClick(widget: View) { openedBy = widget }
        }
        val bold = StyleSpan(Typeface.BOLD)
        authored.setSpan(link, 0, 2, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        authored.setSpan(bold, 0, 2, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        val source = SpannedString(authored)
        val paint = TextPaint().apply { textSize = 16f; typeface = Typeface.MONOSPACE; color = Color.BLACK; linkColor = Color.BLUE }
        val reference = StaticLayout.Builder.obtain(source, 0, source.length, TextPaint().apply { set(paint) }, 120)
            .setIncludePad(false).setUseLineSpacingFromFallbacks(true).build()
        val cap = reference.height
        val height = mutableStateOf(cap)
        val clear = mutableStateOf(true)
        val rtl = mutableStateOf(false)
        val keep = mutableStateOf(false)
        var containerX = 0f
        val positions = mutableMapOf<Int, Offset>()
        var inputCreates = 0
        compose.setContent {
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalLayoutDirection provides if (rtl.value) LayoutDirection.Rtl else LayoutDirection.Ltr) {
                TW.Float(source, paint, Modifier.requiredSize(250.dp, height.value.dp)
                    .onGloballyPositioned { containerX = it.positionInRoot().x }, count = 2, columnGap = 10.dp,
                    fill = TWColumnFill.Auto, fragmentationRanges = if (keep.value) listOf(
                        TWParagraphFragmentationRange(1, 2, TWParagraphFragmentation(avoidInside = true))) else emptyList()) {
                    Layout(content = { AndroidView(factory = { context ->
                        inputCreates++
                        EditText(context).apply { setSingleLine(true); setText("Kept") }
                    }) }, modifier = Modifier.floatStart().onGloballyPositioned { positions[0] = it.positionInRoot() }) { measurables, constraints ->
                        val width = constraints.maxWidth / 2
                        val native = measurables.single().measure(Constraints.fixed(width, cap))
                        layout(width, cap) { native.place(0, 0) }
                    }
                    Box(Modifier.requiredSize(60.dp, 36.dp).floatEnd().clearBoth(clear.value)
                        .onGloballyPositioned { positions[1] = it.positionInRoot() })
                }
            }
        }
        fun root() = compose.activity.window.decorView
        val owner = compose.runOnIdle { root().descendants().filterIsInstance<TWNativeParagraphColumnView>().single() }
        val input = compose.runOnIdle { root().descendants().filterIsInstance<EditText>().single() }
        compose.runOnIdle {
            assertEquals(1, inputCreates)
            assertEquals(60, input.width)
            assertEquals(0f, requireNotNull(positions[0]).x - containerX, 0f)
            assertEquals(190f, requireNotNull(positions[1]).x - containerX, 0f)
            assertSame(source, owner.flow.nativeText?.source)
            assertTrue(owner.flow.nativeText is TWNativeFloatColumnText)
            assertTrue(owner.paintFragments.isEmpty())
            assertEquals(1, owner.flow.lines.first().column)
            val first = owner.flow.characterBounds(0)
            assertTrue(first.width > 0f && first.height > 0f)
            assertTrue(owner.activateLink(first.center))
            assertSame(owner, openedBy)
            assertEquals(raw, owner.createAccessibilityNodeInfo().text.toString())
            val bitmap = Bitmap.createBitmap(owner.width, owner.height, Bitmap.Config.ARGB_8888)
            owner.draw(Canvas(bitmap))
            val pixels = IntArray(bitmap.width * bitmap.height).also { bitmap.getPixels(it, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height) }
            assertTrue(pixels.any { Color.alpha(it) > 0 })
            bitmap.recycle()
            owner.selection = TextRange(0, 2)
            keep.value = true
        }
        compose.runOnIdle {
            assertSame(owner, root().descendants().filterIsInstance<TWNativeParagraphColumnView>().single())
            assertEquals(TextRange(0, 2), owner.selection)
            val kept = (owner.flow.nativeText as TWNativeFloatColumnText).projection
            assertEquals(listOf(2), kept.rows.map { it.column }.distinct())
            assertEquals(reference.lineCount, kept.rows.size)
            kept.rows.forEach { row ->
                assertEquals(reference.getLineStart(row.native.index), row.native.start)
                assertEquals(reference.getLineEnd(row.native.index), row.native.end)
                assertEquals(reference.getLineBaseline(row.native.index), row.native.baseline)
            }
            val copy = paragraphColumnClipboard(owner.flow, owner.selection) as Spanned
            assertEquals("aa", copy.toString())
            assertSame(link, copy.getSpans(0, 2, URLSpan::class.java).single())
            assertSame(bold, copy.getSpans(0, 2, StyleSpan::class.java).single())
            assertTrue(input.requestFocus())
            input.setSelection(1, 3)
            val connection = requireNotNull(input.onCreateInputConnection(EditorInfo()))
            assertTrue(connection.setComposingText("仮", 1))
        }
        val composition = compose.runOnIdle {
            val text = input.text
            Triple(text.toString(), BaseInputConnection.getComposingSpanStart(text), BaseInputConnection.getComposingSpanEnd(text))
        }
        assertTrue(composition.second >= 0 && composition.third > composition.second)
        compose.runOnIdle { height.value = cap * 2; clear.value = false; rtl.value = true; keep.value = false }
        compose.runOnIdle {
            assertSame(owner, root().descendants().filterIsInstance<TWNativeParagraphColumnView>().single())
            assertSame(input, root().descendants().filterIsInstance<EditText>().single())
            assertEquals(1, inputCreates)
            assertTrue(input.hasFocus())
            assertEquals(composition.first, input.text.toString())
            assertEquals(composition.second, BaseInputConnection.getComposingSpanStart(input.text))
            assertEquals(composition.third, BaseInputConnection.getComposingSpanEnd(input.text))
            assertEquals(190f, requireNotNull(positions[0]).x - containerX, 0f)
            assertEquals(130f, requireNotNull(positions[1]).x - containerX, 0f)
            assertSame(source, owner.flow.nativeText?.source)
            assertEquals(TextRange(0, 2), owner.selection)
            assertEquals(raw, owner.createAccessibilityNodeInfo().text.toString())
        }
    }
}
