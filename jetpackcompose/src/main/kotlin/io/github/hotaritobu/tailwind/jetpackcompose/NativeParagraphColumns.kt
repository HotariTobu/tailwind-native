package io.github.hotaritobu.tailwind.jetpackcompose

import android.content.ClipData
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.ClipEntry
import androidx.compose.ui.platform.LocalClipboard
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.copyText
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setSelection
import androidx.compose.ui.semantics.text
import androidx.compose.ui.semantics.textSelectionRange
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.unit.constrainWidth
import kotlinx.coroutines.launch

/** Read-only explicit paragraph source; one canonical native layout defines all source geometry. */
@Composable
public fun TW.Columns(
    text: AnnotatedString,
    modifier: Modifier = Modifier,
    textStyle: TextStyle = TextStyle.Default,
    count: Int? = null,
    columnWidth: Dp? = null,
    columnGap: Dp? = null,
    fill: TW.ColumnFill = TW.ColumnFill.Balance,
    whitespace: TW.ParagraphWhitespace? = null,
    fragmentation: TW.ParagraphFragmentation = TW.ParagraphFragmentation(),
    fragmentationRanges: List<TW.ParagraphFragmentationRange> = emptyList(),
    tabSize: TW.TabSize? = null,
) {
    require(count == null || count > 0)
    require(columnWidth == null || (columnWidth.value.isFinite() && columnWidth.value >= 0))
    require(columnGap == null || (columnGap.value.isFinite() && columnGap.value >= 0))
    val measurer = rememberTextMeasurer()
    var linkStates by remember(text.text) { mutableStateOf(TWParagraphLinkStates()) }
    val styledText = remember(text, linkStates) { paragraphLinkStyles(text, linkStates) }
    val displayText =
        remember(styledText, whitespace) { paragraphWhitespaceText(styledText, whitespace) }
    val density = LocalDensity.current
    val direction = LocalLayoutDirection.current
    BoxWithConstraints(modifier) {
        val gap =
            with(density) {
                columnGap?.roundToPx()
                    ?: androidx.compose.ui.text
                        .resolveDefaults(textStyle, direction)
                        .fontSize
                        .roundToPx()
            }
        val preferred = with(density) { columnWidth?.roundToPx() }
        val measured = run {
            val natural =
                if (constraints.hasBoundedWidth) constraints.maxWidth
                else {
                    val single =
                        preferred
                            ?: measurer
                                .measure(
                                    displayText,
                                    textStyle,
                                    layoutDirection = direction,
                                    softWrap = whitespace == null || whitespace.wraps,
                                    overflow =
                                        if (whitespace == null)
                                            androidx.compose.ui.text.style.TextOverflow.Clip
                                        else androidx.compose.ui.text.style.TextOverflow.Visible,
                                    placeholders =
                                        paragraphTabPlaceholders(
                                            measurer,
                                            displayText,
                                            textStyle,
                                            direction,
                                            density,
                                            whitespace,
                                            tabSize,
                                        ),
                                )
                                .size
                                .width
                    (single.toLong() * (count ?: 1) + gap.toLong() * ((count ?: 1) - 1))
                        .coerceAtMost((Constraints.Infinity - 1).toLong())
                        .toInt()
                }
            paragraphColumnFlow(
                measurer,
                styledText,
                textStyle,
                constraints.constrainWidth(natural),
                count,
                preferred,
                gap,
                fill,
                if (constraints.hasBoundedHeight) constraints.maxHeight else null,
                direction,
                whitespace,
                fragmentation,
                fragmentationRanges,
                tabSize,
                density,
            )
        }
        val flow =
            remember(
                measured.layout,
                measured.width,
                measured.geometry,
                measured.run,
                measured.lines,
                measured.whitespaceMapping?.original,
                measured.whitespaceMapping?.mode,
                measured.physicalBounds,
            ) {
                measured
            }
        val paints =
            remember(flow, flow.layout.multiParagraph.intrinsics.hasStaleResolvedFonts) {
                paragraphColumnPaintFragments(flow)
            }
        val physical = flow.physicalBounds
        val surfaceModifier =
            if (physical == null) Modifier
            else
                Modifier.layout { measurable, limits ->
                    val placeable =
                        measurable.measure(
                            Constraints.fixed(physical.width.toInt(), physical.height.toInt()),
                        )
                    layout(
                        limits.constrainWidth(flow.width),
                        limits.constrainHeight(flow.run.height),
                    ) {
                        placeable.place(physical.left.toInt(), physical.top.toInt())
                    }
                }
        ParagraphColumnSurface(
            flow = flow,
            paints = paints,
            modifier = surfaceModifier,
            onLinkStatesChanged = { linkStates = it },
        )
    }
}

