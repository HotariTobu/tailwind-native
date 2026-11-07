package dev.tailwind.nativeui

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
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.graphics.drawable.ScaleDrawable
import android.os.Build
import android.view.ContextThemeWrapper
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
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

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

    private fun ProgressBar.pixels(): IntArray {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        return try {
            val canvas = Canvas(bitmap)
            canvas.drawColor(backdrop)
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
}
