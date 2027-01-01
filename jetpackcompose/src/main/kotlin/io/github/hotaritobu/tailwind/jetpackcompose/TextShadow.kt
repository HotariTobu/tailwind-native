package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.Rect
import android.util.Log
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toColorLong
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import java.nio.ByteBuffer
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max

@Composable
private fun textShadowValue(color: Color, blur: Number, x: Number, y: Number): Shadow {
    val radius = nativeFloat(finiteNumber(blur))
    require(radius >= 0) { "Text shadow blur must be nonnegative" }
    val density = LocalDensity.current.density
    val sigma = radius * density / 2
    val nativeRadius = if (sigma == 0f) 0f else max(.001f, (sigma - .5f) / .57735f)
    val shadow =
        Shadow(
            color,
            Offset(nativeFloat(finiteNumber(x)) * density, nativeFloat(finiteNumber(y)) * density),
            nativeRadius,
        )
    // Shadow.None is black at the origin with zero radius. An equivalent black
    // in linear sRGB keeps the color and zero radius without matching that sentinel.
    return if (shadow == Shadow.None) shadow.copy(color = color.convert(ColorSpaces.LinearSrgb))
    else shadow
}

/** Text-only shadow; offsets and CSS blur radius use dp and do not change text layout. */
@Composable
public fun TextStyle.textShadow(
    color: Color,
    blur: Number = 0,
    x: Number = 0,
    y: Number = 0,
): TextStyle = copy(shadow = textShadowValue(color, blur, x, y))

@Composable
public fun SpanStyle.textShadow(
    color: Color,
    blur: Number = 0,
    x: Number = 0,
    y: Number = 0,
): SpanStyle = copy(shadow = textShadowValue(color, blur, x, y))

public fun TextStyle.textShadowNone(): TextStyle = copy(shadow = Shadow.None)

// Native span shadows are applied directly to TextPaint; transparent clears
// inherited shadows without turning Shadow.None's black origin into a visible shadow.
public fun SpanStyle.textShadowNone(): SpanStyle = copy(shadow = Shadow(Color.Transparent))

/**
 * Appends glyph shadows inside the complete native modifier chain. Supply the native onTextLayout
 * result getter and the current effective style passed to the control. The origin uses native
 * pixels; clipToBounds supplies a scrollable input's viewport.
 */
internal fun Modifier.textShadowMask(
    layout: () -> TextLayoutResult?,
    style: TextStyle,
    layers: List<TW.TextShadow>,
    origin: () -> Offset = { Offset.Zero },
    clipToBounds: Boolean = false,
    active: Boolean = true,
    background: TWTextShadowBackground? = null,
): Modifier {
    if (!active || layers.isEmpty() || layers.all { it.color.alpha == 0f }) return this
    return then(
        TWNativeTextShadowElement(layout, style, layers.toList(), origin, clipToBounds, background),
    )
}

private data class TWNativeTextShadowElement(
    val layout: () -> TextLayoutResult?,
    val style: TextStyle,
    val layers: List<TW.TextShadow>,
    val origin: () -> Offset,
    val clipToBounds: Boolean,
    val background: TWTextShadowBackground?,
) : ModifierNodeElement<TWNativeTextShadowNode>() {
    override fun create() =
        TWNativeTextShadowNode(layout, style, layers, origin, clipToBounds, background)

    override fun update(node: TWNativeTextShadowNode) {
        node.layout = layout
        node.style = style
        node.layers = layers
        node.origin = origin
        node.clipToBounds = clipToBounds
        node.background = background
    }

    override fun androidx.compose.ui.platform.InspectorInfo.inspectableProperties() {
        name = "textShadowMask"
        properties["layers"] = layers
        properties["clipToBounds"] = clipToBounds
    }
}

private data class TWTextShadowBitmap(
    val bitmap: Bitmap,
    val left: Float,
    val top: Float,
    val scale: Float,
)

