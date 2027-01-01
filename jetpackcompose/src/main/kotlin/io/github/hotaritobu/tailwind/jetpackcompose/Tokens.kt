// Tailwind CSS v4.3.3 tokens; distributed under the accompanying MIT license.
package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Immutable
import androidx.compose.ui.Alignment
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.ScaleFactor
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt

public object TW {
    /** Offsets and CSS text-shadow blur radius are in dp. */
    @Immutable
    public data class TextShadow(
        val color: Color,
        val blur: Number = 0,
        val x: Number = 0,
        val y: Number = 0,
    ) {
        init {
            require(finiteNumber(blur) >= 0) { "Text shadow blur must be nonnegative" }
            nativeFloat(finiteNumber(blur))
            nativeFloat(finiteNumber(x))
            nativeFloat(finiteNumber(y))
        }
    }

    /** A sequential drop-shadow filter; blur is a Gaussian standard deviation in dp. */
    @Immutable
    public data class DropShadowLayer(
        val color: Color,
        val blur: Number = 0,
        val x: Number = 0,
        val y: Number = 0,
    ) {
        init {
            require(finiteNumber(blur) >= 0) { "Drop shadow blur must be nonnegative" }
            nativeFloat(finiteNumber(blur))
            nativeFloat(finiteNumber(x))
            nativeFloat(finiteNumber(y))
        }
    }

    public enum class DropShadow(
        public val y: Float,
        public val blur: Float,
        public val opacity: Float,
    ) {
        None(0f, 0f, 0f),
        Xs(1f, 1f, .05f),
        Sm(1f, 2f, .15f),
        Md(3f, 3f, .12f),
        Lg(4f, 4f, .15f),
        Xl(9f, 7f, .1f),
        Xxl(25f, 25f, .15f),
    }

    public enum class BackgroundAttachment {
        Scroll,
        Fixed,
    }

    @Immutable
    public sealed interface ChildCondition {
        public data object First : ChildCondition

        public data object Last : ChildCondition

        public data object Only : ChildCondition

        public data object Odd : ChildCondition

        public data object Even : ChildCondition

        public data class Nth(val a: Int, val b: Int) : ChildCondition

        public data class NthLast(val a: Int, val b: Int) : ChildCondition

        public data class Not(val condition: ChildCondition) : ChildCondition

        public data class All(val conditions: List<ChildCondition>) : ChildCondition

        public data class Any(val conditions: List<ChildCondition>) : ChildCondition
    }

    @Immutable
    public data class Ease(val x1: Float, val y1: Float, val x2: Float, val y2: Float) {
        init {
            require(listOf(x1, y1, x2, y2).all { it.isFinite() } && x1 in 0f..1f && x2 in 0f..1f) {
                "Bezier control points must be finite; x must be between zero and one"
            }
        }

        val native: androidx.compose.animation.core.Easing
            get() = androidx.compose.animation.core.CubicBezierEasing(x1, y1, x2, y2)

        public companion object {
            public val Linear: Ease = Ease(0f, 0f, 1f, 1f)
            public val In: Ease = Ease(.4f, 0f, 1f, 1f)
            public val Out: Ease = Ease(0f, 0f, .2f, 1f)
            public val InOut: Ease = Ease(.4f, 0f, .2f, 1f)
        }
    }

    public enum class FontFamily(public val native: androidx.compose.ui.text.font.FontFamily) {
        Sans(androidx.compose.ui.text.font.FontFamily.SansSerif),
        Serif(androidx.compose.ui.text.font.FontFamily.Serif),
        Mono(androidx.compose.ui.text.font.FontFamily.Monospace),
    }

    /** Pass directly to the standard Image composable's contentScale parameter. */
    public enum class ObjectFit : ContentScale {
        Contain,
        Cover,
        Fill,
        None,
        ScaleDown;

        override fun computeScaleFactor(srcSize: Size, dstSize: Size): ScaleFactor =
            when (this) {
                Contain -> ContentScale.Fit
                Cover -> ContentScale.Crop
                Fill -> ContentScale.FillBounds
                None -> ContentScale.None
                ScaleDown -> ContentScale.Inside
            }.computeScaleFactor(srcSize, dstSize)
    }

    public enum class Edge {
        Top,
        Bottom,
        Left,
        Right,
        Start,
        End,
    }

    @Immutable
    public sealed interface BackgroundDimension {
        public data object Auto : BackgroundDimension

        public data class Points(val value: Float) : BackgroundDimension {
            init {
                require(value.isFinite() && value >= 0) {
                    "Background dimension must be finite and nonnegative"
                }
            }
        }

        public data class Fraction(val value: Float) : BackgroundDimension {
            init {
                require(value.isFinite() && value >= 0) {
                    "Background dimension must be finite and nonnegative"
                }
            }
        }
    }

    @Immutable
    public sealed interface BackgroundSize {
        public data object Auto : BackgroundSize

        public data object Contain : BackgroundSize

        public data object Cover : BackgroundSize

        public data class Dimensions(
            val width: BackgroundDimension = BackgroundDimension.Auto,
            val height: BackgroundDimension = BackgroundDimension.Auto,
        ) : BackgroundSize

        public data class Points(val width: Float? = null, val height: Float? = null) :
            BackgroundSize {
            init {
                require(listOfNotNull(width, height).all { it.isFinite() && it >= 0 }) {
                    "Background image dimensions must be finite and nonnegative"
                }
            }
        }

        public data class Fraction(val width: Float? = null, val height: Float? = null) :
            BackgroundSize {
            init {
                require(listOfNotNull(width, height).all { it.isFinite() && it >= 0 }) {
                    "Background image dimensions must be finite and nonnegative"
                }
            }
        }
    }

    public enum class BackgroundAxisRepeat {
        Repeat,
        NoRepeat,
        Space,
        Round,
    }

    public enum class BackgroundRepeat {
        Repeat,
        RepeatX,
        RepeatY,
        NoRepeat,
        Space,
        Round,
    }

    public enum class Backface {
        Visible,
        Hidden,
    }

    public enum class ScrollbarWidth {
        Auto,
        Thin,
        None,
    }

    public enum class SnapAlign {
        Start,
        Center,
        End,
    }

    public enum class SnapStrictness {
        Mandatory,
        Proximity,
    }

    public enum class Resize {
        None,
        Both,
        X,
        Y,
        Inline,
        Block,
    }

    public enum class Cursor {
        Default,
        Pointer,
        Text,
        VerticalText,
        Crosshair,
        Grab,
        Grabbing,
        ZoomIn,
        ZoomOut,
        ColResize,
        RowResize,
        None,
        ContextMenu,
        Alias,
        Copy,
        NoDrop,
        NotAllowed,
        NResize,
        EResize,
        SResize,
        WResize,
        NeResize,
        NwResize,
        SeResize,
        SwResize,
        EwResize,
        NsResize,
        NeswResize,
        NwseResize,
    }

