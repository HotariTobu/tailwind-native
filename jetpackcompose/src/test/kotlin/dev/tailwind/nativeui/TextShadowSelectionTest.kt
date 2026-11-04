package dev.tailwind.nativeui

import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.text.withLink
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.HardwareRenderer
import android.graphics.PixelFormat
import android.graphics.RenderNode
import android.media.ImageReader
import android.view.View
import android.view.ViewGroup
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.remember
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.InternalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.ViewRootForTest
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.text.selection.SelectionState
import androidx.compose.foundation.text.selection.rememberSelectionState
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.TextSelectionColors
@OptIn(androidx.compose.ui.ExperimentalComposeUiApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [31, 37])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class TextShadowSelectionTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()
    @OptIn(InternalComposeUiApi::class)
    private fun invalidateLayers(view: View) {
        (view as? ViewRootForTest)?.invalidateDescendants()
        if (view is ViewGroup) for (index in 0 until view.childCount) invalidateLayers(view.getChildAt(index))
        view.invalidate()
    }

    private fun captureHardware(): Bitmap {
        val view = compose.activity.window.decorView
        invalidateLayers(view)
        val node = RenderNode("TailwindNative.nativeTextShadow.hardware")
        node.setPosition(0, 0, view.width, view.height)
        val recording = node.beginRecording()
        assertTrue("the control must be recorded on a real hardware Canvas", recording.isHardwareAccelerated)
        try { view.draw(recording) } finally { node.endRecording() }
        val reader = ImageReader.newInstance(view.width, view.height, PixelFormat.RGBA_8888, 1)
        val renderer = HardwareRenderer()
        try {
            renderer.setSurface(reader.surface)
            renderer.setContentRoot(node)
            renderer.createRenderRequest().syncAndDraw()
            val image = requireNotNull(reader.acquireNextImage())
            try {
                val plane = image.planes[0]
                return Bitmap.createBitmap(plane.rowStride / plane.pixelStride, image.height, Bitmap.Config.ARGB_8888)
                    .also { it.copyPixelsFromBuffer(plane.buffer) }
            } finally { image.close() }
        } finally {
            renderer.setContentRoot(null)
            node.discardDisplayList()
            renderer.destroy()
            reader.close()
        }
    }


    @Test fun nativeSelectionBackgroundOccludesCurrentShadowsButChildScopedReorderingRestoresThem() {
        val reorder = mutableStateOf(false)
        lateinit var selection: SelectionState
        var layout: TextLayoutResult? = null
        val color = Color(0xff00ffff)
        compose.setContent {
            selection = rememberSelectionState()
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalTextSelectionColors provides TextSelectionColors(Color.Blue, color)) {
                SelectionContainer(selection) {
                    Column {
                        val base = Modifier.width(150.dp).height(65.dp).bg(Color.White)
                        val ordered = if (reorder.value) base.drawWithContent {
                            layout?.let { drawPath(it.getPathForRange(0, it.layoutInput.text.length), color) }
                            drawContent()
                        } else base
                        val prepared = TW.textShadow(AnnotatedString("HHH"), ordered, { layout },
                            TextStyle(color = Color.Black, fontSize = 40.sp),
                            listOf(TW.TextShadow(Color.Red, x = 3), TW.TextShadow(Color.Green, x = 5)))
                        CompositionLocalProvider(LocalTextSelectionColors provides TextSelectionColors(Color.Blue,
                            if (reorder.value) Color.Transparent else color)) {
                            BasicText(prepared.text, prepared.modifier.testTag("target"), prepared.style,
                                onTextLayout = { layout = it })
                        }
                        BasicText("HHH", Modifier.width(150.dp).height(65.dp).bg(Color.White).testTag("sibling"),
                            TextStyle(color = Color.Black, fontSize = 40.sp))
                    }
                }
            }
        }
        compose.runOnIdle { selection.selectAll() }
        compose.waitForIdle()
        fun pixels(tag: String): List<Int> {
            val bounds = compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {
                val bitmap = captureHardware()
                try { (0 until 60).flatMap { y -> (0 until 145).map { x ->
                    bitmap.getPixel(bounds.left.roundToInt()+x, bounds.top.roundToInt()+y)
                } } } finally { bitmap.recycle() }
            }
        }
        val before = pixels("target")
        val sibling = pixels("sibling")
        assertTrue("actual native selection must be visible", before.count { it == color.toArgb() } > 100)
        compose.runOnIdle { reorder.value = true }
        compose.waitForIdle()
        val after = pixels("target")
        val siblingAfter = pixels("sibling")
        val redBefore = before.count { android.graphics.Color.red(it)>200 && android.graphics.Color.green(it)<50 && android.graphics.Color.blue(it)<50 }
        val redAfter = after.count { android.graphics.Color.red(it)>200 && android.graphics.Color.green(it)<50 && android.graphics.Color.blue(it)<50 }
        println("NATIVE_SELECTION_SHADOW beforeRed=$redBefore afterRed=$redAfter changed=${before.zip(after).count { it.first!=it.second }}")
        assertTrue("native selection painted after the current external shadow hides real glyph shadow", redAfter > redBefore + 20)
        assertEquals("target-only colors must preserve unrelated selected native sibling exactly", sibling, siblingAfter)
        assertEquals(listOf("HHH", "HHH"), compose.runOnIdle { selection.selectedTexts.map { it.text } })
    }

    @Test fun productionSelectionConfigMatchesOrderedNativeOracleAndPreservesSiblingAcrossRangesAndToggles() {
        val production = mutableStateOf(false)
        val enabled = mutableStateOf(true)
        var callbackCount = 0
        var layout: TextLayoutResult? = null
        lateinit var selection: SelectionState
        val range = mutableStateOf(TextRange(0,3))
        val color = Color(0xff00ffff)
        val source = buildAnnotatedString {
            append("H仮H")
            addStyle(SpanStyle(fontWeight = androidx.compose.ui.text.font.FontWeight.Bold,
                background = Color(0x55990099)),0,1)
            addLink(androidx.compose.ui.text.LinkAnnotation.Url("https://example.invalid/native"),1,2)
            addStringAnnotation("original", "kept",0,length)
        }
        compose.setContent {
            selection = rememberSelectionState()
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalTextSelectionColors provides TextSelectionColors(Color.Blue,color)) {
                SelectionContainer(selection) { Column {
                    val style = TextStyle(color=Color.Black,fontSize=40.sp,background=Color(0x33770077))
                    val base = Modifier.width(150.dp).height(65.dp).bg(Color.White).testTag("target")
                    val layers = listOf(TW.TextShadow(Color.Red,x=3),TW.TextShadow(Color.Green,x=5))
                    if (production.value) {
                        val config = TW.textShadow(source,base,style,layers,selection,active=enabled.value,
                            onTextLayout={ result ->
                                check(++callbackCount<500) { "selectable shadow layout failed to settle" }
                                layout=result
                            })
                        config.Provide { BasicText(config.text,config.modifier,config.style,onTextLayout=config.onTextLayout) }
                    } else {
                        val native = base.drawWithContent {
                            layout?.let { if (enabled.value) drawPath(it.getPathForRange(range.value.min,range.value.max),color) }
                            drawContent()
                        }
                        val config = TW.textShadow(source,native,{layout},style,layers,active=enabled.value)
                        CompositionLocalProvider(LocalTextSelectionColors provides TextSelectionColors(Color.Blue,
                            if(enabled.value) Color.Transparent else color)) {
                            BasicText(config.text,config.modifier,config.style,onTextLayout={layout=it})
                        }
                    }
                    BasicText("HHH",Modifier.width(150.dp).height(65.dp).bg(Color.White).testTag("sibling"),
                        TextStyle(color=Color.Black,fontSize=40.sp))
                } }
            }
        }
        fun pixels(tag:String):List<Int> {
            val bounds=compose.onNodeWithTag(tag).fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle { val bitmap=captureHardware(); try {
                (0 until 60).flatMap { y -> (0 until 145).map { x ->bitmap.getPixel(bounds.left.roundToInt()+x,bounds.top.roundToInt()+y) } }
            } finally {bitmap.recycle()} }
        }
        for (selectedRange in listOf(TextRange(0,6),TextRange(1,2),TextRange(3,0))) {
            compose.runOnIdle {
                production.value=false
                range.value=TextRange(selectedRange.min.coerceAtMost(3),selectedRange.max.coerceAtMost(3))
            }
            compose.waitForIdle()
            compose.runOnIdle { selection.select(selectedRange) }
            compose.waitForIdle()
            val expected=pixels("target")
            val expectedSibling=pixels("sibling")
            compose.runOnIdle { production.value=true }
            compose.waitForIdle()
            compose.runOnIdle { selection.select(selectedRange) }
            compose.waitForIdle()
            assertEquals("production selection/background/shadow/glyph order must match independent native path oracle",expected,pixels("target"))
            assertEquals("native selected sibling must stay exact",expectedSibling,pixels("sibling"))
            compose.runOnIdle {
                val actual= requireNotNull(layout).layoutInput.text
                assertEquals(source.text,actual.text)
                assertTrue(actual.getStringAnnotations("original",0,actual.length).isNotEmpty())
                assertTrue(actual.getLinkAnnotations(0,actual.length).isNotEmpty())
            }
        }
        compose.runOnIdle { enabled.value=false; selection.selectAll() }
        compose.waitForIdle()
        val disabled=pixels("target")
        assertTrue("inactive utility keeps actual native selection",disabled.any { android.graphics.Color.blue(it)>180 && android.graphics.Color.green(it)>180 })
        compose.runOnIdle { enabled.value=true }
        compose.waitForIdle()
        assertTrue("active utility restores shadow without replacing container selection",pixels("target").zip(disabled).any { it.first!=it.second })
        compose.runOnIdle { selection.clear() }
        compose.waitForIdle()
        assertEquals(emptyList<AnnotatedString>(),compose.runOnIdle { selection.selectedTexts })
    }

    @Test fun productionMarkersStayStableAcrossRecompositionAndRecoverOnSourceAndNativeLinkHoverUpdates() {
        val revision=mutableStateOf(0)
        val unrelated=mutableStateOf(0)
        var layout:TextLayoutResult?=null
        var calls=0
        var clicks=0
        lateinit var selection:SelectionState
        compose.setContent {
            selection=rememberSelectionState()
            val ignored=unrelated.value
            val source=remember(revision.value) { buildAnnotatedString {
                withLink(androidx.compose.ui.text.LinkAnnotation.Clickable("original-link",
                    androidx.compose.ui.text.TextLinkStyles(
                        style=SpanStyle(background=Color.Red),
                        hoveredStyle=SpanStyle(background=Color.Green,textDecoration=TextDecoration.Underline)),
                    androidx.compose.ui.text.LinkInteractionListener {clicks++})) {
                    append(if(revision.value==0) "HHH" else "H仮HH")
                }
                addStringAnnotation("source-revision",revision.value.toString(),0,length)
            } }
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalTextSelectionColors provides TextSelectionColors(Color.Blue,Color.Cyan)) {
                SelectionContainer(selection) {
                    val config=TW.textShadow(source,Modifier.width(180.dp).height(65.dp).bg(Color.White).testTag("target"),
                        TextStyle(color=Color.Black,fontSize=40.sp),
                        listOf(TW.TextShadow(Color.Blue,x=3),TW.TextShadow(Color.Yellow,x=5)),selection,
                        onTextLayout={check(++calls<500);layout=it})
                    config.Provide {BasicText(config.text,config.modifier,config.style,onTextLayout=config.onTextLayout)}
                }
            }
        }
        fun tags():List<String> = compose.runOnIdle {
            val text=requireNotNull(layout).layoutInput.text
            text.getStringAnnotations(0,text.length).filter {it.tag.startsWith("dev.tailwind.nativeui.text-shadow-selection.")}.map {it.tag}
        }
        compose.runOnIdle {selection.select(TextRange(0,2))}
        compose.waitForIdle()
        val before=tags()
        assertTrue(before.isNotEmpty())
        for(index in 1..3) {
            compose.runOnIdle {unrelated.value=index}
            compose.waitForIdle()
            assertEquals("unrelated recomposition must not churn selection marker generations",before,tags())
            assertEquals("HH",compose.runOnIdle {selection.selectedTexts.joinToString(""){it.text}})
        }
        compose.onNodeWithTag("target").performMouseInput {enter(Offset(10f,20f))}
        compose.waitForIdle()
        compose.runOnIdle {
            assertTrue(requireNotNull(layout).layoutInput.text.spanStyles.any {it.item.background==Color.Green})
            assertEquals("same release as the unmodified native link-hover baseline",emptyList<AnnotatedString>(),selection.selectedTexts)
        }
        assertEquals(before,tags())
        compose.onNodeWithTag("target").performMouseInput {exit()}
        compose.runOnIdle {revision.value=1}
        compose.waitForIdle()
        assertTrue("changed annotated source receives a new generation",tags().first()!=before.first())
        compose.runOnIdle {selection.select(TextRange(1,4))}
        compose.waitForIdle()
        compose.runOnIdle {
            val actual=requireNotNull(layout).layoutInput.text
            assertEquals("H仮HH",actual.text)
            assertEquals("仮HH",selection.selectedTexts.joinToString(""){it.text})
            assertTrue(actual.getStringAnnotations("source-revision",0,actual.length).all {it.item=="1"})
        }
        compose.onAllNodes(hasClickAction()).assertCountEquals(1)
        compose.onAllNodes(hasClickAction())[0].performClick()
        assertEquals(1,clicks)
    }

    @Test fun unmodifiedNativeLinkHoverAlsoClearsSelectionOnResolvedSpanChange() {
        lateinit var selection:SelectionState
        val source=buildAnnotatedString {
            withLink(androidx.compose.ui.text.LinkAnnotation.Clickable("native-baseline",
                androidx.compose.ui.text.TextLinkStyles(style=SpanStyle(background=Color.Red),
                    hoveredStyle=SpanStyle(background=Color.Green,textDecoration=TextDecoration.Underline)),null)) {append("HHH")}
        }
        compose.setContent {
            selection=rememberSelectionState()
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                SelectionContainer(selection) {BasicText(source,Modifier.testTag("native-baseline"),TextStyle(fontSize=40.sp))}
            }
        }
        compose.runOnIdle {selection.select(TextRange(0,2))}
        compose.waitForIdle()
        assertEquals("HH",compose.runOnIdle {selection.selectedTexts.joinToString(""){it.text}})
        compose.onNodeWithTag("native-baseline").performMouseInput {enter(Offset(10f,20f))}
        compose.waitForIdle()
        assertEquals("native resolved span update releases its selection even without utility annotations/providers",
            emptyList<AnnotatedString>(),compose.runOnIdle {selection.selectedTexts})
    }

    @Test fun productionProvideKeepsRememberedChildAndNativeSelectionAcrossActiveTogglesWithoutReselecting() {
        val active=mutableStateOf(true)
        lateinit var selection:SelectionState
        val instances=mutableListOf<Any>()
        compose.setContent {
            selection=rememberSelectionState()
            SelectionContainer(selection) {
                val config=TW.textShadow(AnnotatedString("HHH"),Modifier.testTag("target"),
                    TextStyle(fontSize=30.sp),listOf(TW.TextShadow(Color.Red,x=3)),selection,active=active.value)
                config.Provide {
                    instances.add(remember {Any()})
                    BasicText(config.text,config.modifier,config.style,onTextLayout=config.onTextLayout)
                }
            }
        }
        compose.runOnIdle {selection.select(TextRange(1,2))}
        compose.waitForIdle()
        for(value in listOf(false,true,false,true)) {
            compose.runOnIdle {active.value=value}
            compose.waitForIdle()
            assertEquals("active toggles must retain native range without restoring/reselecting",listOf("H"),
                compose.runOnIdle {selection.selectedTexts.filter {it.isNotEmpty()}.map {it.text}})
            assertEquals("provider must preserve caller remember identity",1,instances.distinct().size)
        }
    }

    @Test fun productionNativeLinkHoverSurvivesActiveToggles() {
        val active=mutableStateOf(true)
        var layout:TextLayoutResult?=null
        val source=buildAnnotatedString {
            withLink(androidx.compose.ui.text.LinkAnnotation.Clickable("hover",
                androidx.compose.ui.text.TextLinkStyles(style=SpanStyle(background=Color.Red),
                    hoveredStyle=SpanStyle(background=Color.Green)),null)) {append("HHH")}
        }
        compose.setContent {
            val selection=rememberSelectionState()
            SelectionContainer(selection) {
                val config=TW.textShadow(source,Modifier.testTag("target"),TextStyle(fontSize=40.sp),
                    listOf(TW.TextShadow(Color.Blue,x=3)),selection,active=active.value,onTextLayout={layout=it})
                config.Provide {BasicText(config.text,config.modifier,config.style,onTextLayout=config.onTextLayout)}
            }
        }
        compose.onNodeWithTag("target").performMouseInput {enter(Offset(10f,20f))}
        compose.waitForIdle()
        assertTrue(requireNotNull(layout).layoutInput.text.spanStyles.any {it.item.background==Color.Green})
        for(value in listOf(false,true)) {
            compose.runOnIdle {active.value=value}
            compose.waitForIdle()
            assertTrue("native link hover must survive active=$value without synthetic mouse events",
                requireNotNull(layout).layoutInput.text.spanStyles.any {it.item.background==Color.Green})
        }
    }

    @Test fun productionSelectionMatchesNativeTrailingWhitespaceEllipsisAndClippedHeight() {
        val production=mutableStateOf(false)
        val fixture=mutableStateOf(0)
        lateinit var selection:SelectionState
        val texts=listOf("H   ","HH\nHH\nHH","HHH HHH HHH HHH","HH\nHH\nHH")
        compose.setContent {
            selection=rememberSelectionState()
            CompositionLocalProvider(LocalDensity provides Density(1f),
                LocalTextSelectionColors provides TextSelectionColors(Color.Blue,Color.Cyan)) {
                SelectionContainer(selection) {
                    val text=AnnotatedString(texts[fixture.value])
                    val modifier=Modifier.width(90.dp).height(22.dp).bg(Color.White).testTag("target")
                    val style=TextStyle(color=Color.Black,fontSize=22.sp)
                    val overflow=when(fixture.value) {
                        2->androidx.compose.ui.text.style.TextOverflow.Ellipsis
                        3->androidx.compose.ui.text.style.TextOverflow.Visible
                        else->androidx.compose.ui.text.style.TextOverflow.Clip
                    }
                    val maxLines=if(fixture.value==2) 1 else Int.MAX_VALUE
                    if(production.value) {
                        val config=TW.textShadow(text,modifier,style,
                            listOf(TW.TextShadow(Color.Red,x=200),TW.TextShadow(Color.Green,x=250)),selection)
                        config.Provide {BasicText(config.text,config.modifier,config.style,
                            onTextLayout=config.onTextLayout,overflow=overflow,maxLines=maxLines)}
                    } else BasicText(text,modifier,style,overflow=overflow,maxLines=maxLines)
                }
            }
        }
        fun pixels():List<Int> {
            val bounds=compose.onNodeWithTag("target").fetchSemanticsNode().boundsInWindow
            return compose.runOnIdle {val bitmap=captureHardware();try {
                (0 until 85).flatMap {y->(0 until 140).map {x->bitmap.getPixel(bounds.left.roundToInt()+x,bounds.top.roundToInt()+y)}}
            } finally {bitmap.recycle()}}
        }
        for(index in texts.indices) {
            compose.runOnIdle {production.value=false;fixture.value=index}
            compose.waitForIdle()
            compose.runOnIdle {selection.selectAll()}
            compose.waitForIdle()
            val expected=pixels()
            compose.runOnIdle {production.value=true}
            compose.waitForIdle()
            compose.runOnIdle {selection.selectAll()}
            compose.waitForIdle()
            assertEquals("native highlight clamps trailing visible line offsets and clip only when native clips fixture=$index",expected,pixels())
        }
    }

    @Test fun actualPublicSelectedTextsPreservePerUtf16IdentityAndAllSourceAnnotations() {
        val sources = listOf("repeat repeat", "repeat repeat", "仮名漢字", "אבג العربية", "A😀B👩‍💻Z")
        val originals = sources.mapIndexed { index, value -> buildAnnotatedString {
            append(value)
            addStyle(SpanStyle(fontWeight = androidx.compose.ui.text.font.FontWeight.Bold), 0, length)
            addStringAnnotation("original", "original-$index", 0, length)
            addLink(androidx.compose.ui.text.LinkAnnotation.Url("https://example.invalid/$index"), 0, length)
        } }
        val marked = originals.mapIndexed { index, text -> AnnotatedString.Builder(text).apply {
            for (offset in 0 until text.length) addStringAnnotation("proof-source", "$index:$offset", offset, offset+1)
        }.toAnnotatedString() }
        lateinit var selection: SelectionState
        compose.setContent {
            selection = rememberSelectionState()
            CompositionLocalProvider(LocalDensity provides Density(1f)) {
                SelectionContainer(selection) { Column {
                    marked.forEach { BasicText(it, style = TextStyle(fontSize = 20.sp)) }
                } }
            }
        }
        val length = sources.sumOf { it.length }
        val ranges = listOf(TextRange(0,length), TextRange(2,length-2), TextRange(length-2,2), TextRange(13,25))
        for (range in ranges) {
            compose.runOnIdle { selection.select(range) }
            compose.waitForIdle()
            val selected = compose.runOnIdle { selection.selectedTexts }
            val expected = marked.flatMapIndexed { index, text -> (0 until text.length).map { "$index:$it" } }
                .subList(range.min,range.max)
            val actual = selected.flatMap { it.getStringAnnotations("proof-source",0,it.length).sortedBy { r->r.start }.map { r->r.item } }
            assertEquals("native selection must retain exact UTF16 source identity, including repeated strings and surrogate code units",expected,actual)
            assertTrue(selected.filter { it.isNotEmpty() }.all { it.getStringAnnotations("original",0,it.length).isNotEmpty() })
            assertTrue(selected.filter { it.isNotEmpty() }.all { it.spanStyles.any { r->r.item.fontWeight==androidx.compose.ui.text.font.FontWeight.Bold } })
            assertTrue(selected.filter { it.isNotEmpty() }.all { it.getLinkAnnotations(0,it.length).isNotEmpty() })
            println("SELECTED_UTF16 range=$range actual=$actual")
        }
    }
}
