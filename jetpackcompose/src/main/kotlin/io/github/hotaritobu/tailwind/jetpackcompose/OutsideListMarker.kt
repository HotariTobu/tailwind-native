package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.LayoutAwareModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.LayoutDirection

/** Measure an arbitrary marker with the standard text engine and current font environment. */
@Composable
public fun TW.listMarker(
    text: AnnotatedString,
    style: TextStyle = TextStyle.Default,
): TextLayoutResult = rememberTextMeasurer().measure(text, style, softWrap = false, maxLines = 1)

@Composable
public fun TW.listDecimal(
    itemNumber: Int = 1,
    style: TextStyle = TextStyle.Default,
): TextLayoutResult = listMarker(AnnotatedString("$itemNumber.\u00A0"), style)

/** Draw a native text marker outside the content; null hides only the marker. */
public fun Modifier.listOutside(marker: TextLayoutResult?): Modifier =
    then(TWOutsideMarkerElement(marker))

private data class TWOutsideMarkerElement(val marker: TextLayoutResult?) :
    ModifierNodeElement<TWOutsideMarkerNode>() {
    override fun create() = TWOutsideMarkerNode(marker)

    override fun update(node: TWOutsideMarkerNode) {
        node.updateMarker(marker)
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "listOutside"
        properties["marker"] = marker
    }
}

private class TWOutsideMarkerNode(private var marker: TextLayoutResult?) :
    Modifier.Node(), LayoutAwareModifierNode, DrawModifierNode {
    override val shouldAutoInvalidate: Boolean
        get() = false

    private var firstBaseline = 0

    fun updateMarker(value: TextLayoutResult?) {
        if (marker == value) return
        marker = value
        invalidateDraw()
    }

    override fun onPlaced(coordinates: LayoutCoordinates) {
        val baseline =
            coordinates[FirstBaseline].takeUnless { it == AlignmentLine.Unspecified }
                ?: coordinates.size.height
        if (firstBaseline != baseline) {
            firstBaseline = baseline
            invalidateDraw()
        }
    }

    override fun ContentDrawScope.draw() {
        marker?.let {
            val x =
                if (layoutDirection == LayoutDirection.Ltr) -it.size.width.toFloat() else size.width
            drawText(it, topLeft = Offset(x, firstBaseline - it.firstBaseline))
        }
        drawContent()
    }
}
