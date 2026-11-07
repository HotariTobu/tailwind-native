package dev.tailwind.nativeui

import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.BlendMode
import android.graphics.BlendModeColorFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.graphics.drawable.RippleDrawable
import android.graphics.drawable.ScaleDrawable
import android.graphics.drawable.StateListDrawable
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.ContextThemeWrapper
import android.view.InputDevice
import android.view.MotionEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.SeekBar
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color as ComposeColor
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Stock Material SeekBar primary-track paint and original native interaction. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeSeekBarAccentProbeTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private val backdrop = Color.rgb(95, 37, 121)
    private val ink = Color.rgb(230, 81, 19)

    private fun SeekBar.primaryTrack(): GradientDrawable {
        val layers = progressDrawable as LayerDrawable
        val scale = layers.findDrawableByLayerId(android.R.id.progress) as ScaleDrawable
        val selector = scale.drawable as StateListDrawable
        val enabled = selector.findStateDrawableIndex(intArrayOf(android.R.attr.state_enabled))
        val disabled = selector.findStateDrawableIndex(intArrayOf(-android.R.attr.state_enabled))
        assertNotEquals(-1, enabled)
        assertNotEquals(enabled, disabled)
        return selector.getStateDrawable(enabled) as GradientDrawable
    }

    private fun bitmap(width: Int, height: Int, draw: (Canvas) -> Unit): IntArray {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        return try {
            draw(Canvas(bitmap))
            IntArray(width * height).also { bitmap.getPixels(it, 0, width, 0, 0, width, height) }
        } finally {
            bitmap.recycle()
        }
    }

    private fun SeekBar.pixels() = bitmap(width, height) {
        it.drawColor(backdrop)
        draw(it)
    }

    private fun SeekBar.interior(pixels: IntArray) = pixels[(height / 2) * width + width / 3]

    private fun SeekBar.themeColor(attribute: Int): Int {
        val attributes = context.obtainStyledAttributes(intArrayOf(attribute))
        return try {
            check(attributes.hasValue(0))
            attributes.getColor(0, Color.TRANSPARENT)
        } finally {
            attributes.recycle()
        }
    }

    private fun SeekBar.nativeEvent(down: Long, action: Int, x: Float): Boolean {
        val event = MotionEvent.obtain(down, SystemClock.uptimeMillis(), action, x, height / 2f, 0)
        return try {
            event.source = InputDevice.SOURCE_TOUCHSCREEN
            dispatchTouchEvent(event)
        } finally {
            event.recycle()
        }
    }

    private fun fixture(dark: Boolean, probe: (SeekBar, SeekBar, (Int?) -> Unit) -> Unit) {
        lateinit var reference: SeekBar
        lateinit var target: SeekBar
        var targetFactories = 0
        val accent = mutableStateOf<Int?>(null)
        val theme = if (dark) android.R.style.Theme_Material_NoActionBar else android.R.style.Theme_Material_Light_NoActionBar
        compose.setContent {
            Column {
                AndroidView(
                    factory = { context ->
                        SeekBar(ContextThemeWrapper(context, theme)).apply {
                            max = 100
                            progress = 67
                            reference = this
                        }
                    },
                    modifier = Modifier.size(224.dp, 48.dp),
                )
                AndroidView(
                    factory = { context ->
                        SeekBar(ContextThemeWrapper(context, theme)).apply {
                            max = 100
                            progress = 67
                            target = this
                            targetFactories++
                        }
                    },
                    modifier = Modifier.size(224.dp, 48.dp),
                    update = { view ->
                        val value = accent.value
                        view.accent(ComposeColor(value ?: ink), active = value != null)
                    },
                )
            }
        }
        compose.runOnIdle {
            assertEquals(reference.width, target.width)
            assertEquals(reference.height, target.height)
            assertTrue(target.width > 100)
            assertTrue(target.isAttachedToWindow)
            assertTrue(targetFactories == 1)
            assertNull(reference.progressTintList)
            assertNull(target.progressTintList)
            assertNull(reference.thumbTintList)
            assertNull(target.thumbTintList)
            assertNull(reference.primaryTrack().colorFilter)
            assertNull(target.primaryTrack().colorFilter)
            val initial = reference.pixels()
            assertEquals(reference.themeColor(android.R.attr.colorControlActivated), reference.interior(initial))
            assertNotEquals(backdrop, reference.interior(initial))
            assertTrue("Native stock reference and target", initial.contentEquals(target.pixels()))
        }
        probe(reference, target) { value ->
            compose.runOnIdle { accent.value = value }
            compose.waitForIdle()
        }
        compose.runOnIdle { assertEquals("Original AndroidView factory", 1, targetFactories) }
    }

    private fun nullTintIsDestructive(dark: Boolean) = fixture(dark) { reference, target, _ ->
        compose.runOnIdle {
            val saved = target.progressTintList
            val default = reference.interior(reference.pixels())
            target.progressTintList = ColorStateList.valueOf(ink)
            assertEquals("Public explicit tint positive", ink, target.interior(target.pixels()))
            target.progressTintList = saved
            val cleared = target.interior(target.pixels())
            assertNull(target.progressTintList)
            assertNotEquals("Getter null does not restore embedded theme tint", default, cleared)
            assertEquals("Independent native reference remains unchanged", default, reference.interior(reference.pixels()))
            println("SEEK_BAR_NULL_TINT sdk=${Build.VERSION.SDK_INT} dark=$dark stock=${default.toUInt().toString(16)} cleared=${cleared.toUInt().toString(16)}")
        }
    }

    private fun leafFilter(dark: Boolean) = fixture(dark) { reference, target, setAccent ->
        val track = compose.runOnIdle { target.primaryTrack() }
        val layers = compose.runOnIdle { target.progressDrawable }
        val thumb = compose.runOnIdle { target.thumb }
        val ripple = compose.runOnIdle { target.background as RippleDrawable }
        val canvasColor = compose.runOnIdle { target.themeColor(android.R.attr.colorBackground) }
        val initial = compose.runOnIdle { reference.pixels() }
        val disabled = compose.runOnIdle {
            reference.isEnabled = false
            val pixels = reference.pixels()
            reference.isEnabled = true
            assertNotEquals(reference.interior(initial), reference.interior(pixels))
            pixels
        }
        assertEquals(255, Color.alpha(canvasColor))
        assertNotEquals(backdrop, canvasColor)

        for (alpha in listOf(0, 128, 255)) {
            val supplied = Color.argb(alpha, Color.red(ink), Color.green(ink), Color.blue(ink))
            val expected = bitmap(1, 1) {
                it.drawColor(canvasColor)
                it.drawRect(0f, 0f, 1f, 1f, Paint().apply { color = supplied })
            }.single()
            setAccent(supplied)
            compose.runOnIdle {
                val actual = target.pixels()
                assertEquals("Opaque composed accent pixel at alpha $alpha", expected, target.interior(actual))
                val differences = initial.indices.filter { initial[it] != actual[it] }
                assertTrue("Accent changes original pixels", differences.isNotEmpty())
                assertTrue("Changes stay in primary track lane", differences.all {
                    it % target.width < target.width * 3 / 4 &&
                        kotlin.math.abs(it / target.width - target.height / 2) < target.height / 8
                })
                assertSame(track, target.primaryTrack())
                assertSame(layers, target.progressDrawable)
                assertSame(thumb, target.thumb)
                assertSame(ripple, target.background)
                assertNull(target.progressTintList)
                assertTrue("Untouched stock reference is unchanged", initial.contentEquals(reference.pixels()))
                target.isEnabled = false
                assertTrue("Native disabled pixels unchanged", disabled.contentEquals(target.pixels()))
                target.isEnabled = true
                println("SEEK_BAR_ACCENT sdk=${Build.VERSION.SDK_INT} dark=$dark alpha=$alpha changed=${differences.size} pixel=${expected.toUInt().toString(16)}")
            }
        }

        setAccent(null)
        compose.runOnIdle {
            assertNull(track.colorFilter)
            assertPixelsEqual("Untouched native pixels after restoration before input", target.width, initial, target.pixels())
        }
        setAccent(ink)
        compose.runOnIdle { target.exerciseNativeInput() }
        setAccent(null)
        val restoredFocused = compose.runOnIdle {
            assertTrue(target.isFocused)
            assertSame(track, target.primaryTrack())
            assertSame(ripple, target.background)
            assertNull(track.colorFilter)
            target.jumpDrawablesToCurrentState()
            println("SEEK_BAR_TARGET_AFTER_INPUT ${target.paintState()}")
            target.pixels()
        }
        compose.runOnIdle { reference.exerciseNativeInput() }
        compose.waitForIdle()
        compose.runOnIdle {
            reference.jumpDrawablesToCurrentState()
            println("SEEK_BAR_REFERENCE_AFTER_INPUT ${reference.paintState()}")
            assertPixelsEqual("Restores the stock native bitmap after matching input",
                reference.width, reference.pixels(), restoredFocused)
        }
    }

    private fun SeekBar.exerciseNativeInput() {
        assertTrue(requestFocusFromTouch())
        assertTrue(isFocused)
        val down = SystemClock.uptimeMillis()
        assertTrue(nativeEvent(down, MotionEvent.ACTION_DOWN, width * .3f))
        assertTrue(nativeEvent(down, MotionEvent.ACTION_MOVE, width * .8f))
        assertTrue(isPressed)
        assertTrue(background.state.contains(android.R.attr.state_pressed))
        assertTrue(nativeEvent(down, MotionEvent.ACTION_UP, width * .8f))
        assertTrue(progress > 67)
        assertTrue(!isPressed)
        val info = createAccessibilityNodeInfo()
        assertEquals("android.widget.SeekBar", info.className.toString())
        assertEquals(progress.toFloat(), checkNotNull(info.rangeInfo).current, 0f)
        val action = AccessibilityNodeInfo.AccessibilityAction.ACTION_SET_PROGRESS
        assertTrue(info.actionList.contains(action))
        assertTrue(performAccessibilityAction(action.id, Bundle().apply {
            putFloat(AccessibilityNodeInfo.ACTION_ARGUMENT_PROGRESS_VALUE, 67f)
        }))
        assertEquals(67, progress)
    }

    private fun SeekBar.paintState(): String {
        val active = (progressDrawable as LayerDrawable).findDrawableByLayerId(android.R.id.progress)
        return "progress=$progress level=${active.level} thumb=${thumb.bounds} focused=$isFocused " +
            "pressed=$isPressed ripple=${background.state.contentToString()}"
    }

    private fun assertPixelsEqual(message: String, width: Int, expected: IntArray, actual: IntArray) {
        val differences = expected.indices.filter { expected[it] != actual[it] }
        if (differences.isNotEmpty()) {
            val xs = differences.map { it % width }
            val ys = differences.map { it / width }
            val pixels = differences.take(12).map {
                "${it % width},${it / width}:${expected[it].toUInt().toString(16)}→${actual[it].toUInt().toString(16)}"
            }
            println("SEEK_BAR_DIFF sdk=${Build.VERSION.SDK_INT} count=${differences.size} " +
                "bounds=[${xs.min()},${ys.min()}..${xs.max()},${ys.max()}] $pixels")
        }
        assertTrue(message, differences.isEmpty())
    }

    @Test fun repeatedAndConditionalDeclarationsRetainFilterOwnership() = fixture(dark = false) { reference, target, _ ->
        compose.runOnIdle {
            val initial = reference.pixels()
            val track = target.primaryTrack()
            val blue = Color.BLUE
            target.accent(ComposeColor(ink))
            val installed = track.colorFilter
            target.accent(ComposeColor(ink))
                .accent(ComposeColor(blue), active = false)
                .accentAuto(active = false)
            assertSame("No churn for unchanged or inactive later declarations", installed, track.colorFilter)
            assertEquals(ink, target.interior(target.pixels()))

            target.accent(ComposeColor(ink)).accent(ComposeColor(blue))
            assertEquals(blue, target.interior(target.pixels()))
            target.accentAuto(active = false)
            assertEquals(blue, target.interior(target.pixels()))
            target.accent(ComposeColor(ink), active = false)
            assertNull(track.colorFilter)
            assertPixelsEqual("Inactive update restores stock", target.width, initial, target.pixels())
            target.accent(ComposeColor(ink)).accentAuto()
            assertPixelsEqual("Later active auto wins", target.width, initial, target.pixels())

            val outside = BlendModeColorFilter(blue, BlendMode.SRC_IN)
            track.colorFilter = outside
            target.accent(ComposeColor(ink))
            target.accentAuto()
            assertSame("Original explicit filter restored", outside, track.colorFilter)
            target.accent(ComposeColor(ink))
            val laterOutside = BlendModeColorFilter(Color.MAGENTA, BlendMode.SRC_IN)
            track.colorFilter = laterOutside
            target.accentAuto()
            assertSame("Reset preserves an outside write", laterOutside, track.colorFilter)
            target.accent(ComposeColor(ink))
            track.colorFilter = outside
            target.accent(ComposeColor(ink))
            assertEquals(ink, target.interior(target.pixels()))
            target.accentAuto()
            assertSame("Explicit reapply uses the latest outside filter as original", outside, track.colorFilter)
            assertPixelsEqual("Neighbor remains untouched", reference.width, initial, reference.pixels())
        }
    }

    @Test fun replacementRestoresOnlyOwnedDrawableFilters() = fixture(dark = true) { reference, target, _ ->
        compose.runOnIdle {
            val original = target.primaryTrack()
            val replacement = SeekBar(target.context).progressDrawable
            val referencePixels = reference.pixels()
            target.accent(ComposeColor(ink))
            assertEquals(ink, target.interior(target.pixels()))
            target.progressDrawable = replacement
            target.accent(ComposeColor(ink))
            assertNull("Replaced drawable releases its owned filter", original.colorFilter)
            assertSame(replacement, target.progressDrawable)
            assertEquals(ink, target.interior(target.pixels()))

            val replacementTrack = target.primaryTrack()
            val outside = BlendModeColorFilter(Color.BLUE, BlendMode.SRC_IN)
            replacementTrack.colorFilter = outside
            target.progressDrawable = ColorDrawable(Color.YELLOW)
            val unsupported = target.progressDrawable
            target.accent(ComposeColor(ink))
            target.accentAuto()
            assertSame("Unsupported drawable remains installed", unsupported, target.progressDrawable)
            assertNull(unsupported.colorFilter)
            assertSame("Replacement releases without overwriting outside filter", outside, replacementTrack.colorFilter)
            assertPixelsEqual("Neighbor remains untouched", reference.width, referencePixels, reference.pixels())
        }
    }

    @Test fun nullTintDoesNotRestoreStockLightTrack() = nullTintIsDestructive(dark = false)
    @Test fun nullTintDoesNotRestoreStockDarkTrack() = nullTintIsDestructive(dark = true)
    @Test fun originalLightTrackFilterRetainsNativePixelsAndInteraction() = leafFilter(dark = false)
    @Test fun originalDarkTrackFilterRetainsNativePixelsAndInteraction() = leafFilter(dark = true)
}
