package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.ui.Modifier

internal fun isVariantClassKt(cls: String): Boolean =
    cls.endsWith(":flex") || cls == "@container" || cls.startsWith("@container/")

internal fun parseChildConditionKt(prefix: String): TW.ChildCondition? =
    when (prefix) {
        "first" -> TW.ChildCondition.First
        "last" -> TW.ChildCondition.Last
        "only" -> TW.ChildCondition.Only
        "odd" -> TW.ChildCondition.Odd
        "even" -> TW.ChildCondition.Even
        "nth-3" -> TW.ChildCondition.Nth(0, 3)
        "nth-[2n+1]" -> TW.ChildCondition.Nth(2, 1)
        "nth-last-3" -> TW.ChildCondition.NthLast(0, 3)
        "nth-last-[2n+1]" -> TW.ChildCondition.NthLast(2, 1)
        "not-first" -> TW.ChildCondition.Not(TW.ChildCondition.First)
        "not-last" -> TW.ChildCondition.Not(TW.ChildCondition.Last)
        "not-only" -> TW.ChildCondition.Not(TW.ChildCondition.Only)
        "not-odd" -> TW.ChildCondition.Not(TW.ChildCondition.Odd)
        "not-even" -> TW.ChildCondition.Not(TW.ChildCondition.Even)
        else -> null
    }

internal fun parseBreakpointTokenKt(token: String): TW.Breakpoint? =
    when (token) {
        "sm" -> TW.Breakpoint.Sm
        "md" -> TW.Breakpoint.Md
        "lg" -> TW.Breakpoint.Lg
        "xl" -> TW.Breakpoint.Xl
        "2xl" -> TW.Breakpoint.Xxl
        else -> null
    }

internal fun parseContainerTokenKt(token: String): TW.Container? =
    when (token) {
        "3xs" -> TW.Container.Xxxs
        "2xs" -> TW.Container.Xxs
        "xs" -> TW.Container.Xs
        "sm" -> TW.Container.Sm
        "md" -> TW.Container.Md
        "lg" -> TW.Container.Lg
        "xl" -> TW.Container.Xl
        "2xl" -> TW.Container.Xxl
        "3xl" -> TW.Container.Xxxl
        "4xl" -> TW.Container.X4l
        "5xl" -> TW.Container.X5l
        "6xl" -> TW.Container.X6l
        "7xl" -> TW.Container.X7l
        else -> null
    }

internal fun parseContainerNameKt(classes: List<String>): Pair<Boolean, String?> {
    for (cls in classes) {
        if (cls == "@container") return true to null
        if (cls.startsWith("@container/")) return true to cls.removePrefix("@container/")
    }
    return false to null
}

@Composable
internal fun Modifier.applyVariantProbe(
    variantClass: String,
    index: Int,
    count: Int,
    theme: Map<String, String>,
    onSyncMatch: () -> Unit,
    onAsyncMatch: () -> Unit,
): Modifier {
    val prefix = variantClass.removeSuffix(":flex")
    parseChildConditionKt(prefix)?.let { cond ->
        return atChild(cond, index, count) {
            onSyncMatch()
            this
        }
    }
    when (prefix) {
        "rtl" ->
            return rtl {
                onSyncMatch()
                this
            }
        "ltr" ->
            return ltr {
                onSyncMatch()
                this
            }
        "dark" ->
            return dark {
                onSyncMatch()
                this
            }
        "print" ->
            return print {
                onSyncMatch()
                this
            }
        "portrait" ->
            return portrait {
                SideEffect { onAsyncMatch() }
                this
            }
        "landscape" ->
            return landscape {
                SideEffect { onAsyncMatch() }
                this
            }
    }
    parseBreakpointTokenKt(prefix)?.let { bp ->
        return at(bp) {
            SideEffect { onAsyncMatch() }
            this
        }
    }
    if (prefix.startsWith("min-")) {
        parseBreakpointTokenKt(prefix.removePrefix("min-"))?.let { bp ->
            return at(bp) {
                SideEffect { onAsyncMatch() }
                this
            }
        }
    }
    if (prefix.startsWith("max-")) {
        parseBreakpointTokenKt(prefix.removePrefix("max-"))?.let { bp ->
            return below(bp) {
                SideEffect { onAsyncMatch() }
                this
            }
        }
    }
    if (prefix.startsWith("@")) {
        val parts = prefix.substring(1).split("/", limit = 2)
        val condStr = parts[0]
        val name = if (parts.size == 2) parts[1] else null
        parseContainerTokenKt(condStr)?.let { container ->
            return atContainer(container, name = name) {
                SideEffect { onAsyncMatch() }
                this
            }
        }
        if (condStr.startsWith("max-")) {
            val containerKey = condStr.removePrefix("max-")
            parseContainerTokenKt(containerKey)?.let { container ->
                val fallback =
                    if (theme.containsKey("--container-$containerKey")) 317f
                    else container.points.toFloat()
                val maxW = LocalTWTheme.current.container(TW.ThemeContainer(containerKey, fallback))
                return atContainer(maxWidth = maxW, name = name) {
                    SideEffect { onAsyncMatch() }
                    this
                }
            }
        }
        if (condStr.startsWith("[") && condStr.endsWith("]")) {
            parseCSSLengthSimple(condStr.substring(1, condStr.length - 1))?.let { px ->
                return atContainer(minWidth = px.toFloat(), name = name) {
                    SideEffect { onAsyncMatch() }
                    this
                }
            }
        }
    }
    error("Unsupported variant class in Compose renderer: $variantClass")
}
