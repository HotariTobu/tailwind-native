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
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt

object TW {
    /** Offsets and CSS text-shadow blur radius are in dp. */
    @Immutable
    data class TextShadow(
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
    data class DropShadowLayer(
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

    enum class DropShadow(val y: Float, val blur: Float, val opacity: Float) {
        None(0f, 0f, 0f),
        Xs(1f, 1f, .05f),
        Sm(1f, 2f, .15f),
        Md(3f, 3f, .12f),
        Lg(4f, 4f, .15f),
        Xl(9f, 7f, .1f),
        Xxl(25f, 25f, .15f),
    }

    enum class BackgroundAttachment {
        Scroll,
        Fixed,
    }

    @Immutable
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

    @Immutable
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
        Mono(androidx.compose.ui.text.font.FontFamily.Monospace),
    }

    /** Pass directly to the standard Image composable's contentScale parameter. */
    enum class ObjectFit : ContentScale {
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

    enum class Edge {
        Top,
        Bottom,
        Left,
        Right,
        Start,
        End,
    }

    @Immutable
    sealed interface BackgroundDimension {
        data object Auto : BackgroundDimension

        data class Points(val value: Float) : BackgroundDimension {
            init {
                require(value.isFinite() && value >= 0) {
                    "Background dimension must be finite and nonnegative"
                }
            }
        }

        data class Fraction(val value: Float) : BackgroundDimension {
            init {
                require(value.isFinite() && value >= 0) {
                    "Background dimension must be finite and nonnegative"
                }
            }
        }
    }

    @Immutable
    sealed interface BackgroundSize {
        data object Auto : BackgroundSize

        data object Contain : BackgroundSize

        data object Cover : BackgroundSize

        data class Dimensions(
            val width: BackgroundDimension = BackgroundDimension.Auto,
            val height: BackgroundDimension = BackgroundDimension.Auto,
        ) : BackgroundSize

        data class Points(val width: Float? = null, val height: Float? = null) : BackgroundSize {
            init {
                require(listOfNotNull(width, height).all { it.isFinite() && it >= 0 }) {
                    "Background image dimensions must be finite and nonnegative"
                }
            }
        }

        data class Fraction(val width: Float? = null, val height: Float? = null) : BackgroundSize {
            init {
                require(listOfNotNull(width, height).all { it.isFinite() && it >= 0 }) {
                    "Background image dimensions must be finite and nonnegative"
                }
            }
        }
    }

    enum class BackgroundAxisRepeat {
        Repeat,
        NoRepeat,
        Space,
        Round,
    }

    enum class BackgroundRepeat {
        Repeat,
        RepeatX,
        RepeatY,
        NoRepeat,
        Space,
        Round,
    }

    enum class Backface {
        Visible,
        Hidden,
    }

    enum class ScrollbarWidth {
        Auto,
        Thin,
        None,
    }

    enum class SnapAlign {
        Start,
        Center,
        End,
    }

    enum class SnapStrictness {
        Mandatory,
        Proximity,
    }

    enum class Resize {
        None,
        Both,
        X,
        Y,
        Inline,
        Block,
    }

    enum class Cursor {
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

    enum class AnimationFillMode {
        None,
        Forwards,
        Backwards,
        Both;

        internal val fillsBefore
            get() = this == Backwards || this == Both

        internal val fillsAfter
            get() = this == Forwards || this == Both
    }

    enum class AnimationDirection {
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
    data class Keyframe(val value: Float, val time: Int, val ease: Ease = Ease.InOut) {
        init {
            require(value.isFinite() && time >= 0) {
                "Keyframe values must be finite and times nonnegative"
            }
        }
    }

    enum class LineStyle {
        Solid,
        Dashed,
        Dotted,
        Double,
        None,
    }

    enum class GradientInterpolation {
        Oklab,
        Srgb,
        LinearRgb,
    }

    enum class RadialShape {
        Ellipse,
        Circle,
    }

    enum class MaskMode {
        Alpha,
        Luminance,
    }

    enum class MaskComposite {
        Add,
        Subtract,
        Intersect,
        Exclude,
    }

    /** Flexible tracks use a zero minimum, matching Tailwind numbered grid tracks. */
    @Immutable
    sealed interface GridMinimum {
        data class Points(val value: Float) : GridMinimum {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid track values must be finite and nonnegative"
                }
            }
        }

        data class Percent(val value: Float) : GridMinimum {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid percentages must be finite and nonnegative"
                }
            }
        }

        data object Auto : GridMinimum

        data object MinContent : GridMinimum

        data object MaxContent : GridMinimum
    }

