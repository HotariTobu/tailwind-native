package dev.tailwind.nativeui

import android.content.Context
import android.graphics.Rect
import android.view.View
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation

internal data class TWParagraphLinkKey(val start: Int, val end: Int, val occurrence: Int)
internal data class TWParagraphLinkStates(val focused: TWParagraphLinkKey? = null,
    val hovered: TWParagraphLinkKey? = null, val pressed: TWParagraphLinkKey? = null)

internal fun paragraphLinkBindings(source: AnnotatedString, mapping: TWParagraphWhitespaceMapping? = null): List<Pair<TWParagraphLinkKey, AnnotatedString.Range<LinkAnnotation>>> {
    if (mapping != null) return mapping.linkBindings()
    val occurrences = mutableMapOf<Pair<Int, Int>, Int>()
    return paragraphAccessibleLinks(source).map { range ->
        val interval = range.start to range.end
        val occurrence = occurrences[interval] ?: 0
        occurrences[interval] = occurrence + 1
        TWParagraphLinkKey(range.start, range.end, occurrence) to range
    }
}

/** Transparent native focus/click target; all glyphs remain in the owner's continuous layout. */
internal class TWParagraphLinkFocusView(context: Context, var binding: AnnotatedString.Range<LinkAnnotation>) : View(context) {
    var changed: (() -> Unit)? = null
    init {
        id = generateViewId()
        isFocusable = true
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        defaultFocusHighlightEnabled = false
    }
    override fun drawableStateChanged() { super.drawableStateChanged(); changed?.invoke() }
    override fun onFocusChanged(gainFocus: Boolean, direction: Int, previouslyFocusedRect: Rect?) {
        super.onFocusChanged(gainFocus, direction, previouslyFocusedRect)
        changed?.invoke()
    }
}

internal class TWParagraphLinkController(private val owner: android.view.ViewGroup,
    private val flow: () -> TWParagraphColumnFlow, private val offsetAt: (androidx.compose.ui.geometry.Offset) -> Int, private val activate: (LinkAnnotation) -> Boolean,
    private val changed: (TWParagraphLinkStates) -> Unit) {
    private val children = linkedMapOf<TWParagraphLinkKey, TWParagraphLinkFocusView>()
    private var published = TWParagraphLinkStates()
    private var hoverPosition: androidx.compose.ui.geometry.Offset? = null
    fun sync() { changed(current()) }
    private fun current() = TWParagraphLinkStates(children.entries.firstOrNull { it.value.isFocused }?.key,
        children.entries.firstOrNull { it.value.isHovered }?.key, children.entries.firstOrNull { it.value.isPressed }?.key)
    private fun publish() {
        val value = current()
        if (value != published) { published = value; changed(value) }
    }
    fun update() {
        val source = flow()
        val bindings = paragraphLinkBindings(source.layout.layoutInput.text, source.whitespaceMapping)
        val retained = bindings.map { it.first }.toSet()
        children.keys.filter { it !in retained }.toList().forEach { key -> owner.removeView(children.remove(key)) }
        bindings.forEach { (key, range) ->
            val child = children.getOrPut(key) {
                TWParagraphLinkFocusView(owner.context, range).also { target ->
                    target.changed = { publish() }
                    target.setOnClickListener { activate(target.binding.item) }
                    owner.addView(target)
                }
            }
            child.binding = range
        }
        val order = bindings.map { children.getValue(it.first) }
        if ((0 until owner.childCount).any { owner.getChildAt(it) !== order[it] }) order.forEach { owner.bringChildToFront(it) }
        bindings.forEachIndexed { index, (key, _) ->
            children.getValue(key).nextFocusForwardId = bindings.getOrNull(index + 1)?.first?.let { children.getValue(it).id } ?: View.NO_ID
        }
        refreshHover()
        publish()
    }
    private fun bounds(range: AnnotatedString.Range<LinkAnnotation>): Rect {
        val boxes = flow().selection(range.start, range.end).map { it.second.getBounds() }
        if (boxes.isEmpty()) return Rect()
        return Rect(kotlin.math.floor(boxes.minOf { it.left }).toInt(), kotlin.math.floor(boxes.minOf { it.top }).toInt(),
            kotlin.math.ceil(boxes.maxOf { it.right }).toInt(), kotlin.math.ceil(boxes.maxOf { it.bottom }).toInt())
    }
    fun measure() { children.values.forEach { child ->
        val rect = bounds(child.binding)
        child.measure(View.MeasureSpec.makeMeasureSpec(rect.width(), View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(rect.height(), View.MeasureSpec.EXACTLY))
    } }
    fun layout() {
        children.values.forEach { child -> bounds(child.binding).let { child.layout(it.left, it.top, it.right, it.bottom) } }
        refreshHover()
    }
    private fun hit(point: androidx.compose.ui.geometry.Offset): TWParagraphLinkKey? {
        val source = flow()
        val hit = offsetAt(point)
        return paragraphLinkBindings(source.layout.layoutInput.text, source.whitespaceMapping).firstOrNull { (_, range) ->
            listOf(hit, hit - 1).any { offset -> offset >= range.start && offset < range.end && source.layout.getBoundingBox(offset).translate(source.lineForOffset(offset).translation).contains(point) }
        }?.first
    }
    fun press(point: androidx.compose.ui.geometry.Offset?) {
        val key = point?.let { hit(it) }
        children.forEach { (candidate, child) -> child.isPressed = candidate == key }
    }
    private fun refreshHover(): Boolean {
        val origin = flow().physicalBounds?.topLeft ?: androidx.compose.ui.geometry.Offset.Zero
        val key = hoverPosition?.let { hit(it - origin) }
        children.forEach { (candidate, child) -> child.isHovered = candidate == key }
        return key != null
    }
    fun hover(point: androidx.compose.ui.geometry.Offset?): Boolean {
        val origin = flow().physicalBounds?.topLeft ?: androidx.compose.ui.geometry.Offset.Zero
        hoverPosition = point?.plus(origin)
        return refreshHover()
    }
    fun hasLink(point: androidx.compose.ui.geometry.Offset) = hit(point) != null
}
