package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.interaction.FocusInteraction
import androidx.compose.foundation.interaction.HoverInteraction
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusEventModifierNode
import androidx.compose.ui.focus.FocusState
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.platform.InspectorInfo
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

internal data class TWPeerEntry(
    val index: Int,
    val name: String?,
    val hovered: Boolean,
    val pressed: Boolean,
    val focused: Boolean,
    val disabled: Boolean,
    val checked: Boolean,
    val selected: Boolean,
    val invalid: Boolean?,
    val empty: Boolean?,
    val placeholderShown: Boolean?,
    val readOnly: Boolean?,
    val required: Boolean?,
) {
    fun matches(condition: TW.PeerCondition): Boolean =
        when (condition) {
            TW.PeerCondition.Hover -> hovered
            TW.PeerCondition.Pressed -> pressed
            TW.PeerCondition.Focus -> focused
            TW.PeerCondition.Disabled -> disabled
            TW.PeerCondition.Checked -> checked
            TW.PeerCondition.Selected -> selected
            TW.PeerCondition.Invalid -> invalid == true
            TW.PeerCondition.Valid -> invalid == false
            TW.PeerCondition.Empty -> empty == true
            TW.PeerCondition.PlaceholderShown -> placeholderShown == true
            TW.PeerCondition.ReadOnly -> readOnly == true
            TW.PeerCondition.Required -> required == true
            is TW.PeerCondition.Not -> !matches(condition.condition)
            is TW.PeerCondition.All -> condition.conditions.all(::matches)
            is TW.PeerCondition.Any -> condition.conditions.any(::matches)
        }
}

/** One remembered owner for a native sibling collection; there is no global registration. */
@Stable
public class TWPeerScope internal constructor() {
    private val entries = mutableStateMapOf<Any, TWPeerEntry>()

    internal fun update(id: Any, entry: TWPeerEntry) {
        Snapshot.withoutReadObservation { if (entries[id] != entry) entries[id] = entry }
    }

    internal fun remove(id: Any) {
        entries.remove(id)
    }

    /** Equal native collection positions never precede each other. */
    public fun matches(condition: TW.PeerCondition, before: Int, name: String? = null): Boolean {
        require(before >= 0) { "Peer position must be nonnegative" }
        return entries.values.any { it.index < before && it.name == name && it.matches(condition) }
    }
}

@Composable public fun TW.rememberPeerScope(): TWPeerScope = remember { TWPeerScope() }

/**
 * Supply the native collection position and the same source/enabled values as the original control.
 * Optional input flags come from the actual native control/binding; unknown validation matches
 * neither Valid nor Invalid. Empty describes structural content; PlaceholderShown describes a
 * native prompt. A reusable modifier applied at separate sites gets a separate registration.
 */
public fun Modifier.peer(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    source: InteractionSource? = null,
    enabled: Boolean = true,
    checked: Boolean = false,
    selected: Boolean = false,
    invalid: Boolean? = null,
    empty: Boolean? = null,
    placeholderShown: Boolean? = null,
    readOnly: Boolean? = null,
    required: Boolean? = null,
): Modifier {
    require(index >= 0) { "Peer position must be nonnegative" }
    return then(
        TWPeerElement(
            scope = scope,
            index = index,
            name = name,
            source = source,
            enabled = enabled,
            checked = checked,
            selected = selected,
            invalid = invalid,
            empty = empty,
            placeholderShown = placeholderShown,
            readOnly = readOnly,
            required = required,
        ),
    )
}

private data class TWPeerElement(
    val scope: TWPeerScope,
    val index: Int,
    val name: String?,
    val source: InteractionSource?,
    val enabled: Boolean,
    val checked: Boolean,
    val selected: Boolean,
    val invalid: Boolean?,
    val empty: Boolean?,
    val placeholderShown: Boolean?,
    val readOnly: Boolean?,
    val required: Boolean?,
) : ModifierNodeElement<TWPeerNode>() {
    override fun create() =
        TWPeerNode(
            scope = scope,
            index = index,
            peerName = name,
            source = source,
            enabled = enabled,
            checked = checked,
            selected = selected,
            invalid = invalid,
            empty = empty,
            placeholderShown = placeholderShown,
            readOnly = readOnly,
            required = required,
        )

    override fun update(node: TWPeerNode) {
        node.update(
            scope = scope,
            index = index,
            name = name,
            source = source,
            enabled = enabled,
            checked = checked,
            selected = selected,
            invalid = invalid,
            empty = empty,
            placeholderShown = placeholderShown,
            readOnly = readOnly,
            required = required,
        )
    }

    override fun InspectorInfo.inspectableProperties() {
        name = "peer"
        properties["index"] = index
        properties["name"] = this@TWPeerElement.name
        properties["enabled"] = enabled
        properties["checked"] = checked
        properties["selected"] = selected
    }
}

