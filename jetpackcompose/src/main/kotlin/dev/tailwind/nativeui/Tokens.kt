// Tailwind CSS v4.3.3 tokens; distributed under the accompanying MIT license.
package dev.tailwind.nativeui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.ScaleFactor
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.dp

object TW {
    /** Offsets and CSS text-shadow blur radius are in dp. */
    data class TextShadow(val color: Color, val blur: Number = 0, val x: Number = 0, val y: Number = 0) {
        init {
            require(finiteNumber(blur) >= 0) { "Text shadow blur must be nonnegative" }
            nativeFloat(finiteNumber(blur)); nativeFloat(finiteNumber(x)); nativeFloat(finiteNumber(y))
        }
    }

    /** A sequential drop-shadow filter; blur is a Gaussian standard deviation in dp. */
    data class DropShadowLayer(val color: Color, val blur: Number = 0, val x: Number = 0, val y: Number = 0) {
        init {
            require(finiteNumber(blur) >= 0) { "Drop shadow blur must be nonnegative" }
            nativeFloat(finiteNumber(blur)); nativeFloat(finiteNumber(x)); nativeFloat(finiteNumber(y))
        }
    }

    enum class DropShadow(val y: Float, val blur: Float, val opacity: Float) {
        None(0f, 0f, 0f), Xs(1f, 1f, .05f), Sm(1f, 2f, .15f), Md(3f, 3f, .12f),
        Lg(4f, 4f, .15f), Xl(9f, 7f, .1f), Xxl(25f, 25f, .15f)
    }

    enum class BackgroundAttachment { Scroll, Fixed }
    sealed interface ChildCondition {
        data object First : ChildCondition
        data object Last : ChildCondition
        data object Only : ChildCondition
        data object Odd : ChildCondition
        data object Even : ChildCondition
        data class Nth(val a: Int, val b: Int) : ChildCondition
        data class NthLast(val a: Int, val b: Int) : ChildCondition
        data class Not(val condition: ChildCondition) : ChildCondition
        data class All(val conditions: List<ChildCondition>) : ChildCondition
        data class Any(val conditions: List<ChildCondition>) : ChildCondition
    }

    data class Ease(val x1: Float, val y1: Float, val x2: Float, val y2: Float) {
        init {
            require(listOf(x1, y1, x2, y2).all { it.isFinite() } && x1 in 0f..1f && x2 in 0f..1f) {
                "Bezier control points must be finite; x must be between zero and one"
            }
        }
        val native: androidx.compose.animation.core.Easing
            get() = androidx.compose.animation.core.CubicBezierEasing(x1, y1, x2, y2)
        companion object {
            val Linear = Ease(0f, 0f, 1f, 1f)
            val In = Ease(.4f, 0f, 1f, 1f)
            val Out = Ease(0f, 0f, .2f, 1f)
            val InOut = Ease(.4f, 0f, .2f, 1f)
        }
    }
    enum class FontFamily(val native: androidx.compose.ui.text.font.FontFamily) {
        Sans(androidx.compose.ui.text.font.FontFamily.SansSerif),
        Serif(androidx.compose.ui.text.font.FontFamily.Serif),
        Mono(androidx.compose.ui.text.font.FontFamily.Monospace);
    }
    /** Pass directly to the standard Image composable's contentScale parameter. */
    enum class ObjectFit : ContentScale {
        Contain, Cover, Fill, None, ScaleDown;
        override fun computeScaleFactor(srcSize: Size, dstSize: Size): ScaleFactor =
            when (this) {
                Contain -> ContentScale.Fit
                Cover -> ContentScale.Crop
                Fill -> ContentScale.FillBounds
                None -> ContentScale.None
                ScaleDown -> ContentScale.Inside
            }.computeScaleFactor(srcSize, dstSize)
    }
    enum class Edge { Top, Bottom, Left, Right, Start, End }
    sealed interface BackgroundDimension {
        data object Auto : BackgroundDimension
        data class Points(val value: Float) : BackgroundDimension {
            init { require(value.isFinite() && value >= 0) { "Background dimension must be finite and nonnegative" } }
        }
        data class Fraction(val value: Float) : BackgroundDimension {
            init { require(value.isFinite() && value >= 0) { "Background dimension must be finite and nonnegative" } }
        }
    }
    sealed interface BackgroundSize {
        data object Auto : BackgroundSize
        data object Contain : BackgroundSize
        data object Cover : BackgroundSize
        data class Dimensions(val width: BackgroundDimension = BackgroundDimension.Auto,
                              val height: BackgroundDimension = BackgroundDimension.Auto) : BackgroundSize
        data class Points(val width: Float? = null, val height: Float? = null) : BackgroundSize {
            init { require(listOfNotNull(width, height).all { it.isFinite() && it >= 0 }) {
                "Background image dimensions must be finite and nonnegative"
            } }
        }
        data class Fraction(val width: Float? = null, val height: Float? = null) : BackgroundSize {
            init { require(listOfNotNull(width, height).all { it.isFinite() && it >= 0 }) {
                "Background image dimensions must be finite and nonnegative"
            } }
        }
    }
    enum class BackgroundAxisRepeat { Repeat, NoRepeat, Space, Round }
    enum class BackgroundRepeat { Repeat, RepeatX, RepeatY, NoRepeat, Space, Round }