    public enum class AnimationFillMode {
        None,
        Forwards,
        Backwards,
        Both;

        internal val fillsBefore
            get() = this == Backwards || this == Both

        internal val fillsAfter
            get() = this == Forwards || this == Both
    }

    public enum class AnimationDirection {
        Normal,
        Reverse,
        Alternate,
        AlternateReverse;

        internal fun reverses(cycle: Int): Boolean =
            when (this) {
                Normal -> false
                Reverse -> true
                Alternate -> cycle % 2 == 1
                AlternateReverse -> cycle % 2 == 0
            }

        internal val alternates: Boolean
            get() = this == Alternate || this == AlternateReverse
    }

    /** Absolute milliseconds; ease applies to the segment ending at this frame. */
    @Immutable
    public data class Keyframe(val value: Float, val time: Int, val ease: Ease = Ease.InOut) {
        init {
            require(value.isFinite() && time >= 0) {
                "Keyframe values must be finite and times nonnegative"
            }
        }
    }

    public enum class LineStyle {
        Solid,
        Dashed,
        Dotted,
        Double,
        None,
    }

    public enum class GradientInterpolation {
        Oklab,
        Srgb,
        LinearRgb,
    }

    public enum class RadialShape {
        Ellipse,
        Circle,
    }

    public enum class MaskMode {
        Alpha,
        Luminance,
    }

    public enum class MaskComposite {
        Add,
        Subtract,
        Intersect,
        Exclude,
    }

