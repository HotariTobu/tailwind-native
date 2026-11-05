package dev.tailwind.nativeui

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.view.View
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.viewinterop.AndroidView

/** Read-only explicit paragraph source; the native paragraph is shaped once at the column width. */
@Composable
fun TW.Columns(text: AnnotatedString, modifier: Modifier = Modifier, textStyle: TextStyle = TextStyle.Default,
               count: Int? = null, columnWidth: Dp? = null, columnGap: Dp? = null,
               fill: TWColumnFill = TWColumnFill.Balance) {
    require(count == null || count > 0)
    require(columnWidth == null || (columnWidth.value.isFinite() && columnWidth.value >= 0))
    require(columnGap == null || (columnGap.value.isFinite() && columnGap.value >= 0))
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val direction = LocalLayoutDirection.current
    BoxWithConstraints(modifier) {
        val gap = with(density) { columnGap?.roundToPx() ?: androidx.compose.ui.text.resolveDefaults(textStyle, direction).fontSize.roundToPx() }
        val preferred = with(density) { columnWidth?.roundToPx() }
        val flow = remember(text, textStyle, count, preferred, gap, fill, constraints, measurer, direction) {
            val natural = if (constraints.hasBoundedWidth) constraints.maxWidth else {
                val single = preferred ?: measurer.measure(text, textStyle, layoutDirection = direction).size.width
                (single.toLong() * (count ?: 1) + gap.toLong() * ((count ?: 1) - 1)).coerceAtMost((Constraints.Infinity - 1).toLong()).toInt()
            }
            paragraphColumnFlow(measurer, text, textStyle, constraints.constrainWidth(natural), count, preferred, gap, fill,
                if (constraints.hasBoundedHeight) constraints.maxHeight else null, direction)
        }
        AndroidView(factory = { TWNativeParagraphColumnView(it, flow) }, update = { it.updateFlow(flow) })
    }
}

