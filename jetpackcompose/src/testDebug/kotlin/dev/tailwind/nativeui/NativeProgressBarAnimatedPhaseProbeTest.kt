package dev.tailwind.nativeui

import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.drawable.Animatable2
import android.graphics.drawable.AnimatedVectorDrawable
import android.graphics.drawable.Drawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.ContextThemeWrapper
import android.view.View
import android.widget.ProgressBar
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color as ComposeColor
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import java.time.Duration
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class NativeProgressBarAnimatedPhaseProbeTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    private class AnimationEvents : Animatable2.AnimationCallback() {
        var started = 0
        var ended = 0
        override fun onAnimationStart(drawable: Drawable?) { started++ }
        override fun onAnimationEnd(drawable: Drawable?) { ended++ }
        fun counts() = started to ended
    }

    @Test fun horizontalIndeterminateFilterAndResetPreserveRunningNativePhases() {
        val color = Color.rgb(230, 81, 19)
        lateinit var stock: ProgressBar
        lateinit var nativeTint: ProgressBar
        lateinit var target: ProgressBar
        fun ProgressBar.vector() = indeterminateDrawable as AnimatedVectorDrawable
        fun bar(context: Context) = ProgressBar(ContextThemeWrapper(context, android.R.style.Theme_Material_Light_NoActionBar),
            null, android.R.attr.progressBarStyleHorizontal).apply { setLayerType(View.LAYER_TYPE_SOFTWARE, null) }
        fun ProgressBar.pixels(): IntArray {
            val image = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            return try {
                val canvas = Canvas(image)
                canvas.drawColor(Color.WHITE)
                draw(canvas)
                IntArray(width * height).also { image.getPixels(it, 0, width, 0, 0, width, height) }
            } finally { image.recycle() }
        }
        compose.setContent {
            Column {
                AndroidView(factory = { bar(it).also { view -> stock = view } }, modifier = Modifier.size(224.dp, 48.dp))
                AndroidView(factory = { bar(it).also { view -> nativeTint = view } }, modifier = Modifier.size(224.dp, 48.dp))
                AndroidView(factory = { bar(it).also { view -> target = view } }, modifier = Modifier.size(224.dp, 48.dp))
            }
        }
        val frameHandler = Handler(Looper.getMainLooper())
        val frames = mutableListOf<IntArray>()
        val events = List(3) { AnimationEvents() }
        var sampled = 0
        var latest = 0L
        var sampleFailure: Throwable? = null
        try {
            compose.runOnUiThread {
                val bars = listOf(stock, nativeTint, target)
                assertTrue(bars.all { it.isAttachedToWindow && it.width > 100 && !it.isIndeterminate })
                val vector = target.vector()
                val originalFilter = vector.colorFilter
                val declaration = target.accent(ComposeColor(color), vector, active = false)
                nativeTint.indeterminateTintList = ColorStateList.valueOf(color)
                bars.zip(events).forEach { (bar, callback) -> bar.vector().registerAnimationCallback(callback) }
                val startTime = SystemClock.uptimeMillis()
                bars.forEach { it.isIndeterminate = true }
                // The native View starts the drawable on its first draw. The second software draw
                // drives a pending render-thread animator through the public UI-thread fallback.
                repeat(2) { bars.forEach { it.pixels() } }
                val initial = stock.pixels()
                assertTrue("Native start frame paints the stock track", initial.any { it != Color.WHITE })
                assertArrayEquals(initial, target.pixels())
                frames.add(initial)
                println("PROGRESS_START sdk=${Build.VERSION.SDK_INT} uptime=$startTime running=${vector.isRunning} events=${events.map { it.counts() }}")
                // Register callbacks before leaving the initiating UI turn, so the test idler
                // cannot drain native frames before the actual samples are installed.
                repeat(16) { index ->
                    frameHandler.postAtTime({
                        try {
                            val elapsed = SystemClock.uptimeMillis() - startTime
                            latest = maxOf(latest, elapsed)
                            val before = stock.pixels()
                            val evolved = frames.none { it.contentEquals(before) }
                            if (evolved) frames.add(before)
                            println("PROGRESS_FRAME sdk=${Build.VERSION.SDK_INT} elapsed=$elapsed evolved=$evolved " +
                                "running=${bars.map { it.vector().isRunning }} events=${events.map { it.counts() }}")
                            assertSame(vector, target.indeterminateDrawable)
                            assertTrue(bars.all { it.vector().isRunning })
                            assertTrue("Running target callbacks match native controls", events.all { it.counts() == events.first().counts() })
                            assertArrayEquals(before, target.pixels())
                            declaration.accent(ComposeColor(color))
                            val tinted = target.pixels()
                            assertFalse(before.contentEquals(tinted))
                            assertArrayEquals(nativeTint.pixels(), tinted)
                            declaration.accentAuto()
                            assertSame(originalFilter, vector.colorFilter)
                            assertArrayEquals(before, target.pixels())
                            assertTrue(vector.isRunning)
                        } catch (error: Throwable) {
                            if (sampleFailure == null) sampleFailure = error
                        } finally {
                            declaration.accentAuto()
                            sampled++
                        }
                    }, startTime + 125L * (index + 1))
                }
            }
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(2150))
            compose.runOnUiThread {
                val running = listOf(stock, nativeTint, target).map { it.vector().isRunning }
                val callbacks = events.map { it.counts() }
                println("PROGRESS_END sdk=${Build.VERSION.SDK_INT} sampled=$sampled elapsed=$latest distinct=${frames.size} running=$running events=$callbacks")
                sampleFailure?.let { throw it }
                assertEquals(16, sampled)
                assertTrue("Sampled the full native cycle", latest >= 2000)
                assertTrue("Independent native geometry changes in multiple phases", frames.size >= 3)
                assertTrue("Independent native animator started", events.first().started > 0)
                assertTrue("Original target matches native callback counts", callbacks.all { it == callbacks.first() })
                assertTrue("Original target matches native running state", running.all { it == running.first() })
            }
        } finally {
            compose.runOnUiThread {
                frameHandler.removeCallbacksAndMessages(null)
                listOf(stock, nativeTint, target).forEach { it.isIndeterminate = false }
            }
        }
    }
}