private class TWNativeTextShadowNode(
    var layout: () -> TextLayoutResult?,
    var style: TextStyle,
    var layers: List<TW.TextShadow>,
    var origin: () -> Offset,
    var clipToBounds: Boolean,
    var background: TWTextShadowBackground?,
) : Modifier.Node(), DrawModifierNode {
    private var source: TextLayoutResult? = null
    private var sourceStyle: TextStyle? = null
    private var normalized: TextLayoutResult? = null
    private var rejected = false
    private var bitmapLayout: TextLayoutResult? = null
    private var bitmapClip: Rect? = null
    private var bitmapOrigin = Offset.Unspecified
    private var bitmapDensity = Float.NaN
    private var bitmapLayers: List<TW.TextShadow> = emptyList()
    private val bitmaps = mutableListOf<TWTextShadowBitmap?>()
    private val selectionPaint = androidx.compose.ui.graphics.Paint()
    private val shadowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val clipBoundsRect = Rect()

    override fun onDetach() {
        clearBitmaps()
    }

    private fun clearBitmaps() {
        bitmaps.forEach { it?.bitmap?.recycle() }
        bitmaps.clear()
        bitmapLayout = null
    }

    private fun maskLayout(actual: TextLayoutResult): TextLayoutResult? {
        // A late font can resolve before the native control publishes its new layout.
        if (actual.multiParagraph.intrinsics.hasStaleResolvedFonts) return null
        if (source === actual && sourceStyle == style) {
            if (rejected) return null
            normalized?.let { if (!it.multiParagraph.intrinsics.hasStaleResolvedFonts) return it }
        }
        val candidate = normalizeTextShadowLayout(actual, style)
        if (
            actual.multiParagraph.intrinsics.hasStaleResolvedFonts ||
                candidate.multiParagraph.intrinsics.hasStaleResolvedFonts
        )
            return null
        source = actual
        sourceStyle = style
        rejected = !sameTextShadowGeometry(actual, candidate)
        normalized = if (rejected) null else candidate
        clearBitmaps()
        if (rejected)
            Log.w(
                "TailwindJetpackCompose",
                "textShadow mask differs from the native text layout; shadow deferred",
            )
        return normalized
    }

    private var backgroundSource: TextLayoutResult? = null
    private var backgroundColor = Color.Unspecified
    private var backgroundLayout: TextLayoutResult? = null

    private fun ContentDrawScope.paintBackground(
        actual: TextLayoutResult,
        config: TWTextShadowBackground,
        point: Offset,
    ) {
        if (backgroundSource !== actual || backgroundColor != config.color) {
            val input = actual.layoutInput
            val overrideIndex =
                if (config.tag == null)
                    input.text.spanStyles.indexOfLast {
                        it.start == 0 &&
                            it.end == input.text.length &&
                            it.item == nativeTextShadowOverride
                    }
                else -1
            var spanIndex = -1
            val text =
                input.text.flatMapAnnotations {
                    val span = it.item as? SpanStyle
                    if (span != null) spanIndex++
                    when {
                        (config.tag != null && it.tag == config.tag) ||
                            (config.tag == null && span != null && spanIndex == overrideIndex) ->
                            emptyList()
                        span == null -> listOf(it)
                        else ->
                            listOf(
                                AnnotatedString.Range(
                                    span.copy(
                                        color = Color.Transparent,
                                        shadow = null,
                                        textDecoration = TextDecoration.None,
                                    ),
                                    it.start,
                                    it.end,
                                    it.tag,
                                ),
                            )
                    }
                }
            backgroundLayout =
                TextMeasurer(
                        input.fontFamilyResolver,
                        input.density,
                        input.layoutDirection,
                        cacheSize = 0,
                    )
                    .measure(
                        text,
                        style =
                            input.style.copy(
                                color = Color.Transparent,
                                background = config.color,
                                shadow = Shadow.None,
                                textDecoration = TextDecoration.None,
                            ),
                        overflow = input.overflow,
                        softWrap = input.softWrap,
                        maxLines = input.maxLines,
                        placeholders = input.placeholders,
                        constraints = input.constraints,
                    )
            backgroundSource = actual
            backgroundColor = config.color
        }
        val composeCanvas = drawContext.canvas
        val native = composeCanvas.nativeCanvas
        val save = native.save()
        try {
            if (clipToBounds) native.clipRect(0f, 0f, size.width, size.height)
            native.translate(point.x, point.y)
            config.selection?.invoke()?.let { range ->
                require(range.min >= 0 && range.max <= actual.layoutInput.text.length) {
                    "Native visual selection is outside the paragraph"
                }
                if (!range.collapsed) {
                    val path = actual.getPathForRange(range.min, range.max)
                    selectionPaint.color = config.selectionColor
                    val selectionSave = native.save()
                    try {
                        if (
                            config.clipSelectionToLayout &&
                                actual.hasVisualOverflow &&
                                actual.layoutInput.overflow !=
                                    androidx.compose.ui.text.style.TextOverflow.Visible
                        ) {
                            native.clipRect(
                                0f,
                                0f,
                                actual.size.width.toFloat(),
                                actual.size.height.toFloat(),
                            )
                        }
                        composeCanvas.drawPath(path, selectionPaint)
                    } finally {
                        native.restoreToCount(selectionSave)
                    }
                }
            }
            // Native input draws its selection path before paragraph backgrounds.
            backgroundLayout?.multiParagraph?.paint(composeCanvas)
        } finally {
            native.restoreToCount(save)
        }
    }

    override fun ContentDrawScope.draw() {
        val actual = layout()
        if (actual == null || size.width <= 0f || size.height <= 0f) {
            drawContent()
            return
        }
        val point = origin()
        background?.let { paintBackground(actual, it, point) }
        val mask = maskLayout(actual)
        if (mask == null) {
            drawContent()
            return
        }
        require(point.x.isFinite() && point.y.isFinite()) { "Text origin must be finite" }
        val native = drawContext.canvas.nativeCanvas
        if (!native.getClipBounds(clipBoundsRect)) {
            drawContent()
            return
        }
        val clip = clipBoundsRect
        if (
            clipToBounds &&
                !clip.intersect(0, 0, ceil(size.width).toInt(), ceil(size.height).toInt())
        ) {
            drawContent()
            return
        }
        if (
            actual.hasVisualOverflow &&
                actual.layoutInput.overflow != TextOverflow.Visible &&
                !clip.intersect(
                    floor(point.x).toInt(),
                    floor(point.y).toInt(),
                    ceil(point.x + actual.size.width).toInt(),
                    ceil(point.y + actual.size.height).toInt(),
                )
        ) {
            drawContent()
            return
        }
        if (clip.isEmpty) {
            drawContent()
            return
        }
        if (
            bitmapLayout !== mask ||
                bitmapClip != clip ||
                bitmapOrigin != point ||
                bitmapDensity != density ||
                bitmapLayers != layers
        ) {
            clearBitmaps()
            bitmapLayout = mask
            bitmapClip = Rect(clip)
            bitmapOrigin = point
            bitmapDensity = density
            bitmapLayers = layers
            layers.forEach {
                bitmaps +=
                    if (it.color.alpha == 0f) null
                    else textShadowBitmap(mask, it, point, clip, density)
            }
        }
        val save = native.save()
        try {
            native.clipRect(clip)
            for (index in layers.indices.reversed()) bitmaps[index]?.let {
                shadowPaint.setColor(
                    layers[index].color.convert(ColorSpaces.ExtendedSrgb).toColorLong(),
                )
                val layerSave = native.save()
                try {
                    native.translate(it.left, it.top)
                    native.scale(it.scale, it.scale)
                    shadowPaint.isFilterBitmap = it.scale != 1f
                    native.drawBitmap(it.bitmap, 0f, 0f, shadowPaint)
                } finally {
                    native.restoreToCount(layerSave)
                }
            }
        } finally {
            native.restoreToCount(save)
        }
        // The original native foreground keeps its real Canvas and hardware effects.
        drawContent()
    }
}

