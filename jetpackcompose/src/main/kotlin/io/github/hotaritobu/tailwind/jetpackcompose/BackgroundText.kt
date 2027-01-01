package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.ComposeShader
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.PorterDuff
import android.graphics.Shader
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle

/**
 * Paints native glyphs only. The optional box uses paragraph-local pixels, independent of
 * background modifiers.
 */
public fun TextStyle.bgClipText(
    background: Brush,
    active: Boolean = true,
    paintBox: Rect? = null,
): TextStyle =
    if (active) copy(brush = backgroundTextBrush(background, paintBox), alpha = 1f) else this

/**
 * Uses the native range style; text, selection and editing remain owned by the standard component.
 */
public fun SpanStyle.bgClipText(
    background: Brush,
    active: Boolean = true,
    paintBox: Rect? = null,
): SpanStyle =
    if (active) copy(brush = backgroundTextBrush(background, paintBox), alpha = 1f) else this

private fun backgroundTextBrush(background: Brush, box: Rect?): Brush {
    if (box == null) return background
    require(
        listOf(box.left, box.top, box.right, box.bottom).all { it.isFinite() } &&
            box.width >= 0 &&
            box.height >= 0,
    ) {
        "Text background paint box must be finite and nonnegative in size"
    }
    if (box.isEmpty) return SolidColor(Color.Transparent)
    return if (background is ShaderBrush) TWAnchoredTextBrush(background, box) else background
}

private data class TWAnchoredTextBrush(private val source: ShaderBrush, private val box: Rect) :
    ShaderBrush() {
    override fun createShader(size: Size): Shader {
        val paint = Paint()
        source.applyTo(box.size, paint, 1f)
        val shader = checkNotNull(paint.shader)
        // An outer shader owns the anchoring matrix, leaving the caller's shared native shader
        // untouched.
        val identity =
            LinearGradient(
                0f,
                0f,
                1f,
                1f,
                android.graphics.Color.WHITE,
                android.graphics.Color.WHITE,
                Shader.TileMode.CLAMP,
            )
        return ComposeShader(shader, identity, PorterDuff.Mode.DST).apply {
            setLocalMatrix(Matrix().apply { setTranslate(box.left, box.top) })
        }
    }
}
