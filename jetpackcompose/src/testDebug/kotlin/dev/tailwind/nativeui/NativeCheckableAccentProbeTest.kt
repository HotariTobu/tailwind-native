package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.BlendMode
import android.graphics.BlendModeColorFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.Animatable2
import android.graphics.drawable.AnimatedStateListDrawable
import android.graphics.drawable.AnimatedVectorDrawable
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.Drawable
import android.graphics.drawable.RippleDrawable
import android.graphics.drawable.VectorDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.ContextThemeWrapper
import android.view.View
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.CheckBox
import android.widget.CompoundButton
import android.widget.FrameLayout
import android.widget.RadioButton
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color as ComposeColor
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import java.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Native checked paint, animation, contrast, and lifecycle of the public accent API. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeCheckableAccentProbeTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private fun CompoundButton.setAccent(color: Int, active: Boolean = true): TWCheckableAccent = when (this) {
        is CheckBox -> accent(ComposeColor(color), active)
        is RadioButton -> accent(ComposeColor(color), active)
        else -> error("Expected a stock checkbox or radio button")
    }

    private fun CompoundButton.resetAccent(active: Boolean = true) = when (this) {
        is CheckBox -> accentAuto(active)
        is RadioButton -> accentAuto(active)
        else -> error("Expected a stock checkbox or radio button")
    }

    private fun CompoundButton.checkedVector(): VectorDrawable {
        val root = buttonDrawable as AnimatedStateListDrawable
        val checked = root.findStateDrawableIndex(intArrayOf(android.R.attr.state_enabled, android.R.attr.state_checked))
        return root.getStateDrawable(checked) as VectorDrawable
    }

    private fun CompoundButton.pixels(backgroundColor: Int): IntArray {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        return try {
            val canvas = Canvas(bitmap)
            canvas.drawColor(backgroundColor)
            draw(canvas)
            IntArray(width * height).also { bitmap.getPixels(it, 0, width, 0, 0, width, height) }
        } finally {
            bitmap.recycle()
        }
    }

    private fun assertPixels(label: String, expected: IntArray, actual: IntArray) {
        val differences = expected.indices.count { expected[it] != actual[it] }
        assertEquals(label, 0, differences)
    }

    private fun contrast(first: Int, second: Int): Double {
        val a = Color.luminance(first).toDouble()
        val b = Color.luminance(second).toDouble()
        return (maxOf(a, b) + .05) / (minOf(a, b) + .05)
    }

    private fun checkContrastCandidate(
        dark: Boolean,
        accent: Int,
        background: Int,
        stock: CompoundButton,
        target: CompoundButton,
    ) {
        val nearCanvas = if (dark) 0xFF303236.toInt() else 0xFFF9F5F4.toInt()
        // Independent relative-luminance arithmetic supplies fixed threshold vectors.
        val transparentExpected = if (dark) 0xFF797979.toInt() else 0xFF919191.toInt()
        val nearExpected = if (dark) 0xFF77797B.toInt() else 0xFF939190.toInt()
        val nativeAlpha = stock.pixels(Color.TRANSPARENT).map(Color::alpha)
        assertTrue("Independent native checked indicator paints ink and holes",
            nativeAlpha.contains(255) && nativeAlpha.contains(0))
        for ((source, expected) in listOf(accent to accent, 0x00112233 to transparentExpected, nearCanvas to nearExpected)) {
            target.setAccent(source)
            assertTrue("WCAG non-text contrast against the painted theme Canvas", contrast(expected, background) >= 3.0)
            target.viewTreeObserver.dispatchOnPreDraw()
            assertTrue("Actual native indicator has positive solid ink", target.pixels(background).contains(expected))
            assertEquals("Native outline, check cutout, and radio gap coverage", nativeAlpha,
                target.pixels(Color.TRANSPARENT).map(Color::alpha))
            target.resetAccent()
            assertPixels("Contrast candidate restores the original stock paint",
                stock.pixels(background), target.pixels(background))
            println("CHECKABLE_CONTRAST_CANDIDATE sdk=${Build.VERSION.SDK_INT} dark=$dark " +
                "source=${source.toUInt().toString(16)} adjusted=${expected.toUInt().toString(16)} " +
                "ratio=${contrast(expected, background)}")
        }
    }

    private fun CompoundButton.themeColor(attribute: Int): Int {
        val styled = context.obtainStyledAttributes(intArrayOf(attribute))
        return try {
            check(styled.hasValue(0))
            styled.getColor(0, Color.TRANSPARENT)
        } finally {
            styled.recycle()
        }
    }

    @Suppress("DEPRECATION")
    private fun CompoundButton.assertAccessibility(expectedChecked: Boolean) {
        val info = createAccessibilityNodeInfo()
        assertEquals(javaClass.name, info.className.toString())
        assertTrue(info.isCheckable)
        assertEquals(expectedChecked, info.isChecked)
        assertTrue(info.actionList.contains(AccessibilityNodeInfo.AccessibilityAction.ACTION_CLICK))
    }

    private fun setState(checked: Boolean, enabled: Boolean, vararg views: CompoundButton) {
        for (view in views) {
            view.isEnabled = enabled
            view.isChecked = checked
            view.jumpDrawablesToCurrentState()
        }
        views.first().viewTreeObserver.dispatchOnPreDraw()
    }

    private fun verify(radio: Boolean, dark: Boolean, contrastOnly: Boolean = false) {
        val stockTheme = if (dark) android.R.style.Theme_Material_NoActionBar else android.R.style.Theme_Material_Light_NoActionBar
        val accentTheme = if (dark) R.style.TwCheckableAccentProbeDark else R.style.TwCheckableAccentProbeLight
        val accent = if (dark) 0xFF5EB4FF.toInt() else 0xFF0F60C9.toInt()
        lateinit var stock: CompoundButton
        lateinit var themed: CompoundButton
        lateinit var target: CompoundButton
        var targetFactoryCount = 0
        fun newControl(context: android.content.Context, theme: Int): CompoundButton {
            val wrapped = ContextThemeWrapper(context, theme)
            return if (radio) RadioButton(wrapped) else CheckBox(wrapped)
        }
        compose.setContent {
            Column {
                AndroidView(
                    factory = { newControl(it, stockTheme).also { view -> stock = view } },
                    modifier = Modifier.size(72.dp, 48.dp),
                )
                AndroidView(
                    factory = { newControl(it, accentTheme).also { view -> themed = view } },
                    modifier = Modifier.size(72.dp, 48.dp),
                )
                AndroidView(
                    factory = { newControl(it, stockTheme).also { view -> target = view; targetFactoryCount++ } },
                    modifier = Modifier.size(72.dp, 48.dp),
                )
            }
        }

        val background = compose.runOnIdle { stock.themeColor(android.R.attr.colorBackground) }
        val root = compose.runOnIdle { target.buttonDrawable as AnimatedStateListDrawable }
        val ripple = compose.runOnIdle { target.background as RippleDrawable }
        compose.runOnIdle {
            assertTrue(target.isAttachedToWindow)
            assertEquals(255, Color.alpha(background))
            assertEquals(accent, themed.themeColor(android.R.attr.colorControlActivated))
            assertTrue(accent != stock.themeColor(android.R.attr.colorControlActivated))
            assertNull(target.buttonTintList)
            assertNotSame(stock.buttonDrawable, root)
            setState(checked = true, enabled = true, stock, themed, target)
            val expected = themed.pixels(background)
            val native = stock.pixels(background)
            assertTrue("Independent checked theme changes actual indicator pixels", !expected.contentEquals(native))
            assertTrue("Themed reference has positive accent pixels", expected.contains(accent))
            assertPixels("Native target starts equal to stock", native, target.pixels(background))
            target.setAccent(accent)
        }

        val endpoints = compose.runOnIdle {
            val endpoints = mutableMapOf<Boolean, IntArray>()
            for (enabled in listOf(true, false)) for (checked in listOf(true, false)) {
                setState(checked, enabled, stock, themed, target)
                val expected = themed.pixels(background)
                assertPixels("Exact independent theme comparison, enabled=$enabled checked=$checked",
                    expected, target.pixels(background))
                if (!enabled || !checked) {
                    assertPixels("Non-accented states keep stock pixels", stock.pixels(background), expected)
                }
                if (enabled) endpoints[checked] = expected
            }
            setState(checked = false, enabled = true, stock, themed, target)
            target.assertAccessibility(expectedChecked = false)
            endpoints
        }

        compose.runOnIdle {
            target.isPressed = true
            assertTrue(ripple.state.contains(android.R.attr.state_pressed))
            target.isPressed = false
            setState(checked = true, enabled = true, stock, themed, target)
            target.resetAccent()
            assertPixels("Exact restored original stock pixels", stock.pixels(background), target.pixels(background))
            assertSame(root, target.buttonDrawable)
            assertSame(ripple, target.background)
            assertEquals(1, targetFactoryCount)
            target.assertAccessibility(expectedChecked = true)

            if (contrastOnly) checkContrastCandidate(dark, accent, background, stock, target)
        }
        println("CHECKABLE_STATIC_PASS sdk=${Build.VERSION.SDK_INT} radio=$radio dark=$dark")
        if (contrastOnly) return
        compose.runOnIdle {
            setState(checked = false, enabled = true, stock, themed, target)
            // Use the public software-layer path on both controls, matching the capture Canvas.
            themed.setLayerType(View.LAYER_TYPE_SOFTWARE, null)
            target.setLayerType(View.LAYER_TYPE_SOFTWARE, null)
            target.setAccent(accent)
        }
        var started = 0
        var ended = 0
        var sampled = 0
        var middleFrames = 0
        var sampleFailure: Throwable? = null
        compose.runOnUiThread {
            for (view in listOf(themed, target)) {
                assertTrue(view.performAccessibilityAction(AccessibilityNodeInfo.ACTION_CLICK, null))
                assertTrue(view.isChecked)
            }
            target.assertAccessibility(expectedChecked = true)
            val active = root.current as AnimatedVectorDrawable
            active.registerAnimationCallback(object : Animatable2.AnimationCallback() {
                override fun onAnimationStart(drawable: Drawable?) { started++ }
                override fun onAnimationEnd(drawable: Drawable?) { ended++ }
            })
            target.viewTreeObserver.dispatchOnPreDraw()
            val expected = themed.pixels(background)
            val actual = target.pixels(background)
            assertPixels("Inbound transition paint starts against themed animation", expected, actual)
            println("CHECKABLE_START sdk=${Build.VERSION.SDK_INT} radio=$radio dark=$dark running=${active.isRunning} " +
                "start=$started end=$ended off=${expected.contentEquals(endpoints.getValue(false))} " +
                "on=${expected.contentEquals(endpoints.getValue(true))}")
            val startTime = SystemClock.uptimeMillis()
            val frameHandler = Handler(Looper.getMainLooper())
            // Schedule within the initiating UI turn. Returning to the instrumentation test
            // can drain the entire native AnimatorSet before the next test call begins.
            repeat(8) { index ->
                frameHandler.postAtTime({
                    try {
                        assertSame("Original native AVD remains selected", active, root.current)
                        val referenceFrame = themed.pixels(background)
                        val candidateFrame = target.pixels(background)
                        val off = referenceFrame.contentEquals(endpoints.getValue(false))
                        val on = referenceFrame.contentEquals(endpoints.getValue(true))
                        val evolved = !referenceFrame.contentEquals(expected)
                        val elapsed = SystemClock.uptimeMillis() - startTime
                        println("CHECKABLE_FRAME sdk=${Build.VERSION.SDK_INT} radio=$radio dark=$dark " +
                            "elapsed=$elapsed running=${active.isRunning} start=$started end=$ended off=$off on=$on evolved=$evolved")
                        assertPixels("Same actual sampled frame and native accent", referenceFrame, candidateFrame)
                        if (!off && !on && evolved) {
                            assertTrue("Native transition is running in a middle frame", active.isRunning)
                            assertTrue("Early native frame", elapsed in 1..200)
                            middleFrames++
                        }
                    } catch (error: Throwable) {
                        if (sampleFailure == null) sampleFailure = error
                    } finally {
                        sampled++
                    }
                }, startTime + 16L * (index + 1))
            }
        }
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(160))
        compose.runOnIdle {
            target.resetAccent()
            sampleFailure?.let { throw it }
            assertEquals("All scheduled frames sampled", 8, sampled)
        }
        assertTrue("Independent native transition produces non-endpoint pixels", middleFrames > 0)

    }

    private fun verifyLifecycle(radio: Boolean) {
        lateinit var container: FrameLayout
        lateinit var target: CompoundButton
        fun stock(context: android.content.Context): CompoundButton {
            val themed = ContextThemeWrapper(context, android.R.style.Theme_Material_Light_NoActionBar)
            return if (radio) RadioButton(themed) else CheckBox(themed)
        }
        compose.setContent {
            AndroidView(
                factory = { context ->
                    FrameLayout(context).also { owner ->
                        container = owner
                        target = stock(context)
                        owner.addView(target, FrameLayout.LayoutParams(-1, -1))
                    }
                },
                modifier = Modifier.size(72.dp, 48.dp),
            )
        }

        compose.runOnIdle {
            assertTrue(target.isAttachedToWindow)
            target.isChecked = true
            target.jumpDrawablesToCurrentState()
            val original = target.checkedVector()
            val root = target.buttonDrawable
            val ripple = target.background
            val blue = 0xFF0F60C9.toInt()
            val purple = 0xFF6D187F.toInt()
            val initial = BlendModeColorFilter(Color.BLACK, BlendMode.SRC_IN)
            original.colorFilter = initial
            target.setAccent(blue)
            val installed = original.colorFilter
            assertNotSame(initial, installed)
            target.setAccent(blue).accent(ComposeColor(purple), active = false).accentAuto(active = false)
            assertSame("Identical or inactive declarations leave filter identity intact", installed, original.colorFilter)
            target.setAccent(blue).accent(ComposeColor(purple))
            assertTrue("Later active declaration wins", target.pixels(Color.WHITE).contains(purple))
            target.setAccent(blue, active = false)
            assertSame("Inactive update restores original filter", initial, original.colorFilter)
            target.setAccent(blue).accentAuto()
            assertSame("Later active auto restores original filter", initial, original.colorFilter)

            target.setAccent(blue)
            target.isEnabled = false
            target.viewTreeObserver.dispatchOnPreDraw()
            assertSame(initial, original.colorFilter)
            target.isEnabled = true
            target.viewTreeObserver.dispatchOnPreDraw()
            assertNotSame(initial, original.colorFilter)
            target.isChecked = false
            target.viewTreeObserver.dispatchOnPreDraw()
            assertSame(initial, original.colorFilter)
            target.isChecked = true
            target.jumpDrawablesToCurrentState()
            target.viewTreeObserver.dispatchOnPreDraw()
            assertNotSame(initial, original.colorFilter)

            val outside = BlendModeColorFilter(Color.MAGENTA, BlendMode.SRC_IN)
            original.colorFilter = outside
            target.viewTreeObserver.dispatchOnPreDraw()
            assertSame("Passive pre-draw respects caller replacement", outside, original.colorFilter)
            target.resetAccent()
            assertSame("Reset leaves an outside write intact", outside, original.colorFilter)
            target.setAccent(blue)
            target.resetAccent()
            assertSame("Reapplying an explicit declaration saves the latest outside filter", outside, original.colorFilter)

            target.setAccent(blue)
            val replacement = stock(target.context).buttonDrawable
            target.buttonDrawable = replacement
            target.viewTreeObserver.dispatchOnPreDraw()
            assertSame("Old drawable restores its actual previous filter", outside, original.colorFilter)
            assertSame(replacement, target.buttonDrawable)
            val replacementVector = target.checkedVector()
            assertTrue("New supported drawable receives current accent", target.pixels(Color.WHITE).contains(blue))
            assertTrue(replacementVector.colorFilter != null)

            container.removeView(target)
            assertFalse(target.isAttachedToWindow)
            assertNull("Detach restores the filter", replacementVector.colorFilter)
            container.addView(target, FrameLayout.LayoutParams(-1, -1))
            assertTrue(target.isAttachedToWindow)
            assertTrue("Reattachment resumes the existing declaration", replacementVector.colorFilter != null)
            val unsupported = ColorDrawable(Color.YELLOW)
            target.buttonDrawable = unsupported
            target.viewTreeObserver.dispatchOnPreDraw()
            assertNull("Unsupported replacement restores former owned filter", replacementVector.colorFilter)
            assertSame(unsupported, target.buttonDrawable)
            assertNull(unsupported.colorFilter)
            target.resetAccent()
            target.buttonDrawable = root
            assertSame("Original view and ripple still serve input", target, container.getChildAt(0))
            assertSame(ripple, target.background)
            assertSame(outside, original.colorFilter)
            target.assertAccessibility(expectedChecked = true)
        }
    }

    @Test fun originalCheckBoxAccentLifecycle() = verifyLifecycle(radio = false)
    @Test fun originalRadioButtonAccentLifecycle() = verifyLifecycle(radio = true)

    @Test fun lightCheckBox() = verify(radio = false, dark = false)
    @Test fun darkCheckBox() = verify(radio = false, dark = true)
    @Test fun lightRadioButton() = verify(radio = true, dark = false)
    @Test fun darkRadioButton() = verify(radio = true, dark = true)
    @Test fun lightCheckBoxContrastAgainstCanvas() = verify(radio = false, dark = false, contrastOnly = true)
    @Test fun darkCheckBoxContrastAgainstCanvas() = verify(radio = false, dark = true, contrastOnly = true)
    @Test fun lightRadioButtonContrastAgainstCanvas() = verify(radio = true, dark = false, contrastOnly = true)
    @Test fun darkRadioButtonContrastAgainstCanvas() = verify(radio = true, dark = true, contrastOnly = true)
}
