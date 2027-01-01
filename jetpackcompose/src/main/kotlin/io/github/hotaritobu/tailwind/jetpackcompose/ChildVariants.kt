package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Modifier
import androidx.compose.ui.text.TextStyle

/** Collection indices are zero-based; an+b uses one-based positions and n >= 0. */
public fun TW.matchesChild(condition: TW.ChildCondition, index: Int, count: Int): Boolean {
    require(index >= 0 && index < count) { "Child index must belong to the collection" }
    fun nth(ordinal: Int, a: Int, b: Int): Boolean {
        val difference = ordinal.toLong() - b.toLong()
        return if (a == 0) difference == 0L else difference % a == 0L && difference / a >= 0
    }
    fun matches(value: TW.ChildCondition): Boolean =
        when (value) {
            TW.ChildCondition.First -> index == 0
            TW.ChildCondition.Last -> index == count - 1
            TW.ChildCondition.Only -> count == 1
            TW.ChildCondition.Odd -> index % 2 == 0
            TW.ChildCondition.Even -> index % 2 == 1
            is TW.ChildCondition.Nth -> nth(index + 1, value.a, value.b)
            is TW.ChildCondition.NthLast -> nth(count - index, value.a, value.b)
            is TW.ChildCondition.Not -> !matches(value.condition)
            is TW.ChildCondition.All -> value.conditions.all(::matches)
            is TW.ChildCondition.Any -> value.conditions.any(::matches)
        }
    return matches(condition)
}

/** Supply the position from the native collection; no layout or control is added. */
public inline fun Modifier.atChild(
    condition: TW.ChildCondition,
    index: Int,
    count: Int,
    transform: Modifier.() -> Modifier,
): Modifier = variant(TW.matchesChild(condition, index, count), transform)

public inline fun TextStyle.atChild(
    condition: TW.ChildCondition,
    index: Int,
    count: Int,
    transform: TextStyle.() -> TextStyle,
): TextStyle = if (TW.matchesChild(condition, index, count)) transform() else this
