package io.github.hotaritobu.tailwind.jetpackcompose

import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Typeface
import android.text.SpannableString
import android.text.Spanned
import android.text.SpannedString
import android.text.TextPaint
import android.text.style.LeadingMarginSpan
import android.view.View
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.LinearGradientShader
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.RadialGradientShader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SweepGradientShader
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.LocalWindowInfo
import androidx.compose.ui.platform.WindowInfo
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.BaselineShift
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.io.File
import java.io.FileOutputStream
import kotlin.math.ceil
import kotlin.math.floor
import org.json.JSONObject
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

private val vpFontsDir: File by lazy {
    val prop = System.getProperty("visualParityDir").orEmpty()
    val candidates = buildList {
        if (prop.isNotBlank()) add(File(prop, "fonts"))
        add(File("../.visual-parity/fonts"))
        add(File(".visual-parity/fonts"))
    }
    candidates.firstOrNull { it.isDirectory }
        ?: error("Missing .visual-parity/fonts directory (run mise run visual-parity:setup)")
}

private val vpSansFamily: FontFamily by lazy {
    FontFamily(
        Font(File(vpFontsDir, "NotoSans-Light.ttf"), FontWeight.Light, FontStyle.Normal),
        Font(File(vpFontsDir, "NotoSans-Regular.ttf"), FontWeight.Normal, FontStyle.Normal),
        Font(File(vpFontsDir, "NotoSans-Italic.ttf"), FontWeight.Normal, FontStyle.Italic),
        Font(File(vpFontsDir, "NotoSans-Medium.ttf"), FontWeight.Medium, FontStyle.Normal),
        Font(File(vpFontsDir, "NotoSans-SemiBold.ttf"), FontWeight.SemiBold, FontStyle.Normal),
        Font(File(vpFontsDir, "NotoSans-Bold.ttf"), FontWeight.Bold, FontStyle.Normal),
    )
}

private val vpSerifFamily: FontFamily by lazy {
    FontFamily(
        Font(File(vpFontsDir, "NotoSerif-Regular.ttf"), FontWeight.Normal, FontStyle.Normal),
        Font(File(vpFontsDir, "NotoSerif-Italic.ttf"), FontWeight.Normal, FontStyle.Italic),
        Font(File(vpFontsDir, "NotoSerif-Bold.ttf"), FontWeight.Bold, FontStyle.Normal),
    )
}

private val vpMonoFamily: FontFamily by lazy {
    FontFamily(
        Font(File(vpFontsDir, "NotoSansMono-Regular.ttf"), FontWeight.Normal, FontStyle.Normal),
        Font(File(vpFontsDir, "NotoSansMono-Medium.ttf"), FontWeight.Medium, FontStyle.Normal),
        Font(File(vpFontsDir, "NotoSansMono-SemiBold.ttf"), FontWeight.SemiBold, FontStyle.Normal),
        Font(File(vpFontsDir, "NotoSansMono-Bold.ttf"), FontWeight.Bold, FontStyle.Normal),
    )
}

private val vpSansTypeface: Typeface by lazy {
    Typeface.createFromFile(File(vpFontsDir, "NotoSans-Regular.ttf"))
}

private val vpSansBoldTypeface: Typeface by lazy {
    Typeface.createFromFile(File(vpFontsDir, "NotoSans-Bold.ttf"))
}

private val vpSerifTypeface: Typeface by lazy {
    Typeface.createFromFile(File(vpFontsDir, "NotoSerif-Regular.ttf"))
}

private val vpMonoTypeface: Typeface by lazy {
    Typeface.createFromFile(File(vpFontsDir, "NotoSansMono-Regular.ttf"))
}

private val LocalVisualTextStyle = compositionLocalOf {
    TextStyle.Default.text(TW.Palette.black).copy(fontFamily = vpSansFamily)
}

private val LocalVPBackdrop = compositionLocalOf<TWBackdrop?> { null }

private data class ViewportSpec(
    val width: Int,
    val height: Int,
)

private data class FragmentationSpec(
    val avoidInside: Boolean? = null,
    val orphans: Int? = null,
    val widows: Int? = null,
)

private sealed class NodeChild {
    data class Text(val value: String) : NodeChild()

    data class Element(val node: ElementNode) : NodeChild()
}

private data class ElementNode(
    val kind: String,
    val classes: List<String>,
    val bgImage: String? = null,
    val image: String? = null,
    val shape: String? = null,
    val rowSpan: Int? = null,
    val colSpan: Int? = null,
    val fragmentation: FragmentationSpec? = null,
    val children: List<NodeChild> = emptyList(),
)

private val THEME_COLOR_SENTINEL = Color(0xFFFF00FF.toInt())
private const val THEME_LENGTH_SENTINEL = 317f

private data class ParsedTheme(
    val key: String,
    val lengths: Map<String, Float>,
    val colors: Map<String, Color>,
    val containers: Map<String, Float>,
    val breakpoints: Map<String, Float>,
)

private data class VisualCase(
    val id: String,
    val browserRefKey: String,
    val direction: String,
    val colorScheme: String,
    val media: String,
    val scale: Double,
    val viewportSize: ViewportSpec?,
    val maxAeRatio: Double?,
    val uaDashBandRects: List<List<Int>>?,
    val theme: Map<String, String>,
    val parsedTheme: ParsedTheme,
    val root: ElementNode,
)

private fun ElementNode.elementChildren(): List<ElementNode> = children.mapNotNull {
    (it as? NodeChild.Element)?.node
}

private fun extractPlainText(children: List<NodeChild>): String = buildString {
    for (child in children) {
        when (child) {
            is NodeChild.Text -> append(child.value)
            is NodeChild.Element ->
                if (child.node.kind == "span") append(extractPlainText(child.node.children))
        }
    }
}

private fun hasBackdropDescendant(node: ElementNode): Boolean =
    node.classes.any { it.startsWith("backdrop-") || it.startsWith("-backdrop-") } ||
        node.elementChildren().any(::hasBackdropDescendant)

private sealed interface LengthValue {
    data class Scale(val units: Double) : LengthValue

    data class Theme(val token: TW.ThemeLength) : LengthValue
}

private sealed interface ColorValue {
    data class Direct(val color: Color) : ColorValue

    data class Theme(val token: TW.ThemeColor) : ColorValue
}

