package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.offset

fun Modifier.m(value: Number) = margin(value, value, value, value)
fun Modifier.mx(value: Number) = margin(first = value, last = value)
fun Modifier.my(value: Number) = margin(top = value, bottom = value)
fun Modifier.mbs(value: Number) = mt(value)
fun Modifier.mbe(value: Number) = mb(value)
fun Modifier.mt(value: Number) = margin(top = value)
fun Modifier.mb(value: Number) = margin(bottom = value)
fun Modifier.ms(value: Number) = margin(first = value)
fun Modifier.me(value: Number) = margin(last = value)
fun Modifier.ml(value: Number) = margin(first = value, physical = true)
fun Modifier.mr(value: Number) = margin(last = value, physical = true)

private fun Modifier.margin(top: Number = 0, bottom: Number = 0, first: Number = 0,
                            last: Number = 0, physical: Boolean = false): Modifier {
    val t = TW.signedSpacing(top); val b = TW.signedSpacing(bottom)
    val f = TW.signedSpacing(first); val l = TW.signedSpacing(last)
    return layout { measurable, constraints ->
        val swap = !physical && layoutDirection == LayoutDirection.Rtl
        val left = (if (swap) l else f).roundToPx()
        val right = (if (swap) f else l).roundToPx()
        val upper = t.roundToPx(); val lower = b.roundToPx()
        val horizontal = Math.addExact(left, right)
        val vertical = Math.addExact(upper, lower)
        val child = measurable.measure(constraints.offset(
            horizontal = Math.negateExact(horizontal), vertical = Math.negateExact(vertical)))
        layout(Math.addExact(child.width, horizontal).coerceAtLeast(0),
            Math.addExact(child.height, vertical).coerceAtLeast(0)) {
            child.place(left, upper)
        }
    }
}

/** Signed spacing between collection children; source indices are unchanged by reverse layout. */
fun Modifier.spaceX(value: Number, index: Int, count: Int, reverse: Boolean = false): Modifier {
    val units = TW.signedSpacing(value).value / TW.spacing(1).value
    val amount = if (TW.matchesChild(TW.ChildCondition.Last, index, count)) 0f else units
    return margin(first = if (reverse) amount else 0f, last = if (reverse) 0f else amount)
}
fun Modifier.spaceY(value: Number, index: Int, count: Int, reverse: Boolean = false): Modifier {
    val units = TW.signedSpacing(value).value / TW.spacing(1).value
    val amount = if (TW.matchesChild(TW.ChildCondition.Last, index, count)) 0f else units
    return margin(top = if (reverse) amount else 0f, bottom = if (reverse) 0f else amount)
}

/** Auto margins resolved by Tailwind Native's grid and flex measure policies. */
fun Modifier.autoMargins(edges: Set<TW.Edge>): Modifier = then(AutoMargins(edges.toSet()))

internal data class TWLayoutData(
    val grid: GridCell? = null,
    val flex: TWFlexCell? = null,
    val autoMargins: Set<TW.Edge>? = null,
    val absolute: TWAbsolutePosition? = null,
    val subgridRows: SubgridState? = null,
    val subgridColumns: SubgridState? = null,
    val sizing: TWSizing? = null,
    val columnFragment: TWColumnFragment? = null,
    val floatChild: TWFloatChildData? = null,
    val tableCell: TWTableCellData? = null,
    val displayNone: Boolean = false,
)

private data class AutoMargins(val edges: Set<TW.Edge>) : androidx.compose.ui.layout.ParentDataModifier {
    override fun androidx.compose.ui.unit.Density.modifyParentData(parentData: Any?): Any {
        if (parentData != null && parentData !is TWLayoutData) return parentData
        return (parentData as? TWLayoutData ?: TWLayoutData()).copy(autoMargins = edges)
    }
}