    /** Flexible tracks use a zero minimum, matching Tailwind numbered grid tracks. */
    @Immutable
    public sealed interface GridMinimum {
        public data class Points(val value: Float) : GridMinimum {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid track values must be finite and nonnegative"
                }
            }
        }

        public data class Percent(val value: Float) : GridMinimum {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid percentages must be finite and nonnegative"
                }
            }
        }

        public data object Auto : GridMinimum

        public data object MinContent : GridMinimum

        public data object MaxContent : GridMinimum
    }

    @Immutable
    public sealed interface GridMaximum {
        public data class Points(val value: Float) : GridMaximum

        public data class Percent(val value: Float) : GridMaximum {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid percentages must be finite and nonnegative"
                }
            }
        }

        public data class Fr(val value: Float) : GridMaximum

        public data object Auto : GridMaximum

        public data object MinContent : GridMaximum

        public data object MaxContent : GridMaximum
    }

    @Immutable
    public sealed interface GridTrack {
        public data object MinContent : GridTrack

        /** Content-sized track capped in dp, without reducing its automatic minimum. */
        public data class FitContent(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid track values must be finite and nonnegative"
                }
            }
        }

        /** Content-sized track capped by a percentage of the container axis before gaps. */
        public data class FitContentPercent(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid percentages must be finite and nonnegative"
                }
            }
        }

        public data object MaxContent : GridTrack

        public data object Auto : GridTrack

        /** Percentage of the container axis before gaps; 100 means the full axis. */
        public data class Percent(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid percentages must be finite and nonnegative"
                }
            }
        }

        public data class Points(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid track values must be finite and nonnegative"
                }
            }
        }

        public data class MinMax(val minimum: GridMinimum, val maximum: GridMaximum) : GridTrack {
            public constructor(
                minimum: Float,
                maximum: GridMaximum,
            ) : this(GridMinimum.Points(minimum), maximum)

            public constructor(
                minimum: Float,
                fr: Float,
            ) : this(GridMinimum.Points(minimum), GridMaximum.Fr(fr))

            public constructor(minimum: GridMinimum, fr: Float) : this(minimum, GridMaximum.Fr(fr))

            val fr: Float
                get() = (maximum as? GridMaximum.Fr)?.value ?: 0f

            init {
                val value =
                    when (maximum) {
                        is GridMaximum.Points -> maximum.value
                        is GridMaximum.Percent -> maximum.value
                        is GridMaximum.Fr -> maximum.value
                        GridMaximum.Auto,
                        GridMaximum.MinContent,
                        GridMaximum.MaxContent -> 0f
                    }
                require(value.isFinite() && value >= 0) {
                    "Grid track values must be finite and nonnegative"
                }
            }
        }

        public data class Fr(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid track values must be finite and nonnegative"
                }
            }
        }
    }

    @Immutable
    public data class ThemeColor(
        val name: String,
        val fallback: Color,
        val opacityPercent: Float = 100f,
    ) {
        init {
            require(opacityPercent.isFinite() && opacityPercent in 0f..100f) {
                "Opacity must be between zero and one hundred"
            }
        }

        public fun opacityPercent(value: Float): ThemeColor = copy(opacityPercent = value)
    }

    @Immutable
    public data class ThemeBreakpoint(val name: String, val fallback: Float) {
        init {
            require(fallback.isFinite() && fallback >= 0) {
                "Breakpoint must be finite and nonnegative"
            }
        }
    }

    @Immutable
    public data class ThemeContainer(val name: String, val fallback: Float) {
        init {
            require(fallback.isFinite() && fallback >= 0) {
                "Container threshold must be finite and nonnegative"
            }
        }
    }

    @Immutable
    public data class ThemeLength(val name: String, val fallback: Float) {
        init {
            require(fallback.isFinite() && fallback >= 0) {
                "Length must be finite and nonnegative"
            }
        }
    }

    @Immutable
    public data class Theme(
        val colors: Map<String, Color> = emptyMap(),
        val breakpoints: Map<String, Float> = emptyMap(),
        val containers: Map<String, Float> = emptyMap(),
        val lengths: Map<String, Float> = emptyMap(),
    ) {
        init {
            require(breakpoints.values.all { it.isFinite() && it >= 0 }) {
                "Breakpoints must be finite and nonnegative"
            }
            require(containers.values.all { it.isFinite() && it >= 0 }) {
                "Container thresholds must be finite and nonnegative"
            }
            require(lengths.values.all { it.isFinite() && it >= 0 }) {
                "Lengths must be finite and nonnegative"
            }
        }

        public fun color(token: ThemeColor): Color {
            val resolved = colors[token.name] ?: token.fallback
            return resolved.copy(alpha = resolved.alpha * token.opacityPercent / 100)
        }

        public fun length(token: ThemeLength): Float = lengths[token.name] ?: token.fallback

        public fun container(token: ThemeContainer): Float =
            containers[token.name] ?: token.fallback

        public fun breakpoint(token: ThemeBreakpoint): Float =
            breakpoints[token.name] ?: token.fallback
    }

    @Immutable
    public sealed interface PeerCondition {
        public data object Hover : PeerCondition

        public data object Pressed : PeerCondition

        public data object Focus : PeerCondition

        public data object Disabled : PeerCondition

        public data object Checked : PeerCondition

        public data object Selected : PeerCondition

        public data object Invalid : PeerCondition

        public data object Valid : PeerCondition

        public data object Empty : PeerCondition

        public data object PlaceholderShown : PeerCondition

        public data object ReadOnly : PeerCondition

        public data object Required : PeerCondition

        public data class Not(val condition: PeerCondition) : PeerCondition

        public data class All(val conditions: List<PeerCondition>) : PeerCondition

        public data class Any(val conditions: List<PeerCondition>) : PeerCondition
    }

    @Immutable
    public sealed interface GroupCondition {
        public data object Hover : GroupCondition

        public data object Pressed : GroupCondition

        public data object Focus : GroupCondition

        public data object Disabled : GroupCondition

        public data object Checked : GroupCondition

        public data object Selected : GroupCondition

        public data object Invalid : GroupCondition

        public data class Not(val condition: GroupCondition) : GroupCondition

        public data class All(val conditions: List<GroupCondition>) : GroupCondition

        public data class Any(val conditions: List<GroupCondition>) : GroupCondition
    }

    public enum class Orientation {
        Portrait,
        Landscape;

        public fun matches(width: Float, height: Float): Boolean {
            require(width.isFinite() && height.isFinite() && width >= 0 && height >= 0) {
                "Size must be finite and nonnegative"
            }
            return if (this == Portrait) height >= width else width > height
        }
    }

    public enum class GridFlow {
        Row,
        Column,
        RowDense,
        ColumnDense,
    }

    public enum class FlexDirection {
        Row,
        RowReverse,
        Column,
        ColumnReverse,
    }

    public enum class FlexWrap {
        NoWrap,
        Wrap,
        WrapReverse,
    }

    public enum class Justify {
        Start,
        End,
        Center,
        Between,
        Around,
        Evenly,
        Stretch,
    }

    public enum class Align {
        Start,
        End,
        Center,
        Stretch,
        Baseline,
    }

    public enum class AlignContent {
        Start,
        End,
        Center,
        Stretch,
        Between,
        Around,
        Evenly,
    }

    @Immutable
    public sealed interface FlexBasis {
        public data object Auto : FlexBasis

        public data class Spacing(val value: Double) : FlexBasis {
            init {
                spacing(value)
            }
        }

        public data class Fraction(val value: Double) : FlexBasis {
            init {
                require(value.isFinite() && value >= 0)
            }
        }
    }

    public const val spacingUnit: Double = 4.0

    public fun spacing(value: Number): androidx.compose.ui.unit.Dp {
        require(value.toDouble() >= 0) { "Spacing must be nonnegative" }
        return signedSpacing(value)
    }

    public fun signedSpacing(value: Number): androidx.compose.ui.unit.Dp {
        val points = finiteNumber(value) * spacingUnit
        return nativeFloat(points).dp
    }

    @Immutable
    public class Radius(points: Number) {
        public val points: Float

        init {
            val value = points.toDouble()
            require(!value.isNaN() && value >= 0) { "Radius must be nonnegative" }
            this.points =
                if (value == Double.POSITIVE_INFINITY) Float.POSITIVE_INFINITY
                else nativeFloat(if (value == 0.0) 0.0 else value)
        }

        override fun equals(other: Any?): Boolean = other is Radius && points == other.points

        override fun hashCode(): Int = points.hashCode()

        override fun toString(): String = "Radius($points)"

        public companion object {
            public val None: Radius = Radius(0)
            public val Xs: Radius = Radius(2)
            public val Sm: Radius = Radius(4)
            public val Md: Radius = Radius(6)
            public val Lg: Radius = Radius(8)
            public val Xl: Radius = Radius(12)
            public val Xxl: Radius = Radius(16)
            public val Xxxl: Radius = Radius(24)
            public val X4l: Radius = Radius(32)
            public val Full: Radius = Radius(Float.POSITIVE_INFINITY)
            public val presets: List<Radius> =
                listOf(None, Xs, Sm, Md, Lg, Xl, Xxl, Xxxl, X4l, Full)
        }
    }

    public enum class TextSize(public val points: Int) {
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

        public val native: TextUnit
            get() = points.sp

        public val lineHeight: Int
            get() =
                when (this) {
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

    public enum class Weight(public val points: Int) {
        Thin(100),
        Extralight(200),
        Light(300),
        Normal(400),
        Medium(500),
        Semibold(600),
        Bold(700),
        Extrabold(800),
        Black(900);

        public val native: FontWeight
            get() = FontWeight(points)
    }

    public enum class Tracking(public val em: Float) {
        Tighter(-0.05f),
        Tight(-0.025f),
        Normal(0f),
        Wide(0.025f),
        Wider(0.05f),
        Widest(0.1f),
    }

    public enum class Leading(public val em: Float) {
        None(1f),
        Tight(1.25f),
        Snug(1.375f),
        Normal(1.5f),
        Relaxed(1.625f),
        Loose(2f),
    }

    public enum class Container(public val points: Int) {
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
        X7l(1280),
    }

    public enum class Breakpoint(public val points: Int) {
        Sm(640),
        Md(768),
        Lg(1024),
        Xl(1280),
        Xxl(1536);

        public fun matches(width: Float): Boolean = width >= points
    }

    public enum class Blur(public val points: Int) {
        None(0),
        Xs(4),
        Sm(8),
        Md(12),
        Lg(16),
        Xl(24),
        Xxl(40),
        Xxxl(64),
    }

    @Immutable
    public data class ShadowLayer(
        val x: Float,
        val y: Float,
        val blur: Float,
        val spread: Float,
        val opacity: Float,
    ) {
        init {
            require(
                listOf(x, y, blur, spread, opacity).all { it.isFinite() } &&
                    blur >= 0 &&
                    opacity in 0f..1f,
            ) {
                "Invalid shadow layer"
            }
        }
    }

    public enum class InsetShadow(public val layers: List<ShadowLayer>) {
        None(emptyList()),
        Xxs(listOf(ShadowLayer(0f, 1f, 0f, 0f, .05f))),
        Xs(listOf(ShadowLayer(0f, 1f, 1f, 0f, .05f))),
        Sm(listOf(ShadowLayer(0f, 2f, 4f, 0f, .05f))),
    }

    public enum class Shadow(public val layers: List<ShadowLayer>) {
        None(listOf()),
        Xxs(listOf(ShadowLayer(0f, 1f, 0f, 0f, 0.05f))),
        Xs(listOf(ShadowLayer(0f, 1f, 2f, 0f, 0.05f))),
        Sm(listOf(ShadowLayer(0f, 1f, 3f, 0f, 0.1f), ShadowLayer(0f, 1f, 2f, -1f, 0.1f))),
        Md(listOf(ShadowLayer(0f, 4f, 6f, -1f, 0.1f), ShadowLayer(0f, 2f, 4f, -2f, 0.1f))),
        Lg(listOf(ShadowLayer(0f, 10f, 15f, -3f, 0.1f), ShadowLayer(0f, 4f, 6f, -4f, 0.1f))),
        Xl(listOf(ShadowLayer(0f, 20f, 25f, -5f, 0.1f), ShadowLayer(0f, 8f, 10f, -6f, 0.1f))),
        Xxl(listOf(ShadowLayer(0f, 25f, 50f, -12f, 0.25f))),
    }

    /** The native layout's background positioning or painting box. */
    public enum class BackgroundBox {
        Border,
        Padding,
        Content,
    }

    /** The nine CSS font-width classes, as percentages of the normal design width. */
    public enum class FontStretch(public val percent: Float) {
        UltraCondensed(50f),
        ExtraCondensed(62.5f),
        Condensed(75f),
        SemiCondensed(87.5f),
        Normal(100f),
        SemiExpanded(112.5f),
        Expanded(125f),
        ExtraExpanded(150f),
        UltraExpanded(200f),
    }

    public class MaskLayer(
        public val composite: MaskComposite = MaskComposite.Add,
        public val mode: MaskMode = MaskMode.Alpha,
        internal val draw: DrawScope.() -> Unit,
    ) {
        public constructor(
            shape: Shape,
            composite: MaskComposite = MaskComposite.Add,
        ) : this(
            composite,
            MaskMode.Alpha,
            {
                drawOutline(shape.createOutline(size, layoutDirection, this), Color.White)
            },
        )

        public constructor(
            painter: Painter,
            composite: MaskComposite = MaskComposite.Add,
            mode: MaskMode = MaskMode.Alpha,
        ) : this(
            composite,
            mode,
            {
                with(painter) { draw(size) }
            },
        )

        public constructor(
            brush: Brush,
            composite: MaskComposite = MaskComposite.Add,
            mode: MaskMode = MaskMode.Alpha,
        ) : this(composite, mode, { drawRect(brush) })
    }

    /** Physical alignment for the standard Image composable's alignment parameter. */
    @Immutable
    @ConsistentCopyVisibility
    public data class ObjectPosition
    private constructor(
        val x: Float,
        val y: Float,
        internal val offsetXPx: Float,
        internal val offsetYPx: Float,
    ) : Alignment {
        public constructor(x: Float = .5f, y: Float = .5f) : this(x, y, 0f, 0f)

        internal fun offsetPixels(x: Float, y: Float) = copy(offsetXPx = x, offsetYPx = y)

        init {
            require(x.isFinite() && y.isFinite() && offsetXPx.isFinite() && offsetYPx.isFinite()) {
                "Object position must be finite"
            }
        }

        override fun align(
            size: IntSize,
            space: IntSize,
            layoutDirection: LayoutDirection,
        ): IntOffset =
            IntOffset(
                ((space.width - size.width) * x + offsetXPx).roundToInt(),
                ((space.height - size.height) * y + offsetYPx).roundToInt(),
            )

        public companion object {
            public val TopLeft: ObjectPosition = ObjectPosition(0f, 0f)
            public val Top: ObjectPosition = ObjectPosition(.5f, 0f)
            public val TopRight: ObjectPosition = ObjectPosition(1f, 0f)
            public val Left: ObjectPosition = ObjectPosition(0f, .5f)
            public val Center: ObjectPosition = ObjectPosition()
            public val Right: ObjectPosition = ObjectPosition(1f, .5f)
            public val BottomLeft: ObjectPosition = ObjectPosition(0f, 1f)
            public val Bottom: ObjectPosition = ObjectPosition(.5f, 1f)
            public val BottomRight: ObjectPosition = ObjectPosition(1f, 1f)
        }
    }

    /** Scroll chaining and edge feedback for a standard native scrolling container. */
    public enum class OverscrollBehavior {
        Auto,
        Contain,
        None,
    }

    /**
     * Default direct-touch panning of an explicitly supplied native single-axis viewport. Custom
     * child gestures, text selection, mouse/trackpad input, keyboard and accessibility retain their
     * native handlers. Directional values constrain only the initial physical scroll direction,
     * independently of layout direction; an admitted gesture may reverse. These viewports do not
     * provide default pinch or double-tap zoom.
     */
    public enum class TouchAction(
        internal val horizontal: Boolean,
        internal val vertical: Boolean,
    ) {
        Auto(true, true),
        None(false, false),
        PanX(true, false),
        PanY(false, true),
        PanLeft(true, false),
        PanRight(true, false),
        PanUp(false, true),
        PanDown(false, true),
        PanXY(true, true),
        PinchZoom(false, false),
        Manipulation(true, true),
    }

    /** The box to which authored width, height and their bounds apply. */
    public enum class BoxSizing {
        Border,
        Content,
    }

    public enum class FloatSide {
        None,
        Left,
        Right,
        Start,
        End,
    }

    public enum class ClearSide {
        None,
        Left,
        Right,
        Both,
        Start,
        End,
    }

    /** Flow is across atomic native children; a paragraph inside a child is not fragmented. */
    public enum class ColumnFill {
        Auto,
        Balance,
    }

    /**
     * Whether a native editor retains its default preference or sizes from its displayed content.
     */
    public enum class FieldSizing {
        Fixed,
        Content,
    }

    /** Emergency wrapping and intrinsic sizing are separate parts of this policy. */
    public enum class OverflowWrap {
        Normal,
        BreakWord,
        Anywhere,
    }

    /**
     * CSS paragraph fragmentation constraints. Overlarge paragraphs relax keep first, then line
     * minima when no legal break can make progress in an empty column.
     */
    @Immutable
    public data class ParagraphFragmentation(
        val avoidInside: Boolean = false,
        val widows: Int = 2,
        val orphans: Int = 2,
    ) {
        init {
            require(widows > 0 && orphans > 0)
        }
    }

    /**
     * Half-open UTF-16 source range. Intersected paragraphs include their separator. Empty ranges
     * do nothing; later entries override earlier entries and the global policy.
     */
    @Immutable
    public data class ParagraphFragmentationRange(
        val start: Int,
        val end: Int,
        val policy: ParagraphFragmentation,
    ) {
        init {
            require(start >= 0 && end >= start)
        }
    }

    /** Whitespace modes supported by the explicit read-only native paragraph factory. */
    public enum class ParagraphWhitespace {
        Normal,
        PreLine,
        Pre,
        Nowrap;

        internal val collapsesSpaces: Boolean
            get() = this != Pre

        internal val preservesBreaks: Boolean
            get() = this == PreLine

        internal val wraps: Boolean
            get() = this == Normal || this == PreLine
    }

    /** Tab stop spacing for an explicit native paragraph in [ParagraphWhitespace.Pre] mode. */
    @Immutable
    public sealed interface TabSize {
        public data class Spaces(public val count: Float) : TabSize {
            init {
                require(count.isFinite() && count >= 0f) {
                    "Tab size must be finite and nonnegative"
                }
            }
        }

        public data class Points(public val value: Float) : TabSize {
            init {
                require(value.isFinite() && value >= 0f) {
                    "Tab size must be finite and nonnegative"
                }
            }
        }

        public companion object {
            /** Eight space advances in the paragraph's block font. */
            public val Default: TabSize = Spaces(8f)
        }
    }

    /** Hyphenation modes matching Tailwind `hyphens-none`, `hyphens-manual`, and `hyphens-auto`. */
    public enum class Hyphens(public val native: androidx.compose.ui.text.style.Hyphens) {
        None(androidx.compose.ui.text.style.Hyphens.None),
        Manual(androidx.compose.ui.text.style.Hyphens.None),
        Auto(androidx.compose.ui.text.style.Hyphens.Auto),
    }

    /** Native BasicText parameters for Tailwind `truncate` and `line-clamp-*`. */
    @Immutable
    public data class TextClamp(
        public val maxLines: Int = Int.MAX_VALUE,
        public val overflow: TextOverflow = TextOverflow.Clip,
        public val softWrap: Boolean = true,
    ) {
        init {
            require(maxLines > 0) { "Max lines must be positive" }
        }
    }

    /** The CSS table-layout algorithms. Fixed needs an explicit table width. */
    public enum class TableLayoutMode {
        Auto,
        Fixed,
    }

    public enum class TableBorderModel {
        Collapse,
        Separate,
    }

    public enum class TableBorderStyle {
        None,
        Hidden,
        Dotted,
        Dashed,
        Solid,
        Double,
    }

    @Immutable
    public sealed interface TableColumn {
        public data object Auto : TableColumn

        public data class Points(val value: Float) : TableColumn {
            init {
                require(value.isFinite() && value >= 0)
            }
        }

        /** A percentage of the assignable table width; indefinite percentages act as auto. */
        public data class Percent(val value: Float) : TableColumn {
            init {
                require(value.isFinite() && value >= 0)
            }
        }
    }

    @Immutable
    public data class TableBorder(
        val width: Float = 1f,
        val color: Color = Color.Black,
        val style: TableBorderStyle = TableBorderStyle.Solid,
    ) {
        init {
            require(width.isFinite() && width >= 0)
        }

        public companion object {
            public val None: TableBorder = TableBorder(0f, style = TableBorderStyle.None)
        }

        internal val effectiveWidth: Float
            get() =
                if (style == TableBorderStyle.None || style == TableBorderStyle.Hidden) 0f
                else width
    }

    @Immutable
    public data class TableCellBorders(
        val top: TableBorder = TableBorder.None,
        val end: TableBorder = TableBorder.None,
        val bottom: TableBorder = TableBorder.None,
        val start: TableBorder = TableBorder.None,
    ) {
        public constructor(all: TableBorder) : this(all, all, all, all)
    }

    /** Native Unicode line opportunities, or no optional line opportunities. */
    public enum class TextIntrinsicWrap {
        Normal,
        NoWrap,
        Anywhere,
    }

    /** Explicit discretionary hyphens only; dictionary hyphenation is not implemented. */
    public enum class TextIntrinsicHyphens {
        None,
        Manual,
    }

    public object Palette {
        public val red50: Color = paletteColor(0.971, 0.013, 17.38)
        public val red100: Color = paletteColor(0.936, 0.032, 17.717)
        public val red200: Color = paletteColor(0.885, 0.062, 18.334)
        public val red300: Color = paletteColor(0.808, 0.114, 19.571)
        public val red400: Color = paletteColor(0.704, 0.191, 22.216)
        public val red500: Color = paletteColor(0.637, 0.237, 25.331)
        public val red600: Color = paletteColor(0.577, 0.245, 27.325)
        public val red700: Color = paletteColor(0.505, 0.213, 27.518)
        public val red800: Color = paletteColor(0.444, 0.177, 26.899)
        public val red900: Color = paletteColor(0.396, 0.141, 25.723)
        public val red950: Color = paletteColor(0.258, 0.092, 26.042)
        public val orange50: Color = paletteColor(0.98, 0.016, 73.684)
        public val orange100: Color = paletteColor(0.954, 0.038, 75.164)
        public val orange200: Color = paletteColor(0.901, 0.076, 70.697)
        public val orange300: Color = paletteColor(0.837, 0.128, 66.29)
        public val orange400: Color = paletteColor(0.75, 0.183, 55.934)
        public val orange500: Color = paletteColor(0.705, 0.213, 47.604)
        public val orange600: Color = paletteColor(0.646, 0.222, 41.116)
        public val orange700: Color = paletteColor(0.553, 0.195, 38.402)
        public val orange800: Color = paletteColor(0.47, 0.157, 37.304)
        public val orange900: Color = paletteColor(0.408, 0.123, 38.172)
        public val orange950: Color = paletteColor(0.266, 0.079, 36.259)
        public val amber50: Color = paletteColor(0.987, 0.022, 95.277)
        public val amber100: Color = paletteColor(0.962, 0.059, 95.617)
        public val amber200: Color = paletteColor(0.924, 0.12, 95.746)
        public val amber300: Color = paletteColor(0.879, 0.169, 91.605)
        public val amber400: Color = paletteColor(0.828, 0.189, 84.429)
        public val amber500: Color = paletteColor(0.769, 0.188, 70.08)
        public val amber600: Color = paletteColor(0.666, 0.179, 58.318)
        public val amber700: Color = paletteColor(0.555, 0.163, 48.998)
        public val amber800: Color = paletteColor(0.473, 0.137, 46.201)
        public val amber900: Color = paletteColor(0.414, 0.112, 45.904)
        public val amber950: Color = paletteColor(0.279, 0.077, 45.635)
        public val yellow50: Color = paletteColor(0.987, 0.026, 102.212)
        public val yellow100: Color = paletteColor(0.973, 0.071, 103.193)
        public val yellow200: Color = paletteColor(0.945, 0.129, 101.54)
        public val yellow300: Color = paletteColor(0.905, 0.182, 98.111)
        public val yellow400: Color = paletteColor(0.852, 0.199, 91.936)
        public val yellow500: Color = paletteColor(0.795, 0.184, 86.047)
        public val yellow600: Color = paletteColor(0.681, 0.162, 75.834)
        public val yellow700: Color = paletteColor(0.554, 0.135, 66.442)
        public val yellow800: Color = paletteColor(0.476, 0.114, 61.907)
        public val yellow900: Color = paletteColor(0.421, 0.095, 57.708)
        public val yellow950: Color = paletteColor(0.286, 0.066, 53.813)
        public val lime50: Color = paletteColor(0.986, 0.031, 120.757)
        public val lime100: Color = paletteColor(0.967, 0.067, 122.328)
        public val lime200: Color = paletteColor(0.938, 0.127, 124.321)
        public val lime300: Color = paletteColor(0.897, 0.196, 126.665)
        public val lime400: Color = paletteColor(0.841, 0.238, 128.85)
        public val lime500: Color = paletteColor(0.768, 0.233, 130.85)
        public val lime600: Color = paletteColor(0.648, 0.2, 131.684)
        public val lime700: Color = paletteColor(0.532, 0.157, 131.589)
        public val lime800: Color = paletteColor(0.453, 0.124, 130.933)
        public val lime900: Color = paletteColor(0.405, 0.101, 131.063)
        public val lime950: Color = paletteColor(0.274, 0.072, 132.109)
        public val green50: Color = paletteColor(0.982, 0.018, 155.826)
        public val green100: Color = paletteColor(0.962, 0.044, 156.743)
        public val green200: Color = paletteColor(0.925, 0.084, 155.995)
        public val green300: Color = paletteColor(0.871, 0.15, 154.449)
        public val green400: Color = paletteColor(0.792, 0.209, 151.711)
        public val green500: Color = paletteColor(0.723, 0.219, 149.579)
        public val green600: Color = paletteColor(0.627, 0.194, 149.214)
        public val green700: Color = paletteColor(0.527, 0.154, 150.069)
        public val green800: Color = paletteColor(0.448, 0.119, 151.328)
        public val green900: Color = paletteColor(0.393, 0.095, 152.535)
        public val green950: Color = paletteColor(0.266, 0.065, 152.934)
        public val emerald50: Color = paletteColor(0.979, 0.021, 166.113)
        public val emerald100: Color = paletteColor(0.95, 0.052, 163.051)
        public val emerald200: Color = paletteColor(0.905, 0.093, 164.15)
        public val emerald300: Color = paletteColor(0.845, 0.143, 164.978)
        public val emerald400: Color = paletteColor(0.765, 0.177, 163.223)
        public val emerald500: Color = paletteColor(0.696, 0.17, 162.48)
        public val emerald600: Color = paletteColor(0.596, 0.145, 163.225)
        public val emerald700: Color = paletteColor(0.508, 0.118, 165.612)
        public val emerald800: Color = paletteColor(0.432, 0.095, 166.913)
        public val emerald900: Color = paletteColor(0.378, 0.077, 168.94)
        public val emerald950: Color = paletteColor(0.262, 0.051, 172.552)
        public val teal50: Color = paletteColor(0.984, 0.014, 180.72)
        public val teal100: Color = paletteColor(0.953, 0.051, 180.801)
        public val teal200: Color = paletteColor(0.91, 0.096, 180.426)
        public val teal300: Color = paletteColor(0.855, 0.138, 181.071)
        public val teal400: Color = paletteColor(0.777, 0.152, 181.912)
        public val teal500: Color = paletteColor(0.704, 0.14, 182.503)
        public val teal600: Color = paletteColor(0.6, 0.118, 184.704)
        public val teal700: Color = paletteColor(0.511, 0.096, 186.391)
        public val teal800: Color = paletteColor(0.437, 0.078, 188.216)
        public val teal900: Color = paletteColor(0.386, 0.063, 188.416)
        public val teal950: Color = paletteColor(0.277, 0.046, 192.524)
        public val cyan50: Color = paletteColor(0.984, 0.019, 200.873)
        public val cyan100: Color = paletteColor(0.956, 0.045, 203.388)
        public val cyan200: Color = paletteColor(0.917, 0.08, 205.041)
        public val cyan300: Color = paletteColor(0.865, 0.127, 207.078)
        public val cyan400: Color = paletteColor(0.789, 0.154, 211.53)
        public val cyan500: Color = paletteColor(0.715, 0.143, 215.221)
        public val cyan600: Color = paletteColor(0.609, 0.126, 221.723)
        public val cyan700: Color = paletteColor(0.52, 0.105, 223.128)
        public val cyan800: Color = paletteColor(0.45, 0.085, 224.283)
        public val cyan900: Color = paletteColor(0.398, 0.07, 227.392)
        public val cyan950: Color = paletteColor(0.302, 0.056, 229.695)
        public val sky50: Color = paletteColor(0.977, 0.013, 236.62)
        public val sky100: Color = paletteColor(0.951, 0.026, 236.824)
        public val sky200: Color = paletteColor(0.901, 0.058, 230.902)
        public val sky300: Color = paletteColor(0.828, 0.111, 230.318)
        public val sky400: Color = paletteColor(0.746, 0.16, 232.661)
        public val sky500: Color = paletteColor(0.685, 0.169, 237.323)
        public val sky600: Color = paletteColor(0.588, 0.158, 241.966)
        public val sky700: Color = paletteColor(0.5, 0.134, 242.749)
        public val sky800: Color = paletteColor(0.443, 0.11, 240.79)
        public val sky900: Color = paletteColor(0.391, 0.09, 240.876)
        public val sky950: Color = paletteColor(0.293, 0.066, 243.157)
        public val blue50: Color = paletteColor(0.97, 0.014, 254.604)
        public val blue100: Color = paletteColor(0.932, 0.032, 255.585)
        public val blue200: Color = paletteColor(0.882, 0.059, 254.128)
        public val blue300: Color = paletteColor(0.809, 0.105, 251.813)
        public val blue400: Color = paletteColor(0.707, 0.165, 254.624)
        public val blue500: Color = paletteColor(0.623, 0.214, 259.815)
        public val blue600: Color = paletteColor(0.546, 0.245, 262.881)
        public val blue700: Color = paletteColor(0.488, 0.243, 264.376)
        public val blue800: Color = paletteColor(0.424, 0.199, 265.638)
        public val blue900: Color = paletteColor(0.379, 0.146, 265.522)
        public val blue950: Color = paletteColor(0.282, 0.091, 267.935)
        public val indigo50: Color = paletteColor(0.962, 0.018, 272.314)
        public val indigo100: Color = paletteColor(0.93, 0.034, 272.788)
        public val indigo200: Color = paletteColor(0.87, 0.065, 274.039)
        public val indigo300: Color = paletteColor(0.785, 0.115, 274.713)
        public val indigo400: Color = paletteColor(0.673, 0.182, 276.935)
        public val indigo500: Color = paletteColor(0.585, 0.233, 277.117)
        public val indigo600: Color = paletteColor(0.511, 0.262, 276.966)
        public val indigo700: Color = paletteColor(0.457, 0.24, 277.023)
        public val indigo800: Color = paletteColor(0.398, 0.195, 277.366)
        public val indigo900: Color = paletteColor(0.359, 0.144, 278.697)
        public val indigo950: Color = paletteColor(0.257, 0.09, 281.288)
        public val violet50: Color = paletteColor(0.969, 0.016, 293.756)
        public val violet100: Color = paletteColor(0.943, 0.029, 294.588)
        public val violet200: Color = paletteColor(0.894, 0.057, 293.283)
        public val violet300: Color = paletteColor(0.811, 0.111, 293.571)
        public val violet400: Color = paletteColor(0.702, 0.183, 293.541)
        public val violet500: Color = paletteColor(0.606, 0.25, 292.717)
        public val violet600: Color = paletteColor(0.541, 0.281, 293.009)
        public val violet700: Color = paletteColor(0.491, 0.27, 292.581)
        public val violet800: Color = paletteColor(0.432, 0.232, 292.759)
        public val violet900: Color = paletteColor(0.38, 0.189, 293.745)
        public val violet950: Color = paletteColor(0.283, 0.141, 291.089)
        public val purple50: Color = paletteColor(0.977, 0.014, 308.299)
        public val purple100: Color = paletteColor(0.946, 0.033, 307.174)
        public val purple200: Color = paletteColor(0.902, 0.063, 306.703)
        public val purple300: Color = paletteColor(0.827, 0.119, 306.383)
        public val purple400: Color = paletteColor(0.714, 0.203, 305.504)
        public val purple500: Color = paletteColor(0.627, 0.265, 303.9)
        public val purple600: Color = paletteColor(0.558, 0.288, 302.321)
        public val purple700: Color = paletteColor(0.496, 0.265, 301.924)
        public val purple800: Color = paletteColor(0.438, 0.218, 303.724)
        public val purple900: Color = paletteColor(0.381, 0.176, 304.987)
        public val purple950: Color = paletteColor(0.291, 0.149, 302.717)
        public val fuchsia50: Color = paletteColor(0.977, 0.017, 320.058)
        public val fuchsia100: Color = paletteColor(0.952, 0.037, 318.852)
        public val fuchsia200: Color = paletteColor(0.903, 0.076, 319.62)
        public val fuchsia300: Color = paletteColor(0.833, 0.145, 321.434)
        public val fuchsia400: Color = paletteColor(0.74, 0.238, 322.16)
        public val fuchsia500: Color = paletteColor(0.667, 0.295, 322.15)
        public val fuchsia600: Color = paletteColor(0.591, 0.293, 322.896)
        public val fuchsia700: Color = paletteColor(0.518, 0.253, 323.949)
        public val fuchsia800: Color = paletteColor(0.452, 0.211, 324.591)
        public val fuchsia900: Color = paletteColor(0.401, 0.17, 325.612)
        public val fuchsia950: Color = paletteColor(0.293, 0.136, 325.661)
        public val pink50: Color = paletteColor(0.971, 0.014, 343.198)
        public val pink100: Color = paletteColor(0.948, 0.028, 342.258)
        public val pink200: Color = paletteColor(0.899, 0.061, 343.231)
        public val pink300: Color = paletteColor(0.823, 0.12, 346.018)
        public val pink400: Color = paletteColor(0.718, 0.202, 349.761)
        public val pink500: Color = paletteColor(0.656, 0.241, 354.308)
        public val pink600: Color = paletteColor(0.592, 0.249, 0.584)
        public val pink700: Color = paletteColor(0.525, 0.223, 3.958)
        public val pink800: Color = paletteColor(0.459, 0.187, 3.815)
        public val pink900: Color = paletteColor(0.408, 0.153, 2.432)
        public val pink950: Color = paletteColor(0.284, 0.109, 3.907)
        public val rose50: Color = paletteColor(0.969, 0.015, 12.422)
        public val rose100: Color = paletteColor(0.941, 0.03, 12.58)
        public val rose200: Color = paletteColor(0.892, 0.058, 10.001)
        public val rose300: Color = paletteColor(0.81, 0.117, 11.638)
        public val rose400: Color = paletteColor(0.712, 0.194, 13.428)
        public val rose500: Color = paletteColor(0.645, 0.246, 16.439)
        public val rose600: Color = paletteColor(0.586, 0.253, 17.585)
        public val rose700: Color = paletteColor(0.514, 0.222, 16.935)
        public val rose800: Color = paletteColor(0.455, 0.188, 13.697)
        public val rose900: Color = paletteColor(0.41, 0.159, 10.272)
        public val rose950: Color = paletteColor(0.271, 0.105, 12.094)
        public val slate50: Color = paletteColor(0.984, 0.003, 247.858)
        public val slate100: Color = paletteColor(0.968, 0.007, 247.896)
        public val slate200: Color = paletteColor(0.929, 0.013, 255.508)
        public val slate300: Color = paletteColor(0.869, 0.022, 252.894)
        public val slate400: Color = paletteColor(0.704, 0.04, 256.788)
        public val slate500: Color = paletteColor(0.554, 0.046, 257.417)
        public val slate600: Color = paletteColor(0.446, 0.043, 257.281)
        public val slate700: Color = paletteColor(0.372, 0.044, 257.287)
        public val slate800: Color = paletteColor(0.279, 0.041, 260.031)
        public val slate900: Color = paletteColor(0.208, 0.042, 265.755)
        public val slate950: Color = paletteColor(0.129, 0.042, 264.695)
        public val gray50: Color = paletteColor(0.985, 0.002, 247.839)
        public val gray100: Color = paletteColor(0.967, 0.003, 264.542)
        public val gray200: Color = paletteColor(0.928, 0.006, 264.531)
        public val gray300: Color = paletteColor(0.872, 0.01, 258.338)
        public val gray400: Color = paletteColor(0.707, 0.022, 261.325)
        public val gray500: Color = paletteColor(0.551, 0.027, 264.364)
        public val gray600: Color = paletteColor(0.446, 0.03, 256.802)
        public val gray700: Color = paletteColor(0.373, 0.034, 259.733)
        public val gray800: Color = paletteColor(0.278, 0.033, 256.848)
        public val gray900: Color = paletteColor(0.21, 0.034, 264.665)
        public val gray950: Color = paletteColor(0.13, 0.028, 261.692)
        public val zinc50: Color = paletteColor(0.985, 0.0, 0.0)
        public val zinc100: Color = paletteColor(0.967, 0.001, 286.375)
        public val zinc200: Color = paletteColor(0.92, 0.004, 286.32)
        public val zinc300: Color = paletteColor(0.871, 0.006, 286.286)
        public val zinc400: Color = paletteColor(0.705, 0.015, 286.067)
        public val zinc500: Color = paletteColor(0.552, 0.016, 285.938)
        public val zinc600: Color = paletteColor(0.442, 0.017, 285.786)
        public val zinc700: Color = paletteColor(0.37, 0.013, 285.805)
        public val zinc800: Color = paletteColor(0.274, 0.006, 286.033)
        public val zinc900: Color = paletteColor(0.21, 0.006, 285.885)
        public val zinc950: Color = paletteColor(0.141, 0.005, 285.823)
        public val neutral50: Color = paletteColor(0.985, 0.0, 0.0)
        public val neutral100: Color = paletteColor(0.97, 0.0, 0.0)
        public val neutral200: Color = paletteColor(0.922, 0.0, 0.0)
        public val neutral300: Color = paletteColor(0.87, 0.0, 0.0)
        public val neutral400: Color = paletteColor(0.708, 0.0, 0.0)
        public val neutral500: Color = paletteColor(0.556, 0.0, 0.0)
        public val neutral600: Color = paletteColor(0.439, 0.0, 0.0)
        public val neutral700: Color = paletteColor(0.371, 0.0, 0.0)
        public val neutral800: Color = paletteColor(0.269, 0.0, 0.0)
        public val neutral900: Color = paletteColor(0.205, 0.0, 0.0)
        public val neutral950: Color = paletteColor(0.145, 0.0, 0.0)
        public val stone50: Color = paletteColor(0.985, 0.001, 106.423)
        public val stone100: Color = paletteColor(0.97, 0.001, 106.424)
        public val stone200: Color = paletteColor(0.923, 0.003, 48.717)
        public val stone300: Color = paletteColor(0.869, 0.005, 56.366)
        public val stone400: Color = paletteColor(0.709, 0.01, 56.259)
        public val stone500: Color = paletteColor(0.553, 0.013, 58.071)
        public val stone600: Color = paletteColor(0.444, 0.011, 73.639)
        public val stone700: Color = paletteColor(0.374, 0.01, 67.558)
        public val stone800: Color = paletteColor(0.268, 0.007, 34.298)
        public val stone900: Color = paletteColor(0.216, 0.006, 56.043)
        public val stone950: Color = paletteColor(0.147, 0.004, 49.25)
        public val mauve50: Color = paletteColor(0.985, 0.0, 0.0)
        public val mauve100: Color = paletteColor(0.96, 0.003, 325.6)
        public val mauve200: Color = paletteColor(0.922, 0.005, 325.62)
        public val mauve300: Color = paletteColor(0.865, 0.012, 325.68)
        public val mauve400: Color = paletteColor(0.711, 0.019, 323.02)
        public val mauve500: Color = paletteColor(0.542, 0.034, 322.5)
        public val mauve600: Color = paletteColor(0.435, 0.029, 321.78)
        public val mauve700: Color = paletteColor(0.364, 0.029, 323.89)
        public val mauve800: Color = paletteColor(0.263, 0.024, 320.12)
        public val mauve900: Color = paletteColor(0.212, 0.019, 322.12)
        public val mauve950: Color = paletteColor(0.145, 0.008, 326.0)
        public val olive50: Color = paletteColor(0.988, 0.003, 106.5)
        public val olive100: Color = paletteColor(0.966, 0.005, 106.5)
        public val olive200: Color = paletteColor(0.93, 0.007, 106.5)
        public val olive300: Color = paletteColor(0.88, 0.011, 106.6)
        public val olive400: Color = paletteColor(0.737, 0.021, 106.9)
        public val olive500: Color = paletteColor(0.58, 0.031, 107.3)
        public val olive600: Color = paletteColor(0.466, 0.025, 107.3)
        public val olive700: Color = paletteColor(0.394, 0.023, 107.4)
        public val olive800: Color = paletteColor(0.286, 0.016, 107.4)
        public val olive900: Color = paletteColor(0.228, 0.013, 107.4)
        public val olive950: Color = paletteColor(0.153, 0.006, 107.1)
        public val mist50: Color = paletteColor(0.987, 0.002, 197.1)
        public val mist100: Color = paletteColor(0.963, 0.002, 197.1)
        public val mist200: Color = paletteColor(0.925, 0.005, 214.3)
        public val mist300: Color = paletteColor(0.872, 0.007, 219.6)
        public val mist400: Color = paletteColor(0.723, 0.014, 214.4)
        public val mist500: Color = paletteColor(0.56, 0.021, 213.5)
        public val mist600: Color = paletteColor(0.45, 0.017, 213.2)
        public val mist700: Color = paletteColor(0.378, 0.015, 216.0)
        public val mist800: Color = paletteColor(0.275, 0.011, 216.9)
        public val mist900: Color = paletteColor(0.218, 0.008, 223.9)
        public val mist950: Color = paletteColor(0.148, 0.004, 228.8)
        public val taupe50: Color = paletteColor(0.986, 0.002, 67.8)
        public val taupe100: Color = paletteColor(0.96, 0.002, 17.2)
        public val taupe200: Color = paletteColor(0.922, 0.005, 34.3)
        public val taupe300: Color = paletteColor(0.868, 0.007, 39.5)
        public val taupe400: Color = paletteColor(0.714, 0.014, 41.2)
        public val taupe500: Color = paletteColor(0.547, 0.021, 43.1)
        public val taupe600: Color = paletteColor(0.438, 0.017, 39.3)
        public val taupe700: Color = paletteColor(0.367, 0.016, 35.7)
        public val taupe800: Color = paletteColor(0.268, 0.011, 36.5)
        public val taupe900: Color = paletteColor(0.214, 0.009, 43.1)
        public val taupe950: Color = paletteColor(0.147, 0.004, 49.3)
        public val black: Color = Color(0xFF000000)
        public val white: Color = Color(0xFFFFFFFF)
        public val transparent: Color = Color.Transparent
    }
}

private fun paletteColor(lightness: Double, chroma: Double, hue: Double): Color {
    val angle = hue * kotlin.math.PI / 180
    val a = chroma * kotlin.math.cos(angle)
    val b = chroma * kotlin.math.sin(angle)
    val x = Math.pow(lightness + .3963377774 * a + .2158037573 * b, 3.0)
    val y = Math.pow(lightness - .1055613458 * a - .0638541728 * b, 3.0)
    val z = Math.pow(lightness - .0894841775 * a - 1.2914855480 * b, 3.0)
    fun encoded(value: Double): Float {
        val magnitude = kotlin.math.abs(value)
        return (kotlin.math.sign(value) *
                if (magnitude <= .0031308) 12.92 * magnitude
                else 1.055 * Math.pow(magnitude, 1 / 2.4) - .055)
            .toFloat()
    }
    return Color(
        encoded(4.0767416621 * x - 3.3077115913 * y + .2309699292 * z),
        encoded(-1.2684380046 * x + 2.6097574011 * y - .3413193965 * z),
        encoded(-.0041960863 * x - .7034186147 * y + 1.7076147010 * z),
        colorSpace = androidx.compose.ui.graphics.colorspace.ColorSpaces.ExtendedSrgb,
    )
}