private fun normalizeTextShadowLayout(
    actual: TextLayoutResult,
    current: TextStyle,
): TextLayoutResult {
    val input = actual.layoutInput
    fun opaque(color: Color, inherited: Color) =
        if (color == Color.Unspecified) inherited else color.copy(alpha = 1f)
    val foreground = opaque(current.color, opaque(input.style.color, Color.Black))
    val maskAnnotations = mutableListOf<AnnotatedString.Range<out AnnotatedString.Annotation>>()
    input.text.mapAnnotations {
        val span = it.item as? SpanStyle
        val normalized =
            if (span == null) it
            else
                AnnotatedString.Range(
                    span.copy(
                        color = opaque(span.color, foreground),
                        background = Color.Transparent,
                        shadow = null,
                    ),
                    it.start,
                    it.end,
                    it.tag,
                )
        maskAnnotations += normalized
        it
    }
    // A local native shadow (including an explicit transparent/none shadow) overrides
    // the inherited list. Leave its actual native paint intact and omit that run's mask.
    input.text.spanStyles
        .filter { it.item.shadow != null }
        .forEach {
            maskAnnotations +=
                AnnotatedString.Range(SpanStyle(color = Color.Transparent), it.start, it.end)
        }
    val text = AnnotatedString(input.text.text, maskAnnotations)
    val maskStyle =
        input.style.copy(
            color = foreground,
            background = Color.Transparent,
            shadow = Shadow.None,
            drawStyle = current.drawStyle ?: Fill,
            textDecoration = current.textDecoration ?: TextDecoration.None,
        )
    return TextMeasurer(
            input.fontFamilyResolver,
            input.density,
            input.layoutDirection,
            cacheSize = 0,
        )
        .measure(
            text,
            style = maskStyle,
            overflow = input.overflow,
            softWrap = input.softWrap,
            maxLines = input.maxLines,
            placeholders = input.placeholders,
            constraints = input.constraints,
        )
}