/**
 * Pure Compose paragraph column surface retaining continuous layout geometry, links, selection, and
 * accessibility.
 */
@Composable
internal fun ParagraphColumnSurface(
    flow: TWParagraphColumnFlow,
    modifier: Modifier = Modifier,
    paints: List<TWParagraphColumnPaintFragment> =
        remember(flow) { paragraphColumnPaintFragments(flow) },
    onLinkStatesChanged: (TWParagraphLinkStates) -> Unit = {},
) {
    val uriHandler = LocalUriHandler.current
    val clipboard = LocalClipboard.current
    val scope = rememberCoroutineScope()
    val highlightColor = LocalTextSelectionColors.current.backgroundColor

    val sourceText = flow.whitespaceMapping?.original ?: flow.displayedText.text
    var selection by remember(sourceText) { mutableStateOf<TextRange?>(null) }
    var dragAnchor by remember(sourceText) { mutableStateOf<TextRange?>(null) }
    var dragPosition by remember(sourceText) { mutableStateOf(Offset.Zero) }

    val bindings =
        remember(flow.displayedText, flow.whitespaceMapping) {
            paragraphLinkBindings(flow.displayedText, flow.whitespaceMapping)
        }
    var focusedLink by remember(sourceText) { mutableStateOf<TWParagraphLinkKey?>(null) }
    var hoveredLink by remember(sourceText) { mutableStateOf<TWParagraphLinkKey?>(null) }
    var pressedLink by remember(sourceText) { mutableStateOf<TWParagraphLinkKey?>(null) }
    LaunchedEffect(focusedLink, hoveredLink, pressedLink) {
        onLinkStatesChanged(TWParagraphLinkStates(focusedLink, hoveredLink, pressedLink))
    }

    fun copySelection(): Boolean {
        val current = selection ?: return false
        if (current.collapsed) return false
        val low = current.min.coerceIn(0, flow.displayedText.length)
        val high = current.max.coerceIn(low, flow.displayedText.length)
        val textToCopy = flow.displayedText.text.substring(low, high)
        scope.launch { clipboard.setClipEntry(ClipEntry(ClipData.newPlainText("", textToCopy))) }
        return true
    }

    fun activateLink(link: LinkAnnotation) {
        val listener = link.linkInteractionListener
        if (listener != null) {
            listener.onClick(link)
        } else if (link is LinkAnnotation.Url) {
            uriHandler.openUri(link.url)
        }
    }

    val surfaceWidth = flow.physicalBounds?.width?.toInt() ?: flow.width
    val surfaceHeight = flow.physicalBounds?.height?.toInt() ?: flow.run.height

    val interactionModifier =
        modifier
            .focusable()
            .onPreviewKeyEvent { event ->
                if (event.type == KeyEventType.KeyDown && event.isCtrlPressed) {
                    when (event.key) {
                        Key.A ->
                            if (flow.displayedText.isNotEmpty()) {
                                selection = TextRange(0, flow.displayedText.length)
                                true
                            } else false
                        Key.C -> copySelection()
                        else -> false
                    }
                } else false
            }
            .pointerInput(flow) {
                detectTapGestures(
                    onTap = { selection = null },
                    onDoubleTap = { pos ->
                        if (flow.displayedText.isNotEmpty()) {
                            val offset = paragraphSourceOffset(flow, pos)
                            selection = flow.wordBoundary(offset)
                        }
                    },
                )
            }
            .pointerInput(flow) {
                detectDragGesturesAfterLongPress(
                    onDragStart = { start ->
                        if (flow.displayedText.isNotEmpty()) {
                            dragPosition = start
                            val offset = paragraphSourceOffset(flow, start)
                            val word = flow.wordBoundary(offset)
                            dragAnchor = word
                            selection = word
                        }
                    },
                    onDrag = { change, dragAmount ->
                        val anchor = dragAnchor ?: return@detectDragGesturesAfterLongPress
                        change.consume()
                        dragPosition += dragAmount
                        val offset = paragraphSourceOffset(flow, dragPosition)
                        val target = flow.wordBoundary(offset)
                        selection =
                            if (offset < anchor.start) TextRange(anchor.end, target.start)
                            else TextRange(anchor.start, target.end)
                    },
                    onDragEnd = { dragAnchor = null },
                    onDragCancel = { dragAnchor = null },
                )
            }
            .semantics {
                text = flow.displayedText
                selection?.let { textSelectionRange = it }
                setSelection { start, end, _ ->
                    if (
                        start in 0..flow.displayedText.length && end in 0..flow.displayedText.length
                    ) {
                        selection = TextRange(start, end)
                        true
                    } else false
                }
                copyText { copySelection() }
            }
            .drawBehind {
                val current = selection
                if (current != null && !current.collapsed) {
                    val low = current.min.coerceIn(0, flow.displayedText.length)
                    val high = current.max.coerceIn(low, flow.displayedText.length)
                    flow.selection(low, high).forEach { (_, path) ->
                        drawPath(path, color = highlightColor)
                    }
                }
                val native = flow.nativeText
                if (native != null) {
                    drawIntoCanvas { canvas -> native.drawColumns(canvas.nativeCanvas, flow.lines) }
                    return@drawBehind
                }
                for (fragment in paints) {
                    translate(fragment.translation.x, fragment.translation.y) {
                        drawIntoCanvas { target ->
                            val style = flow.layout.layoutInput.style
                            val brush = style.brush
                            if (brush != null) {
                                fragment.layout.multiParagraph.paint(
                                    target,
                                    brush = brush,
                                    alpha = style.alpha,
                                    shadow = style.shadow,
                                    decoration = style.textDecoration,
                                    drawStyle = style.drawStyle,
                                )
                            } else {
                                fragment.layout.multiParagraph.paint(
                                    target,
                                    color =
                                        if (style.color == Color.Unspecified) Color.Black
                                        else style.color,
                                    shadow = style.shadow,
                                    decoration = style.textDecoration,
                                    drawStyle = style.drawStyle,
                                )
                            }
                        }
                    }
                }
            }

    val measurePolicy =
        remember(flow, bindings, surfaceWidth, surfaceHeight) {
            MeasurePolicy { measurables, constraints ->
                val rects = bindings.map { (_, range) -> paragraphLinkBounds(flow, range) }
                val placeables = measurables.mapIndexed { index, measurable ->
                    val rect = rects[index]
                    measurable.measure(
                        Constraints.fixed(
                            rect.width.coerceAtLeast(0),
                            rect.height.coerceAtLeast(0),
                        ),
                    )
                }
                layout(
                    constraints.constrainWidth(surfaceWidth),
                    constraints.constrainHeight(surfaceHeight),
                ) {
                    placeables.forEachIndexed { index, placeable ->
                        val rect = rects[index]
                        placeable.place(rect.left, rect.top)
                    }
                }
            }
        }

    Layout(
        content = {
            bindings.forEach { (key, range) ->
                key(key) {
                    val interactionSource = remember(key) { MutableInteractionSource() }
                    val isFocused by interactionSource.collectIsFocusedAsState()
                    val isHovered by interactionSource.collectIsHoveredAsState()
                    val isPressed by interactionSource.collectIsPressedAsState()
                    LaunchedEffect(isFocused) {
                        if (isFocused) focusedLink = key
                        else if (focusedLink == key) focusedLink = null
                    }
                    LaunchedEffect(isHovered) {
                        if (isHovered) hoveredLink = key
                        else if (hoveredLink == key) hoveredLink = null
                    }
                    LaunchedEffect(isPressed) {
                        if (isPressed) pressedLink = key
                        else if (pressedLink == key) pressedLink = null
                    }
                    Box(
                        Modifier.focusable(interactionSource = interactionSource)
                            .hoverable(interactionSource = interactionSource)
                            .clickable(interactionSource = interactionSource, indication = null) {
                                activateLink(range.item)
                            },
                    )
                }
            }
        },
        modifier = interactionModifier,
        measurePolicy = measurePolicy,
    )
}