    enum class Backface { Visible, Hidden }

    enum class ScrollbarWidth { Auto, Thin, None }
    enum class SnapAlign { Start, Center, End }
    enum class SnapStrictness { Mandatory, Proximity }

    enum class Resize { None, Both, X, Y, Inline, Block }

    enum class Cursor {
        Default, Pointer, Text, VerticalText, Crosshair, Grab, Grabbing,
        ZoomIn, ZoomOut, ColResize, RowResize, None,
        ContextMenu, Alias, Copy, NoDrop, NotAllowed,
        NResize, EResize, SResize, WResize, NeResize, NwResize, SeResize, SwResize,
        EwResize, NsResize, NeswResize, NwseResize
    }

    enum class AnimationFillMode {
        None, Forwards, Backwards, Both;
        internal val fillsBefore get() = this == Backwards || this == Both
        internal val fillsAfter get() = this == Forwards || this == Both
    }
    enum class AnimationDirection {
        Normal, Reverse, Alternate, AlternateReverse;
        internal fun reverses(cycle: Int): Boolean = when (this) {
            Normal -> false
            Reverse -> true
            Alternate -> cycle % 2 == 1
            AlternateReverse -> cycle % 2 == 0
        }
        internal val alternates: Boolean get() = this == Alternate || this == AlternateReverse
    }

    /** Absolute milliseconds; ease applies to the segment ending at this frame. */
    data class Keyframe(val value: Float, val time: Int, val ease: Ease = Ease.InOut) {
        init { require(value.isFinite() && time >= 0) { "Keyframe values must be finite and times nonnegative" } }
    }

