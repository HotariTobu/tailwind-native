package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.ui.Alignment

internal data class SpaceSpec(
    val horizontal: Boolean,
    val units: Double,
    val reverse: Boolean,
)

internal data class GridChildDefaults(
    val justifyItems: String = "stretch",
    val alignItems: String = "stretch",
    val justifySafe: Boolean = false,
    val alignSafe: Boolean = false,
)

internal data class GridItemSpec(
    val row: Int = 0,
    val column: Int = 0,
    val rowSpan: Int? = null,
    val columnSpan: Int? = null,
    val rowEnd: Int = 0,
    val columnEnd: Int = 0,
    val alignment: Alignment = Alignment.TopStart,
    val stretchWidth: Boolean = true,
    val stretchHeight: Boolean = true,
    val justifySafe: Boolean = false,
    val alignSafe: Boolean = false,
)

internal data class PositionSpec(
    val isAbsolute: Boolean = false,
    val isRelative: Boolean = false,
    val top: Double? = null,
    val right: Double? = null,
    val bottom: Double? = null,
    val left: Double? = null,
    val start: Double? = null,
    val end: Double? = null,
)

internal fun isFlexContainerClass(cls: String): Boolean {
    if (
        cls == "flex" ||
            cls == "flex-row" ||
            cls == "flex-col" ||
            cls == "flex-row-reverse" ||
            cls == "flex-col-reverse" ||
            cls == "flex-nowrap" ||
            cls == "flex-wrap" ||
            cls == "flex-wrap-reverse"
    )
        return true
    return cls.startsWith("gap-") ||
        cls.startsWith("justify-") ||
        cls.startsWith("items-") ||
        cls.startsWith("content-")
}

internal fun isGridContainerClass(cls: String): Boolean {
    if (cls == "grid") return true
    return cls.startsWith("grid-cols-") ||
        cls.startsWith("grid-rows-") ||
        cls.startsWith("grid-flow-") ||
        cls.startsWith("auto-cols-") ||
        cls.startsWith("auto-rows-") ||
        cls.startsWith("place-content-") ||
        cls.startsWith("place-items-") ||
        cls.startsWith("justify-items-") ||
        cls.startsWith("justify-") ||
        cls.startsWith("items-") ||
        cls.startsWith("content-") ||
        cls.startsWith("gap-")
}

internal fun isSpaceClass(cls: String): Boolean {
    val body = cls.removePrefix("-")
    return body.startsWith("space-x-") || body.startsWith("space-y-")
}

internal fun parseJustifyValue(raw: String): Pair<TW.Justify, Boolean> {
    val safe = raw.endsWith("-safe")
    val base = if (safe) raw.removeSuffix("-safe") else raw
    val value =
        when (base) {
            "normal",
            "start" -> TW.Justify.Start
            "end" -> TW.Justify.End
            "center" -> TW.Justify.Center
            "between" -> TW.Justify.Between
            "around" -> TW.Justify.Around
            "evenly" -> TW.Justify.Evenly
            "stretch" -> TW.Justify.Stretch
            else -> TW.Justify.Start
        }
    return value to safe
}

internal fun parseAlignValue(raw: String): Pair<TW.Align, Boolean>? {
    val safe = raw.endsWith("-safe")
    val base = if (safe) raw.removeSuffix("-safe") else raw
    val value =
        when (base) {
            "start" -> TW.Align.Start
            "end" -> TW.Align.End
            "center" -> TW.Align.Center
            "stretch" -> TW.Align.Stretch
            "baseline" -> TW.Align.Baseline
            else -> return null
        }
    return value to safe
}

internal fun parseAlignContentValue(raw: String): Pair<TW.AlignContent, Boolean> {
    val safe = raw.endsWith("-safe")
    val base = if (safe) raw.removeSuffix("-safe") else raw
    val value =
        when (base) {
            "normal",
            "stretch" -> TW.AlignContent.Stretch
            "start" -> TW.AlignContent.Start
            "end" -> TW.AlignContent.End
            "center" -> TW.AlignContent.Center
            "between" -> TW.AlignContent.Between
            "around" -> TW.AlignContent.Around
            "evenly" -> TW.AlignContent.Evenly
            else -> TW.AlignContent.Stretch
        }
    return value to safe
}

internal fun parseGridContentJustify(raw: String): Pair<TW.Justify, Boolean> {
    val safe = raw.endsWith("-safe")
    val base = if (safe) raw.removeSuffix("-safe") else raw
    val value =
        when (base) {
            "normal",
            "stretch" -> TW.Justify.Stretch
            "start" -> TW.Justify.Start
            "end" -> TW.Justify.End
            "center" -> TW.Justify.Center
            "between" -> TW.Justify.Between
            "around" -> TW.Justify.Around
            "evenly" -> TW.Justify.Evenly
            else -> TW.Justify.Stretch
        }
    return value to safe
}