private fun sameTextShadowGeometry(native: TextLayoutResult, mask: TextLayoutResult): Boolean {
    if (native.size != mask.size || native.lineCount != mask.lineCount) return false
    for (line in 0 until native.lineCount) {
        if (
            native.getLineBaseline(line) != mask.getLineBaseline(line) ||
                native.getLineStart(line) != mask.getLineStart(line) ||
                native.getLineEnd(line) != mask.getLineEnd(line)
        )
            return false
    }
    for (offset in native.layoutInput.text.text.indices) if (
        native.getBoundingBox(offset) != mask.getBoundingBox(offset)
    )
        return false
    return true
}

private fun textShadowBitmap(
    layout: TextLayoutResult,
    layer: TW.TextShadow,
    origin: Offset,
    clip: Rect,
    density: Float,
): TWTextShadowBitmap? {
    val sigma = finiteNumber(layer.blur) * density / 2
    // Gaussian convolution is evaluated at a reduced raster scale for broad filters.
    // This bounds the working image and kernel without imposing a public radius cap.
    val rasterScale =
        if (sigma <= 16.0) 1.0
        else
            minOf(
                16.0 / sigma,
                1020.0 /
                    maxOf(
                        clip.width().toDouble() + sigma * 8,
                        clip.height().toDouble() + sigma * 8,
                    ),
            )
    val scaledSigma = (sigma * rasterScale).toFloat()
    val padding = ceil(scaledSigma * 4).toInt() + 2
    val width = ceil(clip.width() * rasterScale).toInt() + padding * 2
    val height = ceil(clip.height() * rasterScale).toInt() + padding * 2
    val bitmap =
        Bitmap.createBitmap(width, height, Bitmap.Config.ALPHA_8).apply {
            this.density = Bitmap.DENSITY_NONE
        }
    try {
        val x = nativeFloat(finiteNumber(layer.x)) * density
        val y = nativeFloat(finiteNumber(layer.y)) * density
        val recording =
            android.graphics.Canvas(bitmap).apply {
                translate(padding.toFloat(), padding.toFloat())
                scale(rasterScale.toFloat(), rasterScale.toFloat())
                translate(origin.x + x - clip.left, origin.y + y - clip.top)
            }
        // Rasterize only the independent normalized native paragraph, never the control.
        layout.multiParagraph.paint(Canvas(recording))
        val bytes = ByteArray(bitmap.byteCount)
        bitmap.copyPixelsToBuffer(ByteBuffer.wrap(bytes))
        var left = width
        var top = height
        var right = -1
        var bottom = -1
        for (row in 0 until height) for (column in 0 until width) if (
            bytes[row * bitmap.rowBytes + column].toInt() != 0
        ) {
            left = minOf(left, column)
            right = maxOf(right, column)
            top = minOf(top, row)
            bottom = maxOf(bottom, row)
        }
        if (right < left) return null
        left = maxOf(0, left - padding)
        right = minOf(width - 1, right + padding)
        top = maxOf(0, top - padding)
        bottom = minOf(height - 1, bottom + padding)
        val cropped =
            Bitmap.createBitmap(right - left + 1, bottom - top + 1, Bitmap.Config.ALPHA_8).apply {
                this.density = Bitmap.DENSITY_NONE
            }
        android.graphics.Canvas(cropped).drawBitmap(bitmap, -left.toFloat(), -top.toFloat(), null)
        if (scaledSigma > 0f) gaussianBlurPixels(cropped, scaledSigma)
        return TWTextShadowBitmap(
            cropped,
            (clip.left + (left - padding) / rasterScale).toFloat(),
            (clip.top + (top - padding) / rasterScale).toFloat(),
            (1 / rasterScale).toFloat(),
        )
    } finally {
        bitmap.recycle()
    }
}
