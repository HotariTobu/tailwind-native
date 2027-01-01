package io.github.hotaritobu.tailwind.jetpackcompose

import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.InteractionSource
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.Snapshot
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle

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
class TWPeerScope internal constructor() {
    private val entries = mutableStateMapOf<Any, TWPeerEntry>()

    internal fun update(id: Any, entry: TWPeerEntry) {
        Snapshot.withoutReadObservation { if (entries[id] != entry) entries[id] = entry }
    }

    internal fun remove(id: Any) {
        entries.remove(id)
    }

    /** Equal native collection positions never precede each other. */
    fun matches(condition: TW.PeerCondition, before: Int, name: String? = null): Boolean {
        require(before >= 0) { "Peer position must be nonnegative" }
        return entries.values.any { it.index < before && it.name == name && it.matches(condition) }
    }
}

@Composable fun TW.rememberPeerScope(): TWPeerScope = remember { TWPeerScope() }

/**
 * Supply the native collection position and the same source/enabled values as the original control.
 * Optional input flags come from the actual native control/binding; unknown validation matches
 * neither Valid nor Invalid. Empty describes structural content; PlaceholderShown describes a
 * native prompt. A reusable modifier applied at separate sites gets a separate registration.
 */
fun Modifier.peer(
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
    return composed {
        val id = remember { Any() }
        val ownSource = remember { MutableInteractionSource() }
        val interactions = source ?: ownSource
        val hovered by interactions.collectIsHoveredAsState()
        val pressed by interactions.collectIsPressedAsState()
        val sourceFocused by interactions.collectIsFocusedAsState()
        var nativeFocused by remember { mutableStateOf(false) }
        val entry =
            TWPeerEntry(
                index,
                name,
                hovered,
                pressed,
                if (source == null) nativeFocused else sourceFocused,
                !enabled,
                checked,
                selected,
                invalid,
                empty,
                placeholderShown,
                readOnly,
                required,
            )
        scope.update(id, entry)
        DisposableEffect(scope) { onDispose { scope.remove(id) } }
        if (source == null)
            hoverable(ownSource, enabled).onFocusChanged { nativeFocused = it.isFocused }
        else this
    }
}

/** The complete condition must match one earlier peer in this native collection's owner. */
@Composable
fun Modifier.peerWhen(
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
fun TextStyle.peerWhen(
    condition: TW.PeerCondition,
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable TextStyle.() -> TextStyle,
): TextStyle = variant(scope.matches(condition, index, name)) { transform() }

@Composable
fun SpanStyle.peerWhen(
    condition: TW.PeerCondition,
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable SpanStyle.() -> SpanStyle,
): SpanStyle = variant(scope.matches(condition, index, name)) { transform() }

@Composable
fun ParagraphStyle.peerWhen(
    condition: TW.PeerCondition,
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(scope.matches(condition, index, name)) { transform() }

@Composable
fun Modifier.peerHover(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Hover, scope, index, name, transform)

@Composable
fun Modifier.peerPressed(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Pressed, scope, index, name, transform)

@Composable
fun Modifier.peerFocus(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Focus, scope, index, name, transform)

@Composable
fun Modifier.peerDisabled(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Disabled, scope, index, name, transform)

@Composable
fun Modifier.peerChecked(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Checked, scope, index, name, transform)

@Composable
fun Modifier.peerSelected(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Selected, scope, index, name, transform)

@Composable
fun Modifier.peerInvalid(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Invalid, scope, index, name, transform)

@Composable
fun Modifier.peerValid(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Valid, scope, index, name, transform)

@Composable
fun Modifier.peerEmpty(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Empty, scope, index, name, transform)

@Composable
fun Modifier.peerReadOnly(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.ReadOnly, scope, index, name, transform)

@Composable
fun Modifier.peerRequired(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.Required, scope, index, name, transform)

@Composable
fun Modifier.peerPlaceholderShown(
    scope: TWPeerScope,
    index: Int,
    name: String? = null,
    transform: @Composable Modifier.() -> Modifier,
) = peerWhen(TW.PeerCondition.PlaceholderShown, scope, index, name, transform)
