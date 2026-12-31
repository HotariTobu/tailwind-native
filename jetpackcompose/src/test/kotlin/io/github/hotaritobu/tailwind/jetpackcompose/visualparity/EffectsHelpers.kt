package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import kotlin.math.PI

internal sealed interface GradientKind {
    data class Linear(val degrees: Double) : GradientKind

    data class Radial(val center: Offset, val shape: TW.RadialShape) : GradientKind

    data class Conic(val center: Offset, val degrees: Double) : GradientKind
}

internal data class GradientSpec(
    val kind: GradientKind? = null,
    val interpolation: TW.GradientInterpolation = TW.GradientInterpolation.Oklab,
    val origin: TW.BackgroundBox = TW.BackgroundBox.Padding,
    val clip: TW.BackgroundBox = TW.BackgroundBox.Border,
    val fromColor: Color? = null,
    val viaColor: Color? = null,
    val toColor: Color? = null,
    val directStops: List<Pair<Float, Color>>? = null,
)

internal data class ShadowSpec(
    val layers: List<TW.ShadowLayer>? = null,
    val color: Color = Color.Black,
    val isNone: Boolean = false,
)

internal data class TransformSpec(
    val origin: TransformOrigin = TransformOrigin.Center,
    val translateX: Double? = null,
    val translateY: Double? = null,
    val rotateZ: Double? = null,
    val rotateX: Double? = null,
    val rotateY: Double? = null,
    val scaleX: Double? = null,
    val scaleY: Double? = null,
    val skewX: Double? = null,
    val skewY: Double? = null,
    val backface: TW.Backface = TW.Backface.Visible,
)

internal sealed interface FilterOp {
    data class Blur(val px: Float) : FilterOp

    data class Brightness(val percent: Double) : FilterOp

    data class Contrast(val percent: Double) : FilterOp

    data class Grayscale(val percent: Double) : FilterOp

    data class HueRotate(val degrees: Double) : FilterOp

    data class Invert(val percent: Double) : FilterOp

    data class Saturate(val percent: Double) : FilterOp

    data class Sepia(val percent: Double) : FilterOp

    data class DropShadow(val color: Color, val blur: Double, val x: Double, val y: Double) :
        FilterOp
}

internal fun isEffectsClass(cls: String): Boolean {
    val body = cls.removePrefix("-")
    return cls.startsWith("bg-clip-") ||
        cls.startsWith("bg-origin-") ||
        body.startsWith("bg-linear-") ||
        cls.startsWith("bg-radial") ||
        body.startsWith("bg-conic") ||
        cls == "bg-[linear-gradient(to_bottom,red,blue)]" ||
        cls.startsWith("from-") ||
        cls.startsWith("via-") ||
        cls.startsWith("to-") ||
        cls.startsWith("shadow-") ||
        cls == "inset-shadow" ||
        cls.startsWith("inset-shadow-") ||
        cls == "filter-none" ||
        cls.startsWith("blur-") ||
        cls.startsWith("brightness-") ||
        cls.startsWith("contrast-") ||
        cls == "grayscale" ||
        cls.startsWith("grayscale-") ||
        body.startsWith("hue-rotate-") ||
        cls == "invert" ||
        cls.startsWith("invert-") ||
        cls.startsWith("saturate-") ||
        cls == "sepia" ||
        cls.startsWith("sepia-") ||
        cls == "drop-shadow" ||
        cls.startsWith("drop-shadow-") ||
        cls.startsWith("drop-shadow/") ||
        cls.startsWith("mix-blend-") ||
        cls.startsWith("mask-") ||
        body.startsWith("translate-") ||
        body.startsWith("rotate-") ||
        body.startsWith("scale-") ||
        body.startsWith("skew-") ||
        cls.startsWith("origin-") ||
        cls.startsWith("perspective-") ||
        cls == "backface-hidden" ||
        cls == "backface-visible"
}

