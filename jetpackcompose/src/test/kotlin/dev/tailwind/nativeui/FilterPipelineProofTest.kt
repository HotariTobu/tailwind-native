package dev.tailwind.nativeui

import android.graphics.Bitmap
import android.graphics.BlendMode
import android.graphics.BlurMaskFilter
import android.graphics.ColorMatrixColorFilter
import android.graphics.HardwareRenderer
import android.graphics.PixelFormat
import android.graphics.RenderEffect
import android.graphics.RenderNode
import android.graphics.LinearGradient
import android.graphics.Shader
import android.media.ImageReader
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.EditorInfo
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.InternalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toColorLong
import androidx.compose.ui.platform.InterceptPlatformTextInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.PlatformTextInputInterceptor
import androidx.compose.ui.platform.PlatformTextInputMethodRequest
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.assertIsFocused
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

// The production painter consumes a resolved common-scope record. This adapter
// has no declaration ownership and asserts one original foreground call per pass.
private typealias PipelineShadow = TWElementFilterShadow
private typealias PipelineRecord = TWElementFilters
private fun pipelineBitmap(width: Int, height: Int) = Bitmap.createBitmap(width, height, Bitmap.Config.RGBA_F16,
    true, android.graphics.ColorSpace.get(android.graphics.ColorSpace.Named.EXTENDED_SRGB)).apply { density = Bitmap.DENSITY_NONE }
private fun Modifier.pipelineProof(record: PipelineRecord, paintPass: () -> Unit = {}, originalDraw: () -> Unit = {}): Modifier =
    Modifier.drawWithCache {
        val painter = elementFilterPaint(record, androidx.compose.ui.geometry.Rect(0f,0f,size.width,size.height))
        onDrawWithContent {
            paintPass()
            var forwards = 0
            try { painter.draw(this) { forwards++; originalDraw(); drawContent() } }
            finally { check(forwards == 1) { "Each filter paint pass must forward original drawContent exactly once, got $forwards" } }
        }
    }.then(this)

private fun proofBrightness(amount: Float) = floatArrayOf(amount,0f,0f,0f,0f, 0f,amount,0f,0f,0f,
    0f,0f,amount,0f,0f, 0f,0f,0f,1f,0f)
private fun proofContrast(amount: Float): FloatArray { val offset = 127.5f * (1 - amount)
    return floatArrayOf(amount,0f,0f,0f,offset, 0f,amount,0f,0f,offset,
        0f,0f,amount,0f,offset, 0f,0f,0f,1f,0f) }
