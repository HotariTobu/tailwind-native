package dev.tailwind.nativeui.material3

import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.interaction.DragInteraction
import androidx.compose.foundation.interaction.Interaction
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ProgressIndicatorDefaults
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Original Material 3 controls using the public palette and color adapters. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class Material3AccentTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val controlNames = listOf("slider", "checkbox", "radio", "progress")
    private val callerInactive = Color(0xFF344B28)
    private val callerDisabled = Color(0xFFAF5743)
    private val source = Color.White.copy(alpha = .5f)
    private val expected = Color(0xFF808080)

    private class State {
        var slider = mutableStateOf(.65f)
        var checked = mutableStateOf(true)
        var selected = mutableStateOf(true)
        var progress = mutableStateOf(.6f)
        var calls = 0
        val sliderEvents = mutableListOf<Interaction>()
        val checkboxEvents = mutableListOf<Interaction>()
    }

    @Composable
    private fun Controls(
        tag: String,
        state: State,
        enabled: Boolean,
        color: Color?,
        useAdapter: Boolean = false,
        referenceMark: Color? = null,
        customPalette: Boolean = true,
        onSource: (MutableInteractionSource) -> Unit = {},
    ) {
        val interactions = remember { MutableInteractionSource() }
        val checkboxInteractions = remember { MutableInteractionSource() }
        LaunchedEffect(interactions) { interactions.interactions.collect { state.sliderEvents.add(it) } }
        LaunchedEffect(checkboxInteractions) { checkboxInteractions.interactions.collect { state.checkboxEvents.add(it) } }
        onSource(interactions)
        val accent = color ?: source
        val progressOriginal = if (customPalette) Color(0xFF8A5147) else ProgressIndicatorDefaults.linearColor
        val slider = if (!customPalette) SliderDefaults.colors() else SliderDefaults.colors(
            activeTrackColor = Color(0xFF86A746),
            inactiveTrackColor = callerInactive,
            disabledActiveTrackColor = callerDisabled,
        )
        val checkbox = if (!customPalette) CheckboxDefaults.colors() else CheckboxDefaults.colors(
            checkedColor = Color(0xFF789ADD),
            uncheckedColor = callerInactive,
            disabledCheckedColor = callerDisabled,
            checkmarkColor = Color.Black,
        )
        val radio = if (!customPalette) RadioButtonDefaults.colors() else RadioButtonDefaults.colors(
            selectedColor = Color(0xFF789ADD),
            unselectedColor = callerInactive,
            disabledSelectedColor = callerDisabled,
        )
        Column(Modifier.background(MaterialTheme.colorScheme.background).width(148.dp)) {
            // Capture paint from an equal in-window region. Slider semantics have a
            // wider touch envelope than their own measured content.
            Box(Modifier.fillMaxWidth().testTag("$tag-slider-paint").padding(horizontal = 12.dp)) {
                Slider(
                    value = state.slider.value,
                    onValueChange = { state.slider.value = it; state.calls++ },
                    modifier = Modifier.testTag("$tag-slider"),
                    enabled = enabled,
                    interactionSource = interactions,
                    colors = when {
                        useAdapter -> slider.accent(accent, active = color != null)
                        color != null -> slider.copy(thumbColor = color, activeTrackColor = color)
                        else -> slider
                    },
                )
            }
            Checkbox(
                checked = state.checked.value,
                onCheckedChange = { state.checked.value = it; state.calls++ },
                modifier = Modifier.testTag("$tag-checkbox"),
                enabled = enabled,
                interactionSource = checkboxInteractions,
                colors = when {
                    useAdapter -> checkbox.accent(accent, enabled, active = color != null)
                    color != null -> checkbox.copy(
                        checkedBoxColor = color, checkedBorderColor = color,
                        checkedCheckmarkColor = referenceMark ?: checkbox.checkedCheckmarkColor,
                    )
                    else -> checkbox
                },
            )
            RadioButton(
                selected = state.selected.value,
                onClick = { state.selected.value = !state.selected.value; state.calls++ },
                modifier = Modifier.testTag("$tag-radio"),
                enabled = enabled,
                colors = when {
                    useAdapter -> radio.accent(accent, active = color != null)
                    color != null -> radio.copy(selectedColor = color)
                    else -> radio
                },
            )
            LinearProgressIndicator(
                progress = { state.progress.value },
                modifier = Modifier.testTag("$tag-progress").width(112.dp),
                color = if (useAdapter) {
                    linearProgressAccent(accent, active = color != null, original = progressOriginal)
                } else color ?: progressOriginal,
                trackColor = if (customPalette) callerInactive else ProgressIndicatorDefaults.linearTrackColor,
            )
        }
    }

    private fun pixels(tag: String): IntArray {
        val paintTag = if (tag.endsWith("-slider")) "$tag-paint" else tag
        val image = compose.onNodeWithTag(paintTag).captureToImage()
        val pixels = image.toPixelMap()
        return IntArray(image.width * image.height) { pixels[it % image.width, it / image.width].toArgb() }
    }

    @Test fun stockNativeControlsKeepSlotsAndSemanticsAcrossAccentUpdates() =
        verifyNativeControls(customPalette = false)

    @Test fun customNativeControlsKeepSlotsAndSemanticsAcrossAccentUpdates() =
        verifyNativeControls(customPalette = true)

    private fun verifyNativeControls(customPalette: Boolean) {
        val active = mutableStateOf(false)
        val enabled = mutableStateOf(true)
        val target = State()
        val reference = State()
        lateinit var originalInteraction: MutableInteractionSource
        lateinit var currentInteraction: MutableInteractionSource
        compose.setContent {
            MaterialTheme(colorScheme = lightColorScheme(background = Color.Black)) {
                Row {
                    Controls(
                        "target", target, enabled.value, source.takeIf { active.value },
                        useAdapter = true, customPalette = customPalette,
                    ) {
                        currentInteraction = it
                    }
                    Controls(
                        "reference", reference, enabled.value, expected.takeIf { active.value && enabled.value },
                        customPalette = customPalette,
                    )
                }
            }
        }
        val ids = controlNames.associateWith { compose.onNodeWithTag("target-$it").fetchSemanticsNode().id }
        val stock = controlNames.associateWith { pixels("target-$it") }
        val baselineReference = controlNames.associateWith { pixels("reference-$it") }
        compose.runOnIdle { originalInteraction = currentInteraction }
        compose.runOnIdle { active.value = true }
        compose.waitForIdle()
        val activePaint = controlNames.associateWith { pixels("target-$it") }
        val activeReference = controlNames.associateWith { pixels("reference-$it") }
        fun Int.argbHex() = toUInt().toString(16)
        fun IntArray.histogram() = asSequence().groupingBy { it.argbHex() }.eachCount()
            .entries.sortedByDescending { it.value }.take(8)
        println("M3_ORACLE sdk=${Build.VERSION.SDK_INT} source=${source.toArgb().argbHex()} " +
            "resolved=${source.compositeOver(Color.Black).toArgb().argbHex()} expected=${expected.toArgb().argbHex()}")
        for (control in controlNames) {
            val rendered = activePaint.getValue(control)
            val nativeReference = activeReference.getValue(control)
            val targetBounds = compose.onNodeWithTag("target-$control").fetchSemanticsNode().boundsInWindow
            val referenceBounds = compose.onNodeWithTag("reference-$control").fetchSemanticsNode().boundsInWindow
            val matches = stock.getValue(control).contentEquals(baselineReference.getValue(control))
            println("M3_ORACLE control=$control stockMatch=$matches target=$targetBounds reference=$referenceBounds " +
                "targetPixels=${rendered.size} referencePixels=${nativeReference.size} " +
                "targetInk=${rendered.histogram()} referenceInk=${nativeReference.histogram()}")
        }
        for (control in controlNames) {
            val rendered = activePaint.getValue(control)
            assertTrue("$control independent native baseline matches exactly",
                stock.getValue(control).contentEquals(baselineReference.getValue(control)))
            assertTrue("$control changed on original native draw", !stock.getValue(control).contentEquals(rendered))
            assertTrue("$control exact authored native reference", activeReference.getValue(control).contentEquals(rendered))
            assertTrue("$control has independent expected native RGB", rendered.contains(expected.toArgb()))
        }

        val sliders = listOf("target", "reference").map { tag ->
            checkNotNull(compose.onNodeWithTag("$tag-slider").fetchSemanticsNode().config[SemanticsActions.SetProgress].action)
        }
        val clicks = listOf("target", "reference").flatMap { tag ->
            listOf("checkbox", "radio").map { control ->
                checkNotNull(compose.onNodeWithTag("$tag-$control").fetchSemanticsNode().config[SemanticsActions.OnClick].action)
            }
        }
        compose.runOnIdle {
            sliders.forEach { assertTrue(it(.31f)) }
            clicks.forEach { assertTrue(it()) }
            assertSame(originalInteraction, currentInteraction)
            for (state in listOf(target, reference)) {
                assertEquals(.31f, state.slider.value, 0f)
                assertEquals(false, state.checked.value)
                assertEquals(false, state.selected.value)
                assertEquals(3, state.calls)
            }
        }
        compose.mainClock.advanceTimeBy(1_000)
        compose.waitForIdle()
        for (control in listOf("checkbox", "radio")) {
            if (customPalette) {
                assertTrue("$control unchecked keeps caller color", pixels("target-$control").contains(callerInactive.toArgb()))
            }
            assertTrue("$control unchecked still matches native reference",
                pixels("target-$control").contentEquals(pixels("reference-$control")))
        }

        compose.runOnIdle {
            enabled.value = false
            for (state in listOf(target, reference)) {
                state.checked.value = true
                state.selected.value = true
            }
        }
        compose.mainClock.advanceTimeBy(1_000)
        compose.waitForIdle()
        for (control in listOf("slider", "checkbox", "radio")) {
            compose.onNodeWithTag("target-$control").assertIsNotEnabled()
            assertTrue("$control disabled exact", pixels("target-$control").contentEquals(pixels("reference-$control")))
        }
        assertEquals(Role.Checkbox, compose.onNodeWithTag("target-checkbox").fetchSemanticsNode().config[SemanticsProperties.Role])
        assertEquals(Role.RadioButton, compose.onNodeWithTag("target-radio").fetchSemanticsNode().config[SemanticsProperties.Role])
        assertEquals(ProgressBarRangeInfo(.6f, 0f..1f), compose.onNodeWithTag("target-progress").fetchSemanticsNode().config[SemanticsProperties.ProgressBarRangeInfo])

        compose.runOnIdle {
            enabled.value = true
            active.value = false
            target.slider.value = .65f
            target.checked.value = true
            target.selected.value = true
        }
        compose.mainClock.advanceTimeBy(1_000)
        compose.waitForIdle()
        for (control in controlNames) {
            assertEquals("Original semantics owner", ids.getValue(control), compose.onNodeWithTag("target-$control").fetchSemanticsNode().id)
            assertTrue("$control exact auto restoration", stock.getValue(control).contentEquals(pixels("target-$control")))
        }
    }
    @Test fun checkboxAdjustsOnlyNecessaryMarkAndRestoresDisabledPalette() {
        val color = mutableStateOf<Color?>(Color.Black)
        val enabled = mutableStateOf(true)
        val target = State()
        val reference = State()
        val adjustedTransparent = Color(0xFF949494)
        compose.setContent {
            MaterialTheme(colorScheme = lightColorScheme(background = Color.White)) {
                Row {
                    Controls("target", target, enabled.value, color.value, useAdapter = true)
                    Controls(
                        "reference", reference, enabled.value,
                        when {
                            !enabled.value -> null
                            color.value == Color.Transparent -> adjustedTransparent
                            else -> color.value
                        },
                        referenceMark = Color.White.takeIf { color.value == Color.Black },
                    )
                }
            }
        }
        val node = compose.onNodeWithTag("target-checkbox")
        val id = node.fetchSemanticsNode().id
        val active = pixels("target-checkbox")
        assertTrue(active.contains(Color.Black.toArgb()))
        assertTrue(active.contentEquals(pixels("reference-checkbox")))
        compose.runOnIdle { color.value = Color.Transparent }
        compose.mainClock.advanceTimeBy(1_000)
        val visible = pixels("target-checkbox")
        assertTrue("Transparent accent gains visible native ink", visible.contains(adjustedTransparent.toArgb()))
        assertTrue(visible.contentEquals(pixels("reference-checkbox")))
        compose.runOnIdle { color.value = Color.Black; enabled.value = false }
        compose.mainClock.advanceTimeBy(1_000)
        node.assertIsNotEnabled()
        assertEquals(id, node.fetchSemanticsNode().id)
        assertTrue("Disabled mark uses the original Material3 1.4 palette",
            pixels("target-checkbox").contentEquals(pixels("reference-checkbox")))
    }

    @Test fun nativePressAndDragContinueThroughAccentChange() {
        val color = mutableStateOf<Color?>(null)
        val state = State()
        lateinit var originalSource: MutableInteractionSource
        lateinit var currentSource: MutableInteractionSource
        compose.setContent {
            MaterialTheme(colorScheme = lightColorScheme(background = Color.Black)) {
                Controls("target", state, true, color.value, useAdapter = true) { currentSource = it }
            }
        }
        val checkbox = compose.onNodeWithTag("target-checkbox")
        val checkboxId = checkbox.fetchSemanticsNode().id
        compose.runOnIdle { originalSource = currentSource }
        checkbox.performTouchInput { down(center) }
        val press = compose.runOnIdle { state.checkboxEvents.filterIsInstance<PressInteraction.Press>().single() }
        compose.runOnIdle { color.value = source }
        compose.waitForIdle()
        assertEquals(checkboxId, checkbox.fetchSemanticsNode().id)
        checkbox.performTouchInput { up() }
        compose.runOnIdle {
            assertSame(press, state.checkboxEvents.filterIsInstance<PressInteraction.Release>().single().press)
            assertTrue(state.checkboxEvents.none { it is PressInteraction.Cancel })
            assertEquals(false, state.checked.value)
        }

        val slider = compose.onNodeWithTag("target-slider")
        val sliderId = slider.fetchSemanticsNode().id
        slider.performTouchInput {
            down(center)
            moveBy(Offset(-20f, 0f))
        }
        val drag = compose.runOnIdle { state.sliderEvents.filterIsInstance<DragInteraction.Start>().single() }
        val intermediate = compose.runOnIdle { state.slider.value }
        compose.runOnIdle { color.value = null }
        slider.performTouchInput {
            moveBy(Offset(40f, 0f))
            up()
        }
        compose.runOnIdle {
            assertSame(originalSource, currentSource)
            assertSame(drag, state.sliderEvents.filterIsInstance<DragInteraction.Stop>().single().start)
            assertTrue(state.sliderEvents.none { it is DragInteraction.Cancel })
            assertTrue("The original slider accepts a later move during the same drag", state.slider.value > intermediate)
        }
        assertEquals(sliderId, slider.fetchSemanticsNode().id)
    }

    @Test fun indeterminateProgressKeepsNativeAnimationAndRange() {
        val active = mutableStateOf(false)
        compose.mainClock.autoAdvance = false
        compose.setContent {
            MaterialTheme(colorScheme = lightColorScheme(background = Color.Black)) {
                Row(Modifier.background(Color.Black)) {
                    LinearProgressIndicator(
                        modifier = Modifier.testTag("target-indeterminate").width(112.dp),
                        color = linearProgressAccent(source, active.value),
                        trackColor = callerInactive,
                    )
                    LinearProgressIndicator(
                        modifier = Modifier.testTag("reference-indeterminate").width(112.dp),
                        color = if (active.value) expected else ProgressIndicatorDefaults.linearColor,
                        trackColor = callerInactive,
                    )
                }
            }
        }
        compose.mainClock.advanceTimeBy(128)
        val node = compose.onNodeWithTag("target-indeterminate")
        val id = node.fetchSemanticsNode().id
        assertEquals(ProgressBarRangeInfo.Indeterminate, node.fetchSemanticsNode().config[SemanticsProperties.ProgressBarRangeInfo])
        val original = pixels("target-indeterminate")
        assertTrue(original.contentEquals(pixels("reference-indeterminate")))
        compose.runOnIdle { active.value = true }
        compose.mainClock.advanceTimeBy(160)
        val first = pixels("target-indeterminate")
        assertTrue(first.contains(expected.toArgb()))
        assertTrue(first.contentEquals(pixels("reference-indeterminate")))
        compose.mainClock.advanceTimeBy(160)
        val second = pixels("target-indeterminate")
        assertTrue("Actual indicator segment advances", !first.contentEquals(second))
        assertTrue(second.contentEquals(pixels("reference-indeterminate")))
        compose.runOnIdle { active.value = false }
        compose.mainClock.advanceTimeBy(64)
        assertEquals(id, node.fetchSemanticsNode().id)
        assertTrue(pixels("target-indeterminate").contentEquals(pixels("reference-indeterminate")))
    }

    private enum class CircularAccentPhase { Default, Active, InactiveCustom, Unspecified, CustomCanvas }

    private class CircularCapture {
        val showTarget = mutableStateOf(false)
        var drawn: Boolean? = null
    }

    private fun Modifier.selectCircularPaint(capture: CircularCapture, target: Boolean) = drawWithContent {
        if (capture.showTarget.value == target) {
            capture.drawn = target
            drawContent()
        }
    }

    private fun circularFrame(stage: String, capture: CircularCapture, target: Boolean): IntArray {
        val bounds = compose.onNodeWithTag(stage).fetchSemanticsNode().boundsInWindow
        return compose.runOnIdle {
            capture.showTarget.value = target
            capture.drawn = null
            val view = compose.activity.window.decorView
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try {
                view.draw(Canvas(bitmap))
                assertEquals("Selected original indicator drew in this capture", target, capture.drawn)
                val width = bounds.width.roundToInt()
                val height = bounds.height.roundToInt()
                IntArray(width * height).also {
                    bitmap.getPixels(it, 0, width, bounds.left.roundToInt(), bounds.top.roundToInt(), width, height)
                }
            } finally {
                bitmap.recycle()
            }
        }
    }

    @Test fun determinateCircularProgressKeepsNativeRangeAndPaintAcrossAccents() {
        val capture = CircularCapture()
        val phase = mutableStateOf(CircularAccentPhase.Default)
        val progress = mutableStateOf(.25f)
        val original = Color(0xFF8A5147)
        val customCanvasExpected = Color(0xFFFF8080)
        compose.setContent {
            MaterialTheme(colorScheme = lightColorScheme(primary = Color(0xFF157DC1), background = Color.Black)) {
                // Both native rings draw at the same device coordinates, avoiding
                // position-dependent antialiasing in the captured comparison.
                Box(Modifier.background(Color.Black).testTag("circular-stage")) {
                    val accent = when (phase.value) {
                        CircularAccentPhase.Default -> circularProgressAccent(source, active = false)
                        CircularAccentPhase.Active -> circularProgressAccent(source)
                        CircularAccentPhase.InactiveCustom -> circularProgressAccent(source, active = false,
                            original = original, canvas = Color.Unspecified)
                        CircularAccentPhase.Unspecified -> circularProgressAccent(Color.Unspecified,
                            original = original, canvas = Color.Unspecified)
                        CircularAccentPhase.CustomCanvas -> circularProgressAccent(source, canvas = Color.Red)
                    }
                    val nativeColor = when (phase.value) {
                        CircularAccentPhase.Default -> ProgressIndicatorDefaults.circularColor
                        CircularAccentPhase.Active -> expected
                        CircularAccentPhase.InactiveCustom, CircularAccentPhase.Unspecified -> original
                        CircularAccentPhase.CustomCanvas -> customCanvasExpected
                    }
                    CircularProgressIndicator(
                        progress = { progress.value },
                        modifier = Modifier.testTag("target-circular").selectCircularPaint(capture, target = true),
                        color = accent, trackColor = callerInactive, strokeWidth = 5.dp,
                    )
                    CircularProgressIndicator(
                        progress = { progress.value },
                        modifier = Modifier.testTag("reference-circular").selectCircularPaint(capture, target = false),
                        color = nativeColor, trackColor = callerInactive, strokeWidth = 5.dp,
                    )
                }
            }
        }
        val target = compose.onNodeWithTag("target-circular")
        val reference = compose.onNodeWithTag("reference-circular")
        val originalId = target.fetchSemanticsNode().id
        val phases = listOf(
            CircularAccentPhase.Default to .25f,
            CircularAccentPhase.Active to .65f,
            CircularAccentPhase.InactiveCustom to .4f,
            CircularAccentPhase.Unspecified to .8f,
            CircularAccentPhase.CustomCanvas to .55f,
            CircularAccentPhase.Default to .25f,
        )
        for ((accentPhase, value) in phases) {
            compose.runOnIdle { phase.value = accentPhase; progress.value = value }
            val node = target.fetchSemanticsNode()
            val nativeNode = reference.fetchSemanticsNode()
            assertEquals(originalId, node.id)
            val nativeRange = nativeNode.config[SemanticsProperties.ProgressBarRangeInfo]
            assertEquals(ProgressBarRangeInfo(value, 0f..1f), nativeRange)
            assertEquals(nativeRange, node.config[SemanticsProperties.ProgressBarRangeInfo])
            val native = circularFrame("circular-stage", capture, target = false)
            val nativeColor = when (accentPhase) {
                CircularAccentPhase.Default -> Color(0xFF157DC1)
                CircularAccentPhase.Active -> expected
                CircularAccentPhase.InactiveCustom, CircularAccentPhase.Unspecified -> original
                CircularAccentPhase.CustomCanvas -> customCanvasExpected
            }
            assertTrue("Native indicator paints its progress color for $accentPhase", native.contains(nativeColor.toArgb()))
            assertTrue("Native indicator paints its track for $accentPhase", native.contains(callerInactive.toArgb()))
            assertArrayEquals("Determinate circular progress $accentPhase", native,
                circularFrame("circular-stage", capture, target = true))
        }
    }

    @Test fun indeterminateCircularProgressKeepsNativePhaseAndSemantics() {
        val active = mutableStateOf(false)
        val capture = CircularCapture()
        compose.mainClock.autoAdvance = false
        compose.setContent {
            MaterialTheme(colorScheme = lightColorScheme(background = Color.Black)) {
                Box(Modifier.background(Color.Black).testTag("circular-motion-stage")) {
                    CircularProgressIndicator(
                        modifier = Modifier.testTag("target-circular-indeterminate").selectCircularPaint(capture, target = true),
                        color = circularProgressAccent(source, active.value), trackColor = callerInactive,
                    )
                    CircularProgressIndicator(
                        modifier = Modifier.testTag("reference-circular-indeterminate").selectCircularPaint(capture, target = false),
                        color = if (active.value) expected else ProgressIndicatorDefaults.circularColor,
                        trackColor = callerInactive,
                    )
                }
            }
        }
        compose.mainClock.advanceTimeBy(128)
        val target = compose.onNodeWithTag("target-circular-indeterminate")
        val reference = compose.onNodeWithTag("reference-circular-indeterminate")
        val originalId = target.fetchSemanticsNode().id
        fun compareNativeFrame(): IntArray {
            val node = target.fetchSemanticsNode()
            assertEquals(originalId, node.id)
            val nativeRange = reference.fetchSemanticsNode().config[SemanticsProperties.ProgressBarRangeInfo]
            assertEquals(ProgressBarRangeInfo.Indeterminate, nativeRange)
            assertEquals(nativeRange, node.config[SemanticsProperties.ProgressBarRangeInfo])
            // These draw-only switches leave both native animation clocks running
            // at the same controlled frame and preserve their mounted semantics.
            val native = circularFrame("circular-motion-stage", capture, target = false)
            val actual = circularFrame("circular-motion-stage", capture, target = true)
            assertArrayEquals(native, actual)
            return actual
        }
        compareNativeFrame()
        compose.runOnIdle { active.value = true }
        compose.mainClock.advanceTimeBy(160)
        val first = compareNativeFrame()
        assertTrue(first.contains(expected.toArgb()))
        compose.mainClock.advanceTimeBy(160)
        val second = compareNativeFrame()
        assertTrue("The original circular indicator advances", !first.contentEquals(second))
        compose.runOnIdle { active.value = false }
        compose.mainClock.advanceTimeBy(64)
        compareNativeFrame()
    }

}