internal fun parseGridTrackToken(raw: String): TW.GridTrack? =
    when (val part = raw.trim()) {
        "auto" -> TW.GridTrack.Auto
        "min-content",
        "min" -> TW.GridTrack.MinContent
        "max-content",
        "max" -> TW.GridTrack.MaxContent
        "fr" -> TW.GridTrack.Fr(1f)
        else ->
            when {
                part.endsWith("fr") ->
                    part.removeSuffix("fr").toFloatOrNull()?.let { TW.GridTrack.Fr(it) }
                part.endsWith("px") ->
                    part.removeSuffix("px").toFloatOrNull()?.let { TW.GridTrack.Points(it) }
                part.endsWith("rem") ->
                    part.removeSuffix("rem").toFloatOrNull()?.let { TW.GridTrack.Points(it * 16f) }
                else -> part.toFloatOrNull()?.let { TW.GridTrack.Points(it) }
            }
    }

internal fun parseGridTrackList(raw: String): List<TW.GridTrack>? {
    val tracks = raw.split(' ', '_').filter { it.isNotEmpty() }.mapNotNull(::parseGridTrackToken)
    return tracks.ifEmpty { null }
}

internal fun parseGridTrack(
    raw: String,
    theme: Map<String, String> = emptyMap(),
    namespace: String? = null,
): TW.GridTrack? {
    if (namespace != null) {
        theme["--$namespace-$raw"]?.let(::parseGridTrackToken)?.let {
            return it
        }
    }
    return when (raw) {
        "auto" -> TW.GridTrack.Auto
        "min" -> TW.GridTrack.MinContent
        "max" -> TW.GridTrack.MaxContent
        "fr" -> TW.GridTrack.Fr(1f)
        else -> {
            if (raw.startsWith("[") && raw.endsWith("]")) {
                parseGridTrackToken(raw.substring(1, raw.length - 1))
            } else {
                raw.toFloatOrNull()?.let { TW.GridTrack.Points(it * 4f) }
            }
        }
    }
}

internal fun parseGridTemplateTracks(
    arg: String,
    theme: Map<String, String> = emptyMap(),
    namespace: String? = null,
): List<TW.GridTrack>? {
    if (namespace != null) {
        theme["--$namespace-$arg"]?.let(::parseGridTrackList)?.let {
            return it
        }
    }
    if (arg == "none" || arg == "subgrid") return null
    arg.toIntOrNull()
        ?.takeIf { it > 0 }
        ?.let { count ->
            return List(count) { TW.GridTrack.Fr(1f) }
        }
    if (arg.startsWith("[") && arg.endsWith("]")) {
        return parseGridTrackList(arg.substring(1, arg.length - 1))
    }
    return null
}

internal fun parseSpaceSpec(classes: List<String>, parsePx: (String) -> Double?): SpaceSpec? {
    var horizontal: Boolean? = null
    var units: Double? = null
    var reverse = false
    for (cls in classes) {
        if (!isSpaceClass(cls)) continue
        val neg = cls.startsWith("-")
        val body = if (neg) cls.substring(1) else cls
        if (body == "space-x-reverse") {
            horizontal = true
            reverse = true
            continue
        }
        if (body == "space-y-reverse") {
            horizontal = false
            reverse = true
            continue
        }
        val isX = body.startsWith("space-x-")
        val arg = body.substring(8)
        horizontal = isX
        if (arg == "0" || arg == "[0]" || arg == "[-0]" || arg == "[0px]" || arg == "[-0px]") {
            units = 0.0
        } else {
            val px = parsePx(arg)
            if (px != null) units = (if (neg) -px else px) / 4.0
        }
    }
    val h = horizontal ?: return null
    val u = units ?: return null
    return SpaceSpec(h, u, reverse)
}

internal fun gridAlignment(justify: String, align: String): Alignment =
    when (align) {
        "center" ->
            when (justify) {
                "center" -> Alignment.Center
                "end" -> Alignment.CenterEnd
                else -> Alignment.CenterStart
            }
        "end" ->
            when (justify) {
                "center" -> Alignment.BottomCenter
                "end" -> Alignment.BottomEnd
                else -> Alignment.BottomStart
            }
        else ->
            when (justify) {
                "center" -> Alignment.TopCenter
                "end" -> Alignment.TopEnd
                else -> Alignment.TopStart
            }
    }
