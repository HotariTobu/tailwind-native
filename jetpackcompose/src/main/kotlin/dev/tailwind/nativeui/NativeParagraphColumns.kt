package dev.tailwind.nativeui

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.view.View
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.layout
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.constrainWidth
import androidx.compose.ui.unit.constrainHeight
import androidx.compose.ui.viewinterop.AndroidView

/** Read-only explicit paragraph source; one canonical native layout defines all source geometry. */
@Composable
fun TW.Columns(text: AnnotatedString, modifier: Modifier = Modifier, textStyle: TextStyle = TextStyle.Default,
               count: Int? = null, columnWidth: Dp? = null, columnGap: Dp? = null,
               fill: TWColumnFill = TWColumnFill.Balance, whitespace: TWParagraphWhitespace? = null,
               fragmentation: TWParagraphFragmentation = TWParagraphFragmentation(),
               fragmentationRanges: List<TWParagraphFragmentationRange> = emptyList()) {
    require(count == null || count > 0)
    require(columnWidth == null || (columnWidth.value.isFinite() && columnWidth.value >= 0))
    require(columnGap == null || (columnGap.value.isFinite() && columnGap.value >= 0))
    val measurer = rememberTextMeasurer()
    val uriHandler = LocalUriHandler.current
    var linkStates by remember(text.text) { mutableStateOf(TWParagraphLinkStates()) }
    val styledText = remember(text, linkStates) { paragraphLinkStyles(text, linkStates) }
    val displayText = remember(styledText, whitespace) { paragraphWhitespaceText(styledText, whitespace) }
    val density = LocalDensity.current
    val direction = LocalLayoutDirection.current
    BoxWithConstraints(modifier) {
        val gap = with(density) { columnGap?.roundToPx() ?: androidx.compose.ui.text.resolveDefaults(textStyle, direction).fontSize.roundToPx() }
        val preferred = with(density) { columnWidth?.roundToPx() }
        val measured = run {
            val natural = if (constraints.hasBoundedWidth) constraints.maxWidth else {
                val single = preferred ?: measurer.measure(displayText, textStyle, layoutDirection = direction,
                    softWrap = whitespace == null || whitespace.wraps,
                    overflow = if (whitespace == null) androidx.compose.ui.text.style.TextOverflow.Clip else androidx.compose.ui.text.style.TextOverflow.Visible).size.width
                (single.toLong() * (count ?: 1) + gap.toLong() * ((count ?: 1) - 1)).coerceAtMost((Constraints.Infinity - 1).toLong()).toInt()
            }
            paragraphColumnFlow(measurer, styledText, textStyle, constraints.constrainWidth(natural), count, preferred, gap, fill,
                if (constraints.hasBoundedHeight) constraints.maxHeight else null, direction, whitespace, fragmentation, fragmentationRanges)
        }
        val flow = remember(measured.layout, measured.width, measured.geometry, measured.run, measured.lines,
            measured.whitespaceMapping?.original, measured.whitespaceMapping?.mode, measured.physicalBounds) { measured }
        val paints = remember(flow, flow.layout.multiParagraph.intrinsics.hasStaleResolvedFonts) { paragraphColumnPaintFragments(flow) }
        val physical = flow.physicalBounds
        val interop = if (physical == null) Modifier else Modifier.layout { measurable, limits ->
            val view = measurable.measure(Constraints.fixed(physical.width.toInt(), physical.height.toInt()))
            layout(limits.constrainWidth(flow.width), limits.constrainHeight(flow.run.height)) {
                view.place(physical.left.toInt(), physical.top.toInt())
            }
        }
        AndroidView(modifier = interop, factory = { TWNativeParagraphColumnView(it, flow, paints) }, update = {
            it.openUri = uriHandler::openUri
            it.linkStatesChanged = { states -> linkStates = states }
            it.updateFlow(flow, paints)
            it.syncLinkStates()
        })
    }
}

