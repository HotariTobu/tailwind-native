package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.HoverInteraction
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.modifier.ModifierLocalMap
import androidx.compose.ui.modifier.ModifierLocalModifierNode
import androidx.compose.ui.modifier.modifierLocalConsumer
import androidx.compose.ui.modifier.modifierLocalMapOf
import androidx.compose.ui.modifier.modifierLocalOf
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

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

private data class TWGroupElement(
    val name: String?,
    val source: InteractionSource?,
    val enabled: Boolean,
    val checked: Boolean,
    val selected: Boolean,
    val invalid: Boolean,
) : ModifierNodeElement<TWGroupNode>() {
    override fun create() = TWGroupNode(name, source, enabled, checked, selected, invalid)

    override fun update(node: TWGroupNode) {
        node.update(name, source, enabled, checked, selected, invalid)
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "group"
        properties["name"] = this@TWGroupElement.name
        properties["enabled"] = enabled
        properties["checked"] = checked
        properties["selected"] = selected
        properties["invalid"] = invalid
    }
}

private class TWGroupNode(
    private var groupName: String?,
    private var source: InteractionSource?,
    private var enabled: Boolean,
    private var checked: Boolean,
    private var selected: Boolean,
    private var invalid: Boolean,
) : Modifier.Node(), ModifierLocalModifierNode, PointerInputModifierNode {
    private var ownHovered = false
    private var sourceHovered = false
    private var sourcePressed = false
    private var sourceFocused = false
    private var collectJob: Job? = null

    private val entryState = mutableStateOf(currentEntry())
    private val scope =
        GroupScopeNode(entryState) { if (isAttached) LocalTWGroupScope.current else null }

    override val providedValues: ModifierLocalMap = modifierLocalMapOf(LocalTWGroupScope to scope)

    private fun currentEntry(): GroupEntry =
        GroupEntry(
            name = groupName,
            hovered = if (source == null) ownHovered else sourceHovered,
            pressed = if (source == null) false else sourcePressed,
            focused = if (source == null) false else sourceFocused,
            disabled = !enabled,
            checked = checked,
            selected = selected,
            invalid = invalid,
        )

    private fun publish() {
        val next = currentEntry()
        Snapshot.withoutReadObservation { if (entryState.value != next) entryState.value = next }
    }

    private fun startCollecting() {
        collectJob?.cancel()
        collectJob = null
        sourceHovered = false
        sourcePressed = false
        sourceFocused = false
        val interactions = source ?: return
        collectJob = coroutineScope.launch {
            val hovers = mutableListOf<HoverInteraction.Enter>()
            val presses = mutableListOf<PressInteraction.Press>()
            val focuses = mutableListOf<FocusInteraction.Focus>()
            interactions.interactions.collect { interaction ->
                when (interaction) {
                    is HoverInteraction.Enter -> hovers.add(interaction)
                    is HoverInteraction.Exit -> hovers.remove(interaction.enter)
                    is PressInteraction.Press -> presses.add(interaction)
                    is PressInteraction.Release -> presses.remove(interaction.press)
                    is PressInteraction.Cancel -> presses.remove(interaction.press)
                    is FocusInteraction.Focus -> focuses.add(interaction)
                    is FocusInteraction.Unfocus -> focuses.remove(interaction.focus)
                }
                sourceHovered = hovers.isNotEmpty()
                sourcePressed = presses.isNotEmpty()
                sourceFocused = focuses.isNotEmpty()
                publish()
            }
        }
    }

    fun update(
        name: String?,
        source: InteractionSource?,
        enabled: Boolean,
        checked: Boolean,
        selected: Boolean,
        invalid: Boolean,
    ) {
        val sourceChanged = this.source !== source
        this.groupName = name
        this.source = source
        this.enabled = enabled
        this.checked = checked
        this.selected = selected
        this.invalid = invalid
        if (source != null || !enabled) ownHovered = false
        if (sourceChanged && isAttached) startCollecting()
        publish()
    }

    override fun onAttach() {
        if (source != null) startCollecting()
        publish()
    }

    override fun onDetach() {
        collectJob?.cancel()
        collectJob = null
        ownHovered = false
        sourceHovered = false
        sourcePressed = false
        sourceFocused = false
        publish()
    }

    override fun onPointerEvent(
        pointerEvent: PointerEvent,
        pass: PointerEventPass,
        bounds: IntSize,
    ) {
        if (source != null || !enabled || pass != PointerEventPass.Main) return
        when (pointerEvent.type) {
            PointerEventType.Enter -> {
                if (!ownHovered) {
                    ownHovered = true
                    publish()
                }
            }
            PointerEventType.Exit -> {
                if (ownHovered) {
                    ownHovered = false
                    publish()
                }
            }
        }
    }

    override fun onCancelPointerInput() {
        if (ownHovered) {
            ownHovered = false
            publish()
        }
    }
}

/** Tracks native hover, or observes the source already used by a native control. */
public fun Modifier.group(
    name: String? = null,
    source: InteractionSource? = null,
    enabled: Boolean = true,
    checked: Boolean = false,
    selected: Boolean = false,
    invalid: Boolean = false,
): Modifier = then(TWGroupElement(name, source, enabled, checked, selected, invalid))

public fun Modifier.groupHover(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.hovered }, transform)

public fun Modifier.groupPressed(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.pressed }, transform)

public fun Modifier.groupFocus(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.focused }, transform)

/** Supply the same enabled value to group and the native control. */
public fun Modifier.groupDisabled(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.disabled }, transform)

public fun Modifier.groupChecked(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.checked }, transform)

public fun Modifier.groupSelected(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.selected }, transform)

public fun Modifier.groupInvalid(
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = groupVariant(name, { it.invalid }, transform)

// Stays composed: evaluates a user-supplied @Composable transform lambda from a non-@Composable
// Modifier extension.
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
public fun Modifier.groupWhen(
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
