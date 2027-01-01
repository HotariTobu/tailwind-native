package io.github.hotaritobu.tailwind.jetpackcompose

import android.view.PointerIcon as AndroidPointerIcon
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerIcon
import androidx.compose.ui.input.pointer.pointerHoverIcon

private val TW.Cursor.native: PointerIcon
    get() =
        PointerIcon(
            when (this) {
                TW.Cursor.Default -> AndroidPointerIcon.TYPE_ARROW
                TW.Cursor.Pointer -> AndroidPointerIcon.TYPE_HAND
                TW.Cursor.Text -> AndroidPointerIcon.TYPE_TEXT
                TW.Cursor.VerticalText -> AndroidPointerIcon.TYPE_VERTICAL_TEXT
                TW.Cursor.Crosshair -> AndroidPointerIcon.TYPE_CROSSHAIR
                TW.Cursor.Grab -> AndroidPointerIcon.TYPE_GRAB
                TW.Cursor.Grabbing -> AndroidPointerIcon.TYPE_GRABBING
                TW.Cursor.ZoomIn -> AndroidPointerIcon.TYPE_ZOOM_IN
                TW.Cursor.ZoomOut -> AndroidPointerIcon.TYPE_ZOOM_OUT
                TW.Cursor.ColResize -> AndroidPointerIcon.TYPE_HORIZONTAL_DOUBLE_ARROW
                TW.Cursor.RowResize -> AndroidPointerIcon.TYPE_VERTICAL_DOUBLE_ARROW
                TW.Cursor.ContextMenu -> AndroidPointerIcon.TYPE_CONTEXT_MENU
                TW.Cursor.Alias -> AndroidPointerIcon.TYPE_ALIAS
                TW.Cursor.Copy -> AndroidPointerIcon.TYPE_COPY
                TW.Cursor.NoDrop,
                TW.Cursor.NotAllowed -> AndroidPointerIcon.TYPE_NO_DROP
                TW.Cursor.NResize,
                TW.Cursor.SResize,
                TW.Cursor.NsResize -> AndroidPointerIcon.TYPE_VERTICAL_DOUBLE_ARROW
                TW.Cursor.EResize,
                TW.Cursor.WResize,
                TW.Cursor.EwResize -> AndroidPointerIcon.TYPE_HORIZONTAL_DOUBLE_ARROW
                TW.Cursor.NeResize,
                TW.Cursor.SwResize,
                TW.Cursor.NeswResize -> AndroidPointerIcon.TYPE_TOP_RIGHT_DIAGONAL_DOUBLE_ARROW
                TW.Cursor.NwResize,
                TW.Cursor.SeResize,
                TW.Cursor.NwseResize -> AndroidPointerIcon.TYPE_TOP_LEFT_DIAGONAL_DOUBLE_ARROW
                TW.Cursor.None -> AndroidPointerIcon.TYPE_NULL
            },
        )

/**
 * Uses native mouse-hover icons. Child cursor styles take precedence unless explicitly overridden.
 */
public fun Modifier.cursor(style: TW.Cursor, overrideDescendants: Boolean = false): Modifier =
    pointerHoverIcon(style.native, overrideDescendants)