/** Explicit-source read-only paragraph surface. Native layout remains continuous across columns. */
internal class TWNativeParagraphColumnView(context: Context, initialFlow: TWParagraphColumnFlow) : View(context) {
    var flow: TWParagraphColumnFlow = initialFlow
        private set
    fun updateFlow(value: TWParagraphColumnFlow) {
        if (flow === value) return
        val replaced = flow.layout.layoutInput.text.text != value.layout.layoutInput.text.text
        flow = value
        if (replaced) {
            val hadSelection = selectionDefined
            selectedRange = TextRange.Zero; selectionDefined = false; mode?.finish()
            if (hadSelection) sendAccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED)
            val event = android.view.accessibility.AccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED)
            event.contentChangeTypes = android.view.accessibility.AccessibilityEvent.CONTENT_CHANGE_TYPE_TEXT
            if ((context.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager).isEnabled) sendAccessibilityEventUnchecked(event)
        }
        requestLayout(); invalidate()
        if (mode != null) post { if (isAttachedToWindow) { showHandles(); mode?.invalidateContentRect() } }
    }
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        setMeasuredDimension(resolveSize(flow.width, widthMeasureSpec), resolveSize(flow.run.height, heightMeasureSpec))
    }
    override fun onDetachedFromWindow() {
        mode?.finish(); handlePopups.forEach { it.dismiss() }; magnifier?.dismiss(); magnifier = null
        super.onDetachedFromWindow()
    }
    init { importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES; isFocusable = true }
    override fun onInitializeAccessibilityNodeInfo(info: android.view.accessibility.AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        info.text = flow.layout.layoutInput.text.text
        info.isEditable = false
        info.setTextSelection(if (selectionDefined) selection.start else -1, if (selectionDefined) selection.end else -1)
        if (android.os.Build.VERSION.SDK_INT >= 33) info.isTextSelectable = true
        info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_SET_SELECTION)
        if (!selection.collapsed && selectionDefined) info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_COPY)
        info.movementGranularities = android.view.accessibility.AccessibilityNodeInfo.MOVEMENT_GRANULARITY_CHARACTER
        info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_NEXT_AT_MOVEMENT_GRANULARITY)
        info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_PREVIOUS_AT_MOVEMENT_GRANULARITY)
        info.availableExtraData = listOf(android.view.accessibility.AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_KEY)
    }
    override fun onInitializeAccessibilityEvent(event: android.view.accessibility.AccessibilityEvent) {
        super.onInitializeAccessibilityEvent(event)
        event.text.add(flow.layout.layoutInput.text.text)
        if (event.eventType == android.view.accessibility.AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED) {
            event.fromIndex = if (selectionDefined) selection.start else -1; event.toIndex = if (selectionDefined) selection.end else -1
            event.itemCount = flow.layout.layoutInput.text.length
        }
    }
    override fun performAccessibilityAction(action: Int, args: android.os.Bundle?): Boolean {
        val next = action == android.view.accessibility.AccessibilityNodeInfo.ACTION_NEXT_AT_MOVEMENT_GRANULARITY
        val previous = action == android.view.accessibility.AccessibilityNodeInfo.ACTION_PREVIOUS_AT_MOVEMENT_GRANULARITY
        if (next || previous) {
            if (args?.getInt(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_MOVEMENT_GRANULARITY_INT) != android.view.accessibility.AccessibilityNodeInfo.MOVEMENT_GRANULARITY_CHARACTER) return false
            val iterator = java.text.BreakIterator.getCharacterInstance(resources.configuration.locales[0])
            iterator.setText(flow.layout.layoutInput.text.text)
            val current = if (selectionDefined) selection.end else if (next) 0 else flow.layout.layoutInput.text.length
            val boundary = if (next) iterator.following(current) else iterator.preceding(current)
            if (boundary == java.text.BreakIterator.DONE) return false
            val from = minOf(boundary, current)
            val to = maxOf(boundary, current)
            selection = if (args.getBoolean(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_EXTEND_SELECTION_BOOLEAN)) TextRange(if (selectionDefined) selection.start else current, boundary) else TextRange(boundary)
            invalidate()
            val event = android.view.accessibility.AccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_TEXT_TRAVERSED_AT_MOVEMENT_GRANULARITY)
            onInitializeAccessibilityEvent(event)
            event.setSource(this)
            event.action = action
            event.movementGranularity = android.view.accessibility.AccessibilityNodeInfo.MOVEMENT_GRANULARITY_CHARACTER
            event.fromIndex = from; event.toIndex = to
            if ((context.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager).isEnabled) parent?.requestSendAccessibilityEvent(this, event)
            return true
        }
        if (action == android.view.accessibility.AccessibilityNodeInfo.ACTION_SET_SELECTION) {
            val start = args?.getInt(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, -1) ?: -1
            val end = args?.getInt(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, -1) ?: -1
            if (start !in 0..flow.layout.layoutInput.text.length || end !in 0..flow.layout.layoutInput.text.length) return false
            selection = TextRange(start, end)
            invalidate()
            return true
        }
        if (action == android.view.accessibility.AccessibilityNodeInfo.ACTION_COPY) {
            if (!selectionDefined || selection.collapsed) return false
            val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
            clipboard.setPrimaryClip(android.content.ClipData.newPlainText(null, flow.layout.layoutInput.text.text.substring(selection.min, selection.max)))
            return true
        }
        return super.performAccessibilityAction(action, args)
    }
    override fun addExtraDataToAccessibilityNodeInfo(info: android.view.accessibility.AccessibilityNodeInfo, key: String, args: android.os.Bundle?) {
        super.addExtraDataToAccessibilityNodeInfo(info, key, args)
        if (key != android.view.accessibility.AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_KEY) return
        val start = args?.getInt(android.view.accessibility.AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_START_INDEX, -1) ?: -1
        val length = args?.getInt(android.view.accessibility.AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_LENGTH, -1) ?: -1
        if (start < 0 || length < 0 || start.toLong() + length > flow.layout.layoutInput.text.length) return
        val origin = IntArray(2); getLocationOnScreen(origin)
        val rects = Array(length) { index ->
            val offset = start + index
            val rect = flow.layout.getBoundingBox(offset).translate(flow.lineForOffset(offset).translation)
            android.graphics.RectF(rect.left + origin[0], rect.top + origin[1], rect.right + origin[0], rect.bottom + origin[1])
        }
        info.extras.putParcelableArray(key, rects)
    }
    private var selectionDefined = false
    private var selectedRange = TextRange.Zero
    var selection: TextRange
        get() = selectedRange
        set(value) {
            val changed = !selectionDefined || selectedRange != value
            selectedRange = value; selectionDefined = true
            if (changed && isAttachedToWindow) sendAccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED)
        }
    var mode: android.view.ActionMode? = null
    val handlePopups = mutableListOf<android.widget.PopupWindow>()
    internal var magnifier: android.widget.Magnifier? = null
    private fun handleRunDirection(offset: Int, start: Boolean): androidx.compose.ui.text.style.ResolvedTextDirection {
        val character = (if (start) offset else offset - 1).coerceIn(0, (flow.layout.layoutInput.text.length - 1).coerceAtLeast(0))
        return flow.layout.getBidiRunDirection(character)
    }
    internal fun handleAnchor(offset: Int, start: Boolean): Offset {
        val line = flow.lineForOffset(offset)
        val primary = handleRunDirection(offset, start) == flow.layout.getParagraphDirection(offset)
        return Offset(flow.layout.getHorizontalPosition(offset, primary), line.nativeBottom) + line.translation
    }
    private fun showHandles() {
        if (!selectionDefined || selection.collapsed || flow.lines.isEmpty()) { handlePopups.forEach { it.dismiss() }; return }
        val endpoints = listOf(selection.min, selection.max)
        val attrs = context.obtainStyledAttributes(intArrayOf(android.R.attr.textSelectHandleLeft, android.R.attr.textSelectHandleRight))
        endpoints.forEachIndexed { index, offset ->
            val rtl = handleRunDirection(offset, index == 0) == androidx.compose.ui.text.style.ResolvedTextDirection.Rtl
            val drawable = attrs.getDrawable(if ((index == 0) != rtl) 0 else 1)!!
            val w = drawable.intrinsicWidth.coerceAtLeast(1)
            val h = drawable.intrinsicHeight.coerceAtLeast(1)
            val popup = if (handlePopups.size > index) handlePopups[index] else {
                val handle = View(context).apply { background = drawable }
                android.widget.PopupWindow(handle, w, h).also { window ->
                    handlePopups.add(window)
                    handle.setOnTouchListener { _, event ->
                        if (event.actionMasked == android.view.MotionEvent.ACTION_MOVE) {
                            val owner = IntArray(2); getLocationOnScreen(owner)
                            val hit = sourceOffset(Offset(event.rawX - owner[0], event.rawY - owner[1]))
                            selection = if (index == 0) TextRange(hit, selection.max) else TextRange(selection.min, hit)
                            showHandles(); mode?.invalidateContentRect(); invalidate()
                        }
                        true
                    }
                }
            }
            popup.contentView.background = drawable
            popup.contentView.invalidate()
            val anchor = handleAnchor(offset, index == 0)
            val owner = IntArray(2); getLocationOnScreen(owner)
            val hotspot = if ((index == 0) == rtl) w / 4 else 3 * w / 4
            val x = owner[0] + anchor.x.toInt() - hotspot
            val y = owner[1] + anchor.y.toInt()
            if (popup.isShowing) popup.update(x, y, w, h) else popup.showAtLocation(this, android.view.Gravity.NO_GRAVITY, x, y)
        }
        attrs.recycle()
    }
    private var word = TextRange.Zero
    private var selecting = false
    private val actions = object : android.view.ActionMode.Callback2() {
        override fun onCreateActionMode(mode: android.view.ActionMode, menu: android.view.Menu): Boolean {
            menu.add(0, android.R.id.copy, 0, android.R.string.copy)
            menu.add(0, android.R.id.selectAll, 1, android.R.string.selectAll)
            return true
        }
        override fun onPrepareActionMode(mode: android.view.ActionMode, menu: android.view.Menu) = false
        override fun onActionItemClicked(mode: android.view.ActionMode, item: android.view.MenuItem): Boolean {
            if (item.itemId == android.R.id.selectAll) {
                selection = TextRange(0, flow.layout.layoutInput.text.length)
                showHandles(); mode.invalidateContentRect(); invalidate()
                return true
            }
            if (item.itemId != android.R.id.copy) return false
            val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
            clipboard.setPrimaryClip(android.content.ClipData.newPlainText(null,
                flow.layout.layoutInput.text.text.substring(selection.min, selection.max)))
            return true
        }
        override fun onDestroyActionMode(mode: android.view.ActionMode) {
            this@TWNativeParagraphColumnView.mode = null
            handlePopups.forEach { it.dismiss() }
            magnifier?.dismiss()
        }
        override fun onGetContentRect(mode: android.view.ActionMode, view: View, outRect: android.graphics.Rect) {
            outRect.set(selectionContentRect())
        }
    }
    private val gestures = android.view.GestureDetector(context, object : android.view.GestureDetector.SimpleOnGestureListener() {
        override fun onDown(event: android.view.MotionEvent): Boolean { selecting = false; return true }
        override fun onSingleTapUp(event: android.view.MotionEvent): Boolean { performClick(); return true }
        override fun onLongPress(event: android.view.MotionEvent) {
            word = flow.layout.getWordBoundary(sourceOffset(Offset(event.x, event.y)))
            if (word.collapsed || flow.layout.layoutInput.text.text.substring(word.min, word.max).all { it.isWhitespace() }) return
            selection = word
            selecting = true
            mode?.finish()
            mode = startActionMode(actions, android.view.ActionMode.TYPE_FLOATING)
            showHandles()
            invalidate()
        }
    })
    override fun performClick(): Boolean { super.performClick(); return true }
    override fun onTouchEvent(event: android.view.MotionEvent): Boolean {
        gestures.onTouchEvent(event)
        if (selecting && event.actionMasked == android.view.MotionEvent.ACTION_MOVE) {
            val offset = sourceOffset(Offset(event.x, event.y))
            val targetWord = flow.layout.getWordBoundary(offset)
            selection = if (offset < word.start) TextRange(word.end, targetWord.start) else TextRange(word.start, targetWord.end)
            showHandles()
            run {
                if (magnifier == null) magnifier = android.widget.Magnifier.Builder(this).build()
                magnifier!!.show(event.x, event.y)
            }
            mode?.invalidateContentRect()
            invalidate()
        }
        if (event.actionMasked == android.view.MotionEvent.ACTION_UP || event.actionMasked == android.view.MotionEvent.ACTION_CANCEL) magnifier?.dismiss()
        if (event.actionMasked == android.view.MotionEvent.ACTION_CANCEL) selecting = false
        return true
    }
    internal fun selectionContentRect(): android.graphics.Rect {
        val bounds = flow.selection(selection.start, selection.end).map { it.second.getBounds() }
        if (bounds.isEmpty()) {
            if (flow.lines.isEmpty()) return android.graphics.Rect()
            val caret = flow.caret(selection.end.coerceIn(0, flow.layout.layoutInput.text.length))
            return android.graphics.Rect(kotlin.math.floor(caret.left).toInt(), kotlin.math.floor(caret.top).toInt(), kotlin.math.ceil(caret.right).toInt(), kotlin.math.ceil(caret.bottom).toInt())
        }
        return android.graphics.Rect(kotlin.math.floor(bounds.minOf { it.left }).toInt(), kotlin.math.floor(bounds.minOf { it.top }).toInt(),
            kotlin.math.ceil(bounds.maxOf { it.right }).toInt(), kotlin.math.ceil(bounds.maxOf { it.bottom }).toInt())
    }
    internal val selectionHighlightColor: Int = run {
        val attributes = context.obtainStyledAttributes(null, intArrayOf(android.R.attr.textColorHighlight), android.R.attr.textViewStyle, 0)
        try { attributes.getColor(0, 0) } finally { attributes.recycle() }
    }
    private val highlight = Paint().apply { color = selectionHighlightColor }
    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        flow.selection(selection.start, selection.end).forEach { (_, path) -> canvas.drawPath(path.asAndroidPath(), highlight) }
        flow.lines.groupBy { it.column }.values.forEach { lines ->
            val first = lines.first()
            canvas.save()
            canvas.translate(first.translation.x, first.translation.y)
            canvas.clipRect(0f, first.nativeTop, flow.geometry.width.toFloat(), lines.last().nativeBottom)
            val style = flow.layout.layoutInput.style
            val nativeCanvas = androidx.compose.ui.graphics.Canvas(canvas)
            val brush = style.brush
            if (brush != null) flow.layout.multiParagraph.paint(nativeCanvas, brush = brush, alpha = style.alpha, shadow = style.shadow, decoration = style.textDecoration, drawStyle = style.drawStyle)
            else flow.layout.multiParagraph.paint(nativeCanvas, color = if (style.color == Color.Unspecified) Color.Black else style.color, shadow = style.shadow, decoration = style.textDecoration, drawStyle = style.drawStyle)
            canvas.restore()
        }
    }
    fun sourceOffset(point: Offset): Int {
        if (flow.lines.isEmpty()) return 0
        val column = flow.lines.groupBy { it.column }.values.minBy { lines ->
            val x = lines.first().translation.x
            when { point.x < x -> x - point.x; point.x > x + flow.geometry.width -> point.x - x - flow.geometry.width; else -> 0f }
        }
        val line = column.minBy { line ->
            val top = line.nativeTop + line.translation.y
            val bottom = line.nativeBottom + line.translation.y
            when { point.y < top -> top - point.y; point.y > bottom -> point.y - bottom; else -> 0f }
        }
        return flow.offsetAt(point, line)
    }
}