    @Immutable
    sealed interface GridMaximum {
        data class Points(val value: Float) : GridMaximum

        data class Percent(val value: Float) : GridMaximum {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid percentages must be finite and nonnegative"
                }
            }
        }

        data class Fr(val value: Float) : GridMaximum

        data object Auto : GridMaximum

        data object MinContent : GridMaximum

        data object MaxContent : GridMaximum
    }

    @Immutable
    sealed interface GridTrack {
        data object MinContent : GridTrack

        /** Content-sized track capped in dp, without reducing its automatic minimum. */
        data class FitContent(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid track values must be finite and nonnegative"
                }
            }
        }

        /** Content-sized track capped by a percentage of the container axis before gaps. */
        data class FitContentPercent(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid percentages must be finite and nonnegative"
                }
            }
        }

        data object MaxContent : GridTrack

        data object Auto : GridTrack

        /** Percentage of the container axis before gaps; 100 means the full axis. */
        data class Percent(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid percentages must be finite and nonnegative"
                }
            }
        }

        data class Points(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid track values must be finite and nonnegative"
                }
            }
        }

        data class MinMax(val minimum: GridMinimum, val maximum: GridMaximum) : GridTrack {
            constructor(
                minimum: Float,
                maximum: GridMaximum,
            ) : this(GridMinimum.Points(minimum), maximum)

            constructor(
                minimum: Float,
                fr: Float,
            ) : this(GridMinimum.Points(minimum), GridMaximum.Fr(fr))

            constructor(minimum: GridMinimum, fr: Float) : this(minimum, GridMaximum.Fr(fr))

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

        data class Fr(val value: Float) : GridTrack {
            init {
                require(value.isFinite() && value >= 0) {
                    "Grid track values must be finite and nonnegative"
                }
            }
        }
    }

    @Immutable
    data class ThemeColor(val name: String, val fallback: Color, val opacityPercent: Float = 100f) {
        init {
            require(opacityPercent.isFinite() && opacityPercent in 0f..100f) {
                "Opacity must be between zero and one hundred"
            }
        }

        fun opacityPercent(value: Float) = copy(opacityPercent = value)
    }

    @Immutable
    data class ThemeBreakpoint(val name: String, val fallback: Float) {
        init {
            require(fallback.isFinite() && fallback >= 0) {
                "Breakpoint must be finite and nonnegative"
            }
        }
    }

    @Immutable
    data class ThemeContainer(val name: String, val fallback: Float) {
        init {
            require(fallback.isFinite() && fallback >= 0) {
                "Container threshold must be finite and nonnegative"
            }
        }
    }

    @Immutable
    data class ThemeLength(val name: String, val fallback: Float) {
        init {
            require(fallback.isFinite() && fallback >= 0) {
                "Length must be finite and nonnegative"
            }
        }
    }

    @Immutable
    data class Theme(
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

        fun color(token: ThemeColor): Color {
            val resolved = colors[token.name] ?: token.fallback
            return resolved.copy(alpha = resolved.alpha * token.opacityPercent / 100)
        }

        fun length(token: ThemeLength): Float = lengths[token.name] ?: token.fallback

        fun container(token: ThemeContainer): Float = containers[token.name] ?: token.fallback

        fun breakpoint(token: ThemeBreakpoint): Float = breakpoints[token.name] ?: token.fallback
    }

    @Immutable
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

    @Immutable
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
        Portrait,
        Landscape;

        fun matches(width: Float, height: Float): Boolean {
            require(width.isFinite() && height.isFinite() && width >= 0 && height >= 0) {
                "Size must be finite and nonnegative"
            }
            return if (this == Portrait) height >= width else width > height
        }
    }

    enum class GridFlow {
        Row,
        Column,
        RowDense,
        ColumnDense,
    }

    enum class FlexDirection {
        Row,
        RowReverse,
        Column,
        ColumnReverse,
    }

    enum class FlexWrap {
        NoWrap,
        Wrap,
        WrapReverse,
    }

    enum class Justify {
        Start,
        End,
        Center,
        Between,
        Around,
        Evenly,
        Stretch,
    }

    enum class Align {
        Start,
        End,
        Center,
        Stretch,
        Baseline,
    }

    enum class AlignContent {
        Start,
        End,
        Center,
        Stretch,
        Between,
        Around,
        Evenly,
    }

    @Immutable
    sealed interface FlexBasis {
        data object Auto : FlexBasis

        data class Spacing(val value: Double) : FlexBasis {
            init {
                spacing(value)
            }
        }

        data class Fraction(val value: Double) : FlexBasis {
            init {
                require(value.isFinite() && value >= 0)
            }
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

    @Immutable
    class Radius(points: Number) {
        val points: Float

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

        val native
            get() = points.sp

        val lineHeight: Int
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

        val native
            get() = FontWeight(points)
    }

    enum class Tracking(val em: Float) {
        Tighter(-0.05f),
        Tight(-0.025f),
        Normal(0f),
        Wide(0.025f),
        Wider(0.05f),
        Widest(0.1f),
    }

    enum class Leading(val em: Float) {
        None(1f),
        Tight(1.25f),
        Snug(1.375f),
        Normal(1.5f),
        Relaxed(1.625f),
        Loose(2f),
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
        X7l(1280),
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
        Xxxl(64),
    }

    @Immutable
    data class ShadowLayer(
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

    enum class InsetShadow(val layers: List<ShadowLayer>) {
        None(emptyList()),
        Xxs(listOf(ShadowLayer(0f, 1f, 0f, 0f, .05f))),
        Xs(listOf(ShadowLayer(0f, 1f, 1f, 0f, .05f))),
        Sm(listOf(ShadowLayer(0f, 2f, 4f, 0f, .05f))),
    }

    enum class Shadow(val layers: List<ShadowLayer>) {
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
    enum class BackgroundBox {
        Border,
        Padding,
        Content,
    }

    /** The nine CSS font-width classes, as percentages of the normal design width. */
    enum class FontStretch(val percent: Float) {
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

    class MaskLayer(
        val composite: MaskComposite = MaskComposite.Add,
        val mode: MaskMode = MaskMode.Alpha,
        internal val draw: DrawScope.() -> Unit,
    ) {
        constructor(
            shape: Shape,
            composite: MaskComposite = MaskComposite.Add,
        ) : this(
            composite,
            MaskMode.Alpha,
            {
                drawOutline(shape.createOutline(size, layoutDirection, this), Color.White)
            },
        )

        constructor(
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

        constructor(
            brush: Brush,
            composite: MaskComposite = MaskComposite.Add,
            mode: MaskMode = MaskMode.Alpha,
        ) : this(composite, mode, { drawRect(brush) })
    }

    /** Physical alignment for the standard Image composable's alignment parameter. */
    @Immutable
    @ConsistentCopyVisibility
    data class ObjectPosition
    private constructor(
        val x: Float,
        val y: Float,
        internal val offsetXPx: Float,
        internal val offsetYPx: Float,
    ) : Alignment {
        constructor(x: Float = .5f, y: Float = .5f) : this(x, y, 0f, 0f)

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

        companion object {
            val TopLeft = ObjectPosition(0f, 0f)
            val Top = ObjectPosition(.5f, 0f)
            val TopRight = ObjectPosition(1f, 0f)
            val Left = ObjectPosition(0f, .5f)
            val Center = ObjectPosition()
            val Right = ObjectPosition(1f, .5f)
            val BottomLeft = ObjectPosition(0f, 1f)
            val Bottom = ObjectPosition(.5f, 1f)
            val BottomRight = ObjectPosition(1f, 1f)
        }
    }

    /** Scroll chaining and edge feedback for a standard native scrolling container. */
    enum class OverscrollBehavior {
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
    enum class TouchAction(internal val horizontal: Boolean, internal val vertical: Boolean) {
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
    enum class BoxSizing {
        Border,
        Content,
    }

    enum class FloatSide {
        None,
        Left,
        Right,
        Start,
        End,
    }

    enum class ClearSide {
        None,
        Left,
        Right,
        Both,
        Start,
        End,
    }

    /** Flow is across atomic native children; a paragraph inside a child is not fragmented. */
    enum class ColumnFill {
        Auto,
        Balance,
    }

    /**
     * Whether a native editor retains its default preference or sizes from its displayed content.
     */
    enum class FieldSizing {
        Fixed,
        Content,
    }

    /** Emergency wrapping and intrinsic sizing are separate parts of this policy. */
    enum class OverflowWrap {
        Normal,
        BreakWord,
        Anywhere,
    }

    /**
     * CSS paragraph fragmentation constraints. Overlarge paragraphs relax keep first, then line
     * minima when no legal break can make progress in an empty column.
     */
    @Immutable
    data class ParagraphFragmentation(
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
    data class ParagraphFragmentationRange(
        val start: Int,
        val end: Int,
        val policy: ParagraphFragmentation,
    ) {
        init {
            require(start >= 0 && end >= start)
        }
    }

    /** Whitespace modes supported by the explicit read-only native paragraph factory. */
    enum class ParagraphWhitespace {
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

    /** The CSS table-layout algorithms. Fixed needs an explicit table width. */
    enum class TableLayoutMode {
        Auto,
        Fixed,
    }

    enum class TableBorderModel {
        Collapse,
        Separate,
    }

    enum class TableBorderStyle {
        None,
        Hidden,
        Dotted,
        Dashed,
        Solid,
        Double,
    }

    @Immutable
    sealed interface TableColumn {
        data object Auto : TableColumn

        data class Points(val value: Float) : TableColumn {
            init {
                require(value.isFinite() && value >= 0)
            }
        }

        /** A percentage of the assignable table width; indefinite percentages act as auto. */
        data class Percent(val value: Float) : TableColumn {
            init {
                require(value.isFinite() && value >= 0)
            }
        }
    }

    @Immutable
    data class TableBorder(
        val width: Float = 1f,
        val color: Color = Color.Black,
        val style: TableBorderStyle = TableBorderStyle.Solid,
    ) {
        init {
            require(width.isFinite() && width >= 0)
        }

        companion object {
            val None = TableBorder(0f, style = TableBorderStyle.None)
        }

        internal val effectiveWidth: Float
            get() =
                if (style == TableBorderStyle.None || style == TableBorderStyle.Hidden) 0f
                else width
    }

    @Immutable
    data class TableCellBorders(
        val top: TableBorder = TableBorder.None,
        val end: TableBorder = TableBorder.None,
        val bottom: TableBorder = TableBorder.None,
        val start: TableBorder = TableBorder.None,
    ) {
        constructor(all: TableBorder) : this(all, all, all, all)
    }

    /** Native Unicode line opportunities, or no optional line opportunities. */
    enum class TextIntrinsicWrap {
        Normal,
        NoWrap,
        Anywhere,
    }

    /** Explicit discretionary hyphens only; dictionary hyphenation is not implemented. */
    enum class TextIntrinsicHyphens {
        None,
        Manual,
    }

    object Palette {
        val red50 = paletteColor(0.971, 0.013, 17.38)
        val red100 = paletteColor(0.936, 0.032, 17.717)
        val red200 = paletteColor(0.885, 0.062, 18.334)
        val red300 = paletteColor(0.808, 0.114, 19.571)
        val red400 = paletteColor(0.704, 0.191, 22.216)
        val red500 = paletteColor(0.637, 0.237, 25.331)
        val red600 = paletteColor(0.577, 0.245, 27.325)
        val red700 = paletteColor(0.505, 0.213, 27.518)
        val red800 = paletteColor(0.444, 0.177, 26.899)
        val red900 = paletteColor(0.396, 0.141, 25.723)
        val red950 = paletteColor(0.258, 0.092, 26.042)
        val orange50 = paletteColor(0.98, 0.016, 73.684)
        val orange100 = paletteColor(0.954, 0.038, 75.164)
        val orange200 = paletteColor(0.901, 0.076, 70.697)
        val orange300 = paletteColor(0.837, 0.128, 66.29)
        val orange400 = paletteColor(0.75, 0.183, 55.934)
        val orange500 = paletteColor(0.705, 0.213, 47.604)
        val orange600 = paletteColor(0.646, 0.222, 41.116)
        val orange700 = paletteColor(0.553, 0.195, 38.402)
        val orange800 = paletteColor(0.47, 0.157, 37.304)
        val orange900 = paletteColor(0.408, 0.123, 38.172)
        val orange950 = paletteColor(0.266, 0.079, 36.259)
        val amber50 = paletteColor(0.987, 0.022, 95.277)
        val amber100 = paletteColor(0.962, 0.059, 95.617)
        val amber200 = paletteColor(0.924, 0.12, 95.746)
        val amber300 = paletteColor(0.879, 0.169, 91.605)
        val amber400 = paletteColor(0.828, 0.189, 84.429)
        val amber500 = paletteColor(0.769, 0.188, 70.08)
        val amber600 = paletteColor(0.666, 0.179, 58.318)
        val amber700 = paletteColor(0.555, 0.163, 48.998)
        val amber800 = paletteColor(0.473, 0.137, 46.201)
        val amber900 = paletteColor(0.414, 0.112, 45.904)
        val amber950 = paletteColor(0.279, 0.077, 45.635)
        val yellow50 = paletteColor(0.987, 0.026, 102.212)
        val yellow100 = paletteColor(0.973, 0.071, 103.193)
        val yellow200 = paletteColor(0.945, 0.129, 101.54)
        val yellow300 = paletteColor(0.905, 0.182, 98.111)
        val yellow400 = paletteColor(0.852, 0.199, 91.936)
        val yellow500 = paletteColor(0.795, 0.184, 86.047)
        val yellow600 = paletteColor(0.681, 0.162, 75.834)
        val yellow700 = paletteColor(0.554, 0.135, 66.442)
        val yellow800 = paletteColor(0.476, 0.114, 61.907)
        val yellow900 = paletteColor(0.421, 0.095, 57.708)
        val yellow950 = paletteColor(0.286, 0.066, 53.813)
        val lime50 = paletteColor(0.986, 0.031, 120.757)
        val lime100 = paletteColor(0.967, 0.067, 122.328)
        val lime200 = paletteColor(0.938, 0.127, 124.321)
        val lime300 = paletteColor(0.897, 0.196, 126.665)
        val lime400 = paletteColor(0.841, 0.238, 128.85)
        val lime500 = paletteColor(0.768, 0.233, 130.85)
        val lime600 = paletteColor(0.648, 0.2, 131.684)
        val lime700 = paletteColor(0.532, 0.157, 131.589)
        val lime800 = paletteColor(0.453, 0.124, 130.933)
        val lime900 = paletteColor(0.405, 0.101, 131.063)
        val lime950 = paletteColor(0.274, 0.072, 132.109)
        val green50 = paletteColor(0.982, 0.018, 155.826)
        val green100 = paletteColor(0.962, 0.044, 156.743)
        val green200 = paletteColor(0.925, 0.084, 155.995)
        val green300 = paletteColor(0.871, 0.15, 154.449)
        val green400 = paletteColor(0.792, 0.209, 151.711)
        val green500 = paletteColor(0.723, 0.219, 149.579)
        val green600 = paletteColor(0.627, 0.194, 149.214)
        val green700 = paletteColor(0.527, 0.154, 150.069)
        val green800 = paletteColor(0.448, 0.119, 151.328)
        val green900 = paletteColor(0.393, 0.095, 152.535)
        val green950 = paletteColor(0.266, 0.065, 152.934)
        val emerald50 = paletteColor(0.979, 0.021, 166.113)
        val emerald100 = paletteColor(0.95, 0.052, 163.051)
        val emerald200 = paletteColor(0.905, 0.093, 164.15)
        val emerald300 = paletteColor(0.845, 0.143, 164.978)
        val emerald400 = paletteColor(0.765, 0.177, 163.223)
        val emerald500 = paletteColor(0.696, 0.17, 162.48)
        val emerald600 = paletteColor(0.596, 0.145, 163.225)
        val emerald700 = paletteColor(0.508, 0.118, 165.612)
        val emerald800 = paletteColor(0.432, 0.095, 166.913)
        val emerald900 = paletteColor(0.378, 0.077, 168.94)
        val emerald950 = paletteColor(0.262, 0.051, 172.552)
        val teal50 = paletteColor(0.984, 0.014, 180.72)
        val teal100 = paletteColor(0.953, 0.051, 180.801)
        val teal200 = paletteColor(0.91, 0.096, 180.426)
        val teal300 = paletteColor(0.855, 0.138, 181.071)
        val teal400 = paletteColor(0.777, 0.152, 181.912)
        val teal500 = paletteColor(0.704, 0.14, 182.503)
        val teal600 = paletteColor(0.6, 0.118, 184.704)
        val teal700 = paletteColor(0.511, 0.096, 186.391)
        val teal800 = paletteColor(0.437, 0.078, 188.216)
        val teal900 = paletteColor(0.386, 0.063, 188.416)
        val teal950 = paletteColor(0.277, 0.046, 192.524)
        val cyan50 = paletteColor(0.984, 0.019, 200.873)
        val cyan100 = paletteColor(0.956, 0.045, 203.388)
        val cyan200 = paletteColor(0.917, 0.08, 205.041)
        val cyan300 = paletteColor(0.865, 0.127, 207.078)
        val cyan400 = paletteColor(0.789, 0.154, 211.53)
        val cyan500 = paletteColor(0.715, 0.143, 215.221)
        val cyan600 = paletteColor(0.609, 0.126, 221.723)
        val cyan700 = paletteColor(0.52, 0.105, 223.128)
        val cyan800 = paletteColor(0.45, 0.085, 224.283)
        val cyan900 = paletteColor(0.398, 0.07, 227.392)
        val cyan950 = paletteColor(0.302, 0.056, 229.695)
        val sky50 = paletteColor(0.977, 0.013, 236.62)
        val sky100 = paletteColor(0.951, 0.026, 236.824)
        val sky200 = paletteColor(0.901, 0.058, 230.902)
        val sky300 = paletteColor(0.828, 0.111, 230.318)
        val sky400 = paletteColor(0.746, 0.16, 232.661)
        val sky500 = paletteColor(0.685, 0.169, 237.323)
        val sky600 = paletteColor(0.588, 0.158, 241.966)
        val sky700 = paletteColor(0.5, 0.134, 242.749)
        val sky800 = paletteColor(0.443, 0.11, 240.79)
        val sky900 = paletteColor(0.391, 0.09, 240.876)
        val sky950 = paletteColor(0.293, 0.066, 243.157)
        val blue50 = paletteColor(0.97, 0.014, 254.604)
        val blue100 = paletteColor(0.932, 0.032, 255.585)
        val blue200 = paletteColor(0.882, 0.059, 254.128)
        val blue300 = paletteColor(0.809, 0.105, 251.813)
        val blue400 = paletteColor(0.707, 0.165, 254.624)
        val blue500 = paletteColor(0.623, 0.214, 259.815)
        val blue600 = paletteColor(0.546, 0.245, 262.881)
        val blue700 = paletteColor(0.488, 0.243, 264.376)
        val blue800 = paletteColor(0.424, 0.199, 265.638)
        val blue900 = paletteColor(0.379, 0.146, 265.522)
        val blue950 = paletteColor(0.282, 0.091, 267.935)
        val indigo50 = paletteColor(0.962, 0.018, 272.314)
        val indigo100 = paletteColor(0.93, 0.034, 272.788)
        val indigo200 = paletteColor(0.87, 0.065, 274.039)
        val indigo300 = paletteColor(0.785, 0.115, 274.713)
        val indigo400 = paletteColor(0.673, 0.182, 276.935)
        val indigo500 = paletteColor(0.585, 0.233, 277.117)
        val indigo600 = paletteColor(0.511, 0.262, 276.966)
        val indigo700 = paletteColor(0.457, 0.24, 277.023)
        val indigo800 = paletteColor(0.398, 0.195, 277.366)
        val indigo900 = paletteColor(0.359, 0.144, 278.697)
        val indigo950 = paletteColor(0.257, 0.09, 281.288)
        val violet50 = paletteColor(0.969, 0.016, 293.756)
        val violet100 = paletteColor(0.943, 0.029, 294.588)
        val violet200 = paletteColor(0.894, 0.057, 293.283)
        val violet300 = paletteColor(0.811, 0.111, 293.571)
        val violet400 = paletteColor(0.702, 0.183, 293.541)
        val violet500 = paletteColor(0.606, 0.25, 292.717)
        val violet600 = paletteColor(0.541, 0.281, 293.009)
        val violet700 = paletteColor(0.491, 0.27, 292.581)
        val violet800 = paletteColor(0.432, 0.232, 292.759)
        val violet900 = paletteColor(0.38, 0.189, 293.745)
        val violet950 = paletteColor(0.283, 0.141, 291.089)
        val purple50 = paletteColor(0.977, 0.014, 308.299)
        val purple100 = paletteColor(0.946, 0.033, 307.174)
        val purple200 = paletteColor(0.902, 0.063, 306.703)
        val purple300 = paletteColor(0.827, 0.119, 306.383)
        val purple400 = paletteColor(0.714, 0.203, 305.504)
        val purple500 = paletteColor(0.627, 0.265, 303.9)
        val purple600 = paletteColor(0.558, 0.288, 302.321)
        val purple700 = paletteColor(0.496, 0.265, 301.924)
        val purple800 = paletteColor(0.438, 0.218, 303.724)
        val purple900 = paletteColor(0.381, 0.176, 304.987)
        val purple950 = paletteColor(0.291, 0.149, 302.717)
        val fuchsia50 = paletteColor(0.977, 0.017, 320.058)
        val fuchsia100 = paletteColor(0.952, 0.037, 318.852)
        val fuchsia200 = paletteColor(0.903, 0.076, 319.62)
        val fuchsia300 = paletteColor(0.833, 0.145, 321.434)
        val fuchsia400 = paletteColor(0.74, 0.238, 322.16)
        val fuchsia500 = paletteColor(0.667, 0.295, 322.15)
        val fuchsia600 = paletteColor(0.591, 0.293, 322.896)
        val fuchsia700 = paletteColor(0.518, 0.253, 323.949)
        val fuchsia800 = paletteColor(0.452, 0.211, 324.591)
        val fuchsia900 = paletteColor(0.401, 0.17, 325.612)
        val fuchsia950 = paletteColor(0.293, 0.136, 325.661)
        val pink50 = paletteColor(0.971, 0.014, 343.198)
        val pink100 = paletteColor(0.948, 0.028, 342.258)
        val pink200 = paletteColor(0.899, 0.061, 343.231)
        val pink300 = paletteColor(0.823, 0.12, 346.018)
        val pink400 = paletteColor(0.718, 0.202, 349.761)
        val pink500 = paletteColor(0.656, 0.241, 354.308)
        val pink600 = paletteColor(0.592, 0.249, 0.584)
        val pink700 = paletteColor(0.525, 0.223, 3.958)
        val pink800 = paletteColor(0.459, 0.187, 3.815)
        val pink900 = paletteColor(0.408, 0.153, 2.432)
        val pink950 = paletteColor(0.284, 0.109, 3.907)
        val rose50 = paletteColor(0.969, 0.015, 12.422)
        val rose100 = paletteColor(0.941, 0.03, 12.58)
        val rose200 = paletteColor(0.892, 0.058, 10.001)
        val rose300 = paletteColor(0.81, 0.117, 11.638)
        val rose400 = paletteColor(0.712, 0.194, 13.428)
        val rose500 = paletteColor(0.645, 0.246, 16.439)
        val rose600 = paletteColor(0.586, 0.253, 17.585)
        val rose700 = paletteColor(0.514, 0.222, 16.935)
        val rose800 = paletteColor(0.455, 0.188, 13.697)
        val rose900 = paletteColor(0.41, 0.159, 10.272)
        val rose950 = paletteColor(0.271, 0.105, 12.094)
        val slate50 = paletteColor(0.984, 0.003, 247.858)
        val slate100 = paletteColor(0.968, 0.007, 247.896)
        val slate200 = paletteColor(0.929, 0.013, 255.508)
        val slate300 = paletteColor(0.869, 0.022, 252.894)
        val slate400 = paletteColor(0.704, 0.04, 256.788)
        val slate500 = paletteColor(0.554, 0.046, 257.417)
        val slate600 = paletteColor(0.446, 0.043, 257.281)
        val slate700 = paletteColor(0.372, 0.044, 257.287)
        val slate800 = paletteColor(0.279, 0.041, 260.031)
        val slate900 = paletteColor(0.208, 0.042, 265.755)
        val slate950 = paletteColor(0.129, 0.042, 264.695)
        val gray50 = paletteColor(0.985, 0.002, 247.839)
        val gray100 = paletteColor(0.967, 0.003, 264.542)
        val gray200 = paletteColor(0.928, 0.006, 264.531)
        val gray300 = paletteColor(0.872, 0.01, 258.338)
        val gray400 = paletteColor(0.707, 0.022, 261.325)
        val gray500 = paletteColor(0.551, 0.027, 264.364)
        val gray600 = paletteColor(0.446, 0.03, 256.802)
        val gray700 = paletteColor(0.373, 0.034, 259.733)
        val gray800 = paletteColor(0.278, 0.033, 256.848)
        val gray900 = paletteColor(0.21, 0.034, 264.665)
        val gray950 = paletteColor(0.13, 0.028, 261.692)
        val zinc50 = paletteColor(0.985, 0.0, 0.0)
        val zinc100 = paletteColor(0.967, 0.001, 286.375)
        val zinc200 = paletteColor(0.92, 0.004, 286.32)
        val zinc300 = paletteColor(0.871, 0.006, 286.286)
        val zinc400 = paletteColor(0.705, 0.015, 286.067)
        val zinc500 = paletteColor(0.552, 0.016, 285.938)
        val zinc600 = paletteColor(0.442, 0.017, 285.786)
        val zinc700 = paletteColor(0.37, 0.013, 285.805)
        val zinc800 = paletteColor(0.274, 0.006, 286.033)
        val zinc900 = paletteColor(0.21, 0.006, 285.885)
        val zinc950 = paletteColor(0.141, 0.005, 285.823)
        val neutral50 = paletteColor(0.985, 0.0, 0.0)
        val neutral100 = paletteColor(0.97, 0.0, 0.0)
        val neutral200 = paletteColor(0.922, 0.0, 0.0)
        val neutral300 = paletteColor(0.87, 0.0, 0.0)
        val neutral400 = paletteColor(0.708, 0.0, 0.0)
        val neutral500 = paletteColor(0.556, 0.0, 0.0)
        val neutral600 = paletteColor(0.439, 0.0, 0.0)
        val neutral700 = paletteColor(0.371, 0.0, 0.0)
        val neutral800 = paletteColor(0.269, 0.0, 0.0)
        val neutral900 = paletteColor(0.205, 0.0, 0.0)
        val neutral950 = paletteColor(0.145, 0.0, 0.0)
        val stone50 = paletteColor(0.985, 0.001, 106.423)
        val stone100 = paletteColor(0.97, 0.001, 106.424)
        val stone200 = paletteColor(0.923, 0.003, 48.717)
        val stone300 = paletteColor(0.869, 0.005, 56.366)
        val stone400 = paletteColor(0.709, 0.01, 56.259)
        val stone500 = paletteColor(0.553, 0.013, 58.071)
        val stone600 = paletteColor(0.444, 0.011, 73.639)
        val stone700 = paletteColor(0.374, 0.01, 67.558)
        val stone800 = paletteColor(0.268, 0.007, 34.298)
        val stone900 = paletteColor(0.216, 0.006, 56.043)
        val stone950 = paletteColor(0.147, 0.004, 49.25)
        val mauve50 = paletteColor(0.985, 0.0, 0.0)
        val mauve100 = paletteColor(0.96, 0.003, 325.6)
        val mauve200 = paletteColor(0.922, 0.005, 325.62)
        val mauve300 = paletteColor(0.865, 0.012, 325.68)
        val mauve400 = paletteColor(0.711, 0.019, 323.02)
        val mauve500 = paletteColor(0.542, 0.034, 322.5)
        val mauve600 = paletteColor(0.435, 0.029, 321.78)
        val mauve700 = paletteColor(0.364, 0.029, 323.89)
        val mauve800 = paletteColor(0.263, 0.024, 320.12)
        val mauve900 = paletteColor(0.212, 0.019, 322.12)
        val mauve950 = paletteColor(0.145, 0.008, 326.0)
        val olive50 = paletteColor(0.988, 0.003, 106.5)
        val olive100 = paletteColor(0.966, 0.005, 106.5)
        val olive200 = paletteColor(0.93, 0.007, 106.5)
        val olive300 = paletteColor(0.88, 0.011, 106.6)
        val olive400 = paletteColor(0.737, 0.021, 106.9)
        val olive500 = paletteColor(0.58, 0.031, 107.3)
        val olive600 = paletteColor(0.466, 0.025, 107.3)
        val olive700 = paletteColor(0.394, 0.023, 107.4)
        val olive800 = paletteColor(0.286, 0.016, 107.4)
        val olive900 = paletteColor(0.228, 0.013, 107.4)
        val olive950 = paletteColor(0.153, 0.006, 107.1)
        val mist50 = paletteColor(0.987, 0.002, 197.1)
        val mist100 = paletteColor(0.963, 0.002, 197.1)
        val mist200 = paletteColor(0.925, 0.005, 214.3)
        val mist300 = paletteColor(0.872, 0.007, 219.6)
        val mist400 = paletteColor(0.723, 0.014, 214.4)
        val mist500 = paletteColor(0.56, 0.021, 213.5)
        val mist600 = paletteColor(0.45, 0.017, 213.2)
        val mist700 = paletteColor(0.378, 0.015, 216.0)
        val mist800 = paletteColor(0.275, 0.011, 216.9)
        val mist900 = paletteColor(0.218, 0.008, 223.9)
        val mist950 = paletteColor(0.148, 0.004, 228.8)
        val taupe50 = paletteColor(0.986, 0.002, 67.8)
        val taupe100 = paletteColor(0.96, 0.002, 17.2)
        val taupe200 = paletteColor(0.922, 0.005, 34.3)
        val taupe300 = paletteColor(0.868, 0.007, 39.5)
        val taupe400 = paletteColor(0.714, 0.014, 41.2)
        val taupe500 = paletteColor(0.547, 0.021, 43.1)
        val taupe600 = paletteColor(0.438, 0.017, 39.3)
        val taupe700 = paletteColor(0.367, 0.016, 35.7)
        val taupe800 = paletteColor(0.268, 0.011, 36.5)
        val taupe900 = paletteColor(0.214, 0.009, 43.1)
        val taupe950 = paletteColor(0.147, 0.004, 49.3)
        val black = Color(0xFF000000)
        val white = Color(0xFFFFFFFF)
        val transparent = Color.Transparent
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
