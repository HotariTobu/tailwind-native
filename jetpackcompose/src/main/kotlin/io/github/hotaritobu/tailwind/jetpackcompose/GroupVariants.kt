package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.modifier.ModifierLocalMap
import androidx.compose.ui.modifier.ModifierLocalModifierNode
import androidx.compose.ui.modifier.modifierLocalConsumer
import androidx.compose.ui.modifier.modifierLocalMapOf
import androidx.compose.ui.modifier.modifierLocalOf
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.platform.InspectorInfo

private data class GroupEntry(
    val name: String?,
    val hovered: Boolean,
    val pressed: Boolean,
    val focused: Boolean,
    val disabled: Boolean,
    val checked: Boolean,
    val selected: Boolean,
    val invalid: Boolean,
)

private class GroupScopeNode(
    val state: MutableState<GroupEntry>,
    val parent: () -> GroupScopeNode?,
) {
    fun anyMatching(name: String?, predicate: (GroupEntry) -> Boolean): Boolean {
        var current: GroupScopeNode? = this
        while (current != null) {
            val entry = current.state.value
            if (entry.name == name && predicate(entry)) return true
            current = current.parent()
        }
        return false
    }
}

private val LocalTWGroupScope = modifierLocalOf<GroupScopeNode?> { null }

private data class GroupProviderElement(val state: MutableState<GroupEntry>) :
    ModifierNodeElement<GroupProviderNode>() {
    override fun create() = GroupProviderNode(state)

    override fun update(node: GroupProviderNode) {
        node.state = state
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "group"
    }
}

private class GroupProviderNode(var state: MutableState<GroupEntry>) :
    Modifier.Node(), ModifierLocalModifierNode {
    private val scope =
        GroupScopeNode(state) { if (isAttached) LocalTWGroupScope.current else null }

    override val providedValues: ModifierLocalMap = modifierLocalMapOf(LocalTWGroupScope to scope)
}

/** Tracks native hover, or observes the source already used by a native control. */
fun Modifier.group(
    name: String? = null,
    source: InteractionSource? = null,
    enabled: Boolean = true,
    checked: Boolean = false,
    selected: Boolean = false,
    invalid: Boolean = false,
): Modifier = composed {
    val ownSource = remember { MutableInteractionSource() }
    val interactions = source ?: ownSource
    val hovered by interactions.collectIsHoveredAsState()
    val pressed by interactions.collectIsPressedAsState()
    val focused by interactions.collectIsFocusedAsState()
    val entry = GroupEntry(name, hovered, pressed, focused, !enabled, checked, selected, invalid)
    val state = remember { mutableStateOf(entry) }
    Snapshot.withoutReadObservation { if (state.value != entry) state.value = entry }
    val tracker = if (source == null) hoverable(ownSource, enabled = enabled) else this
    tracker.then(GroupProviderElement(state))
}

fun Modifier.groupHover(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.hovered }, transform)

fun Modifier.groupPressed(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.pressed }, transform)

fun Modifier.groupFocus(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.focused }, transform)

/** Supply the same enabled value to group and the native control. */
fun Modifier.groupDisabled(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.disabled }, transform)

fun Modifier.groupChecked(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.checked }, transform)

fun Modifier.groupSelected(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.selected }, transform)

fun Modifier.groupInvalid(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.invalid }, transform)

private fun Modifier.groupVariant(
    name: String?,
    matches: (GroupEntry) -> Boolean,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = composed {
    var scope by remember { mutableStateOf<GroupScopeNode?>(null) }
    val matched = scope?.anyMatching(name, matches) == true
    modifierLocalConsumer { scope = LocalTWGroupScope.current }.variant(matched) { transform() }
}

/** Evaluates the whole condition against each matching ancestor group. */
fun Modifier.groupWhen(
    condition: TW.GroupCondition,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { groupMatches(condition, it) }, transform)

private fun groupMatches(condition: TW.GroupCondition, entry: GroupEntry): Boolean =
    when (condition) {
        TW.GroupCondition.Hover -> entry.hovered
        TW.GroupCondition.Pressed -> entry.pressed
        TW.GroupCondition.Focus -> entry.focused
        TW.GroupCondition.Disabled -> entry.disabled
        TW.GroupCondition.Checked -> entry.checked
        TW.GroupCondition.Selected -> entry.selected
        TW.GroupCondition.Invalid -> entry.invalid
        is TW.GroupCondition.Not -> !groupMatches(condition.condition, entry)
        is TW.GroupCondition.All -> condition.conditions.all { groupMatches(it, entry) }
        is TW.GroupCondition.Any -> condition.conditions.any { groupMatches(it, entry) }
    }
