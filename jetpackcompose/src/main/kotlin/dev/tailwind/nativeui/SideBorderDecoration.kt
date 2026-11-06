package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

internal data class TWBorderSide(val color: Color, val width: Float, val style: TW.LineStyle) {
    fun pixels(density: Float): Float = if (style == TW.LineStyle.None) 0f else width * density
}
internal data class TWBorderSideDeclaration(val edges: Set<TW.Edge>?, val side: TWBorderSide)
private val emptySide = TWBorderSide(Color.Transparent, 0f, TW.LineStyle.None)
/** Physical order: top, right, bottom, left. Logical records participate in authored order. */
private fun List<TWBorderSideDeclaration>.resolve(direction: LayoutDirection): List<TWBorderSide> {
    val result = MutableList(4) { emptySide }
    for (record in this) {
        val edges = record.edges
        if (edges == null) for (i in 0..3) result[i] = record.side
        else for (edge in edges) result[when (edge) {
            TW.Edge.Top -> 0; TW.Edge.Right -> 1; TW.Edge.Bottom -> 2; TW.Edge.Left -> 3
            TW.Edge.Start -> if (direction == LayoutDirection.Ltr) 3 else 1
            TW.Edge.End -> if (direction == LayoutDirection.Ltr) 1 else 3
        }] = record.side
    }
    return result
}
private fun Outline.path(): Path = Path().also { path -> when (this) {
    is Outline.Rectangle -> path.addRect(rect)
    is Outline.Rounded -> path.addRoundRect(roundRect)
    is Outline.Generic -> path.addPath(this.path)
} }
private fun insetOutline(outer: Outline, size: Size, widths: List<Float>, amount: Float): Outline {
    val t = widths[0] * amount; val r = widths[1] * amount
    val b = widths[2] * amount; val l = widths[3] * amount
    val left = l.coerceAtMost(size.width); val top = t.coerceAtMost(size.height)
    val rect = Rect(left, top, maxOf(left, size.width-r), maxOf(top,size.height-b))
    return when (outer) {
        is Outline.Rectangle -> Outline.Rectangle(rect)
        is Outline.Rounded -> {
            val rounded = outer.roundRect
            fun corner(value: CornerRadius, x: Float, y: Float) = CornerRadius((value.x-x).coerceAtLeast(0f),(value.y-y).coerceAtLeast(0f))
            Outline.Rounded(RoundRect(rect.left,rect.top,rect.right,rect.bottom,
                corner(rounded.topLeftCornerRadius,l,t),corner(rounded.topRightCornerRadius,r,t),
                corner(rounded.bottomRightCornerRadius,r,b),corner(rounded.bottomLeftCornerRadius,l,b)))
        }
        is Outline.Generic -> error("Owned radius geometry must remain a native rectangle or rounded rectangle")
    }
}
internal data class TWBorderPaddingShape(val outer: Shape, val declarations: List<TWBorderSideDeclaration>) : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density): Outline =
        insetOutline(outer.createOutline(size,layoutDirection,density),size,
            declarations.resolve(layoutDirection).map { it.pixels(density.density) },1f)
}
/** Clip the border ring into corner transition regions; zero-width neighbors own no corner area. */
private fun sideRegion(index: Int, widths: List<Float>, size: Size): Path {
    val left=widths[3].coerceAtMost(size.width)
    val top=widths[0].coerceAtMost(size.height)
    val right=maxOf(left,size.width-widths[1])
    val bottom=maxOf(top,size.height-widths[2])
    val points=when(index) {
        0 -> listOf(Offset.Zero,Offset(size.width,0f),Offset(right,top),Offset(left,top))
        1 -> listOf(Offset(size.width,0f),Offset(size.width,size.height),Offset(right,bottom),Offset(right,top))
        2 -> listOf(Offset(size.width,size.height),Offset(0f,size.height),Offset(left,bottom),Offset(right,bottom))
        else -> listOf(Offset(0f,size.height),Offset.Zero,Offset(left,top),Offset(left,bottom))
    }
    return Path().apply {
        moveTo(points[0].x,points[0].y); points.drop(1).forEach { lineTo(it.x,it.y) }; close()
    }
}
internal fun Modifier.borderSideStroke(declarations: List<TWBorderSideDeclaration>, shape: Shape): Modifier = drawWithCache {
    val sides=declarations.resolve(layoutDirection)
    val widths=sides.map { it.pixels(density) }
    val outer=shape.createOutline(size,layoutDirection,this)
    fun ring(start: Float,end: Float) = Path().apply {
        fillType=PathFillType.EvenOdd
        addPath(insetOutline(outer,size,widths,start).path())
        val inner=insetOutline(outer,size,widths,end)
        val bounds=inner.bounds
        if(bounds.width>0f && bounds.height>0f) addPath(inner.path())
    }
    val fullRing=ring(0f,1f)
    val doubleRing=Path().apply { fillType=PathFillType.EvenOdd; addPath(ring(0f,1f/3)); addPath(ring(2f/3,1f)) }
    val center=insetOutline(outer,size,widths,.5f).path()
    val regions=(0..3).map { if(widths[it]>0f) sideRegion(it,widths,size) else null }
    val painted = mutableSetOf<Int>()
    val groups = mutableListOf<Triple<Path?,TWBorderSide,Float>>()
    for (i in 0..3) {
        if (i in painted) continue
        var region=regions[i] ?: continue
        val side=sides[i]; val width=widths[i]
        val members=mutableSetOf(i)
        painted.add(i)
        for (j in i+1..3) if (regions[j] != null && sides[j].color == side.color && sides[j].style == side.style &&
            ((side.style == TW.LineStyle.Solid || side.style == TW.LineStyle.Double) || widths[j] == width)) {
            region=Path.combine(PathOperation.Union,region,regions[j]!!)
            painted.add(j); members.add(j)
        }
        groups.add(Triple(if (members.size==regions.count { it!=null }) null else region,side,width))
    }
    onDrawWithContent {
        drawContent()
        for ((region,side,width) in groups) {
            fun paint() {
                when(side.style) {
                    TW.LineStyle.None -> Unit
                    TW.LineStyle.Solid -> drawPath(fullRing,side.color)
                    TW.LineStyle.Double -> drawPath(doubleRing,side.color)
                    TW.LineStyle.Dashed,TW.LineStyle.Dotted -> clipPath(fullRing) {
                        val dotted=side.style==TW.LineStyle.Dotted
                        drawPath(center,side.color,style=Stroke(width,
                            cap=if(dotted) StrokeCap.Round else StrokeCap.Butt,
                            pathEffect=PathEffect.dashPathEffect(if(dotted) floatArrayOf(0f,width*2) else floatArrayOf(width*3,width*3))))
                    }
                }
            }
            if (region == null) paint() else clipPath(region) { paint() }
        }
    }
}