    enum class LineStyle { Solid, Dashed, Dotted, Double, None }
    enum class GradientInterpolation { Oklab, Srgb, LinearRgb }
    enum class RadialShape { Ellipse, Circle }
    enum class MaskMode { Alpha, Luminance }
    enum class MaskComposite { Add, Subtract, Intersect, Exclude }
    /** Flexible tracks use a zero minimum, matching Tailwind numbered grid tracks. */
    sealed interface GridMinimum {
        data class Points(val value: Float) : GridMinimum {
            init { require(value.isFinite() && value >= 0) { "Grid track values must be finite and nonnegative" } }
        }
        data class Percent(val value: Float) : GridMinimum {
            init { require(value.isFinite() && value >= 0) { "Grid percentages must be finite and nonnegative" } }
        }
        data object Auto : GridMinimum
        data object MinContent : GridMinimum
        data object MaxContent : GridMinimum
    }
    sealed interface GridMaximum {
        data class Points(val value: Float) : GridMaximum
        data class Percent(val value: Float) : GridMaximum {
            init { require(value.isFinite() && value >= 0) { "Grid percentages must be finite and nonnegative" } }
        }
        data class Fr(val value: Float) : GridMaximum
        data object Auto : GridMaximum
        data object MinContent : GridMaximum
        data object MaxContent : GridMaximum
    }
    sealed interface GridTrack {
        data object MinContent : GridTrack
        /** Content-sized track capped in dp, without reducing its automatic minimum. */
        data class FitContent(val value: Float) : GridTrack {
            init { require(value.isFinite() && value >= 0) { "Grid track values must be finite and nonnegative" } }
        }
        /** Content-sized track capped by a percentage of the container axis before gaps. */
        data class FitContentPercent(val value: Float) : GridTrack {
            init { require(value.isFinite() && value >= 0) { "Grid percentages must be finite and nonnegative" } }
        }
        data object MaxContent : GridTrack
        data object Auto : GridTrack
        /** Percentage of the container axis before gaps; 100 means the full axis. */
        data class Percent(val value: Float) : GridTrack {
            init { require(value.isFinite() && value >= 0) { "Grid percentages must be finite and nonnegative" } }
        }
        data class Points(val value: Float) : GridTrack {
            init { require(value.isFinite() && value >= 0) { "Grid track values must be finite and nonnegative" } }
        }
        data class MinMax(val minimum: GridMinimum, val maximum: GridMaximum) : GridTrack {
            constructor(minimum: Float, maximum: GridMaximum) : this(GridMinimum.Points(minimum), maximum)
            constructor(minimum: Float, fr: Float) : this(GridMinimum.Points(minimum), GridMaximum.Fr(fr))
            constructor(minimum: GridMinimum, fr: Float) : this(minimum, GridMaximum.Fr(fr))
            val fr: Float get() = (maximum as? GridMaximum.Fr)?.value ?: 0f
            init {
                val value = when (maximum) { is GridMaximum.Points -> maximum.value; is GridMaximum.Percent -> maximum.value; is GridMaximum.Fr -> maximum.value; GridMaximum.Auto, GridMaximum.MinContent, GridMaximum.MaxContent -> 0f }
                require(value.isFinite() && value >= 0) { "Grid track values must be finite and nonnegative" }
            }
        }
        data class Fr(val value: Float) : GridTrack {
            init { require(value.isFinite() && value >= 0) { "Grid track values must be finite and nonnegative" } }
        }
    }
    data class ThemeColor(val name: String, val fallback: Color, val opacityPercent: Float = 100f) {
        init { require(opacityPercent.isFinite() && opacityPercent in 0f..100f) { "Opacity must be between zero and one hundred" } }
        fun opacityPercent(value: Float) = copy(opacityPercent = value)
    }
    data class ThemeBreakpoint(val name: String, val fallback: Float) {
        init { require(fallback.isFinite() && fallback >= 0) { "Breakpoint must be finite and nonnegative" } }
    }
    data class ThemeContainer(val name: String, val fallback: Float) {
        init { require(fallback.isFinite() && fallback >= 0) { "Container threshold must be finite and nonnegative" } }
    }
    data class ThemeLength(val name: String, val fallback: Float) {
        init { require(fallback.isFinite() && fallback >= 0) { "Length must be finite and nonnegative" } }
    }
    data class Theme(val colors: Map<String, Color> = emptyMap(), val breakpoints: Map<String, Float> = emptyMap(), val containers: Map<String, Float> = emptyMap(), val lengths: Map<String, Float> = emptyMap()) {
        init {
            require(breakpoints.values.all { it.isFinite() && it >= 0 }) { "Breakpoints must be finite and nonnegative" }
            require(containers.values.all { it.isFinite() && it >= 0 }) { "Container thresholds must be finite and nonnegative" }
            require(lengths.values.all { it.isFinite() && it >= 0 }) { "Lengths must be finite and nonnegative" }
        }
        fun color(token: ThemeColor): Color {
            val resolved = colors[token.name] ?: token.fallback
            return resolved.copy(alpha = resolved.alpha * token.opacityPercent / 100)
        }
        fun length(token: ThemeLength): Float = lengths[token.name] ?: token.fallback
        fun container(token: ThemeContainer): Float = containers[token.name] ?: token.fallback
        fun breakpoint(token: ThemeBreakpoint): Float = breakpoints[token.name] ?: token.fallback
    }
    sealed interface PeerCondition {
        data object Hover : PeerCondition
        data object Pressed : PeerCondition
        data object Focus : PeerCondition
        data object Disabled : PeerCondition
        data object Checked : PeerCondition
        data object Selected : PeerCondition
        data object Invalid : PeerCondition
        data object Valid : PeerCondition
        data object Empty : PeerCondition
        data object PlaceholderShown : PeerCondition
        data object ReadOnly : PeerCondition
        data object Required : PeerCondition
        data class Not(val condition: PeerCondition) : PeerCondition
        data class All(val conditions: List<PeerCondition>) : PeerCondition
        data class Any(val conditions: List<PeerCondition>) : PeerCondition
    }
    sealed interface GroupCondition {
        data object Hover : GroupCondition
        data object Pressed : GroupCondition
        data object Focus : GroupCondition
        data object Disabled : GroupCondition
        data object Checked : GroupCondition
        data object Selected : GroupCondition
        data object Invalid : GroupCondition
        data class Not(val condition: GroupCondition) : GroupCondition
        data class All(val conditions: List<GroupCondition>) : GroupCondition
        data class Any(val conditions: List<GroupCondition>) : GroupCondition
    }
    enum class Orientation {
        Portrait, Landscape;
        fun matches(width: Float, height: Float): Boolean {
            require(width.isFinite() && height.isFinite() && width >= 0 && height >= 0) { "Size must be finite and nonnegative" }
            return if (this == Portrait) height >= width else width > height
        }
    }
    enum class GridFlow { Row, Column, RowDense, ColumnDense }
    enum class FlexDirection { Row, RowReverse, Column, ColumnReverse }
    enum class FlexWrap { NoWrap, Wrap, WrapReverse }
    enum class Justify { Start, End, Center, Between, Around, Evenly, Stretch }
    enum class Align { Start, End, Center, Stretch, Baseline }
    enum class AlignContent { Start, End, Center, Stretch, Between, Around, Evenly }
    sealed interface FlexBasis {
        data object Auto : FlexBasis
        data class Spacing(val value: Double) : FlexBasis {
            init { spacing(value) }
        }
        data class Fraction(val value: Double) : FlexBasis {
            init { require(value.isFinite() && value >= 0) }
        }
    }
    const val spacingUnit: Double = 4.0
    fun spacing(value: Number): androidx.compose.ui.unit.Dp {
        require(value.toDouble() >= 0) { "Spacing must be nonnegative" }
        return signedSpacing(value)
    }
    fun signedSpacing(value: Number): androidx.compose.ui.unit.Dp {
        val points = finiteNumber(value) * spacingUnit
        return nativeFloat(points).dp
    }
    class Radius(points: Number) {
        val points: Float
        init {
            val value = points.toDouble()
            require(!value.isNaN() && value >= 0) { "Radius must be nonnegative" }
            this.points = if (value == Double.POSITIVE_INFINITY) Float.POSITIVE_INFINITY
                else nativeFloat(if (value == 0.0) 0.0 else value)
        }
        override fun equals(other: Any?): Boolean = other is Radius && points == other.points
        override fun hashCode(): Int = points.hashCode()
        override fun toString(): String = "Radius($points)"
        companion object {
            val None = Radius(0)
            val Xs = Radius(2)
            val Sm = Radius(4)
            val Md = Radius(6)
            val Lg = Radius(8)
            val Xl = Radius(12)
            val Xxl = Radius(16)
            val Xxxl = Radius(24)
            val X4l = Radius(32)
            val Full = Radius(Float.POSITIVE_INFINITY)
            val presets = listOf(None, Xs, Sm, Md, Lg, Xl, Xxl, Xxxl, X4l, Full)
        }
    }
    enum class TextSize(val points: Int) {
        Xs(12),
        Sm(14),
        Base(16),
        Lg(18),
        Xl(20),
        Xxl(24),
        Xxxl(30),
        X4l(36),
        X5l(48),
        X6l(60),
        X7l(72),
        X8l(96),
        X9l(128);
        val native get() = points.sp
        val lineHeight: Int get() = when (this) {
            Xs -> 16
            Sm -> 20
            Base -> 24
            Lg -> 28
            Xl -> 28
            Xxl -> 32
            Xxxl -> 36
            X4l -> 40
            X5l -> 48
            X6l -> 60
            X7l -> 72
            X8l -> 96
            X9l -> 128
        }
    }
    enum class Weight(val points: Int) {
        Thin(100),
        Extralight(200),
        Light(300),
        Normal(400),
        Medium(500),
        Semibold(600),
        Bold(700),
        Extrabold(800),
        Black(900);
        val native get() = FontWeight(points)
    }
    enum class Tracking(val em: Float) {
        Tighter(-0.05f),
        Tight(-0.025f),
        Normal(0f),
        Wide(0.025f),
        Wider(0.05f),
        Widest(0.1f);
    }
    enum class Leading(val em: Float) {
        None(1f),
        Tight(1.25f),
        Snug(1.375f),
        Normal(1.5f),
        Relaxed(1.625f),
        Loose(2f);
    }
    enum class Container(val points: Int) {
        Xxxs(256),
        Xxs(288),
        Xs(320),
        Sm(384),
        Md(448),
        Lg(512),
        Xl(576),
        Xxl(672),
        Xxxl(768),
        X4l(896),
        X5l(1024),
        X6l(1152),
        X7l(1280);
    }
    enum class Breakpoint(val points: Int) {
        Sm(640),
        Md(768),
        Lg(1024),
        Xl(1280),
        Xxl(1536);
        fun matches(width: Float) = width >= points
    }
    enum class Blur(val points: Int) {
        None(0),
        Xs(4),
        Sm(8),
        Md(12),
        Lg(16),
        Xl(24),
        Xxl(40),
        Xxxl(64);
    }
    data class ShadowLayer(val x: Float, val y: Float, val blur: Float, val spread: Float, val opacity: Float) {
        init {
            require(listOf(x, y, blur, spread, opacity).all { it.isFinite() } && blur >= 0 && opacity in 0f..1f) { "Invalid shadow layer" }
        }
    }
    enum class InsetShadow(val layers: List<ShadowLayer>) {
        None(emptyList()),
        Xxs(listOf(ShadowLayer(0f, 1f, 0f, 0f, .05f))),
        Xs(listOf(ShadowLayer(0f, 1f, 1f, 0f, .05f))),
        Sm(listOf(ShadowLayer(0f, 2f, 4f, 0f, .05f)));
    }
    enum class Shadow(val layers: List<ShadowLayer>) {
        None(listOf()),
        Xxs(listOf(ShadowLayer(0f, 1f, 0f, 0f, 0.05f))),
        Xs(listOf(ShadowLayer(0f, 1f, 2f, 0f, 0.05f))),
        Sm(listOf(ShadowLayer(0f, 1f, 3f, 0f, 0.1f), ShadowLayer(0f, 1f, 2f, -1f, 0.1f))),
        Md(listOf(ShadowLayer(0f, 4f, 6f, -1f, 0.1f), ShadowLayer(0f, 2f, 4f, -2f, 0.1f))),
        Lg(listOf(ShadowLayer(0f, 10f, 15f, -3f, 0.1f), ShadowLayer(0f, 4f, 6f, -4f, 0.1f))),
        Xl(listOf(ShadowLayer(0f, 20f, 25f, -5f, 0.1f), ShadowLayer(0f, 8f, 10f, -6f, 0.1f))),
        Xxl(listOf(ShadowLayer(0f, 25f, 50f, -12f, 0.25f)));
    }
}

typealias Breakpoint = TW.Breakpoint