private fun Modifier.nativeProofMatrix(values: FloatArray) = drawWithCache {
    val paint = android.graphics.Paint().apply { colorFilter = ColorMatrixColorFilter(values) }
    onDrawWithContent { val canvas = drawContext.canvas.nativeCanvas; val token = canvas.saveLayer(null, paint)
        try { drawContent() } finally { canvas.restoreToCount(token) } }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class FilterPipelineProofTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @OptIn(InternalComposeUiApi::class)
    private fun invalidate(view: View) { (view as? ViewRootForTest)?.invalidateDescendants();
        if (view is ViewGroup) for (i in 0 until view.childCount) invalidate(view.getChildAt(i)); view.invalidate() }
    private fun drawWindow(hardware: Boolean, action: (Bitmap) -> Unit) = compose.runOnIdle {
        val view = compose.activity.window.decorView
        invalidate(view)
        if (!hardware) {
            val bitmap = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
            try { view.draw(android.graphics.Canvas(bitmap)); action(bitmap) } finally { bitmap.recycle() }
        } else {
            val root = RenderNode("FilterPipelineProof.capture").apply { setPosition(0, 0, view.width, view.height) }
            val canvas = root.beginRecording()
            assertTrue("Native accelerated canvas positive", canvas.isHardwareAccelerated)
            try { view.draw(canvas) } finally { root.endRecording() }
            val reader = ImageReader.newInstance(view.width, view.height, PixelFormat.RGBA_8888, 1)
            val renderer = HardwareRenderer()
            try {
                renderer.setSurface(reader.surface); renderer.setContentRoot(root); renderer.createRenderRequest().syncAndDraw()
                val image = requireNotNull(reader.acquireNextImage())
                try { val plane = image.planes[0]
                    val bitmap = Bitmap.createBitmap(plane.rowStride / plane.pixelStride, image.height, Bitmap.Config.ARGB_8888)
                    try { bitmap.copyPixelsFromBuffer(plane.buffer); action(bitmap) } finally { bitmap.recycle() }
                } finally { image.close() }
            } finally { renderer.setContentRoot(null); root.discardDisplayList(); renderer.destroy(); reader.close() }
        }
    }
    private fun capture(tag: String, hardware: Boolean = false): IntArray {
        compose.waitForIdle()
        val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
        var pixels = IntArray(0)
        drawWindow(hardware) { image -> pixels = IntArray(80 * 64).also {
            image.getPixels(it, 0, 80, bounds.left.roundToInt(), bounds.top.roundToInt(), 80, 64)
        } }
        return pixels
    }
    private val shadows = listOf(
        PipelineShadow(Color(0x800000FF), 0f, 8f, 0f),
        PipelineShadow(Color(0x8000FF00), 0f, 0f, 9f),
        PipelineShadow(Color(0x80FF0000), 0f, -7f, 0f),
        PipelineShadow(Color(0x80000000), 0f, 0f, -6f),
        PipelineShadow(Color(0x80FF00FF), 0f, 5f, 4f))
    private fun seed(bitmap: Bitmap, multiColor: Boolean = false) = seedCanvas(android.graphics.Canvas(bitmap),multiColor)
    private fun seedCanvas(canvas: android.graphics.Canvas, multiColor: Boolean = false) {
        val paint = android.graphics.Paint().apply { color = android.graphics.Color.argb(160, 160, 96, 32) }
        canvas.drawRect(12f, 12f, 28f, 28f, paint)
        canvas.drawRect(28f, 12f, 36f, 18f, paint)
        if (multiColor) {
            paint.color = android.graphics.Color.rgb(221,204,187); canvas.drawRect(28f,12f,44f,28f,paint)
            paint.color = android.graphics.Color.argb(96,32,144,224); canvas.drawRect(20f,22f,40f,38f,paint)
        }
    }
    // Independent native alpha extraction/source-over oracle, not the pipeline
    // callback or library renderer. The wrong parallel oracle is a positive
    // distinction showing that preceding shadows feed subsequent silhouettes.
    private fun expectedShadows(list: List<PipelineShadow>, sequential: Boolean): IntArray {
        val original = pipelineBitmap(80, 64).also { seed(it) }
        var result = original.copy(Bitmap.Config.RGBA_F16, true)
        try {
            for (shadow in list) {
                val input = if (sequential) result else original
                val alpha = input.extractAlpha()
                val next = pipelineBitmap(80, 64)
                val canvas = android.graphics.Canvas(next)
                canvas.drawBitmap(alpha, shadow.x, shadow.y, android.graphics.Paint().apply { setColor(shadow.color.convert(ColorSpaces.ExtendedSrgb).toColorLong()) })
                canvas.drawBitmap(result, 0f, 0f, null)
                alpha.recycle(); result.recycle(); result = next
            }
            val final = Bitmap.createBitmap(80, 64, Bitmap.Config.ARGB_8888)
            try { val canvas = android.graphics.Canvas(final); canvas.drawColor(android.graphics.Color.WHITE); canvas.drawBitmap(result, 0f, 0f, null)
                return IntArray(80 * 64).also { final.getPixels(it, 0, 80, 0, 0, 80, 64) }
            } finally { final.recycle() }
        } finally { result.recycle(); original.recycle() }
    }
    private fun expectedHardwareShadows(list: List<PipelineShadow>): IntArray = expectedHardwareGraph(list)
    private fun expectedHardwareGraph(list: List<PipelineShadow>, matrices: List<FloatArray> = emptyList(), sigma: Float = 0f, multiColor: Boolean = false): IntArray = compose.runOnIdle {
        val layers = mutableListOf<RenderNode>()
        val leaf = RenderNode("Independent.native.original").apply { setPosition(0,0,80,64); setClipToBounds(false) }
        layers += leaf
        val source = leaf.beginRecording()
        try {
            seedCanvas(source,multiColor)
        } finally { leaf.endRecording() }
        var previous = leaf
        fun nativeStage(effect: RenderEffect) {
            val layer = RenderNode("Independent.native.function").apply {
                setPosition(0,0,80,64); setClipToBounds(false); setRenderEffect(effect)
            }
            layers += layer
            val recording = layer.beginRecording()
            try { recording.drawRenderNode(previous) } finally { layer.endRecording() }
            previous = layer
        }
        if (sigma > 0) nativeStage(RenderEffect.createBlurEffect(max(.001f,(sigma-.5f)/.57735f),max(.001f,(sigma-.5f)/.57735f),Shader.TileMode.DECAL))
        for (matrix in matrices) {
            nativeStage(RenderEffect.createColorFilterEffect(ColorMatrixColorFilter(matrix)))
            if (android.os.Build.VERSION.SDK_INT >= 33) nativeStage(RenderEffect.createRuntimeShaderEffect(android.graphics.RuntimeShader("""
                uniform shader source;
                half4 main(float2 point) { half4 c = source.eval(point); return half4(clamp(c.rgb,half3(0),half3(c.a)),c.a); }
            """.trimIndent()),"source"))
        }
        for (entry in list) if (entry.color.alpha != 0f) {
            val packed = entry.color.convert(ColorSpaces.ExtendedSrgb).toColorLong()
            val input = RenderEffect.createOffsetEffect(0f,0f)
            val color = RenderEffect.createShaderEffect(LinearGradient(0f,0f,1f,0f,longArrayOf(packed,packed),null,Shader.TileMode.CLAMP))
            var silhouette = RenderEffect.createBlendModeEffect(input,color,BlendMode.SRC_IN)
            if (entry.sigma > 0) silhouette = RenderEffect.createBlurEffect(max(.001f,(entry.sigma-.5f)/.57735f),max(.001f,(entry.sigma-.5f)/.57735f),silhouette,Shader.TileMode.DECAL)
            val shifted = RenderEffect.createOffsetEffect(entry.x,entry.y,silhouette)
            val oneNativeStage = RenderEffect.createBlendModeEffect(shifted,input,BlendMode.SRC_OVER)
            val layer = RenderNode("Independent.native.stage").apply {
                setPosition(0,0,80,64); setClipToBounds(false); setRenderEffect(oneNativeStage)
            }
            layers += layer
            val recording = layer.beginRecording()
            try { recording.drawRenderNode(previous) } finally { layer.endRecording() }
            previous = layer
        }
        val root = RenderNode("Independent.native.background").apply { setPosition(0,0,80,64) }
        layers += root
        val recording = root.beginRecording()
        try { recording.drawColor(android.graphics.Color.WHITE); recording.drawRenderNode(previous) }
        finally { root.endRecording() }
        val reader = ImageReader.newInstance(80,64,PixelFormat.RGBA_8888,1)
        val renderer = HardwareRenderer()
        try {
            renderer.setSurface(reader.surface); renderer.setContentRoot(root); renderer.createRenderRequest().syncAndDraw()
            val image = requireNotNull(reader.acquireNextImage())
            try {
                val plane = image.planes[0]
                val bitmap = Bitmap.createBitmap(plane.rowStride / plane.pixelStride,64,Bitmap.Config.ARGB_8888)
                try { bitmap.copyPixelsFromBuffer(plane.buffer)
                    IntArray(80 * 64).also { bitmap.getPixels(it,0,80,0,0,80,64) }
                } finally { bitmap.recycle() }
            } finally { image.close() }
        } finally { renderer.setContentRoot(null); layers.forEach { it.discardDisplayList() }; renderer.destroy(); reader.close() }
    }
    private fun recordPixelAgreement(label: String, expected: IntArray, actual: IntArray, failures: MutableList<String>) {
        val first = expected.indices.firstOrNull { expected[it] != actual[it] }
        val count = expected.indices.count { expected[it] != actual[it] }
        println("FILTER_PIXELS $label differences=$count first=$first expected=${first?.let { expected[it].toUInt().toString(16) }} actual=${first?.let { actual[it].toUInt().toString(16) }}")
        if (first != null) failures += "$label/$count/$first/${expected[first].toUInt().toString(16)}/${actual[first].toUInt().toString(16)}"
    }
    @Test fun arbitrarySequentialShadowListPaintsTheOriginalOnce() {
        val current = mutableStateOf(PipelineRecord())
        var draws = 0
        var passes = 0
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Box(Modifier.size(80.dp, 64.dp).background(Color.White).testTag("source")
                .then(Modifier.pipelineProof(current.value, paintPass = { passes++ }) { draws++ }).drawWithContent {
                    val p = android.graphics.Paint().apply { color = android.graphics.Color.argb(160,160,96,32) }
                    drawContext.canvas.nativeCanvas.drawRect(12f,12f,28f,28f,p)
                    drawContext.canvas.nativeCanvas.drawRect(28f,12f,36f,18f,p)
                    drawContent()
                })
        } }
        assertFalse("Independent sequential and parallel shadows differ", expectedShadows(shadows, true).contentEquals(expectedShadows(shadows, false)))
        val failures = mutableListOf<String>()
        for (length in listOf(0,1,3,5,0)) {
            compose.runOnIdle { current.value = PipelineRecord(shadows = shadows.take(length)) }
            for (hardware in listOf(false, true)) {
                compose.waitForIdle(); compose.runOnIdle { draws = 0; passes = 0 }
                val actual = capture("source", hardware)
                assertTrue("Actual paint pass positive length=$length hardware=$hardware", passes > 0)
                assertEquals("One original drawContent per actual paint pass length=$length hardware=$hardware", passes, draws)
                val expected = if (hardware) expectedHardwareShadows(shadows.take(length)) else expectedShadows(shadows.take(length),true)
                recordPixelAgreement("nativeSequential length=$length hardware=$hardware",expected,actual,failures)
            }
        }
        assertTrue("Exact independent native stage disagreements: $failures", failures.isEmpty())
    }
    @Test fun intermediateClampMatchesIndependentNativeColorAndDiffersFromCombinedMatrix() {
        val record = PipelineRecord(brightness = 200.0, contrast = 50.0)
        @Composable fun Sample(prefix: String, alpha: Float) {
            val source = Color(.8f,.8f,.8f,alpha,ColorSpaces.ExtendedSrgb)
            val expected = Color(.75f,.75f,.75f,alpha,ColorSpaces.ExtendedSrgb)
            Row {
                Box(Modifier.size(80.dp,64.dp).testTag("${prefix}actual").background(Color.White)
                    .then(Modifier.pipelineProof(record)).background(source))
                Box(Modifier.size(80.dp,64.dp).testTag("${prefix}native").background(Color.White).background(expected))
                Box(Modifier.size(80.dp,64.dp).testTag("${prefix}wrong").background(Color.White)
                    .nativeProofMatrix(floatArrayOf(1f,0f,0f,0f,63.75f,0f,1f,0f,0f,63.75f,0f,0f,1f,0f,63.75f,0f,0f,0f,1f,0f)).background(source))
            }
        }
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column { Sample("opaque-",1f); Sample("alpha-",.5f) }
        } }
        val failures = mutableListOf<String>()
        for (prefix in listOf("opaque-","alpha-")) for (hardware in listOf(false,true)) {
            val expected = capture("${prefix}native", hardware)
            assertFalse("Independent combined matrix is observably wrong", expected.contentEquals(capture("${prefix}wrong", hardware)))
            recordPixelAgreement("componentClamp $prefix hardware=$hardware",expected,capture("${prefix}actual",hardware),failures)
        }
        assertTrue("Each component must clamp: $failures",failures.isEmpty())
    }

    @Test fun nativeInterposedFilterKeepsItsOriginalPositionAsTheRecordUpdates() {
        val current = mutableStateOf(PipelineRecord(brightness = 75.0))
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Row {
                Box(Modifier.size(80.dp,64.dp).testTag("actual").then(Modifier.pipelineProof(current.value))
                    .nativeProofMatrix(proofContrast(1.25f)).background(Color(0xFFA06020)))
                Box(Modifier.size(80.dp,64.dp).testTag("native").nativeProofMatrix(proofContrast(1.25f))
                    .nativeProofMatrix(proofBrightness(.75f)).background(Color(0xFFA06020)))
            }
        } }
        // Changing only record values cannot move the fixed pipeline across the
        // caller-owned native filter. The reference is an independently native
        // ordered layer graph with the same source.
        for (hardware in listOf(false,true)) {
            val actual = capture("actual",hardware)
            val native = capture("native",hardware)
            assertFalse("Native interposition must be an observable order distinction", actual.contentEquals(native))
            val center = actual[32 * 80 + 40]
            assertEquals("Native C125 then owned B75", android.graphics.Color.rgb(126,66,6), center)
        }
        compose.runOnIdle { current.value = PipelineRecord(brightness = 75.0, contrast = 125.0) }
        for (hardware in listOf(false,true)) {
            val center = capture("actual",hardware)[32 * 80 + 40]
            // Source C125→owned B75→owned C125: independent encoded-sRGB affine formula.
            assertEquals(android.graphics.Color.rgb(126,51,0), center)
        }
    }
    private fun independentAllColorFunctions(): List<FloatArray> {
        val brightness=proofBrightness(1.75f); val contrast=proofContrast(.65f)
        val gray=floatArrayOf(.84252f,.14304f,.01444f,0f,0f, .04252f,.94304f,.01444f,0f,0f,
            .04252f,.14304f,.81444f,0f,0f, 0f,0f,0f,1f,0f)
        val c=kotlin.math.cos(kotlin.math.PI/6).toFloat(); val q=kotlin.math.sin(kotlin.math.PI/6).toFloat()
        val hue=floatArrayOf(.213f+.787f*c-.213f*q,.715f-.715f*c-.715f*q,.072f-.072f*c+.928f*q,0f,0f,
            .213f-.213f*c+.143f*q,.715f+.285f*c+.140f*q,.072f-.072f*c-.283f*q,0f,0f,
            .213f-.213f*c-.787f*q,.715f-.715f*c+.715f*q,.072f+.928f*c+.072f*q,0f,0f, 0f,0f,0f,1f,0f)
        val invert=floatArrayOf(.8f,0f,0f,0f,25.5f, 0f,.8f,0f,0f,25.5f, 0f,0f,.8f,0f,25.5f, 0f,0f,0f,1f,0f)
        val saturation=floatArrayOf(1.27545f,-.25025f,-.0252f,0f,0f, -.07455f,1.09975f,-.0252f,0f,0f,
            -.07455f,-.25025f,1.3248f,0f,0f, 0f,0f,0f,1f,0f)
        val sepia=floatArrayOf(.8786f,.1538f,.0378f,0f,0f, .0698f,.9372f,.0336f,0f,0f,
            .0544f,.1068f,.8262f,0f,0f, 0f,0f,0f,1f,0f)
        return listOf(brightness,contrast,gray,hue,invert,saturation,sepia)
    }
    private fun idealSoftwareGraph(matrices: List<FloatArray>, list: List<PipelineShadow>, sigma: Float, blurFirst: Boolean): IntArray {
        var image=pipelineBitmap(80,64).also { seed(it,true) }
        try {
            if (blurFirst && sigma>0) gaussianBlurPixels(image,sigma)
            // Scalar primary matrix equations over the actual F16 source, rather
            // than the production ColorMatrixColorFilter implementation.
            for (matrix in matrices) {
                val bytes=java.nio.ByteBuffer.allocateDirect(image.byteCount).order(java.nio.ByteOrder.nativeOrder())
                image.copyPixelsToBuffer(bytes)
                for (y in 0 until image.height) for (x in 0 until image.width) {
                    val offset=y*image.rowBytes+x*8
                    val a=android.util.Half.toFloat(bytes.getShort(offset+6)).toDouble()
                    val source=DoubleArray(3) { channel -> if(a==0.0) 0.0 else android.util.Half.toFloat(bytes.getShort(offset+channel*2))/a }
                    val result=DoubleArray(3) { row -> (source[0]*matrix[row*5]+source[1]*matrix[row*5+1]+source[2]*matrix[row*5+2]+a*matrix[row*5+3]+matrix[row*5+4]/255.0).coerceIn(0.0,1.0)*a }
                    for (channel in 0..2) bytes.putShort(offset+channel*2,android.util.Half.toHalf(result[channel].toFloat()))
                }
                bytes.rewind();image.copyPixelsFromBuffer(bytes)
            }
            if (!blurFirst && sigma>0) gaussianBlurPixels(image,sigma)
            for (entry in list) if(entry.color.alpha!=0f) {
                val offsets=IntArray(2)
                val alpha=image.extractAlpha(android.graphics.Paint().apply { if(entry.sigma>0) maskFilter=BlurMaskFilter(max(.001f,(entry.sigma-.5f)/.57735f),BlurMaskFilter.Blur.NORMAL) },offsets)
                val next=pipelineBitmap(80,64);val canvas=android.graphics.Canvas(next)
                canvas.drawBitmap(alpha,entry.x+offsets[0],entry.y+offsets[1],android.graphics.Paint().apply { setColor(entry.color.convert(ColorSpaces.ExtendedSrgb).toColorLong()) })
                canvas.drawBitmap(image,0f,0f,null);alpha.recycle();image.recycle();image=next
            }
            val final=Bitmap.createBitmap(80,64,Bitmap.Config.ARGB_8888)
            try { val canvas=android.graphics.Canvas(final);canvas.drawColor(android.graphics.Color.WHITE);canvas.drawBitmap(image,0f,0f,null)
                return IntArray(80*64).also { final.getPixels(it,0,80,0,0,80,64) }
            } finally { final.recycle() }
        } finally { image.recycle() }
    }
    private fun independentSampledShadowAlpha(source: Bitmap, sigma: Float): Bitmap {
        // Direct 2-D Gaussian over independently read F16 source coverage;
        // production evaluates a separable Float convolution in its capture.
        val radius=ceil(4*sigma.toDouble()).toInt()
        val weights=(-radius..radius).map {kotlin.math.exp(-it.toDouble()*it/(2*sigma.toDouble()*sigma))}
        val total=weights.sum()
        val input=java.nio.ByteBuffer.allocateDirect(source.byteCount).order(java.nio.ByteOrder.nativeOrder())
        source.copyPixelsToBuffer(input)
        val result=pipelineBitmap(source.width,source.height)
        val output=java.nio.ByteBuffer.allocateDirect(result.byteCount).order(java.nio.ByteOrder.nativeOrder())
        for(y in 0 until source.height) for(x in 0 until source.width) {
            var alpha=0.0
            for(dy in -radius..radius) for(dx in -radius..radius) {
                if(y+dy !in 0 until source.height || x+dx !in 0 until source.width) continue
                val a=android.util.Half.toFloat(input.getShort((y+dy)*source.rowBytes+(x+dx)*8+6))
                alpha+=a*weights[dy+radius]*weights[dx+radius]
            }
            output.putShort(y*result.rowBytes+x*8+6,android.util.Half.toHalf((alpha/(total*total)).toFloat()))
        }
        result.copyPixelsFromBuffer(output)
        return result
    }
    private fun nativeSoftwareGraph(matrices: List<FloatArray>, list: List<PipelineShadow>, sigma: Float, blurFirst: Boolean): IntArray {
        var image=pipelineBitmap(80,64).also { seed(it,true) }
        try {
            if(blurFirst && sigma>0) gaussianBlurPixels(image,sigma)
            for(matrix in matrices) {
                val next=pipelineBitmap(80,64)
                android.graphics.Canvas(next).drawBitmap(image,0f,0f,android.graphics.Paint().apply { colorFilter=ColorMatrixColorFilter(matrix) })
                // Native API precision and premultiplication are part of this
                // independent renderer. A Double+Half ideal model is not its
                // bit-exact substitute, even when the coefficients are equal.
                val bytes=java.nio.ByteBuffer.allocateDirect(next.byteCount).order(java.nio.ByteOrder.nativeOrder());next.copyPixelsToBuffer(bytes)
                for(y in 0 until next.height) for(x in 0 until next.width) {
                    val offset=y*next.rowBytes+x*8;val alpha=android.util.Half.toFloat(bytes.getShort(offset+6))
                    for(channel in 0..2) bytes.putShort(offset+channel*2,android.util.Half.toHalf(android.util.Half.toFloat(bytes.getShort(offset+channel*2)).coerceIn(0f,alpha)))
                }
                bytes.rewind();next.copyPixelsFromBuffer(bytes);image.recycle();image=next
            }
            if(!blurFirst && sigma>0) gaussianBlurPixels(image,sigma)
            for(entry in list) if(entry.color.alpha!=0f) {
                val color=entry.color.convert(ColorSpaces.ExtendedSrgb).toColorLong()
                val next=pipelineBitmap(80,64);val canvas=android.graphics.Canvas(next)
                if(entry.sigma>0 && entry.sigma<2) {
                    val alpha=independentSampledShadowAlpha(image,entry.sigma)
                    try {
                        android.graphics.Canvas(alpha).drawColor(color,BlendMode.SRC_IN)
                        canvas.drawBitmap(alpha,entry.x,entry.y,null)
                    } finally {alpha.recycle()}
                } else {
                    val offsets=IntArray(2)
                    val alpha=image.extractAlpha(android.graphics.Paint().apply { if(entry.sigma>0) maskFilter=BlurMaskFilter(max(.001f,(entry.sigma-.5f)/.57735f),BlurMaskFilter.Blur.NORMAL) },offsets)
                    try {canvas.drawBitmap(alpha,entry.x+offsets[0],entry.y+offsets[1],android.graphics.Paint().apply {setColor(color)})}
                    finally {alpha.recycle()}
                }
                canvas.drawBitmap(image,0f,0f,null);image.recycle();image=next
            }
            val final=Bitmap.createBitmap(80,64,Bitmap.Config.ARGB_8888)
            try { val canvas=android.graphics.Canvas(final);canvas.drawColor(android.graphics.Color.WHITE);canvas.drawBitmap(image,0f,0f,null)
                return IntArray(80*64).also { final.getPixels(it,0,80,0,0,80,64) }
            } finally { final.recycle() }
        } finally { image.recycle() }
    }
    private fun scalarIdealAndOpaqueMidpointControls() {
        fun brightness(value:Double,amount:Double)=(value*amount).coerceIn(0.0,1.0)
        fun contrast(value:Double,amount:Double)=(value*amount+(1-amount)/2).coerceIn(0.0,1.0)
        val source=listOf(.625,.375,.125)
        val canonical=source.map { contrast(brightness(it,.75),1.25) }
        val reverse=source.map { brightness(contrast(it,1.25),.75) }
        assertEquals(listOf(.4609375,.2265625,0.0),canonical)
        assertEquals(listOf(.4921875,.2578125,.0234375),reverse)
        assertEquals(.75,contrast(brightness(.8,2.0),.5),0.0)
        assertEquals(.5,(1.0+.5*(1-1.0))*.5,0.0)
        assertEquals(.625,.5+.25*(1-.5),0.0)
        val nativeBits=mutableListOf<Int>()
        val nearestBits=mutableListOf<Int>()
        val towardZeroBits=mutableListOf<Int>()
        for(bias in listOf(-.0001f,0f,.0001f)) {
            val pixel=pipelineBitmap(1,1);val raw=java.nio.ByteBuffer.allocateDirect(pixel.byteCount).order(java.nio.ByteOrder.nativeOrder())
            raw.putShort(0,0x37f4.toShort());raw.putShort(6,0x3c00.toShort());pixel.copyPixelsFromBuffer(raw)
            val output=pipelineBitmap(1,1);val matrix=proofBrightness(1.75f).also { it[4]=bias*255f }
            try {
                android.graphics.Canvas(output).drawBitmap(pixel,0f,0f,android.graphics.Paint().apply { colorFilter=ColorMatrixColorFilter(matrix) })
                val bytes=java.nio.ByteBuffer.allocateDirect(output.byteCount).order(java.nio.ByteOrder.nativeOrder());output.copyPixelsToBuffer(bytes)
                assertEquals("Opaque native alpha positive",0x3c00,bytes.getShort(6).toInt() and 65535)
                nativeBits+=bytes.getShort(0).toInt() and 65535
                val exact=android.util.Half.toFloat(0x37f4.toShort())*1.75f+bias
                val nearest=android.util.Half.toHalf(exact);val nearestInt=nearest.toInt() and 65535
                nearestBits+=nearestInt
                towardZeroBits+=if(android.util.Half.toFloat(nearest)>exact) nearestInt-1 else nearestInt
            } finally { pixel.recycle();output.recycle() }
        }
        assertEquals(listOf(0x3af5,0x3af6,0x3af6),nearestBits)
        assertEquals(listOf(0x3af5,0x3af5,0x3af5),towardZeroBits)
        // Different native raster backends have distinct legitimate F16 stores;
        // neither profile is used to alter the main native-reference pixels.
        assertTrue("Independent opaque native F16 conversion profile: $nativeBits",nativeBits==nearestBits || nativeBits==towardZeroBits)
    }
    @Test fun actualTypedPainterKeepsAllFunctionsInCanonicalOrderWithBlurredColoredShadowList() = fullFunctionGraph(false)
    @Test fun publicFiltersKeepAllFunctionsInCanonicalOrderWithBlurredColoredShadowList() = fullFunctionGraph(true)
    private fun fullFunctionGraph(publicApi: Boolean) {
        val list=listOf(PipelineShadow(Color(.8f,.3f,.6f,.4f,ColorSpaces.ExtendedSrgb),1f,3.5f,-1.25f),
            PipelineShadow(Color(.1f,.7f,.2f,.65f,ColorSpaces.ExtendedSrgb),2f,-4f,5f),
            PipelineShadow(Color.Transparent,17f,17f,10f))
        // Deliberately write the fields out of canonical order, and overwrite an
        // earlier brightness declaration without replacing the original source.
        val declarations=listOf(TWElementFilterDeclaration.Brightness(40.0),TWElementFilterDeclaration.Shadows(list),
            TWElementFilterDeclaration.Sepia(20.0),TWElementFilterDeclaration.Saturate(135.0),TWElementFilterDeclaration.Invert(10.0),
            TWElementFilterDeclaration.Hue(390.0),TWElementFilterDeclaration.Grayscale(20.0),TWElementFilterDeclaration.Contrast(65.0),
            TWElementFilterDeclaration.Brightness(175.0),TWElementFilterDeclaration.Blur(1f))
        val record=declarations.fold(TWElementFilters()) { values,next->values.merged(next) }
        val matrices=independentAllColorFunctions()
        scalarIdealAndOpaqueMidpointControls()
        val native=nativeSoftwareGraph(matrices,list,1f,true)
        assertFalse("Independent wrong blur placement must differ",native.contentEquals(nativeSoftwareGraph(matrices,list,1f,false)))
        assertFalse("Independent reverse component order must differ",native.contentEquals(nativeSoftwareGraph(matrices.reversed(),list,1f,true)))
        val ideal=idealSoftwareGraph(matrices,list,1f,true)
        assertFalse("Separate scalar ideal wrong order positive",ideal.contentEquals(idealSoftwareGraph(matrices.reversed(),list,1f,true)))
        assertFalse("Separate scalar ideal wrong blur positive",ideal.contentEquals(idealSoftwareGraph(matrices,list,1f,false)))
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Box(Modifier.size(80.dp,64.dp).background(Color.White).testTag("full-painter")
                .then(if(publicApi) Modifier.brightnessPercent(40).dropShadow(list.map { TW.DropShadowLayer(it.color,it.sigma,it.x,it.y) })
                    .sepia(20).saturate(135).invert(10).hueRotate(390).grayscalePercent(20)
                    .contrastPercent(65).brightnessPercent(175).blur(1) else Modifier.pipelineProof(record))
                .drawWithContent { seedCanvas(drawContext.canvas.nativeCanvas,true);drawContent() })
        } }
        val failures=mutableListOf<String>()
        val actualSoftware=capture("full-painter",false)
        val actualHardware=capture("full-painter",true)
        val independentHardware=expectedHardwareGraph(list,matrices,1f,true)
        recordPixelAgreement("allFunctions software",native,actualSoftware,failures)
        recordPixelAgreement("allFunctions hardware",independentHardware,actualHardware,failures)
        assertTrue("Actual typed painter differs from independent complete native references: $failures",failures.isEmpty())
    }
    @Test fun laterPublicShadowListReplacesTheEntireEarlierComponent() {
        val earlier=shadows.take(1)
        val later=shadows.drop(1).take(1)
        val count=mutableStateOf(1)
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Box(Modifier.size(80.dp,64.dp).background(Color.White).testTag("latest-list")
                .dropShadow(earlier.map {TW.DropShadowLayer(it.color,it.sigma,it.x,it.y)})
                .dropShadow(later.take(count.value).map {TW.DropShadowLayer(it.color,it.sigma,it.x,it.y)})
                .drawWithContent {seedCanvas(drawContext.canvas.nativeCanvas);drawContent()})
        } }
        assertFalse("Independent accumulated old shadow must differ from replacement",expectedShadows(later,true).contentEquals(expectedShadows(earlier+later,true)))
        val failures=mutableListOf<String>()
        for(length in listOf(1,0,1,0)) {
            compose.runOnIdle {count.value=length};compose.waitForIdle()
            val list=later.take(length)
            recordPixelAgreement("public latest software length=$length",expectedShadows(list,true),capture("latest-list",false),failures)
            recordPixelAgreement("public latest hardware length=$length",expectedHardwareGraph(list),capture("latest-list",true),failures)
        }
        assertTrue("Public shadow list must replace/reset the component: $failures",failures.isEmpty())
    }
    @Test fun publicOpacityIsAGroupAfterFiltersInBothDeclarationOrders() {
        fun nativePixel(alphaBeforeShadow: Boolean): Int {
            val image=Bitmap.createBitmap(40,40,Bitmap.Config.ARGB_8888)
            val canvas=android.graphics.Canvas(image)
            canvas.drawColor(android.graphics.Color.WHITE)
            val alphaPaint=android.graphics.Paint().apply { alpha=128 }
            val token=if(!alphaBeforeShadow) canvas.saveLayer(null,alphaPaint) else -1
            val sourceAlpha=if(alphaBeforeShadow) 128 else 255
            canvas.drawRect(16f,8f,32f,24f,android.graphics.Paint().apply {
                color=android.graphics.Color.argb((128*sourceAlpha/255f).roundToInt(),0,0,255)
            })
            canvas.drawRect(8f,8f,24f,24f,android.graphics.Paint().apply {
                color=android.graphics.Color.argb(sourceAlpha,255,0,0)
            })
            if(token>=0) canvas.restoreToCount(token)
            return image.getPixel(20,12).also { image.recycle() }
        }
        val expected=nativePixel(false)
        val single=Bitmap.createBitmap(40,40,Bitmap.Config.ARGB_8888)
        val singleCanvas=android.graphics.Canvas(single)
        singleCanvas.drawColor(android.graphics.Color.WHITE)
        val singleLayer=singleCanvas.saveLayer(null,android.graphics.Paint().apply { alpha=128 })
        singleCanvas.drawRect(8f,8f,24f,24f,android.graphics.Paint().apply { color=android.graphics.Color.RED })
        singleCanvas.restoreToCount(singleLayer)
        assertEquals("Opaque source must cover its shadow before native group alpha",single.getPixel(20,12),expected)
        assertNotEquals("Native group alpha must remain visible against white",android.graphics.Color.WHITE,expected)
        assertNotEquals("Native group alpha must remain distinguishable from opaque source",android.graphics.Color.RED,expected)
        single.recycle()
        assertNotEquals("Alpha before shadow must be independently distinguishable",expected,nativePixel(true))
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            Column { for(order in 0..1) {
                val shadow=Modifier.dropShadow(listOf(TW.DropShadowLayer(Color(0x800000FF),0,8,0)))
                val effects=if(order==0) shadow.opacityPercent(50) else Modifier.opacityPercent(50).then(shadow)
                Box(Modifier.size(80.dp,64.dp).background(Color.White).testTag("opacity-$order").then(effects)
                    .drawWithContent { drawRect(Color.Red,androidx.compose.ui.geometry.Offset(8f,8f),androidx.compose.ui.geometry.Size(16f,16f));drawContent() })
            } }
        } }
        val failures=mutableListOf<String>()
        for(order in 0..1) for(hardware in listOf(false,true)) {
            val actual=capture("opacity-$order",hardware)[12*80+20]
            if(actual!=expected) failures+="order=$order hardware=$hardware expected=${expected.toUInt().toString(16)} actual=${actual.toUInt().toString(16)}"
        }
        assertTrue("Own opacity must follow the complete same-element filter graph: $failures",failures.isEmpty())
    }
    @OptIn(ExperimentalComposeUiApi::class)
    @Test fun changingArbitraryListKeepsTheOriginalNativeInputImeAndAccessibility() = nativeInputList(false)
    @OptIn(ExperimentalComposeUiApi::class)
    @Test fun publicFilterListKeepsTheOriginalNativeInputImeAndAccessibility() = nativeInputList(true)
    @OptIn(ExperimentalComposeUiApi::class)
    @Test fun fractionalShadowListKeepsTheOriginalNativeInputImeAndAccessibility() =
        nativeInputList(publicApi = true, fractional = true)
    @OptIn(ExperimentalComposeUiApi::class)
    private fun nativeInputList(publicApi: Boolean, fractional: Boolean = false) {
        val count = mutableStateOf(0)
        val requester = FocusRequester()
        lateinit var state: TextFieldState
        var producer: Any? = null
        var request: PlatformTextInputMethodRequest? = null
        var platform: View? = null
        var starts = 0
        val interceptor = PlatformTextInputInterceptor { value, _ -> request = value; starts++; awaitCancellation() }
        compose.setContent { CompositionLocalProvider(LocalDensity provides Density(1f)) {
            platform = LocalView.current
            InterceptPlatformTextInput(interceptor) {
                producer = remember { Any() }; state = rememberTextFieldState("Kept")
                BasicTextField(state, Modifier.size(180.dp,80.dp)
                    .then(if(publicApi) {
                        val filters = if (fractional) Modifier else Modifier.blur(1).brightnessPercent(75)
                        filters.dropShadow(shadows.take(count.value).mapIndexed { index, shadow ->
                            val sigma = if (fractional) listOf(.49f, .5f, .51f)[index % 3] else shadow.sigma
                            TW.DropShadowLayer(shadow.color, sigma, shadow.x, shadow.y)
                        })
                    } else Modifier.pipelineProof(PipelineRecord(brightness = 75.0,shadows=shadows.take(count.value))))
                    .focusRequester(requester).testTag("original"))
            }
        } }
        compose.runOnIdle { requester.requestFocus() }; compose.onNodeWithTag("original").assertIsFocused()
        val originalState=state; val originalProducer=producer
        val node=compose.onNodeWithTag("original").fetchSemanticsNode(); val id=node.id; val bounds=node.boundsInWindow
        val originalRequest=compose.runOnIdle { requireNotNull(request) }
        val connection=compose.runOnIdle { originalRequest.createInputConnection(EditorInfo()) }
        compose.runOnIdle { assertTrue(connection.setSelection(1,3)); assertTrue(connection.setComposingText("仮",1)) }
        compose.waitForIdle(); val selection=state.selection
        for (length in listOf(0,1,3,5,0)) {
            compose.runOnIdle { count.value=length }; compose.waitForIdle()
            compose.onNodeWithTag("original").assertIsFocused()
            val current=compose.onNodeWithTag("original").fetchSemanticsNode()
            assertEquals(id,current.id); assertEquals(bounds,current.boundsInWindow)
            compose.runOnIdle {
                assertSame(originalState,state); assertSame(originalProducer,producer); assertSame(originalRequest,request); assertEquals(1,starts)
                assertEquals("K仮t",state.text.toString()); assertEquals(TextRange(1,2),state.composition); assertEquals(selection,state.selection)
                assertEquals("K仮",connection.getTextBeforeCursor(100,0).toString()); assertEquals("t",connection.getTextAfterCursor(100,0).toString())
                val ax=requireNotNull(platform!!.accessibilityNodeProvider.createAccessibilityNodeInfo(id))
                assertTrue(ax.isEditable); assertEquals("android.widget.EditText",ax.className.toString()); assertEquals("K仮t",ax.text.toString())
            }
            for (hardware in listOf(false,true)) drawWindow(hardware) { }
        }
        compose.runOnIdle { assertTrue(connection.commitText("確",1)) }; compose.waitForIdle()
        assertEquals("K確t",state.text.toString())
    }
}