private data class FixedWindowInfo(
    override val containerSize: IntSize,
) : WindowInfo {
    override val isWindowFocused: Boolean = true
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [37], qualifiers = "w4096dp-h4096dp-mdpi")
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class VisualParityTest {
    @get:Rule val rule = createComposeRule()

    @Test
    fun visualParityMatchesBrowser() {
        val refDirPath = System.getProperty("visualParityDir").orEmpty()
        if (refDirPath.isBlank()) {
            fail("visualParityDir property is not set.")
            return
        }

        val refDir = File(refDirPath)
        val casesFile = File(refDir, "cases.json")
        val browserDir = File(refDir, "browser")
        if (!casesFile.isFile) {
            fail("Missing reference cases manifest: ${casesFile.absolutePath}")
            return
        }

        val cases =
            parseManifest(casesFile.readText(Charsets.UTF_8))
                .sortedWith(
                    compareBy<VisualCase>(
                        { it.direction },
                        { it.colorScheme },
                        { it.media },
                        { it.scale },
                        { it.viewportSize?.width ?: -1 },
                        { it.viewportSize?.height ?: -1 },
                        { it.parsedTheme.key },
                        { it.id },
                    ),
                )
        val failureDir = File("build/visual-parity-failures")
        failureDir.deleteRecursively()

        var activeCase by mutableStateOf<VisualCase?>(null)
        var hostView: View? = null
        var rootBounds = Rect.Zero

        rule.setContent {
            hostView = LocalView.current
            val current = activeCase
            if (current != null) {
                val parsed = current.parsedTheme
                val layoutDir =
                    if (current.direction == "rtl") LayoutDirection.Rtl else LayoutDirection.Ltr
                val vp = current.viewportSize
                val scale = current.scale
                val windowInfo =
                    if (vp != null) {
                        remember(vp, scale) {
                            FixedWindowInfo(
                                IntSize((vp.width * scale).toInt(), (vp.height * scale).toInt()),
                            )
                        }
                    } else {
                        LocalWindowInfo.current
                    }
                val density = remember(scale) { Density(density = scale.toFloat()) }
                val baseConfig = LocalConfiguration.current
                val nightMode =
                    if (current.colorScheme == "dark") Configuration.UI_MODE_NIGHT_YES
                    else Configuration.UI_MODE_NIGHT_NO
                val config =
                    remember(baseConfig, nightMode) {
                        Configuration(baseConfig).apply {
                            uiMode =
                                (uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or nightMode
                        }
                    }
                val isPrint = current.media == "print"
                CompositionLocalProvider(
                    LocalConfiguration provides config,
                    LocalDensity provides density,
                    LocalLayoutDirection provides layoutDir,
                    LocalWindowInfo provides windowInfo,
                ) {
                    TWPrintMode(enabled = isPrint) {
                        TWTheme(
                            colors = parsed.colors,
                            replace = true,
                            breakpoints = parsed.breakpoints,
                            containers = parsed.containers,
                            lengths = parsed.lengths,
                        ) {
                            key(current.id) {
                                Box(
                                    Modifier.wrapContentSize(Alignment.TopStart, unbounded = true),
                                ) {
                                    RenderElement(
                                        current.root,
                                        current.theme,
                                        Modifier.onGloballyPositioned { coords ->
                                            rootBounds = coords.boundsInRoot()
                                        },
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        val failures = mutableListOf<String>()
        val pngCache =
            DecodedPngCache(
                maxBytes = 24L * 1024L * 1024L,
                maxEntryBytes = 4L * 1024L * 1024L,
            )
        var scratchNativePixels = IntArray(0)

        for (visualCase in cases) {
            val browserFile = File(browserDir, "${visualCase.browserRefKey}.png")
            if (!browserFile.isFile) {
                failures.add("MISSING ${visualCase.id}: ${browserFile.absolutePath}")
                continue
            }

            rule.runOnUiThread {
                rootBounds = Rect.Zero
                activeCase = visualCase
            }

            val nativeBitmap = rule.runOnIdle {
                val bounds = rootBounds
                val left = floor(bounds.left.toDouble()).toInt()
                val top = floor(bounds.top.toDouble()).toInt()
                val width = (ceil(bounds.right.toDouble()).toInt() - left).coerceAtLeast(1)
                val height = (ceil(bounds.bottom.toDouble()).toInt() - top).coerceAtLeast(1)
                val view =
                    requireNotNull(hostView) { "Host view missing for case ${visualCase.id}" }
                Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also { bmp ->
                    val canvas = Canvas(bmp)
                    canvas.translate(-left.toFloat(), -top.toFloat())
                    view.draw(canvas)
                }
            }

            val nw = nativeBitmap.width
            val nh = nativeBitmap.height
            val nTotal = nw.toLong() * nh.toLong()
            val maxAe = visualCase.maxAeRatio ?: defaultMaxAeRatio(visualCase.root)
            val browserPng =
                if (nTotal <= 1_000_000L)
                    pngCache.getOrDecode(visualCase.browserRefKey, browserFile)
                else null

            try {
                if (browserPng != null) {
                    val nCount = nTotal.toInt()
                    if (scratchNativePixels.size < nCount) {
                        scratchNativePixels = IntArray(nCount)
                    }
                    nativeBitmap.getPixels(scratchNativePixels, 0, nw, 0, 0, nw, nh)

                    val dashRects =
                        visualCase.uaDashBandRects?.map { r ->
                            if (visualCase.direction == "rtl" && r.size == 4) {
                                val w = browserPng.width
                                intArrayOf(w - r[2], r[1], w - r[0], r[3])
                            } else {
                                r.toIntArray()
                            }
                        }
                    when (
                        val result =
                            comparePixels(
                                browserPng.width,
                                browserPng.height,
                                browserPng.pixels,
                                nw,
                                nh,
                                scratchNativePixels,
                                maxAe,
                                dashRects,
                            )
                    ) {
                        ImageComparisonResult.Pass -> Unit
                        is ImageComparisonResult.Fail -> {
                            failureDir.mkdirs()
                            FileOutputStream(File(failureDir, "${visualCase.id}-native.png")).use {
                                out ->
                                nativeBitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                            }
                            writeDiffBitmap(
                                browserPng.width,
                                browserPng.height,
                                browserPng.pixels,
                                nw,
                                nh,
                                scratchNativePixels,
                                File(failureDir, "${visualCase.id}-diff.png"),
                            )
                            failures.add("MISMATCH ${visualCase.id}: ${result.reason}")
                        }
                    }
                } else {
                    val browserBitmap = loadPngBitmap(browserFile)
                    try {
                        when (
                            val result = compareBitmapsStreaming(browserBitmap, nativeBitmap, maxAe)
                        ) {
                            ImageComparisonResult.Pass -> Unit
                            is ImageComparisonResult.Fail -> {
                                failureDir.mkdirs()
                                FileOutputStream(File(failureDir, "${visualCase.id}-native.png"))
                                    .use { out ->
                                        nativeBitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                                    }
                                writeDiffBitmapFromBitmaps(
                                    browserBitmap,
                                    nativeBitmap,
                                    File(failureDir, "${visualCase.id}-diff.png"),
                                )
                                failures.add("MISMATCH ${visualCase.id}: ${result.reason}")
                            }
                        }
                    } finally {
                        browserBitmap.recycle()
                    }
                }
            } finally {
                nativeBitmap.recycle()
            }
        }

        val passed = cases.size - failures.size
        println("Visual parity (Jetpack Compose): $passed/${cases.size} passed")
        if (failures.isNotEmpty()) {
            fail(
                "Visual parity failed for ${failures.size}/${cases.size} cases " +
                    "(artifacts in ${failureDir.absolutePath}):\n" +
                    failures.take(30).joinToString("\n"),
            )
        }
    }
}

private fun defaultMaxAeRatio(node: ElementNode): Double =
    if (hasTextOrSoftEffect(node)) 0.035 else 0.003

private fun hasTextOrSoftEffect(node: ElementNode): Boolean {
    if (
        node.kind == "text" ||
            node.kind == "span" ||
            node.kind == "paragraph" ||
            node.kind == "ul" ||
            node.kind == "ol"
    ) {
        return true
    }
    if (
        node.classes.any { cls ->
            !cls.endsWith("-none") &&
                cls != "rotate-0" &&
                cls != "-rotate-0" &&
                (cls.contains("blur") ||
                    cls.contains("shadow") ||
                    cls.contains("backdrop-") ||
                    cls.contains("drop-shadow") ||
                    cls.contains("rotate-") ||
                    cls.contains("skew-") ||
                    cls.contains("mask-"))
        }
    ) {
        return true
    }
    return node.children.any { child ->
        when (child) {
            is NodeChild.Text -> child.value.isNotEmpty()
            is NodeChild.Element -> hasTextOrSoftEffect(child.node)
        }
    }
}

private fun parseManifest(text: String): List<VisualCase> {
    val root = JSONObject(text)
    val array = root.getJSONArray("cases")
    val parsedThemeCache = HashMap<Map<String, String>, ParsedTheme>()
    return List(array.length()) { i ->
        val obj = array.getJSONObject(i)
        val themeObj = obj.optJSONObject("theme")
        val theme = buildMap {
            if (themeObj != null) {
                val keys = themeObj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    put(key, themeObj.getString(key))
                }
            }
        }
        val parsedTheme =
            parsedThemeCache.getOrPut(theme) {
                val key = theme.entries.sortedBy { it.key }.joinToString(";") { (k, v) -> "$k=$v" }
                ParsedTheme(
                    key = key,
                    lengths = parseThemeLengths(theme),
                    colors = parseThemeColors(theme),
                    containers = parseThemePrefixLengths(theme, "--container-"),
                    breakpoints = parseThemePrefixLengths(theme, "--breakpoint-"),
                )
            }
        val vpObj = obj.optJSONObject("viewportSize")
        val viewportSize = vpObj?.let { ViewportSpec(it.getInt("width"), it.getInt("height")) }
        val scale = if (obj.has("scale") && !obj.isNull("scale")) obj.getDouble("scale") else 1.0
        val colorScheme = obj.optString("colorScheme", "light")
        val media = obj.optString("media", "screen")
        val maxAeRatio =
            if (obj.has("maxAeRatio") && !obj.isNull("maxAeRatio")) obj.getDouble("maxAeRatio")
            else null
        val uaDashArr = obj.optJSONArray("uaDashBandRects")
        val uaDashBandRects =
            if (uaDashArr != null) {
                List(uaDashArr.length()) { rIdx ->
                    val rect = uaDashArr.getJSONArray(rIdx)
                    List(rect.length()) { k -> rect.getInt(k) }
                }
            } else {
                null
            }
        VisualCase(
            id = obj.getString("id"),
            browserRefKey = obj.getString("browserRefKey"),
            direction = obj.optString("direction", "ltr"),
            colorScheme = colorScheme,
            media = media,
            scale = scale,
            viewportSize = viewportSize,
            maxAeRatio = maxAeRatio,
            uaDashBandRects = uaDashBandRects,
            theme = theme,
            parsedTheme = parsedTheme,
            root = parseNode(obj.getJSONObject("root")),
        )
    }
}

private fun parseNode(obj: JSONObject): ElementNode {
    val classesArr = obj.optJSONArray("classes")
    val classes =
        if (classesArr != null) {
            List(classesArr.length()) { classesArr.getString(it) }
        } else {
            emptyList()
        }
    val fragObj = obj.optJSONObject("fragmentation")
    val fragmentation = fragObj?.let { f ->
        FragmentationSpec(
            avoidInside =
                if (f.has("avoidInside") && !f.isNull("avoidInside")) f.getBoolean("avoidInside")
                else null,
            orphans = if (f.has("orphans") && !f.isNull("orphans")) f.getInt("orphans") else null,
            widows = if (f.has("widows") && !f.isNull("widows")) f.getInt("widows") else null,
        )
    }
    val childrenArr = obj.optJSONArray("children")
    val children =
        if (childrenArr != null) {
            List(childrenArr.length()) { idx ->
                when (val item = childrenArr.get(idx)) {
                    is String -> NodeChild.Text(item)
                    is JSONObject -> NodeChild.Element(parseNode(item))
                    else -> error("Unsupported child entry in VP node: $item")
                }
            }
        } else {
            emptyList()
        }
    return ElementNode(
        kind = obj.getString("kind"),
        classes = classes,
        bgImage =
            if (obj.has("bgImage") && !obj.isNull("bgImage")) obj.getString("bgImage") else null,
        image = if (obj.has("image") && !obj.isNull("image")) obj.getString("image") else null,
        shape = if (obj.has("shape") && !obj.isNull("shape")) obj.getString("shape") else null,
        rowSpan = if (obj.has("rowSpan") && !obj.isNull("rowSpan")) obj.getInt("rowSpan") else null,
        colSpan = if (obj.has("colSpan") && !obj.isNull("colSpan")) obj.getInt("colSpan") else null,
        fragmentation = fragmentation,
        children = children,
    )
}

private fun parseThemeLengths(theme: Map<String, String>): Map<String, Float> = buildMap {
    for ((key, value) in theme) {
        if (!key.startsWith("--")) continue
        val px = parseCSSLengthPx(value) ?: continue
        put(key.removePrefix("--"), px.toFloat())
    }
}

private fun parseThemePrefixLengths(
    theme: Map<String, String>,
    prefix: String,
): Map<String, Float> = buildMap {
    for ((key, value) in theme) {
        if (!key.startsWith(prefix)) continue
        val px = parseCSSLengthPx(value) ?: continue
        put(key.removePrefix(prefix), px.toFloat())
    }
}

private fun parseThemeColors(theme: Map<String, String>): Map<String, Color> = buildMap {
    for ((key, value) in theme) {
        if (!key.startsWith("--")) continue
        val color = tryParseHexColor(value) ?: continue
        put(key.removePrefix("--"), color)
    }
}

private fun parseCSSLengthPx(raw: String): Double? {
    val s = raw.trim()
    return when {
        s.endsWith("px") -> s.removeSuffix("px").toDoubleOrNull()
        s.endsWith("rem") -> s.removeSuffix("rem").toDoubleOrNull()?.times(16.0)
        else -> null
    }
}

private fun tryParseHexColor(raw: String): Color? {
    val s = raw.trim()
    if (!s.startsWith("#") || s.length != 7) return null
    val rgb = s.substring(1).toLongOrNull(16) ?: return null
    return Color((0xFF000000L or rgb).toInt())
}

private fun parseHexColor(raw: String): Color =
    requireNotNull(tryParseHexColor(raw)) { "Unsupported color: $raw" }

private fun parseAlphaPercent(raw: String): Double {
    if (raw.startsWith("[") && raw.endsWith("]")) {
        val inner = raw.substring(1, raw.length - 1).trim()
        if (inner.endsWith("%")) {
            return requireNotNull(inner.removeSuffix("%").toDoubleOrNull()) {
                "Unsupported alpha: $raw"
            }
        }
        return requireNotNull(inner.toDoubleOrNull()) { "Unsupported alpha: $raw" } * 100.0
    }
    return requireNotNull(raw.toDoubleOrNull()) { "Unsupported alpha: $raw" }
}

private fun parseColorToken(
    raw: String,
    namespace: String,
    theme: Map<String, String>,
    currentColor: Color = TW.Palette.black,
): ColorValue {
    val slashIdx = raw.indexOf('/')
    val base = if (slashIdx >= 0) raw.substring(0, slashIdx) else raw
    val alphaPercent = if (slashIdx >= 0) parseAlphaPercent(raw.substring(slashIdx + 1)) else 100.0

    if (base == "current") {
        val c = if (currentColor != Color.Unspecified) currentColor else TW.Palette.black
        return ColorValue.Direct(
            if (alphaPercent < 100.0) c.copy(alpha = c.alpha * (alphaPercent / 100.0).toFloat())
            else c,
        )
    }
    if (base == "[black]") {
        val c = TW.Palette.black
        return ColorValue.Direct(
            if (alphaPercent < 100.0) c.copy(alpha = (alphaPercent / 100.0).toFloat()) else c,
        )
    }
    if (base == "[white]") {
        val c = TW.Palette.white
        return ColorValue.Direct(
            if (alphaPercent < 100.0) c.copy(alpha = (alphaPercent / 100.0).toFloat()) else c,
        )
    }
    if (base.startsWith("[") && base.endsWith("]")) {
        val c = parseHexColor(base.substring(1, base.length - 1))
        return ColorValue.Direct(
            if (alphaPercent < 100.0) c.copy(alpha = (alphaPercent / 100.0).toFloat()) else c,
        )
    }

    val nsKey = "--$namespace-$base"
    if (theme[nsKey]?.let(::tryParseHexColor) != null) {
        return ColorValue.Theme(
            TW.ThemeColor(
                "$namespace-$base",
                THEME_COLOR_SENTINEL,
                opacityPercent = alphaPercent.toFloat(),
            ),
        )
    }
    val colorKey = "--color-$base"
    if (theme[colorKey]?.let(::tryParseHexColor) != null) {
        return ColorValue.Theme(
            TW.ThemeColor(
                "color-$base",
                THEME_COLOR_SENTINEL,
                opacityPercent = alphaPercent.toFloat(),
            ),
        )
    }
    visualParityPaletteColors[base]?.let { palette ->
        return ColorValue.Direct(
            if (alphaPercent < 100.0) palette.copy(alpha = (alphaPercent / 100.0).toFloat())
            else palette,
        )
    }
    error("Unsupported color token in Compose renderer: $raw")
}

private fun parseUtilityLength(
    arg: String,
    theme: Map<String, String>,
    extraNamespaces: List<String> = emptyList(),
): LengthValue {
    if (arg.startsWith("[") && arg.endsWith("]")) {
        val inner = arg.substring(1, arg.length - 1)
        val px = requireNotNull(parseCSSLengthPx(inner)) { "Unsupported arbitrary length: $arg" }
        return LengthValue.Scale(px / 4.0)
    }
    val num = arg.toDoubleOrNull()
    if (num != null) {
        if (theme["--spacing-$arg"]?.let(::parseCSSLengthPx) != null) {
            return LengthValue.Theme(TW.ThemeLength("spacing-$arg", THEME_LENGTH_SENTINEL))
        }
        val basePx = theme["--spacing"]?.let(::parseCSSLengthPx)
        if (basePx != null && basePx != 4.0) {
            return LengthValue.Scale((num * basePx) / 4.0)
        }
        return LengthValue.Scale(num)
    }
    for (ns in listOf("spacing") + extraNamespaces) {
        if (theme["--$ns-$arg"]?.let(::parseCSSLengthPx) != null) {
            return LengthValue.Theme(TW.ThemeLength("$ns-$arg", THEME_LENGTH_SENTINEL))
        }
    }
    error("Unsupported length token: $arg")
}

private fun parseFraction(raw: String): Float? {
    val parts = raw.split("/")
    if (parts.size != 2) return null
    val num = parts[0].toDoubleOrNull() ?: return null
    val den = parts[1].toDoubleOrNull() ?: return null
    if (den <= 0.0) return null
    return (num / den).toFloat()
}

private fun parseAspect(arg: String, theme: Map<String, String>): Float {
    if (arg == "square") return 1f
    if (arg == "video") return 16f / 9f
    val expr =
        when {
            arg.startsWith("[") && arg.endsWith("]") -> arg.substring(1, arg.length - 1)
            theme.containsKey("--aspect-$arg") -> theme.getValue("--aspect-$arg")
            else -> arg
        }
    val parts = expr.split("/").map { it.trim() }
    require(parts.size == 2) { "Unsupported aspect ratio: $arg" }
    val num = requireNotNull(parts[0].toDoubleOrNull()) { "Unsupported aspect ratio: $arg" }
    val den = requireNotNull(parts[1].toDoubleOrNull()) { "Unsupported aspect ratio: $arg" }
    return (num / den).toFloat()
}

@Composable
private fun resolveDp(value: LengthValue): Double =
    when (value) {
        is LengthValue.Scale -> value.units * 4.0
        is LengthValue.Theme -> TW.length(value.token).toDouble()
    }

@Composable
private fun resolveColor(value: ColorValue): Color =
    when (value) {
        is ColorValue.Direct -> value.color
        is ColorValue.Theme -> TW.color(value.token)
    }

private val viewportWidthTokens = setOf("screen", "svw", "lvw", "dvw")
private val viewportHeightTokens = setOf("screen", "svh", "lvh", "dvh")

private fun parseViewportWidthFraction(arg: String): Float? {
    if (!arg.startsWith("[") || !arg.endsWith("]")) return null
    val inner = arg.substring(1, arg.length - 1).trim()
    if (!inner.endsWith("vw")) return null
    return inner.removeSuffix("vw").toFloatOrNull()?.div(100f)
}

private fun parseViewportHeightFraction(arg: String): Float? {
    if (!arg.startsWith("[") || !arg.endsWith("]")) return null
    val inner = arg.substring(1, arg.length - 1).trim()
    if (!inner.endsWith("vh")) return null
    return inner.removeSuffix("vh").toFloatOrNull()?.div(100f)
}

private fun isMarginClass(cls: String): Boolean {
    val body = cls.removePrefix("-")
    return body.startsWith("m-") ||
        body.startsWith("mx-") ||
        body.startsWith("my-") ||
        body.startsWith("mt-") ||
        body.startsWith("mr-") ||
        body.startsWith("mb-") ||
        body.startsWith("ml-") ||
        body.startsWith("ms-") ||
        body.startsWith("me-") ||
        body.startsWith("mbs-") ||
        body.startsWith("mbe-")
}

private data class DivideSpec(
    val horizontal: Boolean,
    val width: Float,
    val color: ColorValue,
    val style: TW.LineStyle,
    val reverse: Boolean,
)

private fun parseLineStyle(raw: String): TW.LineStyle? =
    when (raw) {
        "solid" -> TW.LineStyle.Solid
        "dashed" -> TW.LineStyle.Dashed
        "dotted" -> TW.LineStyle.Dotted
        "double" -> TW.LineStyle.Double
        "none",
        "hidden" -> TW.LineStyle.None
        else -> null
    }

private fun parseLineWidth(arg: String, theme: Map<String, String>, defaultVar: String): Float? {
    if (arg.isEmpty()) {
        return theme[defaultVar]?.let(::parseCSSLengthPx)?.toFloat() ?: 1f
    }
    arg.toDoubleOrNull()
        ?.takeIf { it >= 0 }
        ?.let {
            return it.toFloat()
        }
    if (arg.startsWith("[") && arg.endsWith("]")) {
        val inner = arg.substring(1, arg.length - 1).trim()
        return when (inner) {
            "thin" -> 1f
            "medium" -> 3f
            "thick" -> 5f
            else ->
                inner.toDoubleOrNull()?.takeIf { it >= 0 }?.toFloat()
                    ?: parseCSSLengthPx(inner)?.takeIf { it >= 0 }?.toFloat()
        }
    }
    return null
}

private fun parseRadius(arg: String, theme: Map<String, String>): TW.Radius {
    if (arg.isEmpty()) {
        return theme["--radius"]?.let(::parseCSSLengthPx)?.let { TW.Radius(it) } ?: TW.Radius.Sm
    }
    if (arg == "none") {
        return theme["--radius-none"]?.let(::parseCSSLengthPx)?.let { TW.Radius(it) }
            ?: TW.Radius.None
    }
    if (arg == "full") return TW.Radius.Full
    if (arg.startsWith("[") && arg.endsWith("]")) {
        val px =
            requireNotNull(parseCSSLengthPx(arg.substring(1, arg.length - 1))) {
                "Unsupported arbitrary radius: $arg"
            }
        return TW.Radius(px)
    }
    theme["--radius-$arg"]?.let(::parseCSSLengthPx)?.let {
        return TW.Radius(it)
    }
    return when (arg) {
        "xs" -> TW.Radius.Xs
        "sm" -> TW.Radius.Sm
        "md" -> TW.Radius.Md
        "lg" -> TW.Radius.Lg
        "xl" -> TW.Radius.Xl
        "2xl" -> TW.Radius.Xxl
        "3xl" -> TW.Radius.Xxxl
        "4xl" -> TW.Radius.X4l
        else -> error("Unsupported radius token: $arg")
    }
}

private fun parseBorderEdges(cls: String): Pair<Set<TW.Edge>, String>? {
    val prefixes =
        listOf(
            "border-bs" to setOf(TW.Edge.Top),
            "border-be" to setOf(TW.Edge.Bottom),
            "border-x" to setOf(TW.Edge.Left, TW.Edge.Right),
            "border-y" to setOf(TW.Edge.Top, TW.Edge.Bottom),
            "border-t" to setOf(TW.Edge.Top),
            "border-r" to setOf(TW.Edge.Right),
            "border-b" to setOf(TW.Edge.Bottom),
            "border-l" to setOf(TW.Edge.Left),
            "border-s" to setOf(TW.Edge.Start),
            "border-e" to setOf(TW.Edge.End),
            "border" to setOf(TW.Edge.Top, TW.Edge.Right, TW.Edge.Bottom, TW.Edge.Left),
        )
    for ((p, edges) in prefixes) {
        if (cls == p) return edges to ""
        if (cls.startsWith("$p-")) return edges to cls.substring(p.length + 1)
    }
    return null
}

private fun parseTableBorderStyle(raw: String): TW.TableBorderStyle? =
    when (raw) {
        "solid" -> TW.TableBorderStyle.Solid
        "dashed" -> TW.TableBorderStyle.Dashed
        "dotted" -> TW.TableBorderStyle.Dotted
        "double" -> TW.TableBorderStyle.Double
        "none" -> TW.TableBorderStyle.None
        "hidden" -> TW.TableBorderStyle.Hidden
        else -> null
    }

private data class TableCellProps(
    val strippedCell: ElementNode,
    val borders: TW.TableCellBorders,
    val alignment: Alignment,
    val width: Float?,
)

@Composable
private fun extractTableCellProps(
    cell: ElementNode,
    theme: Map<String, String>,
    currentColor: Color,
): TableCellProps {
    val remaining = mutableListOf<String>()
    val edgeWidths = mutableMapOf<TW.Edge, Float>()
    val edgeColors = mutableMapOf<TW.Edge, ColorValue>()
    var defaultColor: ColorValue = ColorValue.Direct(TW.Palette.black)
    var style = TW.TableBorderStyle.Solid
    var alignment: Alignment = Alignment.TopStart
    var cellWidth: Float? = null

    for (cls in cell.classes) {
        when (cls) {
            "align-top" -> {
                alignment = Alignment.TopStart
                continue
            }
            "align-middle" -> {
                alignment = Alignment.CenterStart
                continue
            }
            "align-bottom" -> {
                alignment = Alignment.BottomStart
                continue
            }
        }
        if (cls.startsWith("w-")) {
            val arg = cls.removePrefix("w-")
            if (
                arg !in setOf("auto", "full", "screen", "min", "max", "fit", "svw", "lvw", "dvw") &&
                    !arg.contains("/")
            ) {
                cellWidth = resolveDp(parseUtilityLength(arg, theme)).toFloat()
                continue
            }
        }
        val parsed = parseBorderEdges(cls)
        if (parsed != null) {
            val (edges, arg) = parsed
            val parsedStyle = if (edges.size == 4) parseTableBorderStyle(arg) else null
            val parsedWidth =
                if (parsedStyle == null) parseLineWidth(arg, theme, "--default-border-width")
                else null
            when {
                parsedStyle != null -> style = parsedStyle
                parsedWidth != null -> for (e in edges) edgeWidths[e] = parsedWidth
                else -> {
                    val c = parseColorToken(arg, "border-color", theme, currentColor)
                    if (edges.size == 4) defaultColor = c else for (e in edges) edgeColors[e] = c
                }
            }
            continue
        }
        remaining.add(cls)
    }

    val twTheme = LocalTWTheme.current
    fun resolveCellColor(cv: ColorValue): Color =
        when (cv) {
            is ColorValue.Direct -> cv.color
            is ColorValue.Theme -> twTheme.color(cv.token)
        }

    fun borderFor(edges: List<TW.Edge>): TW.TableBorder {
        for (e in edges) {
            val w = edgeWidths[e] ?: continue
            val c = resolveCellColor(edgeColors[e] ?: defaultColor)
            return TW.TableBorder(width = w, color = c, style = style)
        }
        return TW.TableBorder.None
    }

    val borders =
        TW.TableCellBorders(
            top = borderFor(listOf(TW.Edge.Top)),
            end = borderFor(listOf(TW.Edge.End, TW.Edge.Right)),
            bottom = borderFor(listOf(TW.Edge.Bottom)),
            start = borderFor(listOf(TW.Edge.Start, TW.Edge.Left)),
        )
    return TableCellProps(cell.copy(classes = remaining), borders, alignment, cellWidth)
}

private fun parseDivideSpec(classes: List<String>, theme: Map<String, String>): DivideSpec? {
    var horizontal: Boolean? = null
    var width: Float? = null
    var color: ColorValue = ColorValue.Direct(TW.Palette.black)
    var style: TW.LineStyle = TW.LineStyle.Solid
    var reverse = false
    for (cls in classes) {
        if (!cls.startsWith("divide-")) continue
        when {
            cls == "divide-x-reverse" -> {
                horizontal = true
                reverse = true
            }
            cls == "divide-y-reverse" -> {
                horizontal = false
                reverse = true
            }
            cls == "divide-x" -> {
                horizontal = true
                width = parseLineWidth("", theme, "--default-border-width") ?: 1f
            }
            cls == "divide-y" -> {
                horizontal = false
                width = parseLineWidth("", theme, "--default-border-width") ?: 1f
            }
            cls.startsWith("divide-x-") -> {
                horizontal = true
                width =
                    parseLineWidth(cls.removePrefix("divide-x-"), theme, "--default-border-width")
            }
            cls.startsWith("divide-y-") -> {
                horizontal = false
                width =
                    parseLineWidth(cls.removePrefix("divide-y-"), theme, "--default-border-width")
            }
            else -> {
                val rest = cls.removePrefix("divide-")
                val s = parseLineStyle(rest)
                if (s != null) style = s else color = parseColorToken(rest, "border-color", theme)
            }
        }
    }
    val h = horizontal ?: return null
    val w = width ?: return null
    return DivideSpec(h, w, color, style, reverse)
}

@Composable
private fun extractFixedBoxDimensionsPx(
    classes: List<String>,
    theme: Map<String, String>,
): Pair<Double, Double> {
    var w = 0.0
    var h = 0.0
    val twTheme = LocalTWTheme.current
    fun resolveLengthDp(lv: LengthValue): Double =
        when (lv) {
            is LengthValue.Scale -> lv.units * 4.0
            is LengthValue.Theme -> twTheme.length(lv.token).toDouble()
        }
    for (cls in classes) {
        when {
            cls.startsWith("w-") -> {
                val arg = cls.removePrefix("w-")
                if (
                    arg !in setOf("full", "auto", "max", "fit", "min") &&
                        arg !in viewportWidthTokens &&
                        parseViewportWidthFraction(arg) == null &&
                        parseFraction(arg) == null
                ) {
                    runCatching {
                        resolveLengthDp(
                            parseUtilityLength(arg, theme, listOf("width", "container")),
                        )
                    }
                        .getOrNull()
                        ?.let { w = it }
                }
            }
            cls.startsWith("h-") -> {
                val arg = cls.removePrefix("h-")
                if (
                    arg !in setOf("full", "auto", "max", "fit", "min") &&
                        arg !in viewportHeightTokens &&
                        parseViewportHeightFraction(arg) == null &&
                        parseFraction(arg) == null
                ) {
                    runCatching {
                        resolveLengthDp(parseUtilityLength(arg, theme, listOf("height")))
                    }
                        .getOrNull()
                        ?.let { h = it }
                }
            }
            cls.startsWith("size-") -> {
                val arg = cls.removePrefix("size-")
                if (
                    arg !in setOf("full", "auto", "max", "fit", "min") && parseFraction(arg) == null
                ) {
                    runCatching { resolveLengthDp(parseUtilityLength(arg, theme)) }
                        .getOrNull()
                        ?.let {
                            w = it
                            h = it
                        }
                }
            }
        }
    }
    return w to h
}

private fun applyBackdropClass(
    modifier: Modifier,
    cls: String,
    backdrop: TWBackdrop?,
    theme: Map<String, String>,
): Pair<Boolean, Modifier> {
    val neg = cls.startsWith("-")
    val body = if (neg) cls.substring(1) else cls
    if (!body.startsWith("backdrop-")) return false to modifier
    if (backdrop == null) return true to modifier

    val next =
        when {
            body == "backdrop-filter-none" -> modifier
            body == "backdrop-blur" -> modifier.backdropBlur(backdrop, TW.Blur.Sm)
            body == "backdrop-blur-none" -> modifier.backdropBlur(backdrop, TW.Blur.None)
            body == "backdrop-blur-xs" -> modifier.backdropBlur(backdrop, TW.Blur.Xs)
            body == "backdrop-blur-sm" -> modifier.backdropBlur(backdrop, TW.Blur.Sm)
            body == "backdrop-blur-md" -> modifier.backdropBlur(backdrop, TW.Blur.Md)
            body == "backdrop-blur-lg" -> modifier.backdropBlur(backdrop, TW.Blur.Lg)
            body == "backdrop-blur-xl" -> modifier.backdropBlur(backdrop, TW.Blur.Xl)
            body == "backdrop-blur-2xl" -> modifier.backdropBlur(backdrop, TW.Blur.Xxl)
            body == "backdrop-blur-3xl" -> modifier.backdropBlur(backdrop, TW.Blur.Xxxl)
            body.startsWith("backdrop-blur-[") && body.endsWith("]") -> {
                val px = parseCSSLengthSimple(body.substring(15, body.length - 1))?.toFloat()
                if (px != null) modifier.backdropBlur(backdrop, px) else modifier
            }
            body == "backdrop-invert" -> modifier.backdropInvert(backdrop, 100)
            body.startsWith("backdrop-invert-") -> {
                val pct = body.removePrefix("backdrop-invert-").toDoubleOrNull()
                if (pct != null) modifier.backdropInvert(backdrop, pct) else modifier
            }
            body.startsWith("backdrop-hue-rotate-") -> {
                val raw = body.removePrefix("backdrop-hue-rotate-").removeSurrounding("[", "]")
                val deg = parseAngleDegrees(raw)
                if (deg != null) modifier.backdropHueRotate(backdrop, if (neg) -deg else deg)
                else modifier
            }
            body.startsWith("backdrop-contrast-") -> {
                val raw = body.removePrefix("backdrop-contrast-")
                val pct =
                    if (raw.startsWith("[") && raw.endsWith("]"))
                        raw.substring(1, raw.length - 1).toDoubleOrNull()?.times(100.0)
                    else raw.toDoubleOrNull()
                if (pct != null) modifier.backdropContrastPercent(backdrop, pct) else modifier
            }
            body.startsWith("backdrop-brightness-") -> {
                val raw = body.removePrefix("backdrop-brightness-")
                val pct =
                    if (raw.startsWith("[") && raw.endsWith("]"))
                        raw.substring(1, raw.length - 1).toDoubleOrNull()?.times(100.0)
                    else raw.toDoubleOrNull()
                if (pct != null) modifier.backdropBrightnessPercent(backdrop, pct) else modifier
            }
            body == "backdrop-grayscale" -> modifier.backdropGrayscalePercent(backdrop, 100)
            body.startsWith("backdrop-grayscale-") -> {
                val pct = body.removePrefix("backdrop-grayscale-").toDoubleOrNull()
                if (pct != null) modifier.backdropGrayscalePercent(backdrop, pct) else modifier
            }
            body.startsWith("backdrop-saturate-") -> {
                val raw = body.removePrefix("backdrop-saturate-")
                val pct =
                    if (raw.startsWith("[") && raw.endsWith("]"))
                        raw.substring(1, raw.length - 1).toDoubleOrNull()?.times(100.0)
                    else raw.toDoubleOrNull()
                if (pct != null) modifier.backdropSaturate(backdrop, pct) else modifier
            }
            body == "backdrop-sepia" -> modifier.backdropSepia(backdrop, 100)
            body.startsWith("backdrop-sepia-") -> {
                val raw = body.removePrefix("backdrop-sepia-")
                val pct =
                    if (raw.startsWith("[") && raw.endsWith("%]"))
                        raw.substring(1, raw.length - 2).toDoubleOrNull()
                    else raw.toDoubleOrNull()
                if (pct != null) modifier.backdropSepia(backdrop, pct) else modifier
            }
            body.startsWith("backdrop-opacity-") -> {
                val pct = body.removePrefix("backdrop-opacity-").toDoubleOrNull()
                if (pct != null) modifier.backdropOpacity(backdrop, pct)
                else error("Unsupported backdrop class in Compose renderer: $cls")
            }
            else -> error("Unsupported backdrop class in Compose renderer: $cls")
        }
    return true to next
}

private enum class TextCaseTransform {
    None,
    Uppercase,
    Lowercase,
    Capitalize,
}

@Composable
private fun applyTextCase(raw: String, mode: TextCaseTransform): String =
    when (mode) {
        TextCaseTransform.None -> raw
        TextCaseTransform.Uppercase -> TW.uppercase(raw)
        TextCaseTransform.Lowercase -> TW.lowercase(raw)
        TextCaseTransform.Capitalize -> TW.capitalize(raw)
    }

@Composable
private fun buildInlineAnnotatedString(
    children: List<NodeChild>,
    theme: Map<String, String>,
    caseTransform: TextCaseTransform,
    currentColor: Color,
): AnnotatedString {
    val parts = mutableListOf<AnnotatedString>()
    for (child in children) {
        when (child) {
            is NodeChild.Text ->
                parts.add(AnnotatedString(applyTextCase(child.value, caseTransform)))
            is NodeChild.Element -> {
                if (child.node.kind != "span") continue
                val span = child.node
                var spanStyle = SpanStyle()
                var hasStyle = false
                var childTransform = caseTransform

                for (cls in span.classes) {
                    when {
                        cls == "align-sub" -> {
                            spanStyle = spanStyle.copy(baselineShift = BaselineShift.Subscript)
                            hasStyle = true
                        }
                        cls == "align-super" -> {
                            spanStyle = spanStyle.copy(baselineShift = BaselineShift.Superscript)
                            hasStyle = true
                        }
                        cls == "align-baseline" -> {
                            spanStyle = spanStyle.copy(baselineShift = BaselineShift.None)
                            hasStyle = true
                        }
                        cls == "text-xs" -> {
                            spanStyle = spanStyle.copy(fontSize = TW.TextSize.Xs.native)
                            hasStyle = true
                        }
                        cls == "text-sm" -> {
                            spanStyle = spanStyle.copy(fontSize = TW.TextSize.Sm.native)
                            hasStyle = true
                        }
                        cls == "text-base" -> {
                            spanStyle = spanStyle.copy(fontSize = TW.TextSize.Base.native)
                            hasStyle = true
                        }
                        cls == "text-lg" -> {
                            spanStyle = spanStyle.copy(fontSize = TW.TextSize.Lg.native)
                            hasStyle = true
                        }
                        cls == "text-xl" -> {
                            spanStyle = spanStyle.copy(fontSize = TW.TextSize.Xl.native)
                            hasStyle = true
                        }
                        cls == "text-2xl" -> {
                            spanStyle = spanStyle.copy(fontSize = TW.TextSize.Xxl.native)
                            hasStyle = true
                        }
                        cls == "font-light" -> {
                            spanStyle = spanStyle.copy(fontWeight = TW.Weight.Light.native)
                            hasStyle = true
                        }
                        cls == "font-medium" -> {
                            spanStyle = spanStyle.copy(fontWeight = TW.Weight.Medium.native)
                            hasStyle = true
                        }
                        cls == "font-semibold" -> {
                            spanStyle = spanStyle.copy(fontWeight = TW.Weight.Semibold.native)
                            hasStyle = true
                        }
                        cls == "font-bold" -> {
                            spanStyle = spanStyle.copy(fontWeight = TW.Weight.Bold.native)
                            hasStyle = true
                        }
                        cls == "italic" -> {
                            spanStyle = spanStyle.copy(fontStyle = FontStyle.Italic)
                            hasStyle = true
                        }
                        cls == "not-italic" -> {
                            spanStyle = spanStyle.copy(fontStyle = FontStyle.Normal)
                            hasStyle = true
                        }
                        cls == "font-sans" -> {
                            spanStyle = spanStyle.copy(fontFamily = vpSansFamily)
                            hasStyle = true
                        }
                        cls == "font-serif" -> {
                            spanStyle = spanStyle.copy(fontFamily = vpSerifFamily)
                            hasStyle = true
                        }
                        cls == "font-mono" -> {
                            spanStyle = spanStyle.copy(fontFamily = vpMonoFamily)
                            hasStyle = true
                        }
                        cls == "underline" -> {
                            spanStyle = spanStyle.underlineText()
                            hasStyle = true
                        }
                        cls == "line-through" -> {
                            spanStyle = spanStyle.lineThrough()
                            hasStyle = true
                        }
                        cls == "no-underline" -> {
                            spanStyle = spanStyle.noUnderline()
                            hasStyle = true
                        }
                        cls == "uppercase" -> childTransform = TextCaseTransform.Uppercase
                        cls == "lowercase" -> childTransform = TextCaseTransform.Lowercase
                        cls == "capitalize" -> childTransform = TextCaseTransform.Capitalize
                        cls == "normal-case" -> childTransform = TextCaseTransform.None
                        cls.startsWith("dark:text-") -> {
                            val cv =
                                parseColorToken(
                                    cls.removePrefix("dark:text-"),
                                    "color",
                                    theme,
                                    currentColor,
                                )
                            spanStyle = spanStyle.dark {
                                when (cv) {
                                    is ColorValue.Direct -> text(cv.color)
                                    is ColorValue.Theme -> text(cv.token)
                                }
                            }
                            hasStyle = true
                        }
                        cls.startsWith("text-") -> {
                            val cv =
                                parseColorToken(
                                    cls.removePrefix("text-"),
                                    "color",
                                    theme,
                                    currentColor,
                                )
                            spanStyle =
                                when (cv) {
                                    is ColorValue.Direct -> spanStyle.text(cv.color)
                                    is ColorValue.Theme -> spanStyle.text(cv.token)
                                }
                            hasStyle = true
                        }
                        cls.startsWith("bg-") -> {
                            val cv =
                                parseColorToken(
                                    cls.removePrefix("bg-"),
                                    "background-color",
                                    theme,
                                    currentColor,
                                )
                            spanStyle = spanStyle.copy(background = resolveColor(cv))
                            hasStyle = true
                        }
                        else -> error("Unsupported inline span class in Compose renderer: $cls")
                    }
                }
                val nextColor =
                    if (spanStyle.color != Color.Unspecified) spanStyle.color else currentColor
                val inner =
                    buildInlineAnnotatedString(span.children, theme, childTransform, nextColor)
                if (hasStyle) {
                    parts.add(
                        buildAnnotatedString {
                            withStyle(spanStyle) { append(inner) }
                        },
                    )
                } else {
                    parts.add(inner)
                }
            }
        }
    }
    return buildAnnotatedString {
        for (part in parts) {
            append(part)
        }
    }
}

@Composable
private fun RenderElement(
    node: ElementNode,
    theme: Map<String, String>,
    extraModifier: Modifier = Modifier,
    divide: Triple<DivideSpec, Int, Int>? = null,
    space: Triple<SpaceSpec, Int, Int>? = null,
    gridParent: GridChildDefaults? = null,
    parentPerspective: Double? = null,
    siblingIndex: Int = 0,
    siblingCount: Int = 1,
    boxAlignment: Alignment = Alignment.TopStart,
) {
    // In Compose, modifiers apply outside-in: apply outer layout modifiers BEFORE element-internal
    // sizing/bg/padding.
    var modifier = extraModifier
    val marginClasses = node.classes.filter(::isMarginClass)
    val innerClasses = node.classes.filterNot(::isMarginClass)
    val vpBackdrop = LocalVPBackdrop.current

    // Subgrid state if this grid node is a subgrid
    val isSubgridCols = node.kind == "grid" && "grid-cols-subgrid" in node.classes
    val isSubgridRows = node.kind == "grid" && "grid-rows-subgrid" in node.classes
    val subgridColsState = if (isSubgridCols) TW.rememberSubgridState(true) else null
    val subgridRowsState = if (isSubgridRows) TW.rememberSubgridState(true) else null
    if (subgridColsState != null) modifier = modifier.subgridColumns(subgridColsState)
    if (subgridRowsState != null) modifier = modifier.subgridRows(subgridRowsState)

    val (isQueryContainer, queryContainerName) = parseContainerNameKt(node.classes)
    if (isQueryContainer) {
        modifier = modifier.queryContainer(name = queryContainerName)
    }

    // Outer position / flexItem / gridItem / space / margins
    var posSpec = PositionSpec()
    var hasInsetProp = false
    var flexGrow = 0.0
    var flexShrink = 1.0
    var flexBasis: TW.FlexBasis = TW.FlexBasis.Auto
    var flexOrder = 0
    var flexAlign: TW.Align? = null
    var flexAlignSafe = false
    var hasFlexItem = false

    var gridSpec = gridParent?.let { d ->
        GridItemSpec(
            alignment = gridAlignment(d.justifyItems, d.alignItems),
            stretchWidth = d.justifyItems == "stretch",
            stretchHeight = d.alignItems == "stretch",
            justifySafe = d.justifySafe,
            alignSafe = d.alignSafe,
        )
    }
    var gridJustifySelf = gridParent?.justifyItems ?: "stretch"
    var gridAlignSelf = gridParent?.alignItems ?: "stretch"
    var gridJustifySafe = gridParent?.justifySafe ?: false
    var gridAlignSafe = gridParent?.alignSafe ?: false

    for (cls in innerClasses) {
        when {
            cls == "relative" -> posSpec = posSpec.copy(isRelative = true)
            cls == "absolute" -> posSpec = posSpec.copy(isAbsolute = true)
            tryParseInset(cls, posSpec, theme) != null -> {
                posSpec = tryParseInset(cls, posSpec, theme)!!
                hasInsetProp = true
            }
            cls == "order-first" -> {
                flexOrder = theme["--order-first"]?.trim()?.toIntOrNull() ?: -9999
                hasFlexItem = true
            }
            cls == "order-last" -> {
                flexOrder = theme["--order-last"]?.trim()?.toIntOrNull() ?: 9999
                hasFlexItem = true
            }
            cls == "order-none" -> {
                flexOrder = theme["--order-none"]?.trim()?.toIntOrNull() ?: 0
                hasFlexItem = true
            }
            cls.startsWith("order-") || cls.startsWith("-order-") -> {
                val neg = cls.startsWith("-")
                val raw =
                    cls.removePrefix(if (neg) "-order-" else "order-").removeSurrounding("[", "]")
                flexOrder = (if (neg) -1 else 1) * raw.toInt()
                hasFlexItem = true
            }
            cls == "flex-auto" -> {
                flexGrow = 1.0
                flexShrink = 1.0
                flexBasis = TW.FlexBasis.Auto
                hasFlexItem = true
            }
            cls == "flex-initial" -> {
                flexGrow = 0.0
                flexShrink = 1.0
                flexBasis = TW.FlexBasis.Auto
                hasFlexItem = true
            }
            cls == "flex-none" -> {
                flexGrow = 0.0
                flexShrink = 0.0
                flexBasis = TW.FlexBasis.Auto
                hasFlexItem = true
            }
            cls.startsWith("flex-") && !isFlexContainerClass(cls) -> {
                val arg = cls.removePrefix("flex-")
                val frac = parseFraction(arg)
                if (frac != null) {
                    flexGrow = 1.0
                    flexShrink = 1.0
                    flexBasis = TW.FlexBasis.Fraction(frac.toDouble())
                    hasFlexItem = true
                } else {
                    val raw = arg.removeSurrounding("[", "]")
                    raw.toDoubleOrNull()?.let { n ->
                        flexGrow = n
                        flexShrink = 1.0
                        flexBasis = TW.FlexBasis.Fraction(0.0)
                        hasFlexItem = true
                    }
                }
            }
            cls == "grow" -> {
                flexGrow = 1.0
                hasFlexItem = true
            }
            cls.startsWith("grow-") -> {
                val raw = cls.removePrefix("grow-").removeSurrounding("[", "]")
                flexGrow = raw.toDouble()
                hasFlexItem = true
            }
            cls == "shrink" -> {
                flexShrink = 1.0
                hasFlexItem = true
            }
            cls.startsWith("shrink-") -> {
                val raw = cls.removePrefix("shrink-").removeSurrounding("[", "]")
                flexShrink = raw.toDouble()
                hasFlexItem = true
            }
            cls.startsWith("basis-") -> {
                val arg = cls.removePrefix("basis-")
                flexBasis =
                    when {
                        arg == "auto" -> TW.FlexBasis.Auto
                        arg == "full" -> TW.FlexBasis.Fraction(1.0)
                        parseFraction(arg) != null ->
                            TW.FlexBasis.Fraction(parseFraction(arg)!!.toDouble())
                        else ->
                            TW.FlexBasis.Spacing(
                                resolveDp(parseUtilityLength(arg, theme, listOf("container"))) /
                                    4.0,
                            )
                    }
                hasFlexItem = true
            }
            gridParent != null &&
                (cls.startsWith("col-") ||
                    cls.startsWith("-col-") ||
                    cls.startsWith("row-") ||
                    cls.startsWith("-row-")) -> {
                gridSpec = gridSpec?.let { applyGridPlacement(cls, it, theme) }
            }
            gridParent != null && cls.startsWith("place-self-") -> {
                val raw = cls.removePrefix("place-self-")
                val safe = raw.endsWith("-safe")
                val base = if (safe) raw.removeSuffix("-safe") else raw
                if (base == "auto") {
                    gridJustifySelf = gridParent.justifyItems
                    gridAlignSelf = gridParent.alignItems
                } else {
                    gridJustifySelf = base
                    gridAlignSelf = base
                    gridJustifySafe = safe
                    gridAlignSafe = safe
                }
            }
            gridParent != null && cls.startsWith("justify-self-") -> {
                val raw = cls.removePrefix("justify-self-")
                val safe = raw.endsWith("-safe")
                val base = if (safe) raw.removeSuffix("-safe") else raw
                if (base == "auto") gridJustifySelf = gridParent.justifyItems
                else {
                    gridJustifySelf = base
                    gridJustifySafe = safe
                }
            }
            gridParent != null && cls.startsWith("self-") -> {
                val raw = cls.removePrefix("self-")
                val safe = raw.endsWith("-safe")
                val base = if (safe) raw.removeSuffix("-safe") else raw
                if (base == "auto") gridAlignSelf = gridParent.alignItems
                else {
                    gridAlignSelf = base
                    gridAlignSafe = safe
                }
            }
            gridParent == null && cls.startsWith("self-") -> {
                val raw = cls.removePrefix("self-")
                if (raw != "auto") {
                    parseAlignValue(raw)?.let { (a, safe) ->
                        flexAlign = a
                        flexAlignSafe = safe
                        hasFlexItem = true
                    }
                }
            }
        }
    }

    if (posSpec.isAbsolute) {
        modifier =
            modifier.absolute(
                top = posSpec.top,
                right = posSpec.right,
                bottom = posSpec.bottom,
                left = posSpec.left,
                start = posSpec.start,
                end = posSpec.end,
            )
    } else if (posSpec.isRelative && hasInsetProp) {
        modifier =
            modifier.relativeInset(
                top = posSpec.top,
                right = posSpec.right,
                bottom = posSpec.bottom,
                left = posSpec.left,
                start = posSpec.start,
                end = posSpec.end,
            )
    }
    gridSpec?.let { baseSpec ->
        val gs =
            baseSpec.copy(
                alignment = gridAlignment(gridJustifySelf, gridAlignSelf),
                stretchWidth = gridJustifySelf == "stretch",
                stretchHeight = gridAlignSelf == "stretch",
                justifySafe = gridJustifySafe,
                alignSafe = gridAlignSafe,
            )
        modifier =
            modifier.gridItem(
                row = gs.row,
                column = gs.column,
                rowSpan = gs.rowSpan,
                columnSpan = gs.columnSpan,
                alignment = gs.alignment,
                rowEnd = gs.rowEnd,
                columnEnd = gs.columnEnd,
                stretchWidth = gs.stretchWidth,
                stretchHeight = gs.stretchHeight,
                justifySafe = gs.justifySafe,
                alignSafe = gs.alignSafe,
            )
    }
    if (hasFlexItem) {
        modifier =
            modifier.flexItem(
                grow = flexGrow,
                shrink = flexShrink,
                basis = flexBasis,
                order = flexOrder,
                alignment = flexAlign,
                safe = flexAlignSafe,
            )
    }
    if (space != null) {
        val (spec, idx, cnt) = space
        modifier =
            if (spec.horizontal) {
                modifier.spaceX(spec.units, idx, cnt, spec.reverse)
            } else {
                modifier.spaceY(spec.units, idx, cnt, spec.reverse)
            }
    }
    for (cls in marginClasses) {
        modifier = applyMarginClass(modifier, cls, theme)
    }
    for (cls in innerClasses) {
        when (cls) {
            "visible" -> modifier = modifier.invisible(false)
            "invisible",
            "collapse" -> modifier = modifier.invisible(true)
        }
    }

    val (boxWPx, boxHPx) = extractFixedBoxDimensionsPx(innerClasses, theme)
    val (transformSpec, consumedTransformClasses) =
        parseTransformSpecKt(
            innerClasses,
            theme,
            boxWPx,
            boxHPx,
        )
    transformSpec.translateX?.let { modifier = modifier.translateX(it / 4.0) }
    transformSpec.translateY?.let { modifier = modifier.translateY(it / 4.0) }
    if (transformSpec.rotateX != null || transformSpec.rotateY != null) {
        modifier =
            modifier.rotate3D(
                x = transformSpec.rotateX ?: 0.0,
                y = transformSpec.rotateY ?: 0.0,
                z = transformSpec.rotateZ ?: 0.0,
                perspective = parentPerspective,
                origin = transformSpec.origin,
                backface = transformSpec.backface,
            )
    } else if (transformSpec.rotateZ != null) {
        modifier = modifier.rotate(transformSpec.rotateZ, origin = transformSpec.origin)
    }
    if (
        transformSpec.scaleX != null &&
            transformSpec.scaleY != null &&
            transformSpec.scaleX == transformSpec.scaleY
    ) {
        modifier = modifier.scale(transformSpec.scaleX, origin = transformSpec.origin)
    } else {
        transformSpec.scaleX?.let { modifier = modifier.scaleX(it, origin = transformSpec.origin) }
        transformSpec.scaleY?.let { modifier = modifier.scaleY(it, origin = transformSpec.origin) }
    }
    transformSpec.skewX?.let { modifier = modifier.skewX(it, origin = transformSpec.origin) }
    transformSpec.skewY?.let { modifier = modifier.skewY(it, origin = transformSpec.origin) }

    var gradSpec = GradientSpec()
    var hasBgClip = innerClasses.any { it.startsWith("bg-clip-") }
    val hasBgClipText = "bg-clip-text" in innerClasses
    var bgImageSize: TW.BackgroundSize = TW.BackgroundSize.Auto
    var bgImagePosition: TW.ObjectPosition = TW.ObjectPosition.TopLeft
    var bgImageRepeat: TW.BackgroundRepeat = TW.BackgroundRepeat.Repeat
    var clippedBgColor: Color? = null
    var outerShadowSpec = ShadowSpec()
    var innerShadowSpec = ShadowSpec()
    var blendModeVal: androidx.compose.ui.graphics.BlendMode? = null
    var hasMaskWhiteToClear = false
    var hasMaskRadialWhiteToClear = false
    var hasMaskConicWhiteToClear = false
    var hasMaskLinearWhiteToBlackRight = false
    var hasMaskRadialWhiteToBlack = false
    var hasMaskCompositeCross = false
    var maskMode = TW.MaskMode.Alpha
    var maskComposite = TW.MaskComposite.Add
    var textStyle = LocalVisualTextStyle.current
    val twTheme = LocalTWTheme.current

    val resolveColorFn: (String, String?) -> Color = { raw, ns ->
        when (val cv = parseColorToken(raw, ns ?: "color", theme, textStyle.color)) {
            is ColorValue.Direct -> cv.color
            is ColorValue.Theme -> twTheme.color(cv.token)
        }
    }
    val (filterOps, consumedFilterClasses) =
        parseFilterClassesKt(innerClasses, theme, resolveColorFn)
    val (ownPerspective, consumedPerspectiveClasses) = parsePerspectivePx(node.classes, theme)

    val borderEdgeWidths = mutableMapOf<TW.Edge, Float>()
    val borderEdgeColors = mutableMapOf<TW.Edge, ColorValue>()
    var borderColor: ColorValue = ColorValue.Direct(TW.Palette.black)
    var borderStyle: TW.LineStyle = TW.LineStyle.Solid

    var hasOutline = false
    var outlineWidth = 1f
    var outlineColor: ColorValue = ColorValue.Direct(TW.Palette.black)
    var outlineStyle = TW.LineStyle.Solid
    var outlineOffset = 0f

    var hasOutsetRing = false
    var ringWidth = 1f
    var ringColor: ColorValue = ColorValue.Direct(TW.Palette.black)
    var ringInset = false

    var hasInsetRing = false
    var insetRingWidth = 1f
    var insetRingColor: ColorValue = ColorValue.Direct(TW.Palette.black)
    val deferredBackdropClasses = mutableListOf<String>()

    for (cls in innerClasses) {
        if (cls.startsWith("divide-") || isSpaceClass(cls)) continue
        if (node.kind == "flex" && isFlexContainerClass(cls)) continue
        if (node.kind == "grid" && isGridContainerClass(cls)) continue
        if (
            (node.kind == "hstack" || node.kind == "vstack") &&
                (cls in setOf("items-start", "items-center", "items-end") || cls.startsWith("gap-"))
        )
            continue
        if (
            node.kind == "zstack" &&
                (cls.startsWith("place-items-") ||
                    cls.startsWith("place-content-") ||
                    cls.startsWith("items-") ||
                    cls.startsWith("justify-"))
        )
            continue
        if (
            node.kind == "table" &&
                (cls.startsWith("table-") ||
                    cls == "border-collapse" ||
                    cls == "border-separate" ||
                    cls.startsWith("border-spacing") ||
                    parseBorderEdges(cls) != null)
        )
            continue
        if (
            (node.kind == "columns" || node.kind == "paragraph") &&
                (cls.startsWith("columns-") ||
                    cls == "col-gap-16" ||
                    cls.startsWith("gap-x-") ||
                    cls.startsWith("gap-") ||
                    cls.startsWith("indent-"))
        )
            continue
        if (node.kind == "img" && isImageObjectClass(cls)) continue
        if (
            (node.kind == "ol" || node.kind == "ul") &&
                cls in
                    setOf(
                        "list-outside",
                        "list-inside",
                        "list-decimal",
                        "list-disc",
                        "list-circle",
                        "list-square",
                        "list-none",
                    )
        )
            continue
        val (matchedBackdrop, _) = applyBackdropClass(Modifier, cls, vpBackdrop, theme)
        if (matchedBackdrop) {
            deferredBackdropClasses.add(cls)
            continue
        }
        if (
            cls == "break-inside-avoid" ||
                cls == "[column-span:all]" ||
                cls == "flex-col-root" ||
                cls == "flow-root" ||
                cls.startsWith("float-") ||
                cls.startsWith("clear-") ||
                isVariantClassKt(cls)
        )
            continue
        if (
            cls == "truncate" ||
                cls.startsWith("line-clamp-") ||
                cls.startsWith("text-shadow-") ||
                cls.startsWith("leading-")
        )
            continue
        if (cls == "underline" || cls == "line-through" || cls == "no-underline") continue
        if (cls == "uppercase" || cls == "lowercase" || cls == "capitalize" || cls == "normal-case")
            continue
        if (cls in setOf("text-left", "text-center", "text-right", "text-start", "text-end"))
            continue
        if (
            cls in
                setOf(
                    "tabular-nums",
                    "slashed-zero",
                    "oldstyle-nums",
                    "diagonal-fractions",
                    "stacked-fractions",
                    "lining-nums",
                    "proportional-nums",
                    "ordinal",
                    "normal-nums",
                )
        )
            continue
        if (cls.startsWith("font-stretch-")) continue
        if (cls.startsWith("whitespace-") || cls.startsWith("[tab-size:")) continue
        if (
            node.kind == "svg" &&
                (cls.startsWith("fill-") ||
                    cls.startsWith("stroke-") ||
                    cls.startsWith("[fill-rule:"))
        )
            continue
        if (node.bgImage != null) {
            when {
                cls == "bg-cover" -> {
                    bgImageSize = TW.BackgroundSize.Cover
                    continue
                }
                cls == "bg-contain" -> {
                    bgImageSize = TW.BackgroundSize.Contain
                    continue
                }
                cls == "bg-auto" -> {
                    bgImageSize = TW.BackgroundSize.Auto
                    continue
                }
                cls.startsWith("bg-[length:") && cls.endsWith("]") -> {
                    val inner = cls.removePrefix("bg-[length:").removeSuffix("]")
                    val dims = inner.split("_")
                    val w = dims.getOrNull(0)?.let { parseCSSLengthPx(it)?.toFloat() }
                    val h = dims.getOrNull(1)?.let { parseCSSLengthPx(it)?.toFloat() }
                    bgImageSize = TW.BackgroundSize.Points(width = w, height = h)
                    continue
                }
                cls == "bg-center" -> {
                    bgImagePosition = TW.ObjectPosition.Center
                    continue
                }
                cls == "bg-top" -> {
                    bgImagePosition = TW.ObjectPosition.Top
                    continue
                }
                cls == "bg-bottom" -> {
                    bgImagePosition = TW.ObjectPosition.Bottom
                    continue
                }
                cls == "bg-left" -> {
                    bgImagePosition = TW.ObjectPosition.Left
                    continue
                }
                cls == "bg-right" -> {
                    bgImagePosition = TW.ObjectPosition.Right
                    continue
                }
                cls == "bg-left-top" || cls == "bg-top-left" -> {
                    bgImagePosition = TW.ObjectPosition.TopLeft
                    continue
                }
                cls == "bg-right-top" || cls == "bg-top-right" -> {
                    bgImagePosition = TW.ObjectPosition.TopRight
                    continue
                }
                cls == "bg-left-bottom" || cls == "bg-bottom-left" -> {
                    bgImagePosition = TW.ObjectPosition.BottomLeft
                    continue
                }
                cls == "bg-right-bottom" || cls == "bg-bottom-right" -> {
                    bgImagePosition = TW.ObjectPosition.BottomRight
                    continue
                }
                cls == "bg-repeat" -> {
                    bgImageRepeat = TW.BackgroundRepeat.Repeat
                    continue
                }
                cls == "bg-no-repeat" -> {
                    bgImageRepeat = TW.BackgroundRepeat.NoRepeat
                    continue
                }
                cls == "bg-repeat-x" -> {
                    bgImageRepeat = TW.BackgroundRepeat.RepeatX
                    continue
                }
                cls == "bg-repeat-y" -> {
                    bgImageRepeat = TW.BackgroundRepeat.RepeatY
                    continue
                }
                cls == "bg-repeat-space" -> {
                    bgImageRepeat = TW.BackgroundRepeat.Space
                    continue
                }
                cls == "bg-repeat-round" -> {
                    bgImageRepeat = TW.BackgroundRepeat.Round
                    continue
                }
            }
        }
        if (cls == "wrap-normal" || cls == "wrap-anywhere" || cls == "wrap-break-word") continue
        if (node.kind == "text" && cls == "w-min") continue
        if (
            cls == "font-sans" ||
                cls == "font-serif" ||
                cls == "font-mono" ||
                cls == "font-light" ||
                cls == "font-medium" ||
                cls == "font-semibold" ||
                cls == "font-bold" ||
                cls == "italic" ||
                cls == "not-italic"
        )
            continue
        if (
            cls == "text-xs" ||
                cls == "text-sm" ||
                cls == "text-base" ||
                cls == "text-lg" ||
                cls == "text-xl" ||
                cls == "text-2xl"
        )
            continue
        if (
            cls == "block" ||
                cls == "isolation-auto" ||
                cls == "overflow-visible" ||
                cls == "overflow-x-visible" ||
                cls == "overflow-y-visible" ||
                cls == "static" ||
                cls == "relative" ||
                cls == "absolute" ||
                cls == "fixed"
        )
            continue
        if (cls == "mask-none") continue
        if (
            cls in consumedFilterClasses ||
                cls in consumedTransformClasses ||
                cls in consumedPerspectiveClasses
        )
            continue
        if (cls == "mask-alpha") {
            maskMode = TW.MaskMode.Alpha
            continue
        }
        if (cls == "mask-luminance") {
            maskMode = TW.MaskMode.Luminance
            continue
        }
        if (cls == "mask-add") {
            maskComposite = TW.MaskComposite.Add
            continue
        }
        if (cls == "mask-subtract") {
            maskComposite = TW.MaskComposite.Subtract
            continue
        }
        if (cls == "mask-intersect") {
            maskComposite = TW.MaskComposite.Intersect
            continue
        }
        if (cls == "mask-exclude") {
            maskComposite = TW.MaskComposite.Exclude
            continue
        }
        if (cls == "mask-[linear-gradient(#ffff,#0000)]") {
            hasMaskWhiteToClear = true
            continue
        }
        if (cls == "mask-[radial-gradient(#ffff,#0000)]") {
            hasMaskRadialWhiteToClear = true
            continue
        }
        if (cls == "mask-[conic-gradient(#ffff,#0000)]") {
            hasMaskConicWhiteToClear = true
            continue
        }
        if (cls == "mask-[linear-gradient(to_right,#ffffff,#000000)]") {
            hasMaskLinearWhiteToBlackRight = true
            continue
        }
        if (cls == "mask-[radial-gradient(#ffffff,#000000)]") {
            hasMaskRadialWhiteToBlack = true
            continue
        }
        if (
            cls ==
                "mask-[linear-gradient(to_right,#ffff,#0000),linear-gradient(to_bottom,#ffff,#0000)]"
        ) {
            hasMaskCompositeCross = true
            continue
        }
        parseBlendModeKt(cls)?.let {
            blendModeVal = it
            continue
        }
        val (matchedGrad, nextGrad) = parseGradientClassKt(cls, gradSpec, resolveColorFn)
        if (matchedGrad) {
            gradSpec = nextGrad
            continue
        }
        val (matchedInSh, nextInSh) =
            parseShadowClassKt(cls, true, innerShadowSpec, theme, resolveColorFn)
        if (matchedInSh) {
            innerShadowSpec = nextInSh
            continue
        }
        val (matchedOutSh, nextOutSh) =
            parseShadowClassKt(cls, false, outerShadowSpec, theme, resolveColorFn)
        if (matchedOutSh) {
            outerShadowSpec = nextOutSh
            continue
        }
        if (cls == "bg-clip-text") continue
        if (cls.startsWith("dark:bg-")) {
            val cv =
                parseColorToken(
                    cls.removePrefix("dark:bg-"),
                    "background-color",
                    theme,
                    textStyle.color,
                )
            modifier = modifier.dark {
                when (cv) {
                    is ColorValue.Direct -> bg(cv.color)
                    is ColorValue.Theme -> bg(cv.token)
                }
            }
            continue
        }
        if (cls.startsWith("dark:border-")) {
            val cv =
                parseColorToken(
                    cls.removePrefix("dark:border-"),
                    "border-color",
                    theme,
                    textStyle.color,
                )
            modifier = modifier.dark {
                when (cv) {
                    is ColorValue.Direct -> border(cv.color)
                    is ColorValue.Theme -> border(cv.token)
                }
            }
            continue
        }
        if (cls.startsWith("print:bg-")) {
            val cv =
                parseColorToken(
                    cls.removePrefix("print:bg-"),
                    "background-color",
                    theme,
                    textStyle.color,
                )
            modifier = modifier.print {
                when (cv) {
                    is ColorValue.Direct -> bg(cv.color)
                    is ColorValue.Theme -> bg(cv.token)
                }
            }
            continue
        }
        if (cls == "print:hidden") {
            modifier = modifier.print { displayNone(true) }
            continue
        }
        if (cls.startsWith("ltr:bg-")) {
            val cv =
                parseColorToken(
                    cls.removePrefix("ltr:bg-"),
                    "background-color",
                    theme,
                    textStyle.color,
                )
            modifier = modifier.ltr {
                when (cv) {
                    is ColorValue.Direct -> bg(cv.color)
                    is ColorValue.Theme -> bg(cv.token)
                }
            }
            continue
        }
        if (cls.startsWith("rtl:bg-")) {
            val cv =
                parseColorToken(
                    cls.removePrefix("rtl:bg-"),
                    "background-color",
                    theme,
                    textStyle.color,
                )
            modifier = modifier.rtl {
                when (cv) {
                    is ColorValue.Direct -> bg(cv.color)
                    is ColorValue.Theme -> bg(cv.token)
                }
            }
            continue
        }
        if (cls == "ltr:hidden") {
            modifier = modifier.ltr { displayNone(true) }
            continue
        }
        if (cls == "rtl:hidden") {
            modifier = modifier.rtl { displayNone(true) }
            continue
        }
        if (cls.startsWith("landscape:bg-")) {
            val cv =
                parseColorToken(
                    cls.removePrefix("landscape:bg-"),
                    "background-color",
                    theme,
                    textStyle.color,
                )
            modifier = modifier.landscape {
                when (cv) {
                    is ColorValue.Direct -> bg(cv.color)
                    is ColorValue.Theme -> bg(cv.token)
                }
            }
            continue
        }
        if (cls.startsWith("portrait:bg-")) {
            val cv =
                parseColorToken(
                    cls.removePrefix("portrait:bg-"),
                    "background-color",
                    theme,
                    textStyle.color,
                )
            modifier = modifier.portrait {
                when (cv) {
                    is ColorValue.Direct -> bg(cv.color)
                    is ColorValue.Theme -> bg(cv.token)
                }
            }
            continue
        }
        if (cls == "landscape:hidden") {
            modifier = modifier.landscape { displayNone(true) }
            continue
        }
        if (cls == "portrait:hidden") {
            modifier = modifier.portrait { displayNone(true) }
            continue
        }
        if (cls.startsWith("@") && cls.contains(":bg-")) {
            val colonIdx = cls.indexOf(':')
            val prefix = cls.substring(1, colonIdx)
            val utility = cls.substring(colonIdx + 1)
            val parts = prefix.split("/", limit = 2)
            val container = parseContainerTokenKt(parts[0])
            if (container != null) {
                val containerName = if (parts.size == 2) parts[1] else null
                val cv = parseColorToken(utility.removePrefix("bg-"), "background-color", theme)
                modifier =
                    modifier.atContainer(container, name = containerName) {
                        when (cv) {
                            is ColorValue.Direct -> bg(cv.color)
                            is ColorValue.Theme -> bg(cv.token)
                        }
                    }
                continue
            }
        }
        if (cls.contains(':')) {
            val colonIdx = cls.indexOf(':')
            val prefix = cls.substring(0, colonIdx)
            val utility = cls.substring(colonIdx + 1)
            val cond = parseChildConditionKt(prefix)
            if (cond != null) {
                if (utility.startsWith("bg-")) {
                    val cv = parseColorToken(utility.removePrefix("bg-"), "background-color", theme)
                    modifier =
                        modifier.atChild(cond, siblingIndex, siblingCount) {
                            when (cv) {
                                is ColorValue.Direct -> bg(cv.color)
                                is ColorValue.Theme -> bg(cv.token)
                            }
                        }
                    continue
                }
                if (utility == "rounded" || utility.startsWith("rounded-")) {
                    modifier =
                        modifier.atChild(cond, siblingIndex, siblingCount) {
                            applyInnerClass(this, utility, node.kind, theme)
                        }
                    continue
                }
            }
        }
        if (cls.startsWith("dark:text-")) {
            val cv = parseColorToken(cls.removePrefix("dark:text-"), "color", theme)
            textStyle = textStyle.dark {
                when (cv) {
                    is ColorValue.Direct -> text(cv.color)
                    is ColorValue.Theme -> text(cv.token)
                }
            }
            continue
        }
        if (cls.startsWith("text-")) {
            val cv = parseColorToken(cls.removePrefix("text-"), "color", theme)
            textStyle =
                when (cv) {
                    is ColorValue.Direct -> textStyle.text(cv.color)
                    is ColorValue.Theme -> textStyle.text(cv.token)
                }
            continue
        }
        if (hasBgClip && cls.startsWith("bg-")) {
            clippedBgColor = resolveColorFn(cls.removePrefix("bg-"), "background-color")
            continue
        }
        if (tryParseInset(cls, PositionSpec(), theme) != null) continue
        if (
            cls == "order-first" ||
                cls == "order-last" ||
                cls == "order-none" ||
                cls.startsWith("order-") ||
                cls.startsWith("-order-")
        )
            continue
        if (
            cls == "flex-auto" ||
                cls == "flex-initial" ||
                cls == "flex-none" ||
                (cls.startsWith("flex-") && !isFlexContainerClass(cls))
        )
            continue
        if (
            cls == "grow" ||
                cls.startsWith("grow-") ||
                cls.startsWith("shrink") ||
                cls.startsWith("basis-")
        )
            continue
        if (
            cls.startsWith("col-") ||
                cls.startsWith("-col-") ||
                cls.startsWith("row-") ||
                cls.startsWith("-row-")
        )
            continue
        if (
            cls.startsWith("place-self-") ||
                cls.startsWith("justify-self-") ||
                cls.startsWith("self-")
        )
            continue

        if (cls == "isolate") {
            modifier = modifier.isolate()
            continue
        }
        if (
            cls == "overflow-hidden" ||
                cls == "overflow-clip" ||
                cls == "overflow-x-hidden" ||
                cls == "overflow-x-clip" ||
                cls == "overflow-y-hidden" ||
                cls == "overflow-y-clip"
        ) {
            modifier = modifier.overflowHidden()
            continue
        }
        if (cls == "visible" || cls == "invisible" || cls == "collapse") continue
        if (cls == "hidden") {
            modifier = modifier.displayNone(true)
            continue
        }
        if (cls == "z-auto") {
            val themed = theme["--z-index-auto"]?.trim()?.toIntOrNull()
            modifier = if (themed != null) modifier.z(themed) else modifier.zAuto()
            continue
        }
        if (cls.startsWith("z-") || cls.startsWith("-z-")) {
            val neg = cls.startsWith("-")
            val raw = cls.removePrefix(if (neg) "-z-" else "z-").removeSurrounding("[", "]")
            modifier = modifier.z((if (neg) -1 else 1) * raw.toInt())
            continue
        }

        val borderParsed = parseBorderEdges(cls)
        if (borderParsed != null) {
            val (edges, arg) = borderParsed
            val parsedStyle = if (edges.size == 4) parseLineStyle(arg) else null
            val parsedWidth =
                if (parsedStyle == null) parseLineWidth(arg, theme, "--default-border-width")
                else null
            when {
                parsedStyle != null -> borderStyle = parsedStyle
                parsedWidth != null -> {
                    for (edge in edges) borderEdgeWidths[edge] = parsedWidth
                }
                else -> {
                    val c = parseColorToken(arg, "border-color", theme)
                    if (edges.size == 4) borderColor = c
                    else for (edge in edges) borderEdgeColors[edge] = c
                }
            }
            continue
        }

        if (cls == "outline" || cls.startsWith("outline-") || cls.startsWith("-outline-offset-")) {
            when {
                cls.startsWith("-outline-offset-") -> {
                    outlineOffset = -(cls.removePrefix("-outline-offset-").toFloat())
                }
                cls.startsWith("outline-offset-") -> {
                    outlineOffset = cls.removePrefix("outline-offset-").toFloat()
                }
                else -> {
                    hasOutline = true
                    val arg = if (cls == "outline") "" else cls.removePrefix("outline-")
                    val s = parseLineStyle(arg)
                    val w =
                        if (s == null) parseLineWidth(arg, theme, "--default-outline-width")
                        else null
                    when {
                        s != null -> outlineStyle = s
                        w != null -> outlineWidth = w
                        else -> outlineColor = parseColorToken(arg, "outline-color", theme)
                    }
                }
            }
            continue
        }

        if (cls == "inset-ring" || cls.startsWith("inset-ring-")) {
            hasInsetRing = true
            val arg = if (cls == "inset-ring") "" else cls.removePrefix("inset-ring-")
            val w = parseLineWidth(arg, theme, "--default-inset-ring-width")
            if (w != null) insetRingWidth = w
            else insetRingColor = parseColorToken(arg, "inset-ring-color", theme)
            continue
        }

        if (cls == "ring" || cls.startsWith("ring-")) {
            hasOutsetRing = true
            if (cls == "ring-inset") {
                ringInset = true
                continue
            }
            val arg = if (cls == "ring") "" else cls.removePrefix("ring-")
            val w = parseLineWidth(arg, theme, "--default-ring-width")
            if (w != null) ringWidth = w else ringColor = parseColorToken(arg, "ring-color", theme)
            continue
        }

        modifier = applyInnerClass(modifier, cls, node.kind, theme, textStyle.color)
    }

    for (bCls in deferredBackdropClasses) {
        modifier = applyBackdropClass(modifier, bCls, vpBackdrop, theme).second
    }
    if (clippedBgColor != null && hasBgClip) {
        modifier = modifier.bg(clippedBgColor, clip = gradSpec.clip)
    }
    if (!hasBgClipText) {
        when (val gk = gradSpec.kind) {
            is GradientKind.Linear ->
                modifier =
                    modifier.bgLinear(
                        buildGradientStopsKt(gradSpec),
                        degrees = gk.degrees,
                        interpolation = gradSpec.interpolation,
                        origin = gradSpec.origin,
                        clip = gradSpec.clip,
                    )
            is GradientKind.Radial ->
                modifier =
                    modifier.bgRadial(
                        buildGradientStopsKt(gradSpec),
                        center = gk.center,
                        shape = gk.shape,
                        interpolation = gradSpec.interpolation,
                        origin = gradSpec.origin,
                        clip = gradSpec.clip,
                    )
            is GradientKind.Conic ->
                modifier =
                    modifier.bgConic(
                        buildGradientStopsKt(gradSpec),
                        center = gk.center,
                        degrees = gk.degrees,
                        interpolation = gradSpec.interpolation,
                        origin = gradSpec.origin,
                        clip = gradSpec.clip,
                    )
            null -> Unit
        }
    }
    if (node.bgImage != null) {
        val bgBitmap = remember(node.bgImage) { makeTestImageBitmap(node.bgImage) }
        modifier =
            modifier.bgImage(
                bgBitmap,
                size = bgImageSize,
                position = bgImagePosition,
                repeat = bgImageRepeat,
            )
    }
    if (borderEdgeWidths.isNotEmpty()) {
        val uniqueWidths = borderEdgeWidths.values.toSet()
        if (uniqueWidths.size == 1 && borderEdgeColors.isEmpty()) {
            val bw = uniqueWidths.first()
            modifier =
                when (val bc = borderColor) {
                    is ColorValue.Direct ->
                        modifier.borderEdges(borderEdgeWidths.keys, bc.color, bw, borderStyle)
                    is ColorValue.Theme ->
                        modifier.borderEdges(borderEdgeWidths.keys, bc.token, bw, borderStyle)
                }
        } else {
            val edgeOrder =
                listOf(
                    TW.Edge.Top,
                    TW.Edge.Right,
                    TW.Edge.Bottom,
                    TW.Edge.Left,
                    TW.Edge.Start,
                    TW.Edge.End,
                )
            for (edge in edgeOrder) {
                val bw = borderEdgeWidths[edge] ?: continue
                modifier =
                    when (val bc = borderEdgeColors[edge] ?: borderColor) {
                        is ColorValue.Direct ->
                            modifier.borderEdges(setOf(edge), bc.color, bw, borderStyle)
                        is ColorValue.Theme ->
                            modifier.borderEdges(setOf(edge), bc.token, bw, borderStyle)
                    }
            }
        }
    }
    innerShadowSpec.layers
        ?.takeIf { !innerShadowSpec.isNone }
        ?.let { layers ->
            modifier = modifier.insetShadow(layers, color = innerShadowSpec.color)
        }
    outerShadowSpec.layers
        ?.takeIf { !outerShadowSpec.isNone }
        ?.let { layers ->
            modifier = modifier.shadow(layers, color = outerShadowSpec.color)
        }
    if (hasOutline) {
        modifier =
            when (val oc = outlineColor) {
                is ColorValue.Direct ->
                    modifier.outline(
                        oc.color,
                        width = outlineWidth,
                        offset = outlineOffset,
                        style = outlineStyle,
                    )
                is ColorValue.Theme ->
                    modifier.outline(
                        oc.token,
                        width = outlineWidth,
                        offset = outlineOffset,
                        style = outlineStyle,
                    )
            }
    }
    if (hasInsetRing) {
        modifier =
            when (val rc = insetRingColor) {
                is ColorValue.Direct ->
                    modifier.ring(rc.color, width = insetRingWidth, inset = true)
                is ColorValue.Theme -> modifier.ring(rc.token, width = insetRingWidth, inset = true)
            }
    }
    if (hasOutsetRing) {
        modifier =
            when (val rc = ringColor) {
                is ColorValue.Direct ->
                    modifier.ring(rc.color, width = ringWidth, inset = ringInset)
                is ColorValue.Theme -> modifier.ring(rc.token, width = ringWidth, inset = ringInset)
            }
    }
    if (hasMaskWhiteToClear) {
        modifier =
            modifier.maskLinear(
                listOf(0f to Color.White, 1f to Color.Transparent),
                degrees = 180,
                interpolation = TW.GradientInterpolation.Srgb,
                mode = maskMode,
            )
    }
    if (hasMaskRadialWhiteToClear) {
        modifier =
            modifier.maskRadial(
                listOf(0f to Color.White, 1f to Color.Transparent),
                center = androidx.compose.ui.geometry.Offset(0.5f, 0.5f),
                shape = TW.RadialShape.Ellipse,
                interpolation = TW.GradientInterpolation.Srgb,
                mode = maskMode,
            )
    }
    if (hasMaskConicWhiteToClear) {
        modifier =
            modifier.maskConic(
                listOf(0f to Color.White, 1f to Color.Transparent),
                center = androidx.compose.ui.geometry.Offset(0.5f, 0.5f),
                degrees = 0,
                interpolation = TW.GradientInterpolation.Srgb,
                mode = maskMode,
            )
    }
    if (hasMaskLinearWhiteToBlackRight) {
        modifier =
            modifier.maskLinear(
                listOf(0f to Color.White, 1f to Color.Black),
                degrees = 90,
                interpolation = TW.GradientInterpolation.Srgb,
                mode = maskMode,
            )
    }
    if (hasMaskRadialWhiteToBlack) {
        modifier =
            modifier.maskRadial(
                listOf(0f to Color.White, 1f to Color.Black),
                center = androidx.compose.ui.geometry.Offset(0.5f, 0.5f),
                shape = TW.RadialShape.Ellipse,
                interpolation = TW.GradientInterpolation.Srgb,
                mode = maskMode,
            )
    }
    if (hasMaskCompositeCross) {
        modifier =
            modifier.maskLayers(
                listOf(
                    TW.MaskLayer(
                        Brush.horizontalGradient(listOf(Color.White, Color.Transparent)),
                        composite = maskComposite,
                        mode = maskMode,
                    ),
                    TW.MaskLayer(
                        Brush.verticalGradient(listOf(Color.White, Color.Transparent)),
                        composite = TW.MaskComposite.Add,
                        mode = maskMode,
                    ),
                ),
            )
    }
    for (fop in filterOps) {
        modifier =
            when (fop) {
                is FilterOp.Blur -> modifier.blur(fop.px)
                is FilterOp.Brightness -> modifier.brightnessPercent(fop.percent)
                is FilterOp.Contrast -> modifier.contrastPercent(fop.percent)
                is FilterOp.Grayscale -> modifier.grayscalePercent(fop.percent)
                is FilterOp.HueRotate -> modifier.hueRotate(fop.degrees)
                is FilterOp.Invert -> modifier.invert(fop.percent)
                is FilterOp.Saturate -> modifier.saturate(fop.percent)
                is FilterOp.Sepia -> modifier.sepia(fop.percent)
                is FilterOp.DropShadowToken -> modifier.dropShadow(fop.token, color = fop.color)
                is FilterOp.DropShadowCustom ->
                    modifier.dropShadow(fop.color, blur = fop.blur, x = fop.x, y = fop.y)
            }
    }
    blendModeVal?.let { modifier = modifier.blendMode(it) }
    if (divide != null) {
        val (spec, idx, cnt) = divide
        modifier =
            if (spec.horizontal) {
                when (val dc = spec.color) {
                    is ColorValue.Direct ->
                        modifier.divideX(dc.color, idx, cnt, spec.width, spec.reverse, spec.style)
                    is ColorValue.Theme ->
                        modifier.divideX(dc.token, idx, cnt, spec.width, spec.reverse, spec.style)
                }
            } else {
                when (val dc = spec.color) {
                    is ColorValue.Direct ->
                        modifier.divideY(dc.color, idx, cnt, spec.width, spec.reverse, spec.style)
                    is ColorValue.Theme ->
                        modifier.divideY(dc.token, idx, cnt, spec.width, spec.reverse, spec.style)
                }
            }
    }

    val childDivide = parseDivideSpec(node.classes, theme)
    val childSpace =
        parseSpaceSpec(node.classes) { raw ->
            runCatching {
                when (val lv = parseUtilityLength(raw, theme)) {
                    is LengthValue.Scale -> lv.units * 4.0
                    is LengthValue.Theme -> twTheme.length(lv.token).toDouble()
                }
            }
                .getOrNull()
        }

    val elemChildren = node.elementChildren()

    CompositionLocalProvider(LocalVisualTextStyle provides textStyle) {
        if (node.kind == "flex") {
            var direction = TW.FlexDirection.Row
            var wrap = TW.FlexWrap.NoWrap
            var gapX = 0.0
            var gapY = 0.0
            var justify = TW.Justify.Start
            var justifySafe = false
            var items = TW.Align.Stretch
            var itemsSafe = false
            var contentAlign = TW.AlignContent.Stretch
            var alignSafe = false
            for (cls in node.classes) {
                when {
                    cls == "flex-row" -> direction = TW.FlexDirection.Row
                    cls == "flex-col" -> direction = TW.FlexDirection.Column
                    cls == "flex-row-reverse" -> direction = TW.FlexDirection.RowReverse
                    cls == "flex-col-reverse" -> direction = TW.FlexDirection.ColumnReverse
                    cls == "flex-nowrap" -> wrap = TW.FlexWrap.NoWrap
                    cls == "flex-wrap" -> wrap = TW.FlexWrap.Wrap
                    cls == "flex-wrap-reverse" -> wrap = TW.FlexWrap.WrapReverse
                    cls.startsWith("gap-x-") -> {
                        gapX =
                            when (val v = parseUtilityLength(cls.removePrefix("gap-x-"), theme)) {
                                is LengthValue.Scale -> v.units
                                is LengthValue.Theme -> TW.length(v.token).toDouble() / 4.0
                            }
                    }
                    cls.startsWith("gap-y-") -> {
                        gapY =
                            when (val v = parseUtilityLength(cls.removePrefix("gap-y-"), theme)) {
                                is LengthValue.Scale -> v.units
                                is LengthValue.Theme -> TW.length(v.token).toDouble() / 4.0
                            }
                    }
                    cls.startsWith("gap-") -> {
                        val units =
                            when (val v = parseUtilityLength(cls.removePrefix("gap-"), theme)) {
                                is LengthValue.Scale -> v.units
                                is LengthValue.Theme -> TW.length(v.token).toDouble() / 4.0
                            }
                        gapX = units
                        gapY = units
                    }
                    cls.startsWith("justify-") -> {
                        val (j, safe) = parseJustifyValue(cls.removePrefix("justify-"))
                        justify = j
                        justifySafe = safe
                    }
                    cls.startsWith("items-") -> {
                        parseAlignValue(cls.removePrefix("items-"))?.let { (a, safe) ->
                            items = a
                            itemsSafe = safe
                        }
                    }
                    cls.startsWith("content-") -> {
                        val (c, safe) = parseAlignContentValue(cls.removePrefix("content-"))
                        contentAlign = c
                        alignSafe = safe
                    }
                }
            }
            Layout(
                content = {
                    elemChildren.forEachIndexed { idx, child ->
                        RenderElement(
                            child,
                            theme,
                            divide = childDivide?.let { Triple(it, idx, elemChildren.size) },
                            space = childSpace?.let { Triple(it, idx, elemChildren.size) },
                            siblingIndex = idx,
                            siblingCount = elemChildren.size,
                        )
                    }
                },
                modifier = modifier,
                measurePolicy =
                    TW.flexLayout(
                        direction = direction,
                        wrap = wrap,
                        gapX = gapX,
                        gapY = gapY,
                        justify = justify,
                        items = items,
                        contentAlignment = contentAlign,
                        justifySafe = justifySafe,
                        alignSafe = alignSafe,
                        itemsSafe = itemsSafe,
                    ),
            )
        } else if (node.kind == "grid") {
            var columns: List<TW.GridTrack> = emptyList()
            var rows: List<TW.GridTrack> = emptyList()
            var flow = TW.GridFlow.Row
            var autoCols: List<TW.GridTrack> = listOf(TW.GridTrack.Auto)
            var autoRows: List<TW.GridTrack> = emptyList()
            var gapX: Double? = null
            var gapY: Double? = null
            var justifyContent = TW.Justify.Stretch
            var alignContent = TW.Justify.Stretch
            var justifySafe = false
            var alignSafe = false
            var defaults = GridChildDefaults()

            for (cls in node.classes) {
                when {
                    cls.startsWith("grid-cols-") -> {
                        val arg = cls.removePrefix("grid-cols-")
                        val parsed = parseGridTemplateTracks(arg, theme, "grid-template-columns")
                        if (parsed != null) columns = parsed
                        else if (arg == "none") columns = emptyList()
                    }
                    cls.startsWith("grid-rows-") -> {
                        val arg = cls.removePrefix("grid-rows-")
                        val parsed = parseGridTemplateTracks(arg, theme, "grid-template-rows")
                        if (parsed != null) rows = parsed else if (arg == "none") rows = emptyList()
                    }
                    cls == "grid-flow-row" -> flow = TW.GridFlow.Row
                    cls == "grid-flow-col" -> flow = TW.GridFlow.Column
                    cls == "grid-flow-dense" || cls == "grid-flow-row-dense" ->
                        flow = TW.GridFlow.RowDense
                    cls == "grid-flow-col-dense" -> flow = TW.GridFlow.ColumnDense
                    cls.startsWith("auto-cols-") ->
                        parseGridTrack(cls.removePrefix("auto-cols-"), theme, "grid-auto-columns")
                            ?.let { autoCols = listOf(it) }
                    cls.startsWith("auto-rows-") ->
                        parseGridTrack(cls.removePrefix("auto-rows-"), theme, "grid-auto-rows")
                            ?.let { autoRows = listOf(it) }
                    cls.startsWith("gap-x-") ->
                        gapX =
                            resolveDp(parseUtilityLength(cls.removePrefix("gap-x-"), theme)) / 4.0
                    cls.startsWith("gap-y-") ->
                        gapY =
                            resolveDp(parseUtilityLength(cls.removePrefix("gap-y-"), theme)) / 4.0
                    cls.startsWith("gap-") -> {
                        val u = resolveDp(parseUtilityLength(cls.removePrefix("gap-"), theme)) / 4.0
                        gapX = u
                        gapY = u
                    }
                    cls.startsWith("place-content-") -> {
                        val (j, safe) = parseGridContentJustify(cls.removePrefix("place-content-"))
                        justifyContent = j
                        alignContent = j
                        justifySafe = safe
                        alignSafe = safe
                    }
                    cls.startsWith("justify-items-") -> {
                        val raw = cls.removePrefix("justify-items-")
                        val safe = raw.endsWith("-safe")
                        defaults =
                            defaults.copy(
                                justifyItems = if (safe) raw.removeSuffix("-safe") else raw,
                                justifySafe = safe,
                            )
                    }
                    cls.startsWith("place-items-") -> {
                        val raw = cls.removePrefix("place-items-")
                        val safe = raw.endsWith("-safe")
                        val base = if (safe) raw.removeSuffix("-safe") else raw
                        defaults =
                            defaults.copy(
                                justifyItems = base,
                                alignItems = base,
                                justifySafe = safe,
                                alignSafe = safe,
                            )
                    }
                    cls.startsWith("items-") -> {
                        val raw = cls.removePrefix("items-")
                        val safe = raw.endsWith("-safe")
                        defaults =
                            defaults.copy(
                                alignItems = if (safe) raw.removeSuffix("-safe") else raw,
                                alignSafe = safe,
                            )
                    }
                    cls.startsWith("justify-") -> {
                        val (j, safe) = parseGridContentJustify(cls.removePrefix("justify-"))
                        justifyContent = j
                        justifySafe = safe
                    }
                    cls.startsWith("content-") -> {
                        val (j, safe) = parseGridContentJustify(cls.removePrefix("content-"))
                        alignContent = j
                        alignSafe = safe
                    }
                }
            }
            Layout(
                content = {
                    elemChildren.forEachIndexed { idx, child ->
                        RenderElement(
                            child,
                            theme,
                            divide = childDivide?.let { Triple(it, idx, elemChildren.size) },
                            space = childSpace?.let { Triple(it, idx, elemChildren.size) },
                            gridParent = defaults,
                        )
                    }
                },
                modifier = modifier,
                measurePolicy =
                    TW.grid(
                        columns = columns,
                        rows = rows,
                        flow = flow,
                        gapX = gapX,
                        gapY = gapY,
                        autoRows = autoRows,
                        autoColumns = autoCols,
                        justifyContent = justifyContent,
                        alignContent = alignContent,
                        justifySafe = justifySafe,
                        alignSafe = alignSafe,
                        subgridColumns = subgridColsState,
                        subgridRows = subgridRowsState,
                    ),
            )
        } else if (node.kind == "hstack") {
            var verticalAlignment: Alignment.Vertical = Alignment.CenterVertically
            var gapDp = 0.0
            for (cls in node.classes) {
                when {
                    cls == "items-start" -> verticalAlignment = Alignment.Top
                    cls == "items-center" -> verticalAlignment = Alignment.CenterVertically
                    cls == "items-end" -> verticalAlignment = Alignment.Bottom
                    cls.startsWith("gap-x-") ->
                        gapDp = resolveDp(parseUtilityLength(cls.removePrefix("gap-x-"), theme))
                    cls.startsWith("gap-") && !cls.startsWith("gap-y-") ->
                        gapDp = resolveDp(parseUtilityLength(cls.removePrefix("gap-"), theme))
                }
            }
            val arrangement = if (gapDp > 0.0) Arrangement.spacedBy(gapDp.dp) else Arrangement.Start
            Row(
                modifier = modifier,
                horizontalArrangement = arrangement,
                verticalAlignment = verticalAlignment,
            ) {
                elemChildren.forEachIndexed { idx, child ->
                    RenderElement(
                        child,
                        theme,
                        divide = childDivide?.let { Triple(it, idx, elemChildren.size) },
                        space = childSpace?.let { Triple(it, idx, elemChildren.size) },
                        parentPerspective = ownPerspective,
                        siblingIndex = idx,
                        siblingCount = elemChildren.size,
                    )
                }
            }
        } else if (node.kind == "vstack") {
            var horizontalAlignment: Alignment.Horizontal = Alignment.Start
            var gapDp = 0.0
            for (cls in node.classes) {
                when {
                    cls == "items-start" -> horizontalAlignment = Alignment.Start
                    cls == "items-center" -> horizontalAlignment = Alignment.CenterHorizontally
                    cls == "items-end" -> horizontalAlignment = Alignment.End
                    cls.startsWith("gap-y-") ->
                        gapDp = resolveDp(parseUtilityLength(cls.removePrefix("gap-y-"), theme))
                    cls.startsWith("gap-") && !cls.startsWith("gap-x-") ->
                        gapDp = resolveDp(parseUtilityLength(cls.removePrefix("gap-"), theme))
                }
            }
            val arrangement = if (gapDp > 0.0) Arrangement.spacedBy(gapDp.dp) else Arrangement.Top
            Column(
                modifier = modifier,
                verticalArrangement = arrangement,
                horizontalAlignment = horizontalAlignment,
            ) {
                elemChildren.forEachIndexed { idx, child ->
                    RenderElement(
                        child,
                        theme,
                        divide = childDivide?.let { Triple(it, idx, elemChildren.size) },
                        space = childSpace?.let { Triple(it, idx, elemChildren.size) },
                        parentPerspective = ownPerspective,
                        siblingIndex = idx,
                        siblingCount = elemChildren.size,
                    )
                }
            }
        } else if (node.kind == "zstack") {
            var justify = "start"
            var align = "start"
            for (cls in node.classes) {
                when {
                    cls.startsWith("place-items-") -> {
                        val base = cls.removePrefix("place-items-").removeSuffix("-safe")
                        justify = base
                        align = base
                    }
                    cls.startsWith("place-content-") -> {
                        val base = cls.removePrefix("place-content-").removeSuffix("-safe")
                        justify = base
                        align = base
                    }
                    cls.startsWith("items-") -> {
                        align = cls.removePrefix("items-").removeSuffix("-safe")
                    }
                    cls.startsWith("justify-") -> {
                        justify = cls.removePrefix("justify-").removeSuffix("-safe")
                    }
                }
            }
            val zAlignment = gridAlignment(justify, align)
            val firstBackdropIdx = elemChildren.indexOfFirst(::hasBackdropDescendant)
            if (firstBackdropIdx >= 0) {
                val backdrop = TW.rememberBackdrop()
                CompositionLocalProvider(LocalVPBackdrop provides backdrop) {
                    Box(modifier = modifier, contentAlignment = zAlignment) {
                        elemChildren.forEachIndexed { idx, child ->
                            val sourceMod =
                                if (idx < firstBackdropIdx) Modifier.backdropSource(backdrop)
                                else Modifier
                            RenderElement(
                                child,
                                theme,
                                extraModifier = sourceMod,
                                parentPerspective = ownPerspective,
                                siblingIndex = idx,
                                siblingCount = elemChildren.size,
                            )
                        }
                    }
                }
            } else {
                Box(modifier = modifier, contentAlignment = zAlignment) {
                    elemChildren.forEachIndexed { idx, child ->
                        RenderElement(
                            child,
                            theme,
                            parentPerspective = ownPerspective,
                            siblingIndex = idx,
                            siblingCount = elemChildren.size,
                        )
                    }
                }
            }
        } else if (node.kind == "table") {
            var mode = TW.TableLayoutMode.Auto
            var borderModel = TW.TableBorderModel.Separate
            var spacingX = 0.0
            var spacingY = 0.0
            var tableBorderWidth: Float? = null
            var tableBorderColor: ColorValue = ColorValue.Direct(TW.Palette.black)
            var tableBorderStyle = TW.TableBorderStyle.Solid
            for (cls in node.classes) {
                when {
                    cls == "table-fixed" -> mode = TW.TableLayoutMode.Fixed
                    cls == "table-auto" -> mode = TW.TableLayoutMode.Auto
                    cls == "border-collapse" -> borderModel = TW.TableBorderModel.Collapse
                    cls == "border-separate" -> borderModel = TW.TableBorderModel.Separate
                    cls.startsWith("border-spacing-x-") ->
                        spacingX =
                            resolveDp(
                                parseUtilityLength(cls.removePrefix("border-spacing-x-"), theme),
                            ) / 4.0
                    cls.startsWith("border-spacing-y-") ->
                        spacingY =
                            resolveDp(
                                parseUtilityLength(cls.removePrefix("border-spacing-y-"), theme),
                            ) / 4.0
                    cls.startsWith("border-spacing-") -> {
                        val u =
                            resolveDp(
                                parseUtilityLength(cls.removePrefix("border-spacing-"), theme),
                            ) / 4.0
                        spacingX = u
                        spacingY = u
                    }
                    else -> {
                        val parsed = parseBorderEdges(cls)
                        if (parsed != null && parsed.first.size == 4) {
                            val arg = parsed.second
                            val parsedStyle = parseTableBorderStyle(arg)
                            val parsedWidth =
                                if (parsedStyle == null)
                                    parseLineWidth(arg, theme, "--default-border-width")
                                else null
                            when {
                                parsedStyle != null -> tableBorderStyle = parsedStyle
                                parsedWidth != null -> tableBorderWidth = parsedWidth
                                else ->
                                    tableBorderColor = parseColorToken(arg, "border-color", theme)
                            }
                        }
                    }
                }
            }
            val resolvedTableBorderColor = resolveColor(tableBorderColor)
            val tableBorder =
                tableBorderWidth?.let {
                    TW.TableBorder(
                        width = it,
                        color = resolvedTableBorderColor,
                        style = tableBorderStyle,
                    )
                } ?: TW.TableBorder.None
            val tableRows = elemChildren.filter { it.kind == "tr" }
            val colCount =
                tableRows
                    .maxOfOrNull { tr -> tr.elementChildren().sumOf { it.colSpan ?: 1 } }
                    ?.coerceAtLeast(1) ?: 1
            val cells = tableRows.flatMap { tr -> tr.elementChildren() }
            val tableLayout =
                TW.table(
                    columns = colCount,
                    mode = mode,
                    borderModel = borderModel,
                    borderSpacingX = spacingX,
                    borderSpacingY = spacingY,
                    border = tableBorder,
                )
            Layout(
                content = {
                    cells.forEach { cell ->
                        val (strippedCell, borders, alignment, cellWidth) =
                            extractTableCellProps(cell, theme, textStyle.color)
                        RenderElement(
                            strippedCell,
                            theme,
                            extraModifier =
                                Modifier.tableCell(
                                    rowSpan = cell.rowSpan ?: 1,
                                    columnSpan = cell.colSpan ?: 1,
                                    width = cellWidth,
                                    alignment = alignment,
                                    borders = borders,
                                ),
                            boxAlignment = alignment,
                        )
                    }
                },
                modifier = modifier.tableBorders(tableLayout),
                measurePolicy = tableLayout,
            )
        } else if (node.kind == "columns") {
            var count: Int? = null
            var colWidth: androidx.compose.ui.unit.Dp? = null
            var columnGap = 16.dp
            for (cls in node.classes) {
                when {
                    cls == "columns-auto" -> {
                        val themed =
                            theme["--columns-auto"]?.trim()?.toIntOrNull()?.takeIf { it > 0 }
                        count = themed
                        colWidth = null
                    }
                    cls == "columns-3xs" -> colWidth = TW.Container.Xxxs.points.dp
                    cls.startsWith("columns-") ->
                        cls.removePrefix("columns-")
                            .toIntOrNull()
                            ?.takeIf { it > 0 }
                            ?.let { count = it }
                    cls.startsWith("gap-x-") ->
                        columnGap =
                            resolveDp(parseUtilityLength(cls.removePrefix("gap-x-"), theme)).dp
                    cls.startsWith("gap-") ->
                        columnGap =
                            resolveDp(parseUtilityLength(cls.removePrefix("gap-"), theme)).dp
                }
            }
            Layout(
                content = {
                    elemChildren.forEach { child ->
                        val extra =
                            if ("[column-span:all]" in child.classes) Modifier.columnSpanAll()
                            else Modifier
                        RenderElement(child, theme, extraModifier = extra)
                    }
                },
                modifier = modifier,
                measurePolicy =
                    TW.columns(count = count, columnWidth = colWidth, columnGap = columnGap),
            )
        } else if (node.kind == "paragraph") {
            var count: Int? = null
            var colWidth: androidx.compose.ui.unit.Dp? = null
            var columnGap: androidx.compose.ui.unit.Dp? = null
            var indentDp: Double? = null
            var ws: TW.ParagraphWhitespace? = null
            var pStyle = textStyle
            var typeface = vpSansTypeface
            var isBold = false
            var familyKind = "sans"

            for (cls in node.classes) {
                when {
                    cls == "columns-auto" -> {
                        val themed =
                            theme["--columns-auto"]?.trim()?.toIntOrNull()?.takeIf { it > 0 }
                        count = themed
                        colWidth = null
                    }
                    cls == "columns-3xs" -> colWidth = TW.Container.Xxxs.points.dp
                    cls.startsWith("columns-") ->
                        cls.removePrefix("columns-")
                            .toIntOrNull()
                            ?.takeIf { it > 0 }
                            ?.let { count = it }
                    cls.startsWith("gap-x-") ->
                        columnGap =
                            resolveDp(parseUtilityLength(cls.removePrefix("gap-x-"), theme)).dp
                    cls.startsWith("gap-") ->
                        columnGap =
                            resolveDp(parseUtilityLength(cls.removePrefix("gap-"), theme)).dp
                    cls.startsWith("indent-") ->
                        indentDp = resolveDp(parseUtilityLength(cls.removePrefix("indent-"), theme))
                    cls == "whitespace-normal" -> ws = TW.ParagraphWhitespace.Normal
                    cls == "whitespace-pre-line" -> ws = TW.ParagraphWhitespace.PreLine
                    cls == "whitespace-pre" -> ws = TW.ParagraphWhitespace.Pre
                    cls == "whitespace-nowrap" -> ws = TW.ParagraphWhitespace.Nowrap
                    cls == "text-xs" -> pStyle = pStyle.text(TW.TextSize.Xs)
                    cls == "text-sm" -> pStyle = pStyle.text(TW.TextSize.Sm)
                    cls == "text-base" -> pStyle = pStyle.text(TW.TextSize.Base)
                    cls == "text-lg" -> pStyle = pStyle.text(TW.TextSize.Lg)
                    cls == "text-xl" -> pStyle = pStyle.text(TW.TextSize.Xl)
                    cls == "text-2xl" -> pStyle = pStyle.text(TW.TextSize.Xxl)
                    cls == "font-sans" -> {
                        pStyle = pStyle.copy(fontFamily = vpSansFamily)
                        familyKind = "sans"
                    }
                    cls == "font-serif" -> {
                        pStyle = pStyle.copy(fontFamily = vpSerifFamily)
                        familyKind = "serif"
                    }
                    cls == "font-mono" -> {
                        pStyle = pStyle.copy(fontFamily = vpMonoFamily)
                        familyKind = "mono"
                    }
                    cls == "font-light" -> pStyle = pStyle.font(TW.Weight.Light)
                    cls == "font-medium" -> pStyle = pStyle.font(TW.Weight.Medium)
                    cls == "font-semibold" -> pStyle = pStyle.font(TW.Weight.Semibold)
                    cls == "font-bold" -> {
                        pStyle = pStyle.font(TW.Weight.Bold)
                        isBold = true
                    }
                    cls == "italic" -> pStyle = pStyle.italicText()
                    cls == "not-italic" -> pStyle = pStyle.notItalic()
                    cls == "leading-none" -> pStyle = pStyle.leading(TW.Leading.None)
                    cls == "leading-tight" -> pStyle = pStyle.leading(TW.Leading.Tight)
                    cls == "leading-snug" -> pStyle = pStyle.leading(TW.Leading.Snug)
                    cls == "leading-normal" -> pStyle = pStyle.leading(TW.Leading.Normal)
                    cls == "leading-relaxed" -> pStyle = pStyle.leading(TW.Leading.Relaxed)
                    cls == "leading-loose" -> pStyle = pStyle.leading(TW.Leading.Loose)
                    cls.startsWith("leading-") ->
                        cls.removePrefix("leading-").toDoubleOrNull()?.let {
                            pStyle = pStyle.leading(it)
                        }
                }
            }
            if (indentDp != null) {
                pStyle = pStyle.indent(indentDp / 4.0)
            }
            typeface =
                when (familyKind) {
                    "serif" -> vpSerifTypeface
                    "mono" -> vpMonoTypeface
                    else -> if (isBold) vpSansBoldTypeface else vpSansTypeface
                }

            val floatChildren = elemChildren.filter { it.kind != "span" }
            val plainText = extractPlainText(node.children)
            val useFloatLayout = floatChildren.isNotEmpty() || node.fragmentation != null

            if (useFloatLayout) {
                val density = LocalDensity.current
                val lineHeightPx =
                    when {
                        pStyle.lineHeight.isSp -> with(density) { pStyle.lineHeight.roundToPx() }
                        pStyle.lineHeight.isEm && pStyle.fontSize.isSp ->
                            with(density) {
                                kotlin.math
                                    .round(pStyle.fontSize.toPx() * pStyle.lineHeight.value)
                                    .toInt()
                            }
                        else -> null
                    }
                val indentPx = indentDp?.let { with(density) { it.dp.roundToPx() } }
                val paint =
                    remember(pStyle, density, typeface) {
                        TextPaint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
                            textSize = with(density) { pStyle.fontSize.toPx() }
                            color =
                                if (pStyle.color != Color.Unspecified) pStyle.color.toArgb()
                                else android.graphics.Color.BLACK
                            this.typeface = typeface
                        }
                    }
                val spanned =
                    remember(plainText, lineHeightPx, indentPx) {
                        if ((lineHeightPx != null || indentPx != null) && plainText.isNotEmpty()) {
                            val sp = SpannableString(plainText)
                            if (lineHeightPx != null) {
                                sp.setSpan(
                                    android.text.style.LineHeightSpan.Standard(lineHeightPx),
                                    0,
                                    plainText.length,
                                    Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
                                )
                            }
                            if (indentPx != null && indentPx != 0) {
                                sp.setSpan(
                                    LeadingMarginSpan.Standard(indentPx, 0),
                                    0,
                                    plainText.length,
                                    Spanned.SPAN_EXCLUSIVE_EXCLUSIVE,
                                )
                            }
                            SpannedString(sp)
                        } else {
                            SpannedString(plainText)
                        }
                    }
                val fragPolicy =
                    node.fragmentation?.let { f ->
                        TW.ParagraphFragmentation(
                            avoidInside = f.avoidInside ?: false,
                            orphans = f.orphans ?: 2,
                            widows = f.widows ?: 2,
                        )
                    } ?: TW.ParagraphFragmentation()
                TW.Float(
                    source = spanned,
                    nativePaint = paint,
                    modifier = modifier,
                    count = count,
                    columnWidth = colWidth,
                    columnGap = columnGap,
                    fragmentation = fragPolicy,
                ) {
                    floatChildren.forEach { child ->
                        var extra: Modifier = Modifier
                        for (cls in child.classes) {
                            when (cls) {
                                "float-left" -> extra = extra.floatLeft()
                                "float-right" -> extra = extra.floatRight()
                                "float-start" -> extra = extra.floatStart()
                                "float-end" -> extra = extra.floatEnd()
                                "float-none" -> extra = extra.floatNone()
                                "clear-left" -> extra = extra.clearLeft()
                                "clear-right" -> extra = extra.clearRight()
                                "clear-both" -> extra = extra.clearBoth()
                                "clear-start" -> extra = extra.clearStart()
                                "clear-end" -> extra = extra.clearEnd()
                                "clear-none" -> extra = extra.clearNone()
                            }
                        }
                        RenderElement(child, theme, extraModifier = extra)
                    }
                }
            } else {
                TW.Columns(
                    text = AnnotatedString(plainText),
                    modifier = modifier,
                    textStyle = pStyle,
                    count = count,
                    columnWidth = colWidth,
                    columnGap = columnGap ?: 16.dp,
                    whitespace = ws,
                )
            }
        } else if (node.kind == "svg") {
            var fillColor: ColorValue? = null
            var strokeColor: ColorValue? = null
            var strokeWidth = 1f
            var isEvenOdd = false
            for (cls in node.classes) {
                when {
                    cls == "[fill-rule:evenodd]" -> isEvenOdd = true
                    cls == "[fill-rule:nonzero]" -> isEvenOdd = false
                    cls == "fill-none" -> fillColor = null
                    cls == "stroke-none" -> strokeColor = null
                    cls.startsWith("fill-") -> {
                        fillColor =
                            parseColorToken(
                                cls.removePrefix("fill-"),
                                "fill",
                                theme,
                                textStyle.color,
                            )
                    }
                    cls.startsWith("stroke-") -> {
                        val arg = cls.removePrefix("stroke-")
                        val w = parseLineWidth(arg, theme, "--default-stroke-width")
                        if (w != null) strokeWidth = w
                        else strokeColor = parseColorToken(arg, "stroke", theme, textStyle.color)
                    }
                }
            }
            val shape = visualParityShape(node.shape ?: "rect")
            var svgMod = modifier
            fillColor?.let { fc ->
                svgMod =
                    when (fc) {
                        is ColorValue.Direct ->
                            svgMod.fill(fc.color, shape = shape, evenOdd = isEvenOdd)
                        is ColorValue.Theme ->
                            svgMod.fill(fc.token, shape = shape, evenOdd = isEvenOdd)
                    }
            }
            strokeColor?.let { sc ->
                svgMod =
                    when (sc) {
                        is ColorValue.Direct ->
                            svgMod.stroke(sc.color, width = strokeWidth, shape = shape)
                        is ColorValue.Theme ->
                            svgMod.stroke(sc.token, width = strokeWidth, shape = shape)
                    }
            }
            Box(modifier = svgMod)
        } else if (node.kind == "img") {
            var contentScale: ContentScale = TW.ObjectFit.Fill
            var alignment: Alignment = TW.ObjectPosition.Center
            for (cls in node.classes) {
                when (cls) {
                    "object-contain" -> contentScale = TW.ObjectFit.Contain
                    "object-cover" -> contentScale = TW.ObjectFit.Cover
                    "object-fill" -> contentScale = TW.ObjectFit.Fill
                    "object-none" -> contentScale = TW.ObjectFit.None
                    "object-scale-down" -> contentScale = TW.ObjectFit.ScaleDown
                    "object-center" -> alignment = TW.ObjectPosition.Center
                    "object-top" -> alignment = TW.ObjectPosition.Top
                    "object-bottom" -> alignment = TW.ObjectPosition.Bottom
                    "object-left" -> alignment = TW.ObjectPosition.Left
                    "object-right" -> alignment = TW.ObjectPosition.Right
                    "object-top-left",
                    "object-left-top" -> alignment = TW.ObjectPosition.TopLeft
                    "object-top-right",
                    "object-right-top" -> alignment = TW.ObjectPosition.TopRight
                    "object-bottom-left",
                    "object-left-bottom" -> alignment = TW.ObjectPosition.BottomLeft
                    "object-bottom-right",
                    "object-right-bottom" -> alignment = TW.ObjectPosition.BottomRight
                }
            }
            val imageName = node.image ?: "quadrant-2x1"
            val bitmap = remember(imageName) { makeTestImageBitmap(imageName) }
            TW.Image(
                bitmap = bitmap,
                contentDescription = null,
                contentScale = contentScale,
                alignment = alignment,
                modifier = modifier,
            )
        } else if (node.kind == "ol" || node.kind == "ul") {
            var listTextStyle = textStyle
            for (cls in node.classes) {
                when {
                    cls == "text-xs" -> listTextStyle = listTextStyle.text(TW.TextSize.Xs)
                    cls == "text-sm" -> listTextStyle = listTextStyle.text(TW.TextSize.Sm)
                    cls == "text-base" -> listTextStyle = listTextStyle.text(TW.TextSize.Base)
                    cls == "text-lg" -> listTextStyle = listTextStyle.text(TW.TextSize.Lg)
                    cls == "text-xl" -> listTextStyle = listTextStyle.text(TW.TextSize.Xl)
                    cls == "text-2xl" -> listTextStyle = listTextStyle.text(TW.TextSize.Xxl)
                    cls == "font-sans" ->
                        listTextStyle = listTextStyle.copy(fontFamily = vpSansFamily)
                    cls == "font-serif" ->
                        listTextStyle = listTextStyle.copy(fontFamily = vpSerifFamily)
                    cls == "font-mono" ->
                        listTextStyle = listTextStyle.copy(fontFamily = vpMonoFamily)
                    cls == "font-light" -> listTextStyle = listTextStyle.font(TW.Weight.Light)
                    cls == "font-medium" -> listTextStyle = listTextStyle.font(TW.Weight.Medium)
                    cls == "font-semibold" -> listTextStyle = listTextStyle.font(TW.Weight.Semibold)
                    cls == "font-bold" -> listTextStyle = listTextStyle.font(TW.Weight.Bold)
                    cls == "italic" -> listTextStyle = listTextStyle.italicText()
                    cls == "not-italic" -> listTextStyle = listTextStyle.notItalic()
                    cls == "leading-none" -> listTextStyle = listTextStyle.leading(TW.Leading.None)
                    cls == "leading-tight" ->
                        listTextStyle = listTextStyle.leading(TW.Leading.Tight)
                    cls == "leading-snug" -> listTextStyle = listTextStyle.leading(TW.Leading.Snug)
                    cls == "leading-normal" ->
                        listTextStyle = listTextStyle.leading(TW.Leading.Normal)
                    cls == "leading-relaxed" ->
                        listTextStyle = listTextStyle.leading(TW.Leading.Relaxed)
                    cls == "leading-loose" ->
                        listTextStyle = listTextStyle.leading(TW.Leading.Loose)
                    cls.startsWith("leading-") ->
                        cls.removePrefix("leading-").toDoubleOrNull()?.let {
                            listTextStyle = listTextStyle.leading(it)
                        }
                }
            }
            val isInside = "list-inside" in node.classes
            val isDecimal =
                "list-decimal" in node.classes ||
                    (node.kind == "ol" &&
                        "list-disc" !in node.classes &&
                        "list-circle" !in node.classes &&
                        "list-square" !in node.classes &&
                        "list-none" !in node.classes)
            val bulletMarker =
                when {
                    "list-none" in node.classes -> TW.listNone()
                    "list-circle" in node.classes -> TW.listCircle()
                    "list-square" in node.classes -> TW.listSquare()
                    else -> TW.listDisc()
                }
            val allPlainItems = elemChildren.all { li ->
                li.elementChildren().none { it.kind != "span" }
            }
            if (!isDecimal && !isInside && allPlainItems) {
                val bulletText = buildAnnotatedString {
                    withBulletList(indentation = 0.sp, bullet = bulletMarker) {
                        elemChildren.forEach { li ->
                            withBulletListItem { append(extractPlainText(li.children)) }
                        }
                    }
                }
                BasicText(text = bulletText, style = listTextStyle, modifier = modifier)
            } else {
                Column(modifier = modifier) {
                    elemChildren.forEachIndexed { idx, li ->
                        val liElemChildren = li.elementChildren().filter { it.kind != "span" }
                        if (isInside && liElemChildren.isEmpty()) {
                            val insideMarker =
                                when {
                                    "list-none" in node.classes -> null
                                    isDecimal -> AnnotatedString("${idx + 1}.\u00A0")
                                    "list-circle" in node.classes -> AnnotatedString("◦\u00A0")
                                    "list-square" in node.classes -> AnnotatedString("▪\u00A0")
                                    else -> AnnotatedString("•\u00A0")
                                }
                            BasicText(
                                text =
                                    AnnotatedString(extractPlainText(li.children))
                                        .listInside(insideMarker),
                                style = listTextStyle,
                            )
                        } else {
                            val marker =
                                when {
                                    "list-none" in node.classes -> null
                                    isDecimal -> TW.listDecimal(idx + 1, listTextStyle)
                                    else -> TW.listMarker(AnnotatedString("•\u00A0"), listTextStyle)
                                }
                            if (liElemChildren.isNotEmpty()) {
                                Box(modifier = Modifier.listOutside(marker)) {
                                    if (liElemChildren.size == 1) {
                                        RenderElement(liElemChildren[0], theme)
                                    } else {
                                        Column {
                                            liElemChildren.forEach { RenderElement(it, theme) }
                                        }
                                    }
                                }
                            } else {
                                BasicText(
                                    text = extractPlainText(li.children),
                                    style = listTextStyle,
                                    modifier = Modifier.listOutside(marker),
                                )
                            }
                        }
                    }
                }
            }
        } else if (
            node.kind == "text" ||
                node.kind == "span" ||
                ((node.kind == "td" || node.kind == "th") &&
                    elemChildren.all { it.kind == "span" } &&
                    node.children.isNotEmpty())
        ) {
            var style = textStyle
            var isTruncate = false
            var lineClamp: Int? = null
            var textShadowLayers: List<TW.TextShadow>? = null
            var hasWMin = false
            var overflowWrap = TW.OverflowWrap.Normal
            for (cls in node.classes) {
                when {
                    cls == "w-min" -> hasWMin = true
                    cls == "wrap-normal" -> overflowWrap = TW.OverflowWrap.Normal
                    cls == "wrap-anywhere" -> overflowWrap = TW.OverflowWrap.Anywhere
                    cls == "wrap-break-word" -> overflowWrap = TW.OverflowWrap.BreakWord
                    cls == "text-xs" -> style = style.text(TW.TextSize.Xs)
                    cls == "text-sm" -> style = style.text(TW.TextSize.Sm)
                    cls == "text-base" -> style = style.text(TW.TextSize.Base)
                    cls == "text-lg" -> style = style.text(TW.TextSize.Lg)
                    cls == "text-xl" -> style = style.text(TW.TextSize.Xl)
                    cls == "text-2xl" -> style = style.text(TW.TextSize.Xxl)
                    cls == "font-sans" -> style = style.copy(fontFamily = vpSansFamily)
                    cls == "font-serif" -> style = style.copy(fontFamily = vpSerifFamily)
                    cls == "font-mono" -> style = style.copy(fontFamily = vpMonoFamily)
                    cls == "font-light" -> style = style.font(TW.Weight.Light)
                    cls == "font-medium" -> style = style.font(TW.Weight.Medium)
                    cls == "font-semibold" -> style = style.font(TW.Weight.Semibold)
                    cls == "font-bold" -> style = style.font(TW.Weight.Bold)
                    cls == "italic" -> style = style.italicText()
                    cls == "not-italic" -> style = style.notItalic()
                    cls == "leading-none" -> style = style.leading(TW.Leading.None)
                    cls == "leading-tight" -> style = style.leading(TW.Leading.Tight)
                    cls == "leading-snug" -> style = style.leading(TW.Leading.Snug)
                    cls == "leading-normal" -> style = style.leading(TW.Leading.Normal)
                    cls == "leading-relaxed" -> style = style.leading(TW.Leading.Relaxed)
                    cls == "leading-loose" -> style = style.leading(TW.Leading.Loose)
                    cls == "underline" -> style = style.underlineText()
                    cls == "line-through" -> style = style.lineThrough()
                    cls == "text-left" -> style = style.textLeft()
                    cls == "text-center" -> style = style.textCenter()
                    cls == "text-right" -> style = style.textRight()
                    cls == "text-start" -> style = style.textStart()
                    cls == "text-end" -> style = style.textEnd()
                    cls == "tabular-nums" -> style = style.tabularNums()
                    cls == "slashed-zero" -> style = style.slashedZero()
                    cls == "oldstyle-nums" -> style = style.oldstyleNums()
                    cls == "diagonal-fractions" -> style = style.diagonalFractions()
                    cls == "font-stretch-condensed" ->
                        resolveSystemStretchFontFamily(TW.FontStretch.Condensed)?.let {
                            style = style.copy(fontFamily = it)
                        }
                    cls == "font-stretch-normal" ->
                        resolveSystemStretchFontFamily(TW.FontStretch.Normal)?.let {
                            style = style.copy(fontFamily = it)
                        }
                    cls == "font-stretch-expanded" ->
                        resolveSystemStretchFontFamily(TW.FontStretch.Expanded)?.let {
                            style = style.copy(fontFamily = it)
                        }
                    cls.startsWith("leading-") ->
                        cls.removePrefix("leading-").toDoubleOrNull()?.let {
                            style = style.leading(it)
                        }
                    cls == "truncate" -> isTruncate = true
                    cls.startsWith("line-clamp-") ->
                        lineClamp = cls.removePrefix("line-clamp-").toIntOrNull()?.takeIf { it > 0 }
                    cls == "text-shadow-none" -> {
                        style = style.textShadowNone()
                        textShadowLayers = null
                    }
                    cls == "text-shadow-2xs" -> {
                        style =
                            style.textShadow(
                                Color.Black.copy(alpha = 0.15f),
                                blur = 0,
                                x = 0,
                                y = 1,
                            )
                        textShadowLayers = null
                    }
                    cls == "text-shadow-xs" -> {
                        style =
                            style.textShadow(Color.Black.copy(alpha = 0.2f), blur = 1, x = 0, y = 1)
                        textShadowLayers = null
                    }
                    cls == "text-shadow-sm" ->
                        textShadowLayers =
                            listOf(
                                TW.TextShadow(
                                    Color.Black.copy(alpha = 0.075f),
                                    blur = 0,
                                    x = 0,
                                    y = 1,
                                ),
                                TW.TextShadow(
                                    Color.Black.copy(alpha = 0.075f),
                                    blur = 1,
                                    x = 0,
                                    y = 1,
                                ),
                                TW.TextShadow(
                                    Color.Black.copy(alpha = 0.075f),
                                    blur = 2,
                                    x = 0,
                                    y = 2,
                                ),
                            )
                    cls == "text-shadow-md" ->
                        textShadowLayers =
                            listOf(
                                TW.TextShadow(
                                    Color.Black.copy(alpha = 0.1f),
                                    blur = 1,
                                    x = 0,
                                    y = 1,
                                ),
                                TW.TextShadow(
                                    Color.Black.copy(alpha = 0.1f),
                                    blur = 2,
                                    x = 0,
                                    y = 2,
                                ),
                                TW.TextShadow(
                                    Color.Black.copy(alpha = 0.1f),
                                    blur = 4,
                                    x = 0,
                                    y = 4,
                                ),
                            )
                    cls == "text-shadow-lg" ->
                        textShadowLayers =
                            listOf(
                                TW.TextShadow(
                                    Color.Black.copy(alpha = 0.1f),
                                    blur = 2,
                                    x = 0,
                                    y = 1,
                                ),
                                TW.TextShadow(
                                    Color.Black.copy(alpha = 0.1f),
                                    blur = 2,
                                    x = 0,
                                    y = 3,
                                ),
                                TW.TextShadow(
                                    Color.Black.copy(alpha = 0.1f),
                                    blur = 8,
                                    x = 0,
                                    y = 4,
                                ),
                            )
                }
            }
            val caseTransform =
                when {
                    "uppercase" in node.classes -> TextCaseTransform.Uppercase
                    "lowercase" in node.classes -> TextCaseTransform.Lowercase
                    "capitalize" in node.classes -> TextCaseTransform.Capitalize
                    else -> TextCaseTransform.None
                }
            val textContent = applyTextCase(extractPlainText(node.children), caseTransform)
            if (hasBgClipText && gradSpec.kind != null) {
                style = style.bgClipText(buildTextGradientBrush(gradSpec))
            }
            val hasSpanChildren = elemChildren.any { it.kind == "span" }
            val maxLines = if (isTruncate) 1 else lineClamp ?: Int.MAX_VALUE
            val softWrap = !isTruncate
            val overflow =
                if (isTruncate || lineClamp != null) TextOverflow.Ellipsis else TextOverflow.Clip
            val layers = textShadowLayers
            if (hasSpanChildren) {
                val annotated =
                    buildInlineAnnotatedString(node.children, theme, caseTransform, style.color)
                BasicText(
                    text = annotated,
                    modifier = modifier,
                    style = style,
                    softWrap = softWrap,
                    overflow = overflow,
                    maxLines = maxLines,
                )
            } else if (layers != null || hasWMin) {
                var layoutResult by
                    remember(textContent, style) { mutableStateOf<TextLayoutResult?>(null) }
                val sizedModifier =
                    if (hasWMin) modifier.wMin(layoutResult, overflowWrap = overflowWrap)
                    else modifier
                if (layers != null) {
                    val prepared =
                        TW.textShadow(
                            text = AnnotatedString(textContent),
                            modifier = sizedModifier,
                            layout = { layoutResult },
                            style = style,
                            layers = layers,
                        )
                    BasicText(
                        text = prepared.text,
                        modifier = prepared.modifier,
                        style = prepared.style,
                        softWrap = softWrap,
                        overflow = overflow,
                        maxLines = maxLines,
                        onTextLayout = { layoutResult = it },
                    )
                } else {
                    BasicText(
                        text = textContent,
                        modifier = sizedModifier,
                        style = style,
                        softWrap = softWrap,
                        overflow = overflow,
                        maxLines = maxLines,
                        onTextLayout = { layoutResult = it },
                    )
                }
            } else {
                BasicText(
                    text = textContent,
                    modifier = modifier,
                    style = style,
                    softWrap = softWrap,
                    overflow = overflow,
                    maxLines = maxLines,
                )
            }
        } else if (node.classes.any { it.endsWith(":flex") }) {
            val variantCls = node.classes.first { it.endsWith(":flex") }
            var asyncMatched by
                remember(variantCls, siblingIndex, siblingCount) { mutableStateOf(false) }
            var syncMatched = false
            val probedModifier =
                modifier.applyVariantProbe(
                    variantCls,
                    siblingIndex,
                    siblingCount,
                    theme,
                    onSyncMatch = { syncMatched = true },
                    onAsyncMatch = { if (!asyncMatched) asyncMatched = true },
                )
            val matched = syncMatched || asyncMatched
            Layout(
                content = {
                    elemChildren.forEachIndexed { idx, child ->
                        RenderElement(
                            child,
                            theme,
                            parentPerspective = ownPerspective,
                            siblingIndex = idx,
                            siblingCount = elemChildren.size,
                        )
                    }
                },
                modifier = probedModifier,
                measurePolicy =
                    TW.flexLayout(
                        direction = if (matched) TW.FlexDirection.Row else TW.FlexDirection.Column,
                        wrap = TW.FlexWrap.NoWrap,
                    ),
            )
        } else if (elemChildren.isEmpty()) {
            Box(modifier = modifier)
        } else if (elemChildren.any { "fixed" in it.classes }) {
            val fixedChildren = elemChildren.filter { "fixed" in it.classes }
            val flowChildren = elemChildren.filterNot { "fixed" in it.classes }
            Box(modifier = modifier, contentAlignment = boxAlignment) {
                if (flowChildren.any { "absolute" in it.classes }) {
                    Layout(
                        content = {
                            flowChildren.forEachIndexed { idx, child ->
                                RenderElement(
                                    child,
                                    theme,
                                    divide =
                                        childDivide?.let { Triple(it, idx, flowChildren.size) },
                                    space = childSpace?.let { Triple(it, idx, flowChildren.size) },
                                    parentPerspective = ownPerspective,
                                    siblingIndex = idx,
                                    siblingCount = flowChildren.size,
                                )
                            }
                        },
                        measurePolicy = TW.flexLayout(direction = TW.FlexDirection.Column),
                    )
                } else if (flowChildren.size == 1) {
                    RenderElement(
                        flowChildren[0],
                        theme,
                        divide = childDivide?.let { Triple(it, 0, 1) },
                        space = childSpace?.let { Triple(it, 0, 1) },
                        parentPerspective = ownPerspective,
                    )
                } else if (flowChildren.size > 1) {
                    Column {
                        flowChildren.forEachIndexed { idx, child ->
                            RenderElement(
                                child,
                                theme,
                                divide = childDivide?.let { Triple(it, idx, flowChildren.size) },
                                space = childSpace?.let { Triple(it, idx, flowChildren.size) },
                                parentPerspective = ownPerspective,
                            )
                        }
                    }
                }
                fixedChildren.forEach { fixedChild ->
                    var fPos = PositionSpec()
                    for (fCls in fixedChild.classes) {
                        tryParseInset(fCls, fPos, theme)?.let { fPos = it }
                    }
                    RenderElement(
                        fixedChild,
                        theme,
                        extraModifier =
                            Modifier.fixed(
                                this,
                                top = fPos.top,
                                right = fPos.right,
                                bottom = fPos.bottom,
                                left = fPos.left,
                                start = fPos.start,
                                end = fPos.end,
                            ),
                        parentPerspective = ownPerspective,
                    )
                }
            }
        } else if (elemChildren.any { "absolute" in it.classes }) {
            Layout(
                content = {
                    elemChildren.forEachIndexed { idx, child ->
                        RenderElement(
                            child,
                            theme,
                            divide = childDivide?.let { Triple(it, idx, elemChildren.size) },
                            space = childSpace?.let { Triple(it, idx, elemChildren.size) },
                            parentPerspective = ownPerspective,
                            siblingIndex = idx,
                            siblingCount = elemChildren.size,
                        )
                    }
                },
                modifier = modifier,
                measurePolicy = TW.flexLayout(direction = TW.FlexDirection.Column),
            )
        } else if (elemChildren.size == 1) {
            Box(modifier = modifier, contentAlignment = boxAlignment) {
                RenderElement(
                    elemChildren[0],
                    theme,
                    divide = childDivide?.let { Triple(it, 0, 1) },
                    space = childSpace?.let { Triple(it, 0, 1) },
                    parentPerspective = ownPerspective,
                )
            }
        } else {
            Column(modifier = modifier) {
                elemChildren.forEachIndexed { idx, child ->
                    RenderElement(
                        child,
                        theme,
                        divide = childDivide?.let { Triple(it, idx, elemChildren.size) },
                        space = childSpace?.let { Triple(it, idx, elemChildren.size) },
                        parentPerspective = ownPerspective,
                    )
                }
            }
        }
    }
}

private fun resolveSystemStretchFontFamily(
    stretch: TW.FontStretch,
): androidx.compose.ui.text.font.FontFamily? {
    val fonts = android.graphics.fonts.SystemFonts.getAvailableFonts()
    val roboto =
        fonts.firstOrNull { font ->
            val name = font.file?.name?.lowercase().orEmpty()
            (name.contains("roboto") || name.contains("sans")) &&
                font.style.slant == android.graphics.fonts.FontStyle.FONT_SLANT_UPRIGHT &&
                font.style.weight == android.graphics.fonts.FontStyle.FONT_WEIGHT_NORMAL
        }
            ?: fonts.firstOrNull { font ->
                font.style.slant == android.graphics.fonts.FontStyle.FONT_SLANT_UPRIGHT
            }
            ?: return null
    val nativeFamily = android.graphics.fonts.FontFamily.Builder(roboto).build()
    return TW.fontStretch(nativeFamily, stretch)
}

private fun visualParityShape(kind: String): Shape =
    object : Shape {
        override fun createOutline(
            size: Size,
            layoutDirection: LayoutDirection,
            density: Density,
        ): Outline {
            val path = Path()
            when (kind) {
                "circle" -> {
                    val r = minOf(size.width, size.height) / 2f - 8f * density.density
                    val cx = size.width / 2f
                    val cy = size.height / 2f
                    path.addOval(Rect(cx - r, cy - r, cx + r, cy + r))
                }
                "even-odd-rings" -> {
                    val outer = 8f * density.density
                    val inner = 20f * density.density
                    path.addRect(Rect(outer, outer, size.width - outer, size.height - outer))
                    path.addRect(Rect(inner, inner, size.width - inner, size.height - inner))
                }
                else -> {
                    val inset = 8f * density.density
                    path.addRect(Rect(inset, inset, size.width - inset, size.height - inset))
                }
            }
            return Outline.Generic(path)
        }
    }

private fun isImageObjectClass(cls: String): Boolean =
    cls in
        setOf(
            "object-contain",
            "object-cover",
            "object-fill",
            "object-none",
            "object-scale-down",
            "object-center",
            "object-top",
            "object-bottom",
            "object-left",
            "object-right",
            "object-top-left",
            "object-top-right",
            "object-bottom-left",
            "object-bottom-right",
            "object-left-top",
            "object-right-top",
            "object-left-bottom",
            "object-right-bottom",
        )

private fun buildTextGradientBrush(spec: GradientSpec): Brush {
    val rawStops = checkedStops(buildGradientStopsKt(spec))
    return when (val gk = spec.kind) {
        is GradientKind.Linear -> {
            val angle = (gk.degrees % 360.0) * kotlin.math.PI / 180.0
            val lower = minOf(0f, rawStops.first().first)
            val upper = maxOf(1f, rawStops.last().first)
            val span = upper.toDouble() - lower
            val normalized =
                rawStops
                    .map { ((it.first.toDouble() - lower) / span).toFloat() to it.second }
                    .toTypedArray()
            val stops = gradientStops(normalized, spec.interpolation)
            object : ShaderBrush() {
                override fun createShader(size: Size): android.graphics.Shader {
                    val length =
                        kotlin.math.abs(size.width * kotlin.math.sin(angle)) +
                            kotlin.math.abs(size.height * kotlin.math.cos(angle))
                    val dx = (kotlin.math.sin(angle) * length / 2.0).toFloat()
                    val dy = (-kotlin.math.cos(angle) * length / 2.0).toFloat()
                    val px = size.width / 2f
                    val py = size.height / 2f
                    val s = 2f * lower - 1f
                    val e = 2f * upper - 1f
                    return LinearGradientShader(
                        from = androidx.compose.ui.geometry.Offset(px + dx * s, py + dy * s),
                        to = androidx.compose.ui.geometry.Offset(px + dx * e, py + dy * e),
                        colors = stops.map { it.second },
                        colorStops = stops.map { it.first },
                    )
                }
            }
        }
        is GradientKind.Radial -> {
            val stops = gradientStops(rawStops, spec.interpolation, clipToUnit = true)
            object : ShaderBrush() {
                override fun createShader(size: Size): android.graphics.Shader {
                    val pivot =
                        androidx.compose.ui.geometry.Offset(
                            size.width * gk.center.x,
                            size.height * gk.center.y,
                        )
                    val x = maxOf(kotlin.math.abs(pivot.x), kotlin.math.abs(size.width - pivot.x))
                    val y = maxOf(kotlin.math.abs(pivot.y), kotlin.math.abs(size.height - pivot.y))
                    val r = kotlin.math.hypot(x, y).coerceAtLeast(0.0001f)
                    return RadialGradientShader(
                        center = pivot,
                        radius = r,
                        colors = stops.map { it.second },
                        colorStops = stops.map { it.first },
                    )
                }
            }
        }
        is GradientKind.Conic -> {
            val stops = gradientStops(rawStops, spec.interpolation, clipToUnit = true)
            object : ShaderBrush() {
                override fun createShader(size: Size): android.graphics.Shader {
                    val pivot =
                        androidx.compose.ui.geometry.Offset(
                            size.width * gk.center.x,
                            size.height * gk.center.y,
                        )
                    return SweepGradientShader(
                        center = pivot,
                        colors = stops.map { it.second },
                        colorStops = stops.map { it.first },
                    )
                }
            }
        }
        null -> error("bg-clip-text without gradient kind")
    }
}

private val quadrantTestImageBitmap: ImageBitmap by lazy {
    val width = 192
    val height = 96
    val pixels = IntArray(width * height)
    for (y in 0 until height) {
        val row = y * width
        for (x in 0 until width) {
            pixels[row + x] =
                if (y < 48) {
                    if (x < 96) 0xFF4F46E5.toInt() else 0xFFF43F5E.toInt()
                } else {
                    if (x < 96) 0xFF10B981.toInt() else 0xFFF59E0B.toInt()
                }
        }
    }
    Bitmap.createBitmap(pixels, width, height, Bitmap.Config.ARGB_8888).asImageBitmap()
}

private fun makeTestImageBitmap(name: String): ImageBitmap {
    require(name == "quadrant-2x1") { "Unsupported test image: $name" }
    return quadrantTestImageBitmap
}

@Composable
private fun tryParseInset(
    cls: String,
    spec: PositionSpec,
    theme: Map<String, String>,
): PositionSpec? {
    val neg = cls.startsWith("-")
    val body = if (neg) cls.substring(1) else cls
    if (
        body == "inset-ring" ||
            body.startsWith("inset-ring-") ||
            body == "inset-shadow" ||
            body.startsWith("inset-shadow-")
    ) {
        return null
    }
    val prefixes =
        listOf(
            "inset-bs-",
            "inset-be-",
            "inset-x-",
            "inset-y-",
            "inset-s-",
            "inset-e-",
            "inset-",
            "top-",
            "right-",
            "bottom-",
            "left-",
            "start-",
            "end-",
        )
    for (prefix in prefixes) {
        if (body.startsWith(prefix)) {
            val arg = body.removePrefix(prefix)
            if (arg == "auto") return spec
            val units = (if (neg) -1.0 else 1.0) * resolveDp(parseUtilityLength(arg, theme)) / 4.0
            return when (prefix) {
                "inset-" -> spec.copy(top = units, right = units, bottom = units, left = units)
                "inset-x-" -> spec.copy(start = units, end = units)
                "inset-y-" -> spec.copy(top = units, bottom = units)
                "inset-s-",
                "start-" -> spec.copy(start = units)
                "inset-e-",
                "end-" -> spec.copy(end = units)
                "inset-bs-",
                "top-" -> spec.copy(top = units)
                "inset-be-",
                "bottom-" -> spec.copy(bottom = units)
                "right-" -> spec.copy(right = units)
                "left-" -> spec.copy(left = units)
                else -> spec
            }
        }
    }
    return null
}

private fun applyGridPlacement(
    cls: String,
    spec: GridItemSpec,
    theme: Map<String, String>,
): GridItemSpec {
    val neg = cls.startsWith("-")
    val body = if (neg) cls.substring(1) else cls
    return when {
        body == "col-auto" ->
            spec.copy(
                column = theme["--grid-column-auto"]?.trim()?.toIntOrNull() ?: 0,
                columnEnd = 0,
                columnSpan = null,
            )
        body == "row-auto" ->
            spec.copy(
                row = theme["--grid-row-auto"]?.trim()?.toIntOrNull() ?: 0,
                rowEnd = 0,
                rowSpan = null,
            )
        body == "col-span-full" -> spec.copy(column = 1, columnEnd = -1)
        body == "row-span-full" -> spec.copy(row = 1, rowEnd = -1)
        body.startsWith("col-span-") ->
            body.removePrefix("col-span-").toIntOrNull()?.let { spec.copy(columnSpan = it) } ?: spec
        body.startsWith("row-span-") ->
            body.removePrefix("row-span-").toIntOrNull()?.let { spec.copy(rowSpan = it) } ?: spec
        body.startsWith("col-start-") -> {
            val raw = body.removePrefix("col-start-")
            if (raw == "auto")
                spec.copy(column = theme["--grid-column-start-auto"]?.trim()?.toIntOrNull() ?: 0)
            else raw.toIntOrNull()?.let { spec.copy(column = if (neg) -it else it) } ?: spec
        }
        body.startsWith("col-end-") -> {
            val raw = body.removePrefix("col-end-")
            if (raw == "auto")
                spec.copy(columnEnd = theme["--grid-column-end-auto"]?.trim()?.toIntOrNull() ?: 0)
            else raw.toIntOrNull()?.let { spec.copy(columnEnd = if (neg) -it else it) } ?: spec
        }
        body.startsWith("row-start-") -> {
            val raw = body.removePrefix("row-start-")
            if (raw == "auto")
                spec.copy(row = theme["--grid-row-start-auto"]?.trim()?.toIntOrNull() ?: 0)
            else raw.toIntOrNull()?.let { spec.copy(row = if (neg) -it else it) } ?: spec
        }
        body.startsWith("row-end-") -> {
            val raw = body.removePrefix("row-end-")
            if (raw == "auto")
                spec.copy(rowEnd = theme["--grid-row-end-auto"]?.trim()?.toIntOrNull() ?: 0)
            else raw.toIntOrNull()?.let { spec.copy(rowEnd = if (neg) -it else it) } ?: spec
        }
        body.startsWith("col-") ->
            body.removePrefix("col-").toIntOrNull()?.let {
                spec.copy(column = if (neg) -it else it)
            } ?: spec
        body.startsWith("row-") ->
            body.removePrefix("row-").toIntOrNull()?.let { spec.copy(row = if (neg) -it else it) }
                ?: spec
        else -> spec
    }
}

@Composable
private fun applyMarginClass(
    modifier: Modifier,
    cls: String,
    theme: Map<String, String>,
): Modifier {
    val negative = cls.startsWith("-")
    val body = if (negative) cls.substring(1) else cls
    if (!negative) {
        when (body) {
            "m-auto" ->
                return modifier.autoMargins(
                    setOf(TW.Edge.Top, TW.Edge.Right, TW.Edge.Bottom, TW.Edge.Left),
                )
            "mx-auto" -> return modifier.autoMargins(setOf(TW.Edge.Start, TW.Edge.End))
            "my-auto" -> return modifier.autoMargins(setOf(TW.Edge.Top, TW.Edge.Bottom))
            "mt-auto",
            "mbs-auto" -> return modifier.autoMargins(setOf(TW.Edge.Top))
            "mb-auto",
            "mbe-auto" -> return modifier.autoMargins(setOf(TW.Edge.Bottom))
            "ml-auto" -> return modifier.autoMargins(setOf(TW.Edge.Left))
            "mr-auto" -> return modifier.autoMargins(setOf(TW.Edge.Right))
            "ms-auto" -> return modifier.autoMargins(setOf(TW.Edge.Start))
            "me-auto" -> return modifier.autoMargins(setOf(TW.Edge.End))
        }
    }
    return when {
        body.startsWith("mbs-") ->
            when (val v = parseUtilityLength(body.removePrefix("mbs-"), theme)) {
                is LengthValue.Scale -> modifier.mbs(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.mbs(v.token, negative = negative)
            }
        body.startsWith("mbe-") ->
            when (val v = parseUtilityLength(body.removePrefix("mbe-"), theme)) {
                is LengthValue.Scale -> modifier.mbe(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.mbe(v.token, negative = negative)
            }
        body.startsWith("mx-") ->
            when (val v = parseUtilityLength(body.removePrefix("mx-"), theme)) {
                is LengthValue.Scale -> modifier.mx(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.mx(v.token, negative = negative)
            }
        body.startsWith("my-") ->
            when (val v = parseUtilityLength(body.removePrefix("my-"), theme)) {
                is LengthValue.Scale -> modifier.my(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.my(v.token, negative = negative)
            }
        body.startsWith("mt-") ->
            when (val v = parseUtilityLength(body.removePrefix("mt-"), theme)) {
                is LengthValue.Scale -> modifier.mt(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.mt(v.token, negative = negative)
            }
        body.startsWith("mr-") ->
            when (val v = parseUtilityLength(body.removePrefix("mr-"), theme)) {
                is LengthValue.Scale -> modifier.mr(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.mr(v.token, negative = negative)
            }
        body.startsWith("mb-") ->
            when (val v = parseUtilityLength(body.removePrefix("mb-"), theme)) {
                is LengthValue.Scale -> modifier.mb(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.mb(v.token, negative = negative)
            }
        body.startsWith("ml-") ->
            when (val v = parseUtilityLength(body.removePrefix("ml-"), theme)) {
                is LengthValue.Scale -> modifier.ml(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.ml(v.token, negative = negative)
            }
        body.startsWith("ms-") ->
            when (val v = parseUtilityLength(body.removePrefix("ms-"), theme)) {
                is LengthValue.Scale -> modifier.ms(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.ms(v.token, negative = negative)
            }
        body.startsWith("me-") ->
            when (val v = parseUtilityLength(body.removePrefix("me-"), theme)) {
                is LengthValue.Scale -> modifier.me(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.me(v.token, negative = negative)
            }
        body.startsWith("m-") ->
            when (val v = parseUtilityLength(body.removePrefix("m-"), theme)) {
                is LengthValue.Scale -> modifier.m(if (negative) -v.units else v.units)
                is LengthValue.Theme -> modifier.m(v.token, negative = negative)
            }
        else -> error("Unsupported margin class in Compose renderer: $cls")
    }
}

@Composable
private fun applyInnerClass(
    modifier: Modifier,
    cls: String,
    nodeKind: String,
    theme: Map<String, String>,
    currentColor: Color = TW.Palette.black,
): Modifier {
    if (
        nodeKind == "flex" &&
            (cls == "flex-row" ||
                cls == "flex-col" ||
                cls == "flex-row-reverse" ||
                cls == "flex-col-reverse" ||
                cls == "flex-nowrap" ||
                cls == "flex-wrap" ||
                cls == "flex-wrap-reverse" ||
                cls.startsWith("gap-"))
    ) {
        return modifier
    }
    return when {
        cls == "rounded-tl" || cls.startsWith("rounded-tl-") ->
            modifier.roundedTL(
                parseRadius(
                    if (cls == "rounded-tl") "" else cls.removePrefix("rounded-tl-"),
                    theme,
                ),
            )
        cls == "rounded-tr" || cls.startsWith("rounded-tr-") ->
            modifier.roundedTR(
                parseRadius(
                    if (cls == "rounded-tr") "" else cls.removePrefix("rounded-tr-"),
                    theme,
                ),
            )
        cls == "rounded-br" || cls.startsWith("rounded-br-") ->
            modifier.roundedBR(
                parseRadius(
                    if (cls == "rounded-br") "" else cls.removePrefix("rounded-br-"),
                    theme,
                ),
            )
        cls == "rounded-bl" || cls.startsWith("rounded-bl-") ->
            modifier.roundedBL(
                parseRadius(
                    if (cls == "rounded-bl") "" else cls.removePrefix("rounded-bl-"),
                    theme,
                ),
            )
        cls == "rounded-ss" || cls.startsWith("rounded-ss-") ->
            modifier.roundedSS(
                parseRadius(
                    if (cls == "rounded-ss") "" else cls.removePrefix("rounded-ss-"),
                    theme,
                ),
            )
        cls == "rounded-se" || cls.startsWith("rounded-se-") ->
            modifier.roundedSE(
                parseRadius(
                    if (cls == "rounded-se") "" else cls.removePrefix("rounded-se-"),
                    theme,
                ),
            )
        cls == "rounded-ee" || cls.startsWith("rounded-ee-") ->
            modifier.roundedEE(
                parseRadius(
                    if (cls == "rounded-ee") "" else cls.removePrefix("rounded-ee-"),
                    theme,
                ),
            )
        cls == "rounded-es" || cls.startsWith("rounded-es-") ->
            modifier.roundedES(
                parseRadius(
                    if (cls == "rounded-es") "" else cls.removePrefix("rounded-es-"),
                    theme,
                ),
            )
        cls == "rounded-t" || cls.startsWith("rounded-t-") ->
            modifier.roundedT(
                parseRadius(if (cls == "rounded-t") "" else cls.removePrefix("rounded-t-"), theme),
            )
        cls == "rounded-r" || cls.startsWith("rounded-r-") ->
            modifier.roundedR(
                parseRadius(if (cls == "rounded-r") "" else cls.removePrefix("rounded-r-"), theme),
            )
        cls == "rounded-b" || cls.startsWith("rounded-b-") ->
            modifier.roundedB(
                parseRadius(if (cls == "rounded-b") "" else cls.removePrefix("rounded-b-"), theme),
            )
        cls == "rounded-l" || cls.startsWith("rounded-l-") ->
            modifier.roundedL(
                parseRadius(if (cls == "rounded-l") "" else cls.removePrefix("rounded-l-"), theme),
            )
        cls == "rounded-s" || cls.startsWith("rounded-s-") ->
            modifier.roundedS(
                parseRadius(if (cls == "rounded-s") "" else cls.removePrefix("rounded-s-"), theme),
            )
        cls == "rounded-e" || cls.startsWith("rounded-e-") ->
            modifier.roundedE(
                parseRadius(if (cls == "rounded-e") "" else cls.removePrefix("rounded-e-"), theme),
            )
        cls == "rounded" || cls.startsWith("rounded-") ->
            modifier.rounded(
                parseRadius(if (cls == "rounded") "" else cls.removePrefix("rounded-"), theme),
            )
        cls == "box-border" -> modifier.boxBorder()
        cls == "box-content" -> modifier.boxContent()
        cls.startsWith("aspect-") ->
            modifier.aspect(parseAspect(cls.removePrefix("aspect-"), theme))
        cls.startsWith("opacity-") -> {
            val pct =
                requireNotNull(cls.removePrefix("opacity-").toDoubleOrNull()) {
                    "Unsupported opacity: $cls"
                }
            modifier.opacityPercent(pct)
        }
        cls.startsWith("bg-") ->
            when (
                val cv =
                    parseColorToken(
                        cls.removePrefix("bg-"),
                        "background-color",
                        theme,
                        currentColor,
                    )
            ) {
                is ColorValue.Direct -> modifier.bg(cv.color)
                is ColorValue.Theme -> modifier.bg(cv.token)
            }
        cls.startsWith("pbs-") ->
            when (val v = parseUtilityLength(cls.removePrefix("pbs-"), theme)) {
                is LengthValue.Scale -> modifier.pbs(v.units)
                is LengthValue.Theme -> modifier.pbs(v.token)
            }
        cls.startsWith("pbe-") ->
            when (val v = parseUtilityLength(cls.removePrefix("pbe-"), theme)) {
                is LengthValue.Scale -> modifier.pbe(v.units)
                is LengthValue.Theme -> modifier.pbe(v.token)
            }
        cls.startsWith("px-") ->
            when (val v = parseUtilityLength(cls.removePrefix("px-"), theme)) {
                is LengthValue.Scale -> modifier.px(v.units)
                is LengthValue.Theme -> modifier.px(v.token)
            }
        cls.startsWith("py-") ->
            when (val v = parseUtilityLength(cls.removePrefix("py-"), theme)) {
                is LengthValue.Scale -> modifier.py(v.units)
                is LengthValue.Theme -> modifier.py(v.token)
            }
        cls.startsWith("pt-") ->
            when (val v = parseUtilityLength(cls.removePrefix("pt-"), theme)) {
                is LengthValue.Scale -> modifier.pt(v.units)
                is LengthValue.Theme -> modifier.pt(v.token)
            }
        cls.startsWith("pr-") ->
            when (val v = parseUtilityLength(cls.removePrefix("pr-"), theme)) {
                is LengthValue.Scale -> modifier.pr(v.units)
                is LengthValue.Theme -> modifier.pr(v.token)
            }
        cls.startsWith("pb-") ->
            when (val v = parseUtilityLength(cls.removePrefix("pb-"), theme)) {
                is LengthValue.Scale -> modifier.pb(v.units)
                is LengthValue.Theme -> modifier.pb(v.token)
            }
        cls.startsWith("pl-") ->
            when (val v = parseUtilityLength(cls.removePrefix("pl-"), theme)) {
                is LengthValue.Scale -> modifier.pl(v.units)
                is LengthValue.Theme -> modifier.pl(v.token)
            }
        cls.startsWith("ps-") ->
            when (val v = parseUtilityLength(cls.removePrefix("ps-"), theme)) {
                is LengthValue.Scale -> modifier.ps(v.units)
                is LengthValue.Theme -> modifier.ps(v.token)
            }
        cls.startsWith("pe-") ->
            when (val v = parseUtilityLength(cls.removePrefix("pe-"), theme)) {
                is LengthValue.Scale -> modifier.pe(v.units)
                is LengthValue.Theme -> modifier.pe(v.token)
            }
        cls.startsWith("p-") ->
            when (val v = parseUtilityLength(cls.removePrefix("p-"), theme)) {
                is LengthValue.Scale -> modifier.p(v.units)
                is LengthValue.Theme -> modifier.p(v.token)
            }
        cls.startsWith("min-inline-") -> {
            val arg = cls.removePrefix("min-inline-")
            when (val v = parseUtilityLength(arg, theme, listOf("container"))) {
                is LengthValue.Scale -> modifier.minInlineSize(v.units)
                is LengthValue.Theme -> modifier.minW(v.token)
            }
        }
        cls.startsWith("max-inline-") -> {
            val arg = cls.removePrefix("max-inline-")
            if (arg == "none") modifier.maxWNone()
            else
                when (val v = parseUtilityLength(arg, theme, listOf("container"))) {
                    is LengthValue.Scale -> modifier.maxInlineSize(v.units)
                    is LengthValue.Theme -> modifier.maxW(v.token)
                }
        }
        cls.startsWith("min-block-") -> {
            val arg = cls.removePrefix("min-block-")
            if (arg in viewportHeightTokens) modifier.minHScreen()
            else
                when (val v = parseUtilityLength(arg, theme)) {
                    is LengthValue.Scale -> modifier.minBlockSize(v.units)
                    is LengthValue.Theme -> modifier.minH(v.token)
                }
        }
        cls.startsWith("max-block-") -> {
            val arg = cls.removePrefix("max-block-")
            when {
                arg == "none" -> modifier.maxHNone()
                arg in viewportHeightTokens -> modifier.maxHScreen()
                else ->
                    when (val v = parseUtilityLength(arg, theme)) {
                        is LengthValue.Scale -> modifier.maxBlockSize(v.units)
                        is LengthValue.Theme -> modifier.maxH(v.token)
                    }
            }
        }
        cls.startsWith("min-w-") -> {
            val arg = cls.removePrefix("min-w-")
            when {
                parseViewportWidthFraction(arg) != null ->
                    modifier.minWViewport(parseViewportWidthFraction(arg)!!)
                else ->
                    when (val v = parseUtilityLength(arg, theme, listOf("container"))) {
                        is LengthValue.Scale -> modifier.minW(v.units)
                        is LengthValue.Theme -> modifier.minW(v.token)
                    }
            }
        }
        cls.startsWith("max-w-") -> {
            val arg = cls.removePrefix("max-w-")
            when {
                arg == "none" -> modifier.maxWNone()
                parseViewportWidthFraction(arg) != null ->
                    modifier.maxWViewport(parseViewportWidthFraction(arg)!!)
                else ->
                    when (val v = parseUtilityLength(arg, theme, listOf("container"))) {
                        is LengthValue.Scale -> modifier.maxW(v.units)
                        is LengthValue.Theme -> modifier.maxW(v.token)
                    }
            }
        }
        cls.startsWith("min-h-") -> {
            val arg = cls.removePrefix("min-h-")
            when {
                arg in viewportHeightTokens -> modifier.minHScreen()
                parseViewportHeightFraction(arg) != null ->
                    modifier.minHViewport(parseViewportHeightFraction(arg)!!)
                else ->
                    when (val v = parseUtilityLength(arg, theme)) {
                        is LengthValue.Scale -> modifier.minH(v.units)
                        is LengthValue.Theme -> modifier.minH(v.token)
                    }
            }
        }
        cls.startsWith("max-h-") -> {
            val arg = cls.removePrefix("max-h-")
            when {
                arg == "none" -> modifier.maxHNone()
                arg in viewportHeightTokens -> modifier.maxHScreen()
                parseViewportHeightFraction(arg) != null ->
                    modifier.maxHViewport(parseViewportHeightFraction(arg)!!)
                else ->
                    when (val v = parseUtilityLength(arg, theme)) {
                        is LengthValue.Scale -> modifier.maxH(v.units)
                        is LengthValue.Theme -> modifier.maxH(v.token)
                    }
            }
        }
        cls.startsWith("inline-") -> {
            val arg = cls.removePrefix("inline-")
            when {
                arg == "full" -> modifier.inlineFull()
                arg == "auto" -> modifier.wAuto()
                arg == "max" || arg == "fit" -> modifier.wMax()
                arg in viewportWidthTokens -> modifier.wScreen()
                parseFraction(arg) != null -> modifier.inlineFraction(parseFraction(arg)!!)
                else ->
                    when (val v = parseUtilityLength(arg, theme, listOf("width", "container"))) {
                        is LengthValue.Scale -> modifier.inlineSize(v.units)
                        is LengthValue.Theme -> modifier.w(v.token)
                    }
            }
        }
        cls.startsWith("block-") -> {
            val arg = cls.removePrefix("block-")
            when {
                arg == "full" -> modifier.blockFull()
                arg == "auto" -> modifier.hAuto()
                arg == "max" -> modifier.hMax()
                arg in viewportHeightTokens -> modifier.hScreen()
                parseFraction(arg) != null -> modifier.blockFraction(parseFraction(arg)!!)
                else ->
                    when (val v = parseUtilityLength(arg, theme, listOf("height"))) {
                        is LengthValue.Scale -> modifier.blockSize(v.units)
                        is LengthValue.Theme -> modifier.h(v.token)
                    }
            }
        }
        cls.startsWith("w-") -> {
            val arg = cls.removePrefix("w-")
            when {
                arg == "full" -> modifier.wFull()
                arg == "auto" -> modifier.wAuto()
                arg == "max" || arg == "fit" -> modifier.wMax()
                arg in viewportWidthTokens -> modifier.wScreen()
                parseViewportWidthFraction(arg) != null ->
                    modifier.wViewport(parseViewportWidthFraction(arg)!!)
                parseFraction(arg) != null -> modifier.wFraction(parseFraction(arg)!!)
                else ->
                    when (val v = parseUtilityLength(arg, theme, listOf("width", "container"))) {
                        is LengthValue.Scale -> modifier.w(v.units)
                        is LengthValue.Theme -> modifier.w(v.token)
                    }
            }
        }
        cls.startsWith("h-") -> {
            val arg = cls.removePrefix("h-")
            when {
                arg == "full" -> modifier.hFull()
                arg == "auto" -> modifier.hAuto()
                arg == "max" -> modifier.hMax()
                arg in viewportHeightTokens -> modifier.hScreen()
                parseViewportHeightFraction(arg) != null ->
                    modifier.hViewport(parseViewportHeightFraction(arg)!!)
                parseFraction(arg) != null -> modifier.hFraction(parseFraction(arg)!!)
                else ->
                    when (val v = parseUtilityLength(arg, theme, listOf("height"))) {
                        is LengthValue.Scale -> modifier.h(v.units)
                        is LengthValue.Theme -> modifier.h(v.token)
                    }
            }
        }
        cls.startsWith("size-") -> {
            val arg = cls.removePrefix("size-")
            when {
                arg == "full" -> modifier.wFull().hFull()
                arg == "auto" -> modifier.wAuto().hAuto()
                arg == "max" || arg == "fit" -> modifier.wMax().hMax()
                parseFraction(arg) != null -> {
                    val f = parseFraction(arg)!!
                    modifier.wFraction(f).hFraction(f)
                }
                else ->
                    when (val v = parseUtilityLength(arg, theme)) {
                        is LengthValue.Scale -> modifier.size(v.units)
                        is LengthValue.Theme -> modifier.size(v.token)
                    }
            }
        }
        else -> error("Unsupported Tailwind class in Compose renderer: $cls")
    }
}