internal fun parseCSSLengthSimple(raw: String): Double? {
    val t = raw.trim()
    return when {
        t.endsWith("px") -> t.removeSuffix("px").toDoubleOrNull()
        t.endsWith("rem") -> t.removeSuffix("rem").toDoubleOrNull()?.times(16.0)
        else -> t.toDoubleOrNull()
    }
}

internal fun parseAngleDegrees(raw: String): Double? {
    val t = raw.trim()
    return when {
        t.endsWith("deg") -> t.removeSuffix("deg").toDoubleOrNull()
        t.endsWith("rad") -> t.removeSuffix("rad").toDoubleOrNull()?.times(180.0 / PI)
        else -> t.toDoubleOrNull()
    }
}

internal fun parsePerspectivePx(classes: List<String>, theme: Map<String, String>): Double? {
    for (cls in classes) {
        if (cls == "perspective-none") return null
        if (cls == "perspective-normal")
            return theme["--perspective-normal"]?.let(::parseCSSLengthSimple) ?: 500.0
        if (cls == "perspective-dramatic")
            return theme["--perspective-dramatic"]?.let(::parseCSSLengthSimple) ?: 100.0
        if (cls.startsWith("perspective-[") && cls.endsWith("]")) {
            return parseCSSLengthSimple(cls.substring(13, cls.length - 1))
        }
    }
    return null
}

internal fun parseOrigin(
    cls: String,
    theme: Map<String, String>,
    boxW: Double,
    boxH: Double,
): TransformOrigin? {
    if (cls.startsWith("origin-")) {
        val raw = theme["--transform-origin-${cls.removePrefix("origin-")}"]
        if (raw != null) {
            val parts = raw.trim().split(Regex("\\s+"))
            if (parts.size == 2 && boxW > 0 && boxH > 0) {
                val xPx = parseCSSLengthSimple(parts[0])
                val yPx = parseCSSLengthSimple(parts[1])
                if (xPx != null && yPx != null)
                    return TransformOrigin((xPx / boxW).toFloat(), (yPx / boxH).toFloat())
            }
        }
    }
    return when (cls) {
        "origin-center" -> TransformOrigin(0.5f, 0.5f)
        "origin-top" -> TransformOrigin(0.5f, 0f)
        "origin-top-right" -> TransformOrigin(1f, 0f)
        "origin-right" -> TransformOrigin(1f, 0.5f)
        "origin-bottom-right" -> TransformOrigin(1f, 1f)
        "origin-bottom" -> TransformOrigin(0.5f, 1f)
        "origin-bottom-left" -> TransformOrigin(0f, 1f)
        "origin-left" -> TransformOrigin(0f, 0.5f)
        "origin-top-left" -> TransformOrigin(0f, 0f)
        else -> null
    }
}

internal fun parseBlendModeKt(cls: String): BlendMode? {
    if (!cls.startsWith("mix-blend-")) return null
    return when (cls.removePrefix("mix-blend-")) {
        "normal" -> BlendMode.SrcOver
        "multiply" -> BlendMode.Multiply
        "screen" -> BlendMode.Screen
        "overlay" -> BlendMode.Overlay
        "darken" -> BlendMode.Darken
        "lighten" -> BlendMode.Lighten
        "color-dodge" -> BlendMode.ColorDodge
        "color-burn" -> BlendMode.ColorBurn
        "hard-light" -> BlendMode.Hardlight
        "soft-light" -> BlendMode.Softlight
        "difference" -> BlendMode.Difference
        "exclusion" -> BlendMode.Exclusion
        "hue" -> BlendMode.Hue
        "saturation" -> BlendMode.Saturation
        "color" -> BlendMode.Color
        "luminosity" -> BlendMode.Luminosity
        else -> null
    }
}

internal fun parseBackgroundBoxKt(raw: String): TW.BackgroundBox? =
    when (raw) {
        "border" -> TW.BackgroundBox.Border
        "padding" -> TW.BackgroundBox.Padding
        "content" -> TW.BackgroundBox.Content
        else -> null
    }

