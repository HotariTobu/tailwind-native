package io.github.hotaritobu.tailwind.jetpackcompose

import android.graphics.Canvas
import android.view.View
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.style.ResolvedTextDirection

/** One native text packet supplies every route of the existing column owner. */
internal interface TWNativeColumnText {
    val source: CharSequence
    val annotated: AnnotatedString

    fun lineForOffset(offset: Int): Int

    fun lineForVerticalPosition(y: Float): Int

    fun paragraphDirection(offset: Int): ResolvedTextDirection

    fun direction(offset: Int): ResolvedTextDirection

    fun horizontal(offset: Int, primary: Boolean = true): Float

    fun wordBoundary(offset: Int): TextRange

    fun characterBounds(offset: Int): Rect

    fun caret(offset: Int): Rect

    fun offset(line: Int, x: Float): Int

    fun selection(line: Int, start: Int, end: Int): Path

    fun drawColumns(canvas: Canvas, lines: List<TWParagraphColumnLine>)

    fun activate(link: LinkAnnotation, owner: View): Boolean

    fun clipboard(selection: TextRange): CharSequence
}
