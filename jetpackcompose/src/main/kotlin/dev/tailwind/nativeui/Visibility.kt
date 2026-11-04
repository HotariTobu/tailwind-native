package dev.tailwind.nativeui

import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.hideFromAccessibility
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection

private val emptyClip = object : Shape {
    override fun createOutline(size: Size, layoutDirection: LayoutDirection, density: Density) = Outline.Rectangle(Rect.Zero)
}

fun Modifier.invisible(hidden: Boolean = true): Modifier =
    graphicsLayer {
        alpha = if (hidden) 0f else 1f
        clip = hidden
        shape = emptyClip
    }.focusProperties { if (hidden) canFocus = false }
        .semantics { if (hidden) hideFromAccessibility() }
