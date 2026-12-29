package io.github.hotaritobu.tailwind.jetpackcompose

internal fun sourceParagraphRanges(text: String): List<IntRange> {
    val result = mutableListOf<IntRange>()
    var start = 0
    var offset = 0
    while (offset < text.length) {
        val character = text[offset]
        if (character == '\r' || character == '\n' || character == '\u2029') {
            offset +=
                if (character == '\r' && offset + 1 < text.length && text[offset + 1] == '\n') 2
                else 1
            result += start until offset
            start = offset
        } else offset++
    }
    result += start until text.length
    return result
}

internal fun paragraphFragmentationPolicies(
    text: String,
    global: TW.ParagraphFragmentation,
    ranges: List<TW.ParagraphFragmentationRange>,
): Map<Int, TW.ParagraphFragmentation> {
    ranges.forEach { require(it.end <= text.length) }
    return sourceParagraphRanges(text).associate { paragraph ->
        paragraph.first to
            (ranges
                .lastOrNull {
                    it.start < it.end && paragraph.first < it.end && paragraph.last + 1 > it.start
                }
                ?.policy ?: global)
    }
}

internal fun paragraphFragmentRun(
    heights: List<Int>,
    paragraphs: List<Int>,
    count: Int,
    fill: TW.ColumnFill,
    height: Int?,
    policy: TW.ParagraphFragmentation,
    policies: Map<Int, TW.ParagraphFragmentation> = emptyMap(),
): TWColumnRun {
    require(heights.size == paragraphs.size)
    if (heights.isEmpty()) return TWColumnRun(emptyList(), 0, 0)
    fun distribute(limit: Long, strict: Boolean = false): TWColumnRun? {
        val positions = mutableListOf<TWColumnPlacement>()
        var start = 0
        var column = 0
        var maximum = 0L
        while (start < heights.size) {
            var end = start
            var used = 0L
            while (end < heights.size && (end == start || used + heights[end] <= limit)) {
                used += heights[end]
                end++
            }
            if (end < heights.size && paragraphs[end - 1] == paragraphs[end]) {
                val paragraph = paragraphs[end]
                val paragraphPolicy = policies[paragraph] ?: policy
                var paragraphStart = end - 1
                while (
                    paragraphStart > start && paragraphs[paragraphStart - 1] == paragraph
                ) paragraphStart--
                var paragraphEnd = end
                while (
                    paragraphEnd < heights.size && paragraphs[paragraphEnd] == paragraph
                ) paragraphEnd++
                val wholeFits =
                    (paragraphStart until paragraphEnd).sumOf { heights[it].toLong() } <= limit
                if (strict && paragraphPolicy.avoidInside) {
                    if (paragraphStart == start) return null
                    end = paragraphStart
                } else if (paragraphPolicy.avoidInside && paragraphStart > start && wholeFits)
                    end = paragraphStart
                else {
                    val candidate = minOf(end, paragraphEnd - paragraphPolicy.widows)
                    end =
                        if (candidate - paragraphStart >= paragraphPolicy.orphans) candidate
                        else if (paragraphStart > start) paragraphStart
                        else if (strict) return null else end
                }
            }
            var y = 0L
            for (line in start until end) {
                positions +=
                    TWColumnPlacement(column, y.coerceAtMost(Int.MAX_VALUE.toLong()).toInt())
                y += heights[line]
            }
            maximum = maxOf(maximum, y)
            start = end
            column++
        }
        return TWColumnRun(positions, maximum.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(), column)
    }
    var limit = Long.MAX_VALUE
    if (fill == TW.ColumnFill.Balance) {
        var low = heights.max().toLong()
        var high = heights.sumOf { it.toLong() }
        while (low < high) {
            val middle = low + (high - low) / 2
            // Balancing chooses its own height. An illegal break must increase
            // that height; only the final imposed-height flow may relax policy.
            val trial = distribute(middle, strict = true)
            if (trial != null && trial.columns <= count) high = middle else low = middle + 1
        }
        limit = high
    }
    if (height != null) limit = minOf(limit, height.coerceAtLeast(0).toLong())
    return checkNotNull(distribute(limit))
}