internal fun paragraphSourceOffset(flow: TWParagraphColumnFlow, point: Offset): Int {
    if (flow.lines.isEmpty()) return 0
    val column =
        flow.lines
            .groupBy { it.column }
            .values
            .minBy { lines ->
                val x = lines.first().translation.x
                when {
                    point.x < x -> x - point.x
                    point.x > x + flow.geometry.width -> point.x - x - flow.geometry.width
                    else -> 0f
                }
            }
    val line = column.minBy { line ->
        val top = line.nativeTop + line.translation.y
        val bottom = line.nativeBottom + line.translation.y
        when {
            point.y < top -> top - point.y
            point.y > bottom -> point.y - bottom
            else -> 0f
        }
    }
    return flow.offsetAt(point, line)
}

/**
 * Full-source draw-only copies retain native shaping context; canonical geometry is never replaced.
 */
internal data class TWParagraphColumnPaintFragment(
    val translation: Offset,
    val layout: androidx.compose.ui.text.TextLayoutResult,
)

internal fun paragraphColumnPaintFragments(
    flow: TWParagraphColumnFlow,
): List<TWParagraphColumnPaintFragment> {
    if (flow.nativeText != null) return emptyList()
    val input = flow.layout.layoutInput
    val measurer =
        androidx.compose.ui.text.TextMeasurer(
            input.fontFamilyResolver,
            input.density,
            input.layoutDirection,
            cacheSize = 0,
        )
    val transparent =
        androidx.compose.ui.text.SpanStyle(
            color = Color.Transparent,
            background = Color.Transparent,
            shadow = androidx.compose.ui.graphics.Shadow(Color.Transparent),
            textDecoration = androidx.compose.ui.text.style.TextDecoration.None,
        )
    return flow.lines
        .groupBy { it.column }
        .values
        .map { lines ->
            val text =
                AnnotatedString.Builder()
                    .apply {
                        append(input.text)
                        if (lines.first().start > 0) addStyle(transparent, 0, lines.first().start)
                        if (lines.last().end < input.text.length)
                            addStyle(transparent, lines.last().end, input.text.length)
                    }
                    .toAnnotatedString()
            val paint =
                measurer.measure(
                    text,
                    input.style,
                    constraints = input.constraints,
                    layoutDirection = input.layoutDirection,
                    softWrap = input.softWrap,
                    maxLines = input.maxLines,
                    overflow = input.overflow,
                    placeholders = input.placeholders,
                    skipCache = true,
                )
            TWParagraphColumnPaintFragment(lines.first().translation, paint)
        }
}

/** Link styling participates in the same continuous native layout as its surrounding source. */
internal fun paragraphLinkStyles(
    text: AnnotatedString,
    states: TWParagraphLinkStates = TWParagraphLinkStates(),
): AnnotatedString {
    val styles =
        paragraphLinkBindings(text).mapNotNull { (key, range) ->
            val configured = range.item.styles ?: return@mapNotNull null
            var style = configured.style
            listOf(
                    states.focused to configured.focusedStyle,
                    states.hovered to configured.hoveredStyle,
                    states.pressed to configured.pressedStyle,
                )
                .forEach { (active, extra) ->
                    if (active == key && extra != null) style = style?.merge(extra) ?: extra
                }
            style?.let { Triple(range.start, range.end, it) }
        }
    if (styles.isEmpty()) return text
    return AnnotatedString.Builder(text)
        .apply { styles.forEach { (start, end, style) -> addStyle(style, start, end) } }
        .toAnnotatedString()
}
