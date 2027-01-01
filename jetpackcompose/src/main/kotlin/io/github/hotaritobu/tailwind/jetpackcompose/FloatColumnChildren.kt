package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.ParentDataModifier
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

internal data class TWFloatChildData(
    val side: TW.FloatSide = TW.FloatSide.None,
    val clear: TW.ClearSide = TW.ClearSide.None,
)

private data class FloatChildModifier(val data: TWFloatChildData) : ParentDataModifier {
    override fun Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        return (parentData ?: TWLayoutData()).copy(floatChild = data)
    }
}

private fun Modifier.floatChild(update: (TWFloatChildData) -> TWFloatChildData): Modifier {
    var previous = TWFloatChildData()
    val rest =
        foldIn<Modifier>(Modifier) { chain, element ->
            if (element is FloatChildModifier) {
                previous = element.data
                chain
            } else chain.then(element)
        }
    val next = update(previous)
    return if (next == TWFloatChildData()) rest else rest.then(FloatChildModifier(next))
}

/** Applies inside the containing TW.Float formatting context. */
public fun Modifier.float(side: TW.FloatSide, active: Boolean = true): Modifier = floatChild {
    it.copy(side = if (active) side else TW.FloatSide.None)
}

public fun Modifier.floatLeft(active: Boolean = true): Modifier = float(TW.FloatSide.Left, active)

public fun Modifier.floatRight(active: Boolean = true): Modifier = float(TW.FloatSide.Right, active)

public fun Modifier.floatStart(active: Boolean = true): Modifier = float(TW.FloatSide.Start, active)

public fun Modifier.floatEnd(active: Boolean = true): Modifier = float(TW.FloatSide.End, active)

public fun Modifier.floatNone(): Modifier = float(TW.FloatSide.None)

public fun Modifier.clear(side: TW.ClearSide, active: Boolean = true): Modifier = floatChild {
    it.copy(clear = if (active) side else TW.ClearSide.None)
}

public fun Modifier.clearLeft(active: Boolean = true): Modifier = clear(TW.ClearSide.Left, active)

public fun Modifier.clearRight(active: Boolean = true): Modifier = clear(TW.ClearSide.Right, active)

public fun Modifier.clearStart(active: Boolean = true): Modifier = clear(TW.ClearSide.Start, active)

public fun Modifier.clearEnd(active: Boolean = true): Modifier = clear(TW.ClearSide.End, active)

public fun Modifier.clearBoth(active: Boolean = true): Modifier = clear(TW.ClearSide.Both, active)

public fun Modifier.clearNone(): Modifier = clear(TW.ClearSide.None)

internal data class TWFloatColumnChild(val width: Int, val height: Int, val data: TWFloatChildData)

internal data class TWFloatChildPosition(val column: Int, val x: Long, val y: Long)

internal data class TWFloatChildrenRun(
    val positions: List<TWFloatChildPosition>,
    val bands: List<TWNativeFloatColumnBand>,
    val height: Long,
) {
    val columns: Int
        get() = positions.lastOrNull()?.column?.plus(1) ?: 0
}

internal fun floatColumnChildren(
    children: List<TWFloatColumnChild>,
    width: Int,
    height: Int?,
    direction: LayoutDirection,
): TWFloatChildrenRun {
    data class FloatBox(
        val left: Boolean,
        val x: Long,
        val top: Long,
        val right: Long,
        val bottom: Long,
    )
    val cap = height?.toLong() ?: Long.MAX_VALUE
    var column = 0
    var blockY = 0L
    var maximum = 0L
    var occupied = false
    val positions = mutableListOf<TWFloatChildPosition>()
    val bands = mutableListOf<TWNativeFloatColumnBand>()
    val active = mutableListOf<FloatBox>()
    val rtl = direction == LayoutDirection.Rtl
    fun isLeft(side: TW.FloatSide) =
        side == TW.FloatSide.Left ||
            side == TW.FloatSide.Start && !rtl ||
            side == TW.FloatSide.End && rtl
    fun clears(side: TW.ClearSide, left: Boolean) =
        side == TW.ClearSide.Both ||
            if (left)
                side == TW.ClearSide.Left ||
                    side == TW.ClearSide.Start && !rtl ||
                    side == TW.ClearSide.End && rtl
            else
                side == TW.ClearSide.Right ||
                    side == TW.ClearSide.Start && rtl ||
                    side == TW.ClearSide.End && !rtl
    fun position(child: TWFloatColumnChild): FloatBox {
        val floated = child.data.side != TW.FloatSide.None
        val left = isLeft(child.data.side)
        var y =
            maxOf(
                blockY,
                active.filter { clears(child.data.clear, it.left) }.maxOfOrNull { it.bottom } ?: 0,
            )
        if (!floated) {
            val x = if (rtl) width.toLong() - child.width else 0L
            return FloatBox(false, x, y, x + child.width, y + child.height)
        }
        y = maxOf(y, active.lastOrNull()?.top ?: 0)
        while (true) {
            val overlapping = active.filter { it.bottom > y && it.top < y + child.height }
            val leading = overlapping.filter { it.left }.maxOfOrNull { it.right } ?: 0
            val trailing = overlapping.filter { !it.left }.minOfOrNull { it.x } ?: width.toLong()
            if (overlapping.isEmpty() || child.width <= trailing - leading) {
                val x = if (left) leading else trailing - child.width
                return FloatBox(left, x, y, x + child.width, y + child.height)
            }
            y = overlapping.minOf { it.bottom }
        }
    }
    for (child in children) {
        var frame = position(child)
        if (occupied && frame.bottom > cap) {
            if (height != null && height > 0)
                bands += TWNativeFloatColumnBand(column, 0, height, left = width)
            column++
            blockY = 0
            occupied = false
            active.clear()
            frame = position(child)
        }
        positions += TWFloatChildPosition(column, frame.x, frame.top)
        maximum = maxOf(maximum, frame.bottom)
        occupied = occupied || frame.bottom > 0
        if (child.data.side == TW.FloatSide.None) blockY = frame.bottom else active += frame
    }
    fun clippedBand(top: Long, bottom: Long, left: Int = 0, right: Int = 0) {
        val clipped = minOf(bottom, cap, Int.MAX_VALUE.toLong())
        if (top < clipped)
            bands += TWNativeFloatColumnBand(column, top.toInt(), clipped.toInt(), left, right)
    }
    if (blockY > 0) clippedBand(0, blockY, left = width)
    for (frame in active) {
        val left = if (frame.left) frame.right.coerceIn(0, width.toLong()).toInt() else 0
        val right = if (frame.left) 0 else (width - frame.x).coerceIn(0, width.toLong()).toInt()
        clippedBand(frame.top, frame.bottom, left, right)
    }
    return TWFloatChildrenRun(positions, bands, maximum)
}