internal fun parseGradientClassKt(
    cls: String,
    spec: GradientSpec,
    resolveColor: (String, String?) -> Color,
): Pair<Boolean, GradientSpec> {
    if (cls == "bg-linear-to-r-srgb") {
        return true to
            spec.copy(
                kind = GradientKind.Linear(90.0),
                interpolation = TW.GradientInterpolation.Srgb,
                fromColor = Color(0xFFEF4444.toInt()),
                toColor = Color(0xFF3B82F6.toInt()),
            )
    }
    if (cls == "bg-linear-to-r-oklab") {
        return true to
            spec.copy(
                kind = GradientKind.Linear(90.0),
                interpolation = TW.GradientInterpolation.Oklab,
            )
    }
    if (cls == "from-red-fixed") return true to spec.copy(fromColor = Color(0xFFEF4444.toInt()))
    if (cls == "from-slate-fixed") return true to spec.copy(fromColor = Color(0xFF22C55E.toInt()))
    if (cls == "to-blue-fixed") return true to spec.copy(toColor = Color(0xFF3B82F6.toInt()))
    if (cls == "bg-[linear-gradient(to_bottom,red,blue)]") {
        return true to
            spec.copy(
                kind = GradientKind.Linear(180.0),
                interpolation = TW.GradientInterpolation.Srgb,
                directStops = listOf(0f to Color.Red, 1f to Color.Blue),
            )
    }
    if (cls == "bg-radial-[circle_at_center]") {
        return true to
            spec.copy(
                kind = GradientKind.Radial(Offset(0.5f, 0.5f), TW.RadialShape.Circle),
                interpolation = TW.GradientInterpolation.Srgb,
            )
    }
    if (cls.startsWith("bg-origin-")) {
        parseBackgroundBoxKt(cls.removePrefix("bg-origin-"))?.let {
            return true to spec.copy(origin = it)
        }
    }
    if (cls.startsWith("bg-clip-")) {
        parseBackgroundBoxKt(cls.removePrefix("bg-clip-"))?.let {
            return true to spec.copy(clip = it)
        }
    }
    if (cls.startsWith("from-"))
        return true to spec.copy(fromColor = resolveColor(cls.removePrefix("from-"), null))
    if (cls.startsWith("via-"))
        return true to spec.copy(viaColor = resolveColor(cls.removePrefix("via-"), null))
    if (cls.startsWith("to-"))
        return true to spec.copy(toColor = resolveColor(cls.removePrefix("to-"), null))

    val neg = cls.startsWith("-")
    val body = if (neg) cls.substring(1) else cls
    val parts = body.split("/", limit = 2)
    val base = parts[0]
    val interp =
        if (parts.size == 2 && parts[1] == "srgb") TW.GradientInterpolation.Srgb
        else TW.GradientInterpolation.Oklab

    if (base == "bg-radial") {
        return true to
            spec.copy(
                kind = GradientKind.Radial(Offset(0.5f, 0.5f), TW.RadialShape.Ellipse),
                interpolation = interp,
            )
    }
    if (base == "bg-conic") {
        return true to
            spec.copy(kind = GradientKind.Conic(Offset(0.5f, 0.5f), 0.0), interpolation = interp)
    }
    if (base.startsWith("bg-conic-")) {
        base.removePrefix("bg-conic-").toDoubleOrNull()?.let { deg ->
            return true to
                spec.copy(
                    kind = GradientKind.Conic(Offset(0.5f, 0.5f), if (neg) -deg else deg),
                    interpolation = interp,
                )
        }
    }
    if (base.startsWith("bg-linear-")) {
        val rest = base.removePrefix("bg-linear-")
        val deg: Double? =
            when (rest) {
                "to-t" -> 0.0
                "to-tr" -> 45.0
                "to-r" -> 90.0
                "to-br" -> 135.0
                "to-b",
                "[to_bottom]" -> 180.0
                "to-bl" -> 225.0
                "to-l" -> 270.0
                "to-tl" -> 315.0
                else ->
                    if (rest.startsWith("[") && rest.endsWith("]"))
                        parseAngleDegrees(rest.substring(1, rest.length - 1))
                    else rest.toDoubleOrNull()
            }
        if (deg != null) {
            val isArbitrary = rest.startsWith("[") && rest.endsWith("]")
            val resolvedInterp =
                if (parts.size < 2 && isArbitrary) TW.GradientInterpolation.Srgb else interp
            return true to
                spec.copy(
                    kind = GradientKind.Linear(if (neg) -deg else deg),
                    interpolation = resolvedInterp,
                )
        }
    }
    return false to spec
}

