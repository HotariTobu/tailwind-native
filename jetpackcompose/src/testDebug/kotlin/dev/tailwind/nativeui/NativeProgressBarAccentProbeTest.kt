package dev.tailwind.nativeui

import android.animation.ValueAnimator
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.BlendMode
import android.graphics.BlendModeColorFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.drawable.AnimatedVectorDrawable
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.DrawableContainer
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.graphics.drawable.ScaleDrawable
import android.graphics.drawable.VectorDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.ContextThemeWrapper
import android.view.View
import android.widget.ProgressBar
import androidx.compose.ui.graphics.Color as ComposeColor
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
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
import java.time.Duration

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeProgressBarAccentProbeTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    private val backdrop = Color.rgb(95, 37, 121)
    private val accent = Color.rgb(230, 81, 19)

    private fun horizontal(context: Context, dark: Boolean, nativeAccent: Boolean = false) = ProgressBar(
        ContextThemeWrapper(context, if (dark) android.R.style.Theme_Material_NoActionBar
            else android.R.style.Theme_Material_Light_NoActionBar).apply {
            if (nativeAccent) theme.applyStyle(R.style.TwProgressProbeAccent, true)
        }, null, android.R.attr.progressBarStyleHorizontal,
    ).apply {
        min = 10
        max = 100
        progress = 47
        secondaryProgress = 78
        contentDescription = "Native download progress"
    }

    private fun ProgressBar.track(layer: Int): GradientDrawable =
        ((progressDrawable as LayerDrawable).findDrawableByLayerId(layer) as ScaleDrawable).drawable as GradientDrawable

    private fun ProgressBar.activatedColor(): Int {
        val attrs = context.obtainStyledAttributes(intArrayOf(android.R.attr.colorControlActivated))
        return try { attrs.getColor(0, Color.TRANSPARENT) } finally { attrs.recycle() }
    }

    private fun ProgressBar.pixels(background: Int = backdrop): IntArray {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        return try {
            val canvas = Canvas(bitmap)
            canvas.drawColor(background)
            draw(canvas)
            IntArray(width * height).also { bitmap.getPixels(it, 0, width, 0, 0, width, height) }
        } finally { bitmap.recycle() }
    }

    private fun ProgressBar.assertRange(enabled: Boolean, current: Int) {
        val node = createAccessibilityNodeInfo()
        assertEquals("android.widget.ProgressBar", node.className.toString())
        assertEquals("Native download progress", node.contentDescription.toString())
        assertEquals(enabled, node.isEnabled)
        val range = requireNotNull(node.rangeInfo)
        assertEquals(10f, range.min, 0f)
        assertEquals(100f, range.max, 0f)
        assertEquals(current.toFloat(), range.current, 0f)
    }

    @Test fun determinateStockLightKeepsOriginalProgressPaintAndAccessibility() = determinate(dark = false)
    @Test fun determinateStockDarkKeepsOriginalProgressPaintAndAccessibility() = determinate(dark = true)

    private fun determinate(dark: Boolean) {
        lateinit var stock: ProgressBar
        lateinit var nativeBoth: ProgressBar
        lateinit var target: ProgressBar
        var factoryCalls = 0
        compose.setContent {
            Column {
                AndroidView(factory = { horizontal(it, dark).also { bar -> stock = bar } }, modifier = Modifier.size(224.dp, 48.dp))
                AndroidView(factory = { horizontal(it, dark, nativeAccent = true).also { bar -> nativeBoth = bar } }, modifier = Modifier.size(224.dp, 48.dp))
                AndroidView(factory = { horizontal(it, dark).also { bar -> target = bar; factoryCalls++ } }, modifier = Modifier.size(224.dp, 48.dp))
            }
        }
        compose.runOnIdle {
            assertTrue(target.isAttachedToWindow && target.width > 100)
            val root = target.progressDrawable
            val track = target.track(android.R.id.progress)
            val secondaryTrack = target.track(android.R.id.secondaryProgress)
            val original = track.colorFilter
            val originalSecondary = secondaryTrack.colorFilter
            assertNull(original)
            assertNull(originalSecondary)
            assertNull(target.progressTintList)
            assertEquals(accent, nativeBoth.activatedColor())
            assertNotEquals(accent, stock.activatedColor())

            for ((enabled, value) in listOf(true to 47, false to 47, true to 65, true to 10)) {
                for (bar in listOf(stock, nativeBoth, target)) {
                    bar.isEnabled = enabled
                    bar.setProgress(value, false)
                    bar.secondaryProgress = bar.min
                }
                val initial = stock.pixels()
                assertArrayEquals("Matched original View before apply", initial, target.pixels())
                target.assertRange(enabled, value)
                val declaration = target.accent(ComposeColor(accent))
                val installed = track.colorFilter
                val actual = target.pixels()
                assertArrayEquals("The stock themed primary region is an independent renderer oracle", nativeBoth.pixels(), actual)
                val y = target.height / 2
                val primary = y * target.width + target.width / 4
                val secondary = y * target.width + target.width * 7 / 10
                val remaining = y * target.width + target.width * 9 / 10
                if (value > target.min) {
                    assertEquals(accent, actual[primary])
                    assertNotEquals(initial[primary], actual[primary])
                    assertEquals(initial[remaining], actual[remaining])
                } else assertArrayEquals("Minimum progress has no primary ink", initial, actual)

                for (bar in listOf(stock, nativeBoth, target)) bar.secondaryProgress = 78
                val initialBoth = stock.pixels()
                assertNotEquals(initial[secondary], initialBoth[secondary])
                val both = target.pixels()
                assertArrayEquals("Both native accent regions and their alpha match the stock themed oracle", nativeBoth.pixels(), both)
                assertNotEquals(initialBoth[secondary], both[secondary])
                assertNotEquals(accent, both[secondary])
                assertEquals(initialBoth[remaining], both[remaining])
                assertSame(root, target.progressDrawable)
                assertSame(track, target.track(android.R.id.progress))
                assertSame(secondaryTrack, target.track(android.R.id.secondaryProgress))
                assertSame(target, root.callback)
                assertSame(installed, track.colorFilter)
                assertSame(installed, secondaryTrack.colorFilter)
                target.assertRange(enabled, value)
                declaration.accentAuto()
                assertSame(original, track.colorFilter)
                assertSame(originalSecondary, secondaryTrack.colorFilter)
                assertArrayEquals("Exact native original pixels after reset", initialBoth, target.pixels())
                println("PROGRESS_DETERMINATE sdk=${Build.VERSION.SDK_INT} dark=$dark enabled=$enabled value=$value primaryChanges=${initial.indices.count { initial[it] != actual[it] }} bothChanges=${initialBoth.indices.count { initialBoth[it] != both[it] }}")
            }
            assertEquals(1, factoryCalls)
        }
    }

    @Test fun determinateLeaseRestoresIndividualFiltersAcrossModeAndDrawableChanges() {
        lateinit var target: ProgressBar
        compose.setContent {
            AndroidView(factory = { horizontal(it, false).also { bar -> target = bar } }, modifier = Modifier.size(224.dp, 48.dp))
        }
        compose.runOnIdle {
            val primary = target.track(android.R.id.progress)
            val secondary = target.track(android.R.id.secondaryProgress)
            val oldPrimary = BlendModeColorFilter(Color.RED, BlendMode.SRC_IN)
            val oldSecondary = BlendModeColorFilter(Color.BLUE, BlendMode.SRC_IN)
            val external = BlendModeColorFilter(Color.MAGENTA, BlendMode.SRC_IN)
            primary.colorFilter = oldPrimary
            secondary.colorFilter = oldSecondary

            val originalVector = target.indeterminateDrawable
            val originalVectorFilter = originalVector.colorFilter
            val lease = target.accent(ComposeColor(accent))
            val filter = primary.colorFilter
            assertNotSame(oldPrimary, filter)
            assertEquals(accent, (filter as BlendModeColorFilter).color)
            lease.accent(ComposeColor.Green, active = false).accentAuto(active = false)
            assertSame(filter, primary.colorFilter)
            target.isIndeterminate = true
            assertSame(originalVector, target.indeterminateDrawable)
            assertSame(originalVectorFilter, originalVector.colorFilter)
            target.isIndeterminate = false
            assertSame(filter, primary.colorFilter)
            target.assertRange(true, 47)

            primary.colorFilter = external
            lease.accentAuto()
            assertSame(external, primary.colorFilter)
            assertSame(oldSecondary, secondary.colorFilter)
            lease.accent(ComposeColor(accent))

            val replacement = horizontal(target.context, false).progressDrawable
            target.progressDrawable = replacement
            lease.accent(ComposeColor.Green)
            assertSame(external, primary.colorFilter)
            assertSame(oldSecondary, secondary.colorFilter)
            assertSame(replacement, target.progressDrawable)
            val replacementPrimary = target.track(android.R.id.progress)
            val replacementSecondary = target.track(android.R.id.secondaryProgress)
            assertNotEquals(null, replacementPrimary.colorFilter)
            assertSame(replacementPrimary.colorFilter, replacementSecondary.colorFilter)
            target.accent(ComposeColor.Blue, active = false)
            assertNull(replacementPrimary.colorFilter)
            assertNull(replacementSecondary.colorFilter)
            target.assertRange(true, 47)

            val attributes = target.context.obtainStyledAttributes(intArrayOf(android.R.attr.colorBackground))
            val background = try { attributes.getColor(0, Color.TRANSPARENT) } finally { attributes.recycle() }
            assertEquals(255, Color.alpha(background))
            val translucent = Color.argb(128, Color.red(accent), Color.green(accent), Color.blue(accent))
            val sample = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
            val opaqueAccent = try {
                val canvas = Canvas(sample)
                canvas.drawColor(background)
                canvas.drawRect(0f, 0f, 1f, 1f, Paint().apply { color = translucent })
                sample.getPixel(0, 0)
            } finally { sample.recycle() }
            target.accent(ComposeColor(translucent))
            assertEquals(opaqueAccent, target.pixels()[(target.height / 2) * target.width + target.width / 4])

            val unsupported = ColorDrawable(Color.CYAN)
            target.progressDrawable = unsupported
            target.accent(ComposeColor(accent))
            assertNull(replacementPrimary.colorFilter)
            assertNull(replacementSecondary.colorFilter)
            assertNull(unsupported.colorFilter)
            assertSame(unsupported, target.progressDrawable)
        }
    }

    @Test fun indeterminateHorizontalVectorCanBeCalibratedSeparatelyAtItsInitialFrame() {
        lateinit var stock: ProgressBar
        lateinit var nativeTint: ProgressBar
        lateinit var target: ProgressBar
        fun probeBar(context: Context) = horizontal(context, false).apply { isIndeterminate = true }
        compose.setContent {
            Column {
                AndroidView(factory = { probeBar(it).also { bar -> stock = bar } }, modifier = Modifier.size(224.dp, 48.dp))
                AndroidView(factory = { probeBar(it).also { bar -> nativeTint = bar } }, modifier = Modifier.size(224.dp, 48.dp))
                AndroidView(factory = { probeBar(it).also { bar -> target = bar } }, modifier = Modifier.size(224.dp, 48.dp))
            }
        }
        compose.runOnIdle {
            assertTrue(target.isAttachedToWindow)
            val vector = target.indeterminateDrawable as AnimatedVectorDrawable
            val original = vector.colorFilter
            assertNull(target.indeterminateTintList)
            nativeTint.indeterminateTintList = ColorStateList.valueOf(accent)

            fun ProgressBar.initialFrame(): IntArray {
                (indeterminateDrawable as AnimatedVectorDrawable).reset()
                return pixels()
            }
            val originalPixels = stock.initialFrame()
            assertTrue("Initial native vector must have visible ink", originalPixels.any { it != backdrop })
            assertArrayEquals(originalPixels, target.initialFrame())
            val installed = BlendModeColorFilter(accent, BlendMode.SRC_IN)
            vector.colorFilter = installed
            val actual = target.initialFrame()
            assertNotEquals("Native vector accent must visibly change ink", 0, originalPixels.indices.count { originalPixels[it] != actual[it] })
            assertArrayEquals(nativeTint.initialFrame(), actual)
            assertSame(vector, target.indeterminateDrawable)
            assertSame(target, vector.callback)
            assertSame(installed, vector.colorFilter)
            assertTrue(target.isIndeterminate)
            val ax = target.createAccessibilityNodeInfo()
            val stockAx = stock.createAccessibilityNodeInfo()
            assertEquals("android.widget.ProgressBar", ax.className.toString())
            assertEquals(stockAx.stateDescription, ax.stateDescription)
            assertEquals(stockAx.rangeInfo?.let { listOf(it.type, it.min, it.max, it.current) },
                ax.rangeInfo?.let { listOf(it.type, it.min, it.max, it.current) })
            vector.colorFilter = original
            assertArrayEquals(originalPixels, target.initialFrame())
        }
    }

    @Test fun explicitVectorAccentRespectsModeOwnerAndExternalFilters() {
        lateinit var target: ProgressBar
        lateinit var other: ProgressBar
        compose.setContent {
            Column {
                AndroidView(factory = { horizontal(it, false).also { bar -> target = bar } }, modifier = Modifier.size(224.dp, 48.dp))
                AndroidView(factory = { horizontal(it, false).also { bar -> other = bar } }, modifier = Modifier.size(224.dp, 48.dp))
            }
        }
        compose.runOnIdle {
            val vector = target.indeterminateDrawable as AnimatedVectorDrawable
            val foreign = other.indeterminateDrawable as AnimatedVectorDrawable
            val determinate = target.progressDrawable
            val primary = target.track(android.R.id.progress)
            val secondary = target.track(android.R.id.secondaryProgress)
            val original = BlendModeColorFilter(Color.CYAN, BlendMode.SRC_IN)
            val external = BlendModeColorFilter(Color.MAGENTA, BlendMode.SRC_IN)
            val accentColor = ComposeColor(accent)
            vector.colorFilter = original
            val lease = target.accent(accentColor, vector)
            val installed = vector.colorFilter as BlendModeColorFilter
            assertNotSame(original, installed)
            assertEquals(accent, installed.color)
            assertSame(installed, primary.colorFilter)
            assertSame(installed, secondary.colorFilter)
            assertSame(determinate, target.currentDrawable)
            target.assertRange(true, 47)

            target.isIndeterminate = true
            assertSame(vector, target.currentDrawable)
            assertSame(target, vector.callback)
            assertSame(installed, vector.colorFilter)
            lease.accent(ComposeColor.Green, active = false).accentAuto(active = false)
            assertSame(installed, vector.colorFilter)
            lease.accentAuto()
            assertSame(original, vector.colorFilter)
            assertNull(primary.colorFilter)
            assertNull(secondary.colorFilter)

            lease.accent(accentColor)
            vector.colorFilter = external
            lease.accentAuto()
            assertSame(external, vector.colorFilter)
            lease.accent(accentColor)
            target.accent(ComposeColor.Green)
            assertSame(external, vector.colorFilter)
            assertEquals(Color.GREEN, (primary.colorFilter as BlendModeColorFilter).color)

            assertSame(other, foreign.callback)
            target.accent(accentColor, foreign)
            assertNull(foreign.colorFilter)
            assertSame(external, vector.colorFilter)

            lease.accent(accentColor)
            val replacement = horizontal(target.context, false).indeterminateDrawable as AnimatedVectorDrawable
            target.indeterminateDrawable = replacement
            lease.accent(ComposeColor.Green)
            assertSame(external, vector.colorFilter)
            assertNull(replacement.colorFilter)
            assertSame(replacement, target.currentDrawable)
            val replacementLease = target.accent(accentColor, replacement)
            assertEquals(accent, (replacement.colorFilter as BlendModeColorFilter).color)
            target.isIndeterminate = false
            assertSame(determinate, target.currentDrawable)
            assertSame(replacement, target.indeterminateDrawable)
            target.assertRange(true, 47)
            replacementLease.accent(ComposeColor.Unspecified)
            assertNull(replacement.colorFilter)
            assertNull(primary.colorFilter)
            assertNull(secondary.colorFilter)
        }
    }
    private fun circular(context: Context, nativeAccent: Boolean = false) = ProgressBar(
        ContextThemeWrapper(context, android.R.style.Theme_Material_Light_NoActionBar).apply {
            if (nativeAccent) theme.applyStyle(R.style.TwProgressProbeAccent, true)
        },
    ).apply {
        min = 10
        max = 100
        contentDescription = "Native circular loading"
        setLayerType(View.LAYER_TYPE_SOFTWARE, null)
    }

    private fun ProgressBar.circularLeaves(): Triple<DrawableContainer, AnimatedVectorDrawable, VectorDrawable> {
        val root = indeterminateDrawable as DrawableContainer
        val state = root.constantState as DrawableContainer.DrawableContainerState
        val children = (0 until state.childCount).map(state::getChild)
        assertEquals(2, children.size)
        val animated = children.filterIsInstance<AnimatedVectorDrawable>().single()
        val still = children.filterIsInstance<VectorDrawable>().single()
        assertSame(this, root.callback)
        assertSame(root, animated.callback)
        assertSame(root, still.callback)
        assertSame(root, currentDrawable)
        return Triple(root, animated, still)
    }

    private fun ProgressBar.assertCircularAccessibility(reference: ProgressBar) {
        val node = createAccessibilityNodeInfo()
        val native = reference.createAccessibilityNodeInfo()
        assertEquals("android.widget.ProgressBar", node.className.toString())
        assertEquals("Native circular loading", node.contentDescription.toString())
        assertEquals(native.stateDescription, node.stateDescription)
        assertEquals(native.isEnabled, node.isEnabled)
        fun range(info: android.view.accessibility.AccessibilityNodeInfo) =
            info.rangeInfo?.let { listOf(it.type, it.min, it.max, it.current) }
        assertEquals(range(native), range(node))
    }

    @Test fun stockCircularRetainsItsPlatformSelectorAndStaticMotionFallback() {
        lateinit var stock: ProgressBar
        lateinit var reference: ProgressBar
        lateinit var nativeTint: ProgressBar
        lateinit var target: ProgressBar
        compose.setContent {
            Column {
                AndroidView(factory = { circular(it).also { bar -> stock = bar } }, modifier = Modifier.size(56.dp))
                AndroidView(factory = { circular(it, nativeAccent = true).also { bar -> reference = bar } }, modifier = Modifier.size(56.dp))
                AndroidView(factory = { circular(it).also { bar -> nativeTint = bar } }, modifier = Modifier.size(56.dp))
                AndroidView(factory = { circular(it).also { bar -> target = bar } }, modifier = Modifier.size(56.dp))
            }
        }
        compose.runOnIdle {
            val (root, animated, still) = target.circularLeaves()
            val (stockRoot, stockAnimated, stockStill) = stock.circularLeaves()
            val (refRoot, refAnimated, refStill) = reference.circularLeaves()
            val (tintRoot, _, _) = nativeTint.circularLeaves()
            assertTrue(ValueAnimator.areAnimatorsEnabled())
            assertSame(animated, root.current)
            assertSame(stockAnimated, stockRoot.current)
            assertSame(refAnimated, refRoot.current)
            assertNull(target.progressDrawable)
            target.progress = 77
            target.isIndeterminate = false
            assertTrue("Stock circular widget is indeterminate-only", target.isIndeterminate)
            assertEquals(stock.progress, target.progress)
            target.assertCircularAccessibility(stock)
            val animatedOriginal = animated.colorFilter
            val staticOriginal = still.colorFilter
            val foreignFilter = stockAnimated.colorFilter
            target.accent(ComposeColor(accent), stockAnimated)
            assertSame("A foreign circular animated child is never styled", foreignFilter, stockAnimated.colorFilter)
            assertSame(animatedOriginal, animated.colorFilter)
            val lease = target.accent(ComposeColor(accent), animated)
            val installed = animated.colorFilter as BlendModeColorFilter
            assertNotSame(animatedOriginal, installed)
            assertSame("Original animated and still leaves receive one accent", installed, still.colorFilter)
            assertEquals(accent, installed.color)
            try {
                ProgressMotionScale.set(0f)
                assertFalse(ValueAnimator.areAnimatorsEnabled())
                for (drawable in listOf(root, stockRoot, refRoot, tintRoot)) {
                    drawable.state = intArrayOf(android.R.attr.state_enabled, android.R.attr.state_selected)
                    drawable.alpha = 127
                }
                assertSame(still, root.current)
                assertSame(stockStill, stockRoot.current)
                assertSame(refStill, refRoot.current)
                val stockPixels = stock.pixels()
                val expected = reference.pixels()
                assertTrue("Independent actual native fallback draws ink", expected.any { it != backdrop })
                assertTrue("Independent fallback paint uses the requested tint", !stockPixels.contentEquals(expected))
                nativeTint.indeterminateTintList = ColorStateList.valueOf(accent)
                val actual = target.pixels()
                val nativeTintPixels = nativeTint.pixels()
                val changed = actual.indices.count { actual[it] != expected[it] }
                val maxDelta = actual.indices.maxOf { i ->
                    (listOf(0, 8, 16, 24)).maxOf { shift ->
                        kotlin.math.abs((actual[i] ushr shift and 255) - (expected[i] ushr shift and 255))
                    }
                }
                println("CIRCULAR_STATIC_ORACLE sdk=${Build.VERSION.SDK_INT} themedDelta=$maxDelta changed=$changed " +
                    "explicitTintMatch=${actual.contentEquals(nativeTintPixels)}")
                assertArrayEquals("Native tint operation on independent stock static selector", nativeTintPixels, actual)
                assertArrayEquals("Theme fill and filtered paint preserve exact alpha coverage",
                    reference.pixels(Color.TRANSPARENT).map(Color::alpha).toIntArray(),
                    target.pixels(Color.TRANSPARENT).map(Color::alpha).toIntArray())
                assertTrue("Theme fill vs native tint channel quantization", maxDelta <= 1)
                assertEquals(127, root.alpha)
                assertSame(root, target.indeterminateDrawable)
                target.assertCircularAccessibility(stock)
                println("CIRCULAR_STATIC sdk=${Build.VERSION.SDK_INT} wrapper=${root.javaClass.name} " +
                    "static=${still.javaClass.name} animated=${animated.javaClass.name} nativeInk=${expected.count { it != backdrop }}")
                lease.accentAuto()
                assertSame(animatedOriginal, animated.colorFilter)
                assertSame(staticOriginal, still.colorFilter)
                assertArrayEquals("Exact native static paint after releasing both filters", stockPixels, target.pixels())

                val outside = BlendModeColorFilter(Color.BLUE, BlendMode.SRC_IN)
                still.colorFilter = outside
                lease.accent(ComposeColor(accent))
                assertNotSame(outside, still.colorFilter)
                lease.accentAuto()
                assertSame("Restore caller filter after update", outside, still.colorFilter)
                lease.accent(ComposeColor(accent))
                val newerOutside = BlendModeColorFilter(Color.MAGENTA, BlendMode.SRC_IN)
                still.colorFilter = newerOutside
                lease.accentAuto()
                assertSame("An outside write after styling remains in place", newerOutside, still.colorFilter)
                assertSame(animatedOriginal, animated.colorFilter)
                still.colorFilter = staticOriginal
            } finally {
                ProgressMotionScale.set(1f)
            }
        }
    }

    @Test fun stockCircularOriginalAnimatedVectorMatchesLiveNativeTintFrames() {
        lateinit var stock: ProgressBar
        lateinit var reference: ProgressBar
        lateinit var updatedReference: ProgressBar
        val updatedInk = Color.BLUE
        lateinit var target: ProgressBar
        compose.setContent {
            Column {
                AndroidView(factory = { circular(it).also { bar -> stock = bar } }, modifier = Modifier.size(56.dp))
                AndroidView(factory = { circular(it, nativeAccent = true).also { bar -> reference = bar } }, modifier = Modifier.size(56.dp))
                AndroidView(factory = { circular(it).also { bar ->
                    bar.indeterminateTintList = ColorStateList.valueOf(updatedInk)
                    updatedReference = bar
                } }, modifier = Modifier.size(56.dp))
                AndroidView(factory = { circular(it).also { bar -> target = bar } }, modifier = Modifier.size(56.dp))
            }
        }
        val samples = mutableListOf<IntArray>()
        var failure: Throwable? = null
        compose.runOnUiThread {
            val (root, animated, _) = target.circularLeaves()
            val original = animated.colorFilter
            val lease = target.accent(ComposeColor(accent), animated)
            val installed = animated.colorFilter as BlendModeColorFilter
            assertNotSame(original, installed)
            assertEquals(accent, installed.color)
            for (bar in listOf(target, reference, updatedReference, stock)) {
                val (wrapper, leaf, _) = bar.circularLeaves()
                bar.visibility = View.INVISIBLE
                bar.visibility = View.VISIBLE
                wrapper.alpha = 127
                leaf.reset()
                bar.pixels()
                bar.pixels()
            }
            val start = SystemClock.uptimeMillis()
            val handler = Handler(Looper.getMainLooper())
            for (time in listOf(160L, 320L, 480L)) {
                handler.postAtTime({
                    try {
                        val oracle = when (time) {
                            160L -> reference
                            320L -> {
                                lease.accent(ComposeColor(updatedInk))
                                assertEquals(updatedInk, (animated.colorFilter as BlendModeColorFilter).color)
                                updatedReference
                            }
                            else -> {
                                lease.accentAuto()
                                assertSame(original, animated.colorFilter)
                                stock
                            }
                        }
                        val expected = oracle.pixels()
                        val (_, referenceVector, _) = oracle.circularLeaves()
                        assertTrue("Running native reference frame must have visible ink", expected.any { it != backdrop })
                        assertTrue("Original native animation is running", animated.isRunning && referenceVector.isRunning)
                        assertSame(root, target.indeterminateDrawable)
                        assertSame(animated, root.current)
                        assertArrayEquals("Matched running circular frame after color update or reset", expected, target.pixels())
                        samples.add(stock.pixels(Color.TRANSPARENT).map(Color::alpha).toIntArray())
                        target.assertCircularAccessibility(oracle)
                        println("CIRCULAR_FRAME sdk=${Build.VERSION.SDK_INT} elapsed=${SystemClock.uptimeMillis() - start} " +
                            "ink=${expected.count { it != backdrop }} alpha=${root.alpha}")
                    } catch (error: Throwable) {
                        if (failure == null) failure = error
                    } finally {
                        if (time == 480L) lease.accentAuto()
                    }
                }, start + time)
            }
        }
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(500))
        compose.runOnIdle {
            failure?.let { throw it }
            assertEquals(3, samples.size)
            assertTrue("Original circular frame geometry evolves", !samples[0].contentEquals(samples[1]))
            assertTrue("Original circular frame geometry keeps evolving", !samples[1].contentEquals(samples[2]))
        }
    }

}
