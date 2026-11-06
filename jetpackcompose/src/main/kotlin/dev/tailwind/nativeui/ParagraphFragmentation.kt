package dev.tailwind.nativeui

/** CSS paragraph fragmentation constraints. Overlarge paragraphs relax keep first,
 * then line minima when no legal break can make progress in an empty column. */
data class TWParagraphFragmentation(val avoidInside: Boolean = false, val widows: Int = 2, val orphans: Int = 2) {
    init { require(widows > 0 && orphans > 0) }
}

internal fun paragraphFragmentRun(heights: List<Int>, paragraphs: List<Int>, count: Int,
    fill: TWColumnFill, height: Int?, policy: TWParagraphFragmentation): TWColumnRun {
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
                used += heights[end]; end++
            }
            if (end < heights.size && paragraphs[end - 1] == paragraphs[end]) {
                val paragraph = paragraphs[end]
                var paragraphStart = end - 1
                while (paragraphStart > start && paragraphs[paragraphStart - 1] == paragraph) paragraphStart--
                var paragraphEnd = end
                while (paragraphEnd < heights.size && paragraphs[paragraphEnd] == paragraph) paragraphEnd++
                val wholeFits = (paragraphStart until paragraphEnd).sumOf { heights[it].toLong() } <= limit
                if (strict && policy.avoidInside) {
                    if (paragraphStart == start) return null
                    end = paragraphStart
                } else if (policy.avoidInside && paragraphStart > start && wholeFits) end = paragraphStart
                else {
                    val candidate = minOf(end, paragraphEnd - policy.widows)
                    end = if (candidate - paragraphStart >= policy.orphans) candidate
                        else if (paragraphStart > start) paragraphStart
                        else if (strict) return null
                        else end
                }
            }
            var y = 0L
            for (line in start until end) {
                positions += TWColumnPlacement(column, y.coerceAtMost(Int.MAX_VALUE.toLong()).toInt())
                y += heights[line]
            }
            maximum = maxOf(maximum, y)
            start = end; column++
        }
        return TWColumnRun(positions, maximum.coerceAtMost(Int.MAX_VALUE.toLong()).toInt(), column)
    }
    var limit = Long.MAX_VALUE
    if (fill == TWColumnFill.Balance) {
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