private class TWPeerNode(
    private var scope: TWPeerScope,
    private var index: Int,
    private var peerName: String?,
    private var source: InteractionSource?,
    private var enabled: Boolean,
    private var checked: Boolean,
    private var selected: Boolean,
    private var invalid: Boolean?,
    private var empty: Boolean?,
    private var placeholderShown: Boolean?,
    private var readOnly: Boolean?,
    private var required: Boolean?,
) : Modifier.Node(), PointerInputModifierNode, FocusEventModifierNode {
    private var ownHovered = false
    private var nativeFocused = false
    private var sourceHovered = false
    private var sourcePressed = false
    private var sourceFocused = false
    private var collectJob: Job? = null

    private fun currentEntry(): TWPeerEntry =
        TWPeerEntry(
            index = index,
            name = peerName,
            hovered = if (source == null) ownHovered else sourceHovered,
            pressed = if (source == null) false else sourcePressed,
            focused = if (source == null) nativeFocused else sourceFocused,
            disabled = !enabled,
            checked = checked,
            selected = selected,
            invalid = invalid,
            empty = empty,
            placeholderShown = placeholderShown,
            readOnly = readOnly,
            required = required,
        )

    private fun publish() {
        if (isAttached) {
            scope.update(this, currentEntry())
        }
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
        scope: TWPeerScope,
        index: Int,
        name: String?,
        source: InteractionSource?,
        enabled: Boolean,
        checked: Boolean,
        selected: Boolean,
        invalid: Boolean?,
        empty: Boolean?,
        placeholderShown: Boolean?,
        readOnly: Boolean?,
        required: Boolean?,
    ) {
        if (this.scope !== scope) {
            this.scope.remove(this)
            this.scope = scope
        }
        val sourceChanged = this.source !== source
        this.index = index
        this.peerName = name
        this.source = source
        this.enabled = enabled
        this.checked = checked
        this.selected = selected
        this.invalid = invalid
        this.empty = empty
        this.placeholderShown = placeholderShown
        this.readOnly = readOnly
        this.required = required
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
        nativeFocused = false
        sourceHovered = false
        sourcePressed = false
        sourceFocused = false
        scope.remove(this)
    }

    override fun onFocusEvent(focusState: FocusState) {
        if (source == null && nativeFocused != focusState.isFocused) {
            nativeFocused = focusState.isFocused
            publish()
        }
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

/** The complete condition must match one earlier peer in this native collection's owner. */
@Composable
public fun Modifier.peerWhen(
    condition: TW.PeerCondition,
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier {
    require(index >= 0) { "Peer position must be nonnegative" }
    return variant(scope.matches(condition, index, name)) { transform() }
}

@Composable
public fun TextStyle.peerWhen(
    condition: TW.PeerCondition,
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle = variant(scope.matches(condition, index, name)) { transform() }

@Composable
public fun SpanStyle.peerWhen(
    condition: TW.PeerCondition,
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable SpanStyle.() -> SpanStyle,
): SpanStyle = variant(scope.matches(condition, index, name)) { transform() }

@Composable
public fun ParagraphStyle.peerWhen(
    condition: TW.PeerCondition,
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(scope.matches(condition, index, name)) { transform() }

@Composable
public fun Modifier.peerHover(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Hover, scope, index, name, transform)

@Composable
public fun Modifier.peerPressed(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Pressed, scope, index, name, transform)

@Composable
public fun Modifier.peerFocus(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Focus, scope, index, name, transform)

@Composable
public fun Modifier.peerDisabled(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Disabled, scope, index, name, transform)

@Composable
public fun Modifier.peerChecked(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Checked, scope, index, name, transform)

@Composable
public fun Modifier.peerSelected(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Selected, scope, index, name, transform)

@Composable
public fun Modifier.peerInvalid(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Invalid, scope, index, name, transform)

@Composable
public fun Modifier.peerValid(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Valid, scope, index, name, transform)

@Composable
public fun Modifier.peerEmpty(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Empty, scope, index, name, transform)

@Composable
public fun Modifier.peerReadOnly(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.ReadOnly, scope, index, name, transform)

@Composable
public fun Modifier.peerRequired(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.Required, scope, index, name, transform)

@Composable
public fun Modifier.peerPlaceholderShown(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
): Modifier = peerWhen(TW.PeerCondition.PlaceholderShown, scope, index, name, transform)
