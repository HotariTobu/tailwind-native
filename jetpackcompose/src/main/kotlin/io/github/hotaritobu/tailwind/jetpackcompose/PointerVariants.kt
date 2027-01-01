package io.github.hotaritobu.tailwind.jetpackcompose

import android.hardware.input.InputManager
import android.os.Handler
import android.os.Looper
import android.view.InputDevice
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle

internal data class TWPointerCapabilities(val fine: Boolean, val coarse: Boolean) {
    val none: Boolean
        get() = !fine && !coarse

    // Android browsers prefer touch for the primary pointer on hybrid devices.
    val primaryFine: Boolean
        get() = fine && !coarse
}

internal fun pointerCapabilities(manager: InputManager): TWPointerCapabilities {
    var fine = false
    var coarse = false
    for (id in manager.inputDeviceIds) {
        val device = manager.getInputDevice(id) ?: continue
        fine =
            fine ||
                device.supportsSource(InputDevice.SOURCE_MOUSE) ||
                device.supportsSource(InputDevice.SOURCE_TOUCHPAD) ||
                device.supportsSource(InputDevice.SOURCE_STYLUS) ||
                device.supportsSource(InputDevice.SOURCE_BLUETOOTH_STYLUS) ||
                device.supportsSource(InputDevice.SOURCE_TRACKBALL) ||
                device.supportsSource(InputDevice.SOURCE_MOUSE_RELATIVE)
        coarse = coarse || device.supportsSource(InputDevice.SOURCE_TOUCHSCREEN)
    }
    return TWPointerCapabilities(fine, coarse)
}

@Composable
private fun systemPointerCapabilities(): TWPointerCapabilities {
    val context = LocalContext.current
    val manager = remember(context) { context.getSystemService(InputManager::class.java) }
    val capabilities by
        produceState(pointerCapabilities(manager), manager) {
            val listener =
                object : InputManager.InputDeviceListener {
                    override fun onInputDeviceAdded(deviceId: Int) {
                        value = pointerCapabilities(manager)
                    }

                    override fun onInputDeviceRemoved(deviceId: Int) {
                        value = pointerCapabilities(manager)
                    }

                    override fun onInputDeviceChanged(deviceId: Int) {
                        value = pointerCapabilities(manager)
                    }
                }
            manager.registerInputDeviceListener(listener, Handler(Looper.getMainLooper()))
            value = pointerCapabilities(manager)
            awaitDispose { manager.unregisterInputDeviceListener(listener) }
        }
    return capabilities
}

/** Matches a fine primary pointer. A touchscreen takes precedence when both are available. */
@Composable
public fun Modifier.pointerFine(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(systemPointerCapabilities().primaryFine) { transform() }

@Composable
public fun Modifier.pointerCoarse(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(systemPointerCapabilities().coarse) { transform() }

@Composable
public fun Modifier.pointerNone(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(systemPointerCapabilities().none) { transform() }

@Composable
public fun TextStyle.pointerFine(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(systemPointerCapabilities().primaryFine) { transform() }

@Composable
public fun TextStyle.pointerCoarse(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(systemPointerCapabilities().coarse) { transform() }

@Composable
public fun TextStyle.pointerNone(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(systemPointerCapabilities().none) { transform() }

@Composable
public fun SpanStyle.pointerFine(transform: @Composable SpanStyle.() -> SpanStyle): SpanStyle =
    variant(systemPointerCapabilities().primaryFine) { transform() }

@Composable
public fun SpanStyle.pointerCoarse(transform: @Composable SpanStyle.() -> SpanStyle): SpanStyle =
    variant(systemPointerCapabilities().coarse) { transform() }

@Composable
public fun SpanStyle.pointerNone(transform: @Composable SpanStyle.() -> SpanStyle): SpanStyle =
    variant(systemPointerCapabilities().none) { transform() }

@Composable
public fun ParagraphStyle.pointerFine(
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(systemPointerCapabilities().primaryFine) { transform() }

@Composable
public fun ParagraphStyle.pointerCoarse(
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(systemPointerCapabilities().coarse) { transform() }

@Composable
public fun ParagraphStyle.pointerNone(
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(systemPointerCapabilities().none) { transform() }

/** Matches any available accurate pointing device, independently of keyboard input mode. */
@Composable
public fun Modifier.anyPointerFine(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(systemPointerCapabilities().fine) { transform() }

/** Fine and coarse may both match when, for example, a touchscreen and mouse are available. */
@Composable
public fun Modifier.anyPointerCoarse(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(systemPointerCapabilities().coarse) { transform() }

@Composable
public fun Modifier.anyPointerNone(transform: @Composable Modifier.() -> Modifier): Modifier =
    variant(systemPointerCapabilities().none) { transform() }

@Composable
public fun TextStyle.anyPointerFine(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(systemPointerCapabilities().fine) { transform() }

@Composable
public fun TextStyle.anyPointerCoarse(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(systemPointerCapabilities().coarse) { transform() }

@Composable
public fun TextStyle.anyPointerNone(transform: @Composable TextStyle.() -> TextStyle): TextStyle =
    variant(systemPointerCapabilities().none) { transform() }

@Composable
public fun SpanStyle.anyPointerFine(transform: @Composable SpanStyle.() -> SpanStyle): SpanStyle =
    variant(systemPointerCapabilities().fine) { transform() }

@Composable
public fun SpanStyle.anyPointerCoarse(transform: @Composable SpanStyle.() -> SpanStyle): SpanStyle =
    variant(systemPointerCapabilities().coarse) { transform() }

@Composable
public fun SpanStyle.anyPointerNone(transform: @Composable SpanStyle.() -> SpanStyle): SpanStyle =
    variant(systemPointerCapabilities().none) { transform() }

@Composable
public fun ParagraphStyle.anyPointerFine(
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(systemPointerCapabilities().fine) { transform() }

@Composable
public fun ParagraphStyle.anyPointerCoarse(
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(systemPointerCapabilities().coarse) { transform() }

@Composable
public fun ParagraphStyle.anyPointerNone(
    transform: @Composable ParagraphStyle.() -> ParagraphStyle,
): ParagraphStyle = variant(systemPointerCapabilities().none) { transform() }