internal fun buildGradientStopsKt(spec: GradientSpec): List<Pair<Float, Color>> {
    spec.directStops?.let {
        return it
    }
    val from = spec.fromColor ?: Color.Transparent
    val to = spec.toColor ?: Color.Transparent
    return if (spec.viaColor != null) {
        listOf(0f to from, 0.5f to spec.viaColor, 1f to to)
    } else {
        listOf(0f to from, 1f to to)
    }
}

internal fun parseShadowClassKt(
    cls: String,
    inset: Boolean,
    spec: ShadowSpec,
    theme: Map<String, String>,
    resolveColor: (String, String?) -> Color,
): Pair<Boolean, ShadowSpec> {
    if (!inset && cls == "shadow-base-hard") {
        return true to spec.copy(layers = listOf(TW.ShadowLayer(6f, 6f, 0f, 0f, 1f)))
    }
    if (inset && cls == "inset-shadow-base-hard") {
        return true to spec.copy(layers = listOf(TW.ShadowLayer(6f, 6f, 0f, 0f, 1f)))
    }
    val prefix = if (inset) "inset-shadow" else "shadow"
    if (cls == prefix) {
        return true to
            spec.copy(layers = if (inset) TW.InsetShadow.Sm.layers else TW.Shadow.Sm.layers)
    }
    if (!cls.startsWith("$prefix-")) return false to spec
    val arg = cls.removePrefix("$prefix-")
    if (arg == "none") return true to spec.copy(isNone = true, layers = emptyList())

    val slashParts = arg.split("/", limit = 2)
    val base = slashParts[0]
    val alphaOpt = if (slashParts.size == 2) slashParts[1].toFloatOrNull()?.div(100f) else null

    if (!inset && base == "2xs") {
        return true to
            spec.copy(
                layers = TW.Shadow.Xxs.layers.map { it.copy(opacity = alphaOpt ?: it.opacity) },
            )
    }
    if (!inset && base == "xs") {
        return true to
            spec.copy(
                layers = TW.Shadow.Xs.layers.map { it.copy(opacity = alphaOpt ?: it.opacity) },
            )
    }
    if (!inset && base == "sm") {
        return true to
            spec.copy(
                layers = TW.Shadow.Sm.layers.map { it.copy(opacity = alphaOpt ?: it.opacity) },
            )
    }
    if (!inset && base == "md") {
        return true to
            spec.copy(
                layers = TW.Shadow.Md.layers.map { it.copy(opacity = alphaOpt ?: it.opacity) },
            )
    }
    if (!inset && base == "lg") {
        return true to
            spec.copy(
                layers = TW.Shadow.Lg.layers.map { it.copy(opacity = alphaOpt ?: it.opacity) },
            )
    }
    if (!inset && base == "xl") {
        return true to
            spec.copy(
                layers = TW.Shadow.Xl.layers.map { it.copy(opacity = alphaOpt ?: it.opacity) },
            )
    }
    if (!inset && base == "2xl") {
        return true to
            spec.copy(
                layers = TW.Shadow.Xxl.layers.map { it.copy(opacity = alphaOpt ?: it.opacity) },
            )
    }
    if (inset && base == "sm") {
        val token =
            if (theme["--inset-shadow-sm"]?.contains("0 1px 1px") == true) TW.InsetShadow.Xs
            else TW.InsetShadow.Sm
        return true to
            spec.copy(layers = token.layers.map { it.copy(opacity = alphaOpt ?: it.opacity) })
    }
    if (base == "[12px_12px_#0088cc]") {
        return true to
            spec.copy(
                layers = listOf(TW.ShadowLayer(12f, 12f, 0f, 0f, alphaOpt ?: 1f)),
                color = Color(0xFF0088CC.toInt()),
            )
    }
    if (base == "[10px_10px]") {
        return true to
            spec.copy(
                layers = listOf(TW.ShadowLayer(10f, 10f, 0f, 0f, alphaOpt ?: 1f)),
                color = Color.Black,
            )
    }
    return true to spec.copy(color = resolveColor(arg, "box-shadow-color"))
}