/** Explicit-source read-only paragraph surface. Native layout remains continuous across columns. */
internal class TWNativeParagraphColumnView(context: Context, initialFlow: TWParagraphColumnFlow,
    initialPaints: List<TWParagraphColumnPaintFragment> = paragraphColumnPaintFragments(initialFlow)) : android.view.ViewGroup(context) {
    internal var paintFragments: List<TWParagraphColumnPaintFragment> = initialPaints
        private set
    var flow: TWParagraphColumnFlow = initialFlow
        private set
    fun updateFlow(value: TWParagraphColumnFlow, paints: List<TWParagraphColumnPaintFragment> = paragraphColumnPaintFragments(value)) {
        if (flow === value && paintFragments === paints) return
        paintFragments = paints
        val previousText = flow.displayedText
        val currentText = value.displayedText
        val displayTextChanged = previousText.text != currentText.text
        val sourceReplaced = (flow.whitespaceMapping?.original ?: previousText.text) !=
            (value.whitespaceMapping?.original ?: currentText.text)
        val linksChanged = paragraphAccessibleLinks(previousText) != paragraphAccessibleLinks(currentText)
        val mapped = if (!sourceReplaced && displayTextChanged && selectionDefined) flow.whitespaceMapping?.let { old ->
            value.whitespaceMapping?.let { old.remap(selectedRange, it) }
        } else null
        flow = value
        if (sourceReplaced) {
            val hadSelection = selectionDefined
            selectedRange = TextRange.Zero; selectionDefined = false; mode?.finish()
            if (hadSelection) sendAccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED)
        } else if (mapped != null) {
            selection = mapped
        }
        if (displayTextChanged || linksChanged) {
            val event = android.view.accessibility.AccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED)
            event.contentChangeTypes = android.view.accessibility.AccessibilityEvent.CONTENT_CHANGE_TYPE_TEXT
            if ((context.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager).isEnabled) sendAccessibilityEventUnchecked(event)
        }
        linkController.update()
        requestLayout(); invalidate()
        if (mode != null) post { if (isAttachedToWindow) { showHandles(); mode?.invalidateContentRect() } }
    }
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val physical = flow.physicalBounds
        setMeasuredDimension(resolveSize(physical?.width?.toInt() ?: flow.width, widthMeasureSpec),
            resolveSize(physical?.height?.toInt() ?: flow.run.height, heightMeasureSpec))
        linkController.measure()
    }
    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) { linkController.layout() }
    override fun onDetachedFromWindow() {
        mode?.finish(); handlePopups.forEach { it.dismiss() }; magnifier?.dismiss(); magnifier = null
        linkController.press(null); linkController.hover(null)
        super.onDetachedFromWindow()
    }
    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        isFocusable = true; isFocusableInTouchMode = true
        descendantFocusability = FOCUS_AFTER_DESCENDANTS
        setWillNotDraw(false)
    }
    override fun onInitializeAccessibilityNodeInfo(info: android.view.accessibility.AccessibilityNodeInfo) {
        super.onInitializeAccessibilityNodeInfo(info)
        info.text = accessibleLinks.text(flow.displayedText)
        info.isEditable = false
        info.setTextSelection(if (selectionDefined) selection.start else -1, if (selectionDefined) selection.end else -1)
        if (android.os.Build.VERSION.SDK_INT >= 33) info.isTextSelectable = true
        info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_SET_SELECTION)
        if (!selection.collapsed && selectionDefined) info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_COPY)
        info.movementGranularities = android.view.accessibility.AccessibilityNodeInfo.MOVEMENT_GRANULARITY_CHARACTER or
            android.view.accessibility.AccessibilityNodeInfo.MOVEMENT_GRANULARITY_WORD or
            android.view.accessibility.AccessibilityNodeInfo.MOVEMENT_GRANULARITY_LINE or
            android.view.accessibility.AccessibilityNodeInfo.MOVEMENT_GRANULARITY_PARAGRAPH or
            android.view.accessibility.AccessibilityNodeInfo.MOVEMENT_GRANULARITY_PAGE
        info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_NEXT_AT_MOVEMENT_GRANULARITY)
        info.addAction(android.view.accessibility.AccessibilityNodeInfo.AccessibilityAction.ACTION_PREVIOUS_AT_MOVEMENT_GRANULARITY)
        info.availableExtraData = listOf(android.view.accessibility.AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_KEY)
    }
    override fun onInitializeAccessibilityEvent(event: android.view.accessibility.AccessibilityEvent) {
        super.onInitializeAccessibilityEvent(event)
        event.text.add(flow.displayedText.text)
        if (event.eventType == android.view.accessibility.AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED) {
            event.fromIndex = if (selectionDefined) selection.start else -1; event.toIndex = if (selectionDefined) selection.end else -1
            event.itemCount = flow.displayedText.length
        }
    }
    override fun performAccessibilityAction(action: Int, args: android.os.Bundle?): Boolean {
        val next = action == android.view.accessibility.AccessibilityNodeInfo.ACTION_NEXT_AT_MOVEMENT_GRANULARITY
        val previous = action == android.view.accessibility.AccessibilityNodeInfo.ACTION_PREVIOUS_AT_MOVEMENT_GRANULARITY
        if (next || previous) {
            val granularity = args?.getInt(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_MOVEMENT_GRANULARITY_INT) ?: return false
            val current = if (selectionDefined) selection.end else if (next) 0 else flow.displayedText.length
            val visible = android.graphics.Rect()
            if (!getLocalVisibleRect(visible) && granularity == android.view.accessibility.AccessibilityNodeInfo.MOVEMENT_GRANULARITY_PAGE) return false
            val segment = paragraphColumnTraversal(flow, granularity, current, next, resources.configuration.locales[0],
                visible.height() - paddingTop - paddingBottom) ?: return false
            val boundary = if (next) segment.end else segment.start
            val from = segment.start
            val to = segment.end
            val updated = if (args.getBoolean(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_EXTEND_SELECTION_BOOLEAN)) TextRange(if (selectionDefined) selection.start else if (next) from else to, boundary) else TextRange(boundary)
            if (updated.min >= 0 && updated.max <= flow.displayedText.length) {
                selection = updated
            } else {
                val changed = selectionDefined
                selectionDefined = false
                mode?.finish()
                handlePopups.forEach { it.dismiss() }
                if (changed) sendAccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED)
            }
            invalidate()
            val event = android.view.accessibility.AccessibilityEvent(android.view.accessibility.AccessibilityEvent.TYPE_VIEW_TEXT_TRAVERSED_AT_MOVEMENT_GRANULARITY)
            onInitializeAccessibilityEvent(event)
            event.setSource(this)
            event.action = action
            event.movementGranularity = granularity
            event.fromIndex = from; event.toIndex = to
            if ((context.getSystemService(Context.ACCESSIBILITY_SERVICE) as android.view.accessibility.AccessibilityManager).isEnabled) parent?.requestSendAccessibilityEvent(this, event)
            return true
        }
        if (action == android.view.accessibility.AccessibilityNodeInfo.ACTION_SET_SELECTION) {
            val start = args?.getInt(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, -1) ?: -1
            val end = args?.getInt(android.view.accessibility.AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, -1) ?: -1
            if (start !in 0..flow.displayedText.length || end !in 0..flow.displayedText.length) return false
            selection = TextRange(start, end)
            invalidate()
            return true
        }
        if (action == android.view.accessibility.AccessibilityNodeInfo.ACTION_COPY) {
            if (!selectionDefined || selection.collapsed) return false
            return copySelection()
        }
        return super.performAccessibilityAction(action, args)
    }
    override fun addExtraDataToAccessibilityNodeInfo(info: android.view.accessibility.AccessibilityNodeInfo, key: String, args: android.os.Bundle?) {
        super.addExtraDataToAccessibilityNodeInfo(info, key, args)
        if (key != android.view.accessibility.AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_KEY) return
        val start = args?.getInt(android.view.accessibility.AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_START_INDEX, -1) ?: -1
        val length = args?.getInt(android.view.accessibility.AccessibilityNodeInfo.EXTRA_DATA_TEXT_CHARACTER_LOCATION_ARG_LENGTH, -1) ?: -1
        if (start < 0 || length < 0 || start.toLong() + length > flow.displayedText.length) return
        val origin = IntArray(2); getLocationOnScreen(origin)
        val rects = Array(length) { index ->
            val offset = start + index
            val rect = flow.characterBounds(offset)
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
        val character = (if (start) offset else offset - 1).coerceIn(0, (flow.displayedText.length - 1).coerceAtLeast(0))
        return flow.bidiRunDirection(character)
    }
    internal fun handleAnchor(offset: Int, start: Boolean): Offset {
        val line = flow.lineForOffset(offset)
        val primary = handleRunDirection(offset, start) == flow.paragraphDirection(offset)
        return Offset(flow.horizontal(offset, primary), line.nativeBottom) + line.translation
    }
    private fun nativeWord(offset: Int): TextRange {
        val raw = flow.wordBoundary(offset)
        val iterator = java.text.BreakIterator.getCharacterInstance(resources.configuration.locales[0]).apply { setText(flow.displayedText.text) }
        val text = flow.displayedText.text
        if (text.isEmpty()) return TextRange.Zero
        if (raw.collapsed || text.substring(raw.min, raw.max).all { it.isWhitespace() }) {
            val character = offset.coerceAtMost(text.lastIndex)
            val first = if (iterator.isBoundary(character)) character else iterator.preceding(character)
            return TextRange(first, iterator.following(first))
        }
        val start = if (iterator.isBoundary(raw.min)) raw.min else iterator.preceding(raw.min)
        val end = if (iterator.isBoundary(raw.max)) raw.max else iterator.following(raw.max)
        return TextRange(start.coerceAtLeast(0), end.coerceAtLeast(start).coerceAtMost(flow.displayedText.length))
    }
    private fun runEdge(offset: Int, start: Boolean): Int {
        val text = flow.displayedText
        val character = (if (start) offset else offset - 1).coerceIn(0, text.lastIndex)
        val direction = flow.bidiRunDirection(character)
        val line = flow.lineForOffset(offset)
        var edge = character
        if (start) while (edge > line.start && flow.bidiRunDirection(edge - 1) == direction) edge--
        else { edge++; while (edge < line.end && flow.bidiRunDirection(edge) == direction) edge++ }
        return edge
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
                    window.windowLayoutType = android.view.WindowManager.LayoutParams.TYPE_APPLICATION_SUB_PANEL
                    window.isClippingEnabled = false
                    handlePopups.add(window)
                    var anchor: Int? = null
                    var dragOffset = Offset.Zero
                    var wordDelta = 0f
                    handle.setOnTouchListener { _, event ->
                        if (!window.isShowing) return@setOnTouchListener false
                        val owner = IntArray(2); getLocationOnScreen(owner)
                        val pointer = Offset(event.rawX - owner[0], event.rawY - owner[1])
                        when (event.actionMasked) {
                            android.view.MotionEvent.ACTION_DOWN -> {
                                anchor = if (index == 0) selection.max else selection.min
                                wordDelta = 0f
                                val moving = if (index == 0) selection.min else selection.max
                                val line = flow.lineForOffset(moving)
                                val caret = handleAnchor(moving, index == 0)
                                val point = Offset((caret.x - 0.5f).toInt().toFloat(), (line.nativeTop + line.nativeBottom) / 2 + line.translation.y)
                                dragOffset = point - pointer
                                showMagnifier(point)
                            }
                            android.view.MotionEvent.ACTION_MOVE -> {
                                val fixed = anchor ?: return@setOnTouchListener false
                                val start = index == 0
                                val moving = if (start) selection.min else selection.max
                                val hit = sourceOffset(pointer + dragOffset - Offset(wordDelta, 0f))
                                val iterator = java.text.BreakIterator.getCharacterInstance(resources.configuration.locales[0]).apply { setText(flow.displayedText.text) }
                                val crossing = if (start) hit >= fixed else hit <= fixed
                                var adjusted = hit
                                if (crossing) {
                                    val otherX = handleAnchor(fixed, !start).x
                                    val oldSide = handleAnchor(moving, start).x - otherX
                                    val newSide = handleAnchor(hit, start).x - otherX
                                    adjusted = if (hit != fixed && oldSide * newSide > 0) runEdge(moving, start)
                                        else if (start) iterator.preceding(fixed) else iterator.following(fixed)
                                    wordDelta = 0f
                                } else {
                                    val currentWord = nativeWord(moving)
                                    val expanding = if (start) hit < moving else hit > moving
                                    val onBoundary = moving == currentWord.min || moving == currentWord.max
                                    if (expanding && onBoundary) {
                                        val target = nativeWord(hit)
                                        val snapped = if (start) target.min else target.max
                                        if (snapped != hit) { adjusted = snapped; wordDelta = pointer.x + dragOffset.x - handleAnchor(snapped, start).x }
                                    }
                                }
                                if (adjusted != java.text.BreakIterator.DONE) selection = if (start) TextRange(adjusted, fixed) else TextRange(fixed, adjusted)
                                showHandles(); mode?.invalidateContentRect(); invalidate()
                                val offset = if (start) selection.min else selection.max
                                val line = flow.lineForOffset(offset)
                                showMagnifier(Offset(handleAnchor(offset, start).x, (line.nativeTop + line.nativeBottom) / 2 + line.translation.y))
                            }
                            android.view.MotionEvent.ACTION_UP, android.view.MotionEvent.ACTION_CANCEL -> { anchor = null; magnifier?.dismiss() }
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
            val x = owner[0] + (anchor.x - 0.5f).toInt() - hotspot
            val y = owner[1] + anchor.y.toInt()
            if (popup.isShowing) popup.update(x, y, w, h) else popup.showAtLocation(this, android.view.Gravity.NO_GRAVITY, x, y)
        }
        attrs.recycle()
    }
    private var word = TextRange.Zero
    private var selecting = false
    private fun showMagnifier(point: Offset) {
        if (magnifier == null) magnifier = android.widget.Magnifier.Builder(this).build()
        magnifier!!.show(point.x, point.y)
    }
    private fun copySelection(): Boolean {
        if (!selectionDefined || selection.collapsed) return false
        val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
        clipboard.setPrimaryClip(android.content.ClipData.newPlainText(null, paragraphColumnClipboard(flow, selection)))
        mode?.finish()
        return true
    }
    private val actions = object : android.view.ActionMode.Callback2() {
        override fun onCreateActionMode(mode: android.view.ActionMode, menu: android.view.Menu): Boolean {
            menu.add(0, android.R.id.copy, 0, android.R.string.copy)
            menu.add(0, android.R.id.selectAll, 1, android.R.string.selectAll)
            return true
        }
        override fun onPrepareActionMode(mode: android.view.ActionMode, menu: android.view.Menu) = false
        override fun onActionItemClicked(mode: android.view.ActionMode, item: android.view.MenuItem): Boolean {
            if (item.itemId == android.R.id.selectAll) {
                selection = TextRange(0, flow.displayedText.length)
                showHandles(); mode.invalidateContentRect(); invalidate()
                return true
            }
            if (item.itemId != android.R.id.copy) return false
            return copySelection()
        }
        override fun onDestroyActionMode(mode: android.view.ActionMode) {
            this@TWNativeParagraphColumnView.mode = null
            handlePopups.forEach { it.dismiss() }
            magnifier?.dismiss()
            if (selectionDefined && !selection.collapsed) selection = TextRange(selection.end)
            selecting = false
            invalidate()
        }
        override fun onGetContentRect(mode: android.view.ActionMode, view: View, outRect: android.graphics.Rect) {
            outRect.set(selectionContentRect())
        }
    }
    internal var openUri: ((String) -> Unit)? = null
    private val accessibleLinks = TWParagraphLinkAccessibility { activateLinkAnnotation(it) }
    internal fun activateLink(point: Offset): Boolean {
        val text = flow.displayedText
        val hit = sourceOffset(point)
        val link = text.getLinkAnnotations(0, text.length).firstOrNull { range ->
            listOf(hit, hit - 1).any { offset ->
                offset >= range.start && offset < range.end &&
                    flow.characterBounds(offset).contains(point)
            }
        }?.item ?: return false
        return activateLinkAnnotation(link)
    }
    private fun activateLinkAnnotation(link: androidx.compose.ui.text.LinkAnnotation): Boolean {
        if (flow.nativeSource?.activate(link, this) == true) return true
        val listener = link.linkInteractionListener
        if (listener != null) listener.onClick(link)
        else if (link is androidx.compose.ui.text.LinkAnnotation.Url) {
            val handler = openUri ?: return false
            try { handler(link.url) } catch (_: IllegalArgumentException) { }
        } else return false
        return true
    }
    internal var linkStatesChanged: (TWParagraphLinkStates) -> Unit = {}
    private val linkController = TWParagraphLinkController(this, { flow }, { sourceOffset(it) }, { activateLinkAnnotation(it) }, { linkStatesChanged(it) })
    internal fun syncLinkStates() { linkController.sync() }
    override fun onInterceptTouchEvent(event: android.view.MotionEvent) = true
    override fun onInterceptHoverEvent(event: android.view.MotionEvent) = true
    override fun onHoverEvent(event: android.view.MotionEvent): Boolean =
        linkController.hover(if (event.actionMasked == android.view.MotionEvent.ACTION_HOVER_EXIT) null else Offset(event.x, event.y))
    override fun onResolvePointerIcon(event: android.view.MotionEvent, pointerIndex: Int): android.view.PointerIcon? =
        if (linkController.hasLink(Offset(event.getX(pointerIndex), event.getY(pointerIndex)))) android.view.PointerIcon.getSystemIcon(context, android.view.PointerIcon.TYPE_HAND)
        else super.onResolvePointerIcon(event, pointerIndex)
    private val gestures = android.view.GestureDetector(context, object : android.view.GestureDetector.SimpleOnGestureListener() {
        override fun onDown(event: android.view.MotionEvent): Boolean {
            selecting = false; linkController.press(Offset(event.x, event.y)); return true
        }
        override fun onScroll(first: android.view.MotionEvent?, current: android.view.MotionEvent, distanceX: Float, distanceY: Float): Boolean {
            linkController.press(null)
            return false
        }
        override fun onSingleTapUp(event: android.view.MotionEvent): Boolean {
            mode?.finish()
            selection = TextRange(sourceOffset(Offset(event.x, event.y)))
            invalidate()
            activateLink(Offset(event.x, event.y))
            performClick()
            return true
        }
        override fun onLongPress(event: android.view.MotionEvent) {
            linkController.press(null)
            word = nativeWord(sourceOffset(Offset(event.x, event.y)))
            if (word.collapsed) return
            mode?.finish()
            selection = word
            selecting = true
            mode = startActionMode(actions, android.view.ActionMode.TYPE_FLOATING)
            showHandles()
            invalidate()
        }
    })
    override fun dispatchKeyShortcutEvent(event: android.view.KeyEvent): Boolean {
        if (super.dispatchKeyShortcutEvent(event)) return true
        if (event.action == android.view.KeyEvent.ACTION_DOWN && event.hasModifiers(android.view.KeyEvent.META_CTRL_ON) &&
            (event.keyCode == android.view.KeyEvent.KEYCODE_A || event.keyCode == android.view.KeyEvent.KEYCODE_C)) return onKeyShortcut(event.keyCode, event)
        return false
    }
    override fun onKeyShortcut(keyCode: Int, event: android.view.KeyEvent): Boolean {
        if (event.hasModifiers(android.view.KeyEvent.META_CTRL_ON)) {
            if (keyCode == android.view.KeyEvent.KEYCODE_A && flow.displayedText.isNotEmpty()) {
                selection = TextRange(0, flow.displayedText.length)
                if (mode != null) { showHandles(); mode?.invalidateContentRect() }
                invalidate()
                return true
            }
            if (keyCode == android.view.KeyEvent.KEYCODE_C && copySelection()) return true
        }
        return super.onKeyShortcut(keyCode, event)
    }
    override fun performClick(): Boolean { super.performClick(); return true }
    override fun onTouchEvent(event: android.view.MotionEvent): Boolean {
        if (event.actionMasked == android.view.MotionEvent.ACTION_DOWN && !hasFocus()) requestFocus()
        gestures.onTouchEvent(event)
        if (selecting && event.actionMasked == android.view.MotionEvent.ACTION_MOVE) {
            val offset = sourceOffset(Offset(event.x, event.y))
            val targetWord = nativeWord(offset)
            selection = if (offset < word.start) TextRange(word.end, targetWord.start) else TextRange(word.start, targetWord.end)
            showHandles()
            showMagnifier(Offset(event.x, event.y))
            mode?.invalidateContentRect()
            invalidate()
        }
        if (event.actionMasked == android.view.MotionEvent.ACTION_UP && selecting) {
            selection = TextRange(selection.min, selection.max)
            selecting = false
            showHandles(); mode?.invalidateContentRect()
        }
        if (event.actionMasked == android.view.MotionEvent.ACTION_UP || event.actionMasked == android.view.MotionEvent.ACTION_CANCEL) { magnifier?.dismiss(); linkController.press(null) }
        if (event.actionMasked == android.view.MotionEvent.ACTION_CANCEL) selecting = false
        return true
    }
    internal fun selectionContentRect(): android.graphics.Rect {
        val bounds = flow.selection(selection.start, selection.end).map { it.second.getBounds() }
        if (bounds.isEmpty()) {
            if (flow.lines.isEmpty()) return android.graphics.Rect()
            val caret = flow.caret(selection.end.coerceIn(0, flow.displayedText.length))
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
        if (selectionDefined) flow.selection(selection.start, selection.end).forEach { (_, path) -> canvas.drawPath(path.asAndroidPath(), highlight) }
        val native = flow.nativeSource
        if (native != null) {
            for (line in flow.lines) {
                canvas.save(); canvas.translate(line.translation.x, line.translation.y)
                native.draw(canvas, line.index); canvas.restore()
            }
            return
        }
        for (fragment in paintFragments) {
            canvas.save()
            canvas.translate(fragment.translation.x, fragment.translation.y)
            val style = flow.layout.layoutInput.style
            val target = androidx.compose.ui.graphics.Canvas(canvas)
            val brush = style.brush
            if (brush != null) fragment.layout.multiParagraph.paint(target, brush = brush, alpha = style.alpha, shadow = style.shadow, decoration = style.textDecoration, drawStyle = style.drawStyle)
            else fragment.layout.multiParagraph.paint(target, color = if (style.color == Color.Unspecified) Color.Black else style.color, shadow = style.shadow, decoration = style.textDecoration, drawStyle = style.drawStyle)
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
    init { linkController.update() }
}

/** Full-source draw-only copies retain native shaping context; canonical geometry is never replaced. */
internal data class TWParagraphColumnPaintFragment(val translation: Offset, val layout: androidx.compose.ui.text.TextLayoutResult)
internal fun paragraphColumnPaintFragments(flow: TWParagraphColumnFlow): List<TWParagraphColumnPaintFragment> {
    if (flow.nativeSource != null) return emptyList()
    val input = flow.layout.layoutInput
    val measurer = androidx.compose.ui.text.TextMeasurer(input.fontFamilyResolver, input.density, input.layoutDirection, cacheSize = 0)
    val transparent = androidx.compose.ui.text.SpanStyle(color = Color.Transparent, background = Color.Transparent,
        shadow = androidx.compose.ui.graphics.Shadow(Color.Transparent), textDecoration = androidx.compose.ui.text.style.TextDecoration.None)
    return flow.lines.groupBy { it.column }.values.map { lines ->
        val text = AnnotatedString.Builder().apply {
            append(input.text)
            if (lines.first().start > 0) addStyle(transparent, 0, lines.first().start)
            if (lines.last().end < input.text.length) addStyle(transparent, lines.last().end, input.text.length)
        }.toAnnotatedString()
        val paint = measurer.measure(text, input.style, constraints = input.constraints, layoutDirection = input.layoutDirection,
            softWrap = input.softWrap, maxLines = input.maxLines, overflow = input.overflow, placeholders = input.placeholders, skipCache = true)
        TWParagraphColumnPaintFragment(lines.first().translation, paint)
    }
}

/** Link styling participates in the same continuous native layout as its surrounding source. */
internal fun paragraphLinkStyles(text: AnnotatedString, states: TWParagraphLinkStates = TWParagraphLinkStates()): AnnotatedString {
    val styles = paragraphLinkBindings(text).mapNotNull { (key, range) ->
        val configured = range.item.styles ?: return@mapNotNull null
        var style = configured.style
        listOf(states.focused to configured.focusedStyle, states.hovered to configured.hoveredStyle,
            states.pressed to configured.pressedStyle).forEach { (active, extra) -> if (active == key && extra != null) style = style?.merge(extra) ?: extra }
        style?.let { Triple(range.start, range.end, it) }
    }
    if (styles.isEmpty()) return text
    return AnnotatedString.Builder(text).apply { styles.forEach { (start, end, style) -> addStyle(style, start, end) } }.toAnnotatedString()
}