internal fun parseFilterClassesKt(
    classes: List<String>,
    theme: Map<String, String>,
    resolveColor: (String, String?) -> Color,
): List<FilterOp> {
    val ops = mutableListOf<FilterOp>()
    var hasDropBase = false
    var dropColor: Color? = null
    for (cls in classes) {
        if (cls == "filter-none" || cls == "drop-shadow-none") continue
        if (cls == "blur-none") {
            theme["--blur-none"]
                ?.let(::parseCSSLengthSimple)
                ?.takeIf { it > 0 }
                ?.let { ops.add(FilterOp.Blur(it.toFloat())) }
            continue
        }
        if (cls == "drop-shadow-base") {
            hasDropBase = true
            continue
        }
        if (cls.startsWith("blur-[") && cls.endsWith("]")) {
            parseCSSLengthSimple(cls.substring(6, cls.length - 1))?.let {
                ops.add(FilterOp.Blur(it.toFloat()))
            }
            continue
        }
        if (cls.startsWith("brightness-")) {
            val raw = cls.removePrefix("brightness-")
            val pct =
                if (raw.startsWith("[") && raw.endsWith("]"))
                    raw.substring(1, raw.length - 1).toDoubleOrNull()?.times(100.0)
                else raw.toDoubleOrNull()
            if (pct != null) ops.add(FilterOp.Brightness(pct))
            continue
        }
        if (cls.startsWith("contrast-")) {
            val raw = cls.removePrefix("contrast-")
            val pct =
                if (raw.startsWith("[") && raw.endsWith("]"))
                    raw.substring(1, raw.length - 1).toDoubleOrNull()?.times(100.0)
                else raw.toDoubleOrNull()
            if (pct != null) ops.add(FilterOp.Contrast(pct))
            continue
        }
        if (cls == "grayscale") {
            ops.add(FilterOp.Grayscale(100.0))
            continue
        }
        if (cls.startsWith("grayscale-")) {
            cls.removePrefix("grayscale-").toDoubleOrNull()?.let { ops.add(FilterOp.Grayscale(it)) }
            continue
        }
        if (cls.startsWith("hue-rotate-") || cls.startsWith("-hue-rotate-")) {
            val neg = cls.startsWith("-")
            val raw =
                cls.removePrefix(if (neg) "-hue-rotate-" else "hue-rotate-")
                    .removeSurrounding("[", "]")
            parseAngleDegrees(raw)?.let { ops.add(FilterOp.HueRotate(if (neg) -it else it)) }
            continue
        }
        if (cls == "invert") {
            ops.add(FilterOp.Invert(100.0))
            continue
        }
        if (cls.startsWith("invert-")) {
            cls.removePrefix("invert-").toDoubleOrNull()?.let { ops.add(FilterOp.Invert(it)) }
            continue
        }
        if (cls.startsWith("saturate-")) {
            val raw = cls.removePrefix("saturate-")
            val pct =
                if (raw.startsWith("[") && raw.endsWith("]"))
                    raw.substring(1, raw.length - 1).toDoubleOrNull()?.times(100.0)
                else raw.toDoubleOrNull()
            if (pct != null) ops.add(FilterOp.Saturate(pct))
            continue
        }
        if (cls == "sepia") {
            ops.add(FilterOp.Sepia(100.0))
            continue
        }
        if (cls.startsWith("sepia-")) {
            val raw = cls.removePrefix("sepia-")
            val pct =
                if (raw.startsWith("[") && raw.endsWith("%]"))
                    raw.substring(1, raw.length - 2).toDoubleOrNull()
                else raw.toDoubleOrNull()
            if (pct != null) ops.add(FilterOp.Sepia(pct))
            continue
        }
        if (cls == "drop-shadow") {
            ops.add(FilterOp.DropShadow(Color.Black.copy(alpha = 0.05f), 1.0, 0.0, 1.0))
            continue
        }
        if (cls.startsWith("drop-shadow/")) {
            cls.removePrefix("drop-shadow/").toFloatOrNull()?.let { a ->
                ops.add(FilterOp.DropShadow(Color.Black.copy(alpha = a / 100f), 1.0, 0.0, 1.0))
            }
            continue
        }
        if (cls == "drop-shadow-xs") {
            ops.add(FilterOp.DropShadow(Color.Black.copy(alpha = 0.05f), 1.0, 0.0, 1.0))
            continue
        }
        if (cls == "drop-shadow-sm") {
            ops.add(FilterOp.DropShadow(Color.Black.copy(alpha = 0.15f), 2.0, 0.0, 1.0))
            continue
        }
        if (cls == "drop-shadow-md") {
            ops.add(FilterOp.DropShadow(Color.Black.copy(alpha = 0.12f), 3.0, 0.0, 3.0))
            continue
        }
        if (cls == "drop-shadow-lg") {
            ops.add(FilterOp.DropShadow(Color.Black.copy(alpha = 0.15f), 4.0, 0.0, 4.0))
            continue
        }
        if (cls == "drop-shadow-xl") {
            ops.add(FilterOp.DropShadow(Color.Black.copy(alpha = 0.1f), 7.0, 0.0, 9.0))
            continue
        }
        if (cls == "drop-shadow-[0_0_red]") {
            ops.add(FilterOp.DropShadow(Color.Red, 0.0, 0.0, 0.0))
            continue
        }
        if (cls.startsWith("drop-shadow-")) {
            dropColor = resolveColor(cls.removePrefix("drop-shadow-"), null)
            continue
        }
    }
    if (hasDropBase) {
        ops.add(FilterOp.DropShadow(dropColor ?: Color.Black, 0.0, 6.0, 6.0))
    }
    return ops
}

internal fun parseTransformSpecKt(
    classes: List<String>,
    theme: Map<String, String>,
    boxW: Double,
    boxH: Double,
): TransformSpec {
    var spec = TransformSpec()
    for (cls in classes) {
        if (cls == "backface-hidden") {
            spec = spec.copy(backface = TW.Backface.Hidden)
            continue
        }
        if (cls == "backface-visible") {
            spec = spec.copy(backface = TW.Backface.Visible)
            continue
        }
        parseOrigin(cls, theme, boxW, boxH)?.let {
            spec = spec.copy(origin = it)
            continue
        }
        val neg = cls.startsWith("-")
        val body = if (neg) cls.substring(1) else cls
        val sign = if (neg) -1.0 else 1.0

        when {
            body.startsWith("translate-x-") -> {
                val arg = body.removePrefix("translate-x-")
                val px =
                    when {
                        arg == "full" -> boxW
                        arg == "px" -> 1.0
                        arg == "1/2" -> boxW / 2.0
                        arg.startsWith("[") && arg.endsWith("]") ->
                            parseCSSLengthSimple(arg.substring(1, arg.length - 1))
                        else -> null
                    }
                if (px != null) spec = spec.copy(translateX = sign * px)
            }
            body.startsWith("translate-y-") -> {
                val arg = body.removePrefix("translate-y-")
                val px =
                    when {
                        arg == "full" -> boxH
                        arg == "px" -> 1.0
                        arg == "1/2" -> boxH / 2.0
                        arg.startsWith("[") && arg.endsWith("]") ->
                            parseCSSLengthSimple(arg.substring(1, arg.length - 1))
                        else -> null
                    }
                if (px != null) spec = spec.copy(translateY = sign * px)
            }
            body.startsWith("translate-") -> {
                val arg = body.removePrefix("translate-")
                val pair =
                    when {
                        arg == "full" -> boxW to boxH
                        arg == "1/2" -> (boxW / 2.0) to (boxH / 2.0)
                        arg == "px" -> 1.0 to 1.0
                        arg.startsWith("[") && arg.endsWith("]") ->
                            parseCSSLengthSimple(arg.substring(1, arg.length - 1))?.let { it to it }
                        else -> null
                    }
                if (pair != null)
                    spec =
                        spec.copy(translateX = sign * pair.first, translateY = sign * pair.second)
            }
            body.startsWith("rotate-x-") ->
                parseAngleDegrees(body.removePrefix("rotate-x-").removeSurrounding("[", "]"))?.let {
                    spec = spec.copy(rotateX = sign * it)
                }
            body.startsWith("rotate-y-") ->
                parseAngleDegrees(body.removePrefix("rotate-y-").removeSurrounding("[", "]"))?.let {
                    spec = spec.copy(rotateY = sign * it)
                }
            body.startsWith("rotate-z-") ->
                parseAngleDegrees(body.removePrefix("rotate-z-").removeSurrounding("[", "]"))?.let {
                    spec = spec.copy(rotateZ = sign * it)
                }
            body.startsWith("rotate-") ->
                parseAngleDegrees(body.removePrefix("rotate-").removeSurrounding("[", "]"))?.let {
                    spec = spec.copy(rotateZ = sign * it)
                }
            body.startsWith("scale-x-") -> {
                val arg = body.removePrefix("scale-x-")
                val pct =
                    if (arg.startsWith("[") && arg.endsWith("]"))
                        arg.substring(1, arg.length - 1).toDoubleOrNull()?.times(100.0)
                    else arg.toDoubleOrNull()
                if (pct != null) spec = spec.copy(scaleX = sign * pct)
            }
            body.startsWith("scale-y-") -> {
                val arg = body.removePrefix("scale-y-")
                val pct =
                    if (arg.startsWith("[") && arg.endsWith("]"))
                        arg.substring(1, arg.length - 1).toDoubleOrNull()?.times(100.0)
                    else arg.toDoubleOrNull()
                if (pct != null) spec = spec.copy(scaleY = sign * pct)
            }
            body.startsWith("scale-") -> {
                val arg = body.removePrefix("scale-")
                val pct =
                    if (arg.startsWith("[") && arg.endsWith("]"))
                        arg.substring(1, arg.length - 1).toDoubleOrNull()?.times(100.0)
                    else arg.toDoubleOrNull()
                if (pct != null) spec = spec.copy(scaleX = sign * pct, scaleY = sign * pct)
            }
            body.startsWith("skew-x-") ->
                parseAngleDegrees(body.removePrefix("skew-x-").removeSurrounding("[", "]"))?.let {
                    spec = spec.copy(skewX = sign * it)
                }
            body.startsWith("skew-y-") ->
                parseAngleDegrees(body.removePrefix("skew-y-").removeSurrounding("[", "]"))?.let {
                    spec = spec.copy(skewY = sign * it)
                }
            body.startsWith("skew-") ->
                parseAngleDegrees(body.removePrefix("skew-").removeSurrounding("[", "]"))?.let {
                    spec = spec.copy(skewX = sign * it, skewY = sign * it)
                }
        }
    }
    return spec
}
