import fs from 'node:fs'
import http from 'node:http'
import type { AddressInfo } from 'node:net'
import os from 'node:os'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import type { ElementNode, SpanNode, VisualCase } from './case-schema.mts'

const __dirname = fileURLToPath(new URL('.', import.meta.url))
const tailwindRepoRoot = process.env.VISUAL_PARITY_TAILWIND_DIR
  ? path.resolve(process.env.VISUAL_PARITY_TAILWIND_DIR)
  : path.resolve(__dirname, '../tailwindcss')
const { chromium } = await import(
  pathToFileURL(path.resolve(tailwindRepoRoot, 'node_modules/@playwright/test/index.mjs')).href
)

const FONT_FACES: Array<{
  family: string
  weight: number
  style: string
  stretch?: string
  file: string
}> = [
  { family: 'VP Sans', weight: 300, style: 'normal', file: 'NotoSans-Light.ttf' },
  { family: 'VP Sans', weight: 400, style: 'normal', file: 'NotoSans-Regular.ttf' },
  { family: 'VP Sans', weight: 400, style: 'italic', file: 'NotoSans-Italic.ttf' },
  { family: 'VP Sans', weight: 500, style: 'normal', file: 'NotoSans-Medium.ttf' },
  { family: 'VP Sans', weight: 600, style: 'normal', file: 'NotoSans-SemiBold.ttf' },
  { family: 'VP Sans', weight: 700, style: 'normal', file: 'NotoSans-Bold.ttf' },
  {
    family: 'VP Sans',
    weight: 400,
    style: 'normal',
    stretch: 'condensed',
    file: 'NotoSans-Condensed.ttf',
  },
  { family: 'VP Serif', weight: 400, style: 'normal', file: 'NotoSerif-Regular.ttf' },
  { family: 'VP Serif', weight: 400, style: 'italic', file: 'NotoSerif-Italic.ttf' },
  { family: 'VP Serif', weight: 700, style: 'normal', file: 'NotoSerif-Bold.ttf' },
  { family: 'VP Mono', weight: 400, style: 'normal', file: 'NotoSansMono-Regular.ttf' },
  { family: 'VP Mono', weight: 500, style: 'normal', file: 'NotoSansMono-Medium.ttf' },
  { family: 'VP Mono', weight: 600, style: 'normal', file: 'NotoSansMono-SemiBold.ttf' },
  { family: 'VP Mono', weight: 700, style: 'normal', file: 'NotoSansMono-Bold.ttf' },
]

async function startFontServer(fontsDir: string): Promise<{
  fontFaceCss: string
  close: () => Promise<void>
}> {
  const fontBuffers = new Map<string, Buffer>()
  for (const face of FONT_FACES) {
    if (!fontBuffers.has(face.file)) {
      fontBuffers.set(face.file, fs.readFileSync(path.join(fontsDir, face.file)))
    }
  }

  const server = http.createServer((req, res) => {
    const reqPath = (req.url ?? '/').split('?')[0].replace(/^\/+/, '')
    const buf = fontBuffers.get(reqPath)
    if (!buf) {
      res.writeHead(404)
      res.end()
      return
    }
    res.writeHead(200, {
      'Content-Type': 'font/ttf',
      'Content-Length': buf.length,
      'Cache-Control': 'public, max-age=31536000, immutable',
      'Access-Control-Allow-Origin': '*',
    })
    res.end(buf)
  })

  await new Promise<void>((resolve, reject) => {
    server.once('error', reject)
    server.listen(0, '127.0.0.1', () => {
      server.off('error', reject)
      resolve()
    })
  })

  const { port } = server.address() as AddressInfo
  const rules = FONT_FACES.map((f) => {
    const stretchRule = f.stretch ? ` font-stretch: ${f.stretch};` : ''
    return `@font-face { font-family: '${f.family}'; font-weight: ${f.weight}; font-style: ${f.style};${stretchRule} src: url('http://127.0.0.1:${port}/${f.file}') format('truetype'); }`
  })
  return {
    fontFaceCss: rules.join('\n'),
    close: () =>
      new Promise<void>((resolve, reject) => {
        server.close((err) => (err ? reject(err) : resolve()))
      }),
  }
}

let fontFaceCss = ''
const fontOverrideCss = `:root, :host { --font-sans: 'VP Sans', sans-serif !important; --font-serif: 'VP Serif', serif !important; --font-mono: 'VP Mono', monospace !important; }`

function escapeHtml(value: string): string {
  return value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#x27;')
}

function getTestImageDataUri(name: string): string {
  if (name === 'quadrant-2x1') {
    const svg =
      '<svg xmlns="http://www.w3.org/2000/svg" width="192" height="96" viewBox="0 0 192 96" shape-rendering="crispEdges">' +
      '<rect x="0" y="0" width="96" height="48" fill="#4f46e5"/>' +
      '<rect x="96" y="0" width="96" height="48" fill="#f43f5e"/>' +
      '<rect x="0" y="48" width="96" height="48" fill="#10b981"/>' +
      '<rect x="96" y="48" width="96" height="48" fill="#f59e0b"/>' +
      '</svg>'
    return `data:image/svg+xml;base64,${Buffer.from(svg, 'utf8').toString('base64')}`
  }
  throw new Error(`Unsupported test image: ${name}`)
}

function implicitDisplayClasses(kind: ElementNode['kind'], classes: string[]): string[] {
  switch (kind) {
    case 'flex':
      return ['flex']
    case 'grid':
      return ['grid']
    case 'hstack': {
      const hasAlign = classes.some((c) => c.startsWith('items-'))
      return hasAlign ? ['flex', 'flex-row'] : ['flex', 'flex-row', 'items-center']
    }
    case 'vstack': {
      const hasAlign = classes.some((c) => c.startsWith('items-'))
      return hasAlign ? ['flex', 'flex-col'] : ['flex', 'flex-col', 'items-start']
    }
    case 'zstack':
      return ['grid']
    case 'paragraph':
      return ['flow-root']
    case 'table':
      return ['table']
    default:
      return []
  }
}

function renderInlineChildren(children: Array<string | SpanNode>): string {
  return children
    .map((child) => (typeof child === 'string' ? escapeHtml(child) : renderNode(child)))
    .join('')
}

function renderMixedChildren(
  children: Array<string | ElementNode>,
  extraChildClasses: string[] = [],
): string {
  return children
    .map((child) =>
      typeof child === 'string' ? escapeHtml(child) : renderNode(child, false, extraChildClasses),
    )
    .join('')
}

function renderNode(node: ElementNode, isRoot = false, injectedClasses: string[] = []): string {
  const ownClasses = node.classes ?? []
  const classes = [
    ...implicitDisplayClasses(node.kind, ownClasses),
    ...ownClasses,
    ...injectedClasses,
  ]
  const styleParts: string[] = []

  if ('bgImage' in node && node.bgImage !== undefined) {
    styleParts.push(`background-image: url('${getTestImageDataUri(node.bgImage)}')`)
  }
  if (node.kind === 'paragraph' && node.fragmentation) {
    if (node.fragmentation.avoidInside) styleParts.push('break-inside: avoid')
    if (node.fragmentation.orphans !== undefined)
      styleParts.push(`orphans: ${node.fragmentation.orphans}`)
    if (node.fragmentation.widows !== undefined)
      styleParts.push(`widows: ${node.fragmentation.widows}`)
  }

  const attrs: string[] = []
  if (isRoot) attrs.push('id="case-root"')
  if (classes.length > 0) attrs.push(`class="${escapeHtml(classes.join(' '))}"`)
  if (styleParts.length > 0) attrs.push(`style="${escapeHtml(styleParts.join('; '))}"`)

  if ((node.kind === 'th' || node.kind === 'td') && node.rowSpan && node.rowSpan > 1) {
    attrs.push(`rowspan="${node.rowSpan}"`)
  }
  if ((node.kind === 'th' || node.kind === 'td') && node.colSpan && node.colSpan > 1) {
    attrs.push(`colspan="${node.colSpan}"`)
  }

  const attrStr = attrs.length > 0 ? ` ${attrs.join(' ')}` : ''

  switch (node.kind) {
    case 'span':
      return `<span${attrStr}>${renderInlineChildren(node.children)}</span>`
    case 'text':
      return `<div${attrStr}>${renderInlineChildren(node.children)}</div>`
    case 'img':
      return `<img src="${getTestImageDataUri(node.image ?? 'quadrant-2x1')}" alt=""${attrStr} />`
    case 'svg': {
      const shape = node.shape ?? 'rect'
      const inner =
        shape === 'circle'
          ? `<circle cx="32" cy="32" r="24" />`
          : shape === 'even-odd-rings'
            ? `<path d="M 8 8 H 56 V 56 H 8 Z M 20 20 H 44 V 44 H 20 Z" />`
            : `<rect x="8" y="8" width="48" height="48" />`
      return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"${attrStr}>${inner}</svg>`
    }
    case 'table':
      return `<table${attrStr}><tbody>${node.children.map((r) => renderNode(r)).join('')}</tbody></table>`
    case 'tr':
      return `<tr${attrStr}>${node.children.map((c) => renderNode(c)).join('')}</tr>`
    case 'th':
    case 'td':
      return `<${node.kind}${attrStr}>${renderMixedChildren(node.children)}</${node.kind}>`
    case 'ul':
    case 'ol':
      return `<${node.kind}${attrStr}>${node.children.map((li) => renderNode(li)).join('')}</${node.kind}>`
    case 'li':
      return `<li${attrStr}>${renderMixedChildren(node.children)}</li>`
    case 'zstack':
      return `<div${attrStr}>${(node.children ?? []).map((c) => renderNode(c, false, ['col-start-1', 'row-start-1'])).join('')}</div>`
    case 'paragraph':
      return `<div${attrStr}>${renderMixedChildren(node.children)}</div>`
    default:
      return `<div${attrStr}>${(node.children ?? []).map((c) => renderNode(c)).join('')}</div>`
  }
}

function nodeHasText(node: ElementNode): boolean {
  if (
    node.kind === 'text' ||
    node.kind === 'span' ||
    node.kind === 'paragraph' ||
    node.kind === 'ul' ||
    node.kind === 'ol'
  ) {
    return true
  }
  if ('children' in node && Array.isArray(node.children)) {
    return node.children.some((ch) => typeof ch === 'string' || nodeHasText(ch))
  }
  return false
}

function buildDocument(visualCase: VisualCase, css: string): string {
  const dir = visualCase.direction
  const rootHtml = renderNode(visualCase.root, true)
  const useFonts = nodeHasText(visualCase.root)
  return `<!doctype html>
<html dir="${dir}">
<head>
<meta charset="utf-8">
<style>
@layer theme, base, components, utilities;
${useFonts ? fontFaceCss : ''}
*, *::before, *::after { box-sizing: border-box; }
html, body { margin: 0; padding: 0; background: transparent; color: #000000; font-family: var(--font-sans); }
ol, ul { margin: 0; padding: 0; }
img { display: block; }
@layer base { :where(#case-root) { width: fit-content; } }
${css}
${useFonts ? fontOverrideCss : ''}
</style>
</head>
<body>${rootHtml}</body>
</html>`
}

async function main(): Promise<void> {
  const args = process.argv.slice(2)
  if (args.length !== 2) {
    console.error('Usage: node render-browser.mts <cases.json> <output-dir>')
    process.exit(1)
  }

  const [casesPath, outputDir] = args
  fs.mkdirSync(outputDir, { recursive: true })
  const vpDir = path.dirname(path.resolve(casesPath))

  const manifest = JSON.parse(fs.readFileSync(casesPath, 'utf8')) as {
    version: number
    cases: VisualCase[]
  }
  if (manifest.version !== 2) {
    throw new Error(`Expected cases.json version 2, got ${manifest.version}`)
  }
  const cssByRefKey = JSON.parse(
    fs.readFileSync(path.join(vpDir, 'browser-css.json'), 'utf8'),
  ) as Record<string, string>

  // Deduplicate by browserRefKey and reuse existing PNGs whose hash already matches.
  const uniqueRenderTargets: VisualCase[] = []
  const seenKeys = new Set<string>()
  for (const vc of manifest.cases) {
    if (!seenKeys.has(vc.browserRefKey)) {
      seenKeys.add(vc.browserRefKey)
      const outFile = path.join(outputDir, `${vc.browserRefKey}.png`)
      if (!fs.existsSync(outFile)) {
        uniqueRenderTargets.push(vc)
      }
    }
  }
  for (const existing of fs.readdirSync(outputDir)) {
    if (existing.endsWith('.png') && !seenKeys.has(existing.slice(0, -4))) {
      fs.unlinkSync(path.join(outputDir, existing))
    }
  }
  if (uniqueRenderTargets.length === 0) {
    return
  }

  // Group by scale and viewport so workers minimize BrowserContext recreations and resizes.
  uniqueRenderTargets.sort((a, b) => {
    if (a.scale !== b.scale) return a.scale - b.scale
    const aw = a.viewportSize?.width ?? 4096
    const bw = b.viewportSize?.width ?? 4096
    if (aw !== bw) return aw - bw
    const ah = a.viewportSize?.height ?? 4096
    const bh = b.viewportSize?.height ?? 4096
    return ah - bh
  })

  const fontServer = await startFontServer(path.join(vpDir, 'fonts'))
  fontFaceCss = fontServer.fontFaceCss

  const concurrency = Math.max(1, Math.min(4, os.cpus().length, uniqueRenderTargets.length))
  const browser = await chromium.launch()
  try {
    let cursor = 0
    const worker = async () => {
      let currentViewport = { width: 4096, height: 4096 }
      let currentScale = 1
      let context = await browser.newContext({
        viewport: currentViewport,
        deviceScaleFactor: currentScale,
      })
      let page = await context.newPage()

      try {
        while (true) {
          const idx = cursor++
          if (idx >= uniqueRenderTargets.length) break
          const visualCase = uniqueRenderTargets[idx]
          if (!Object.hasOwn(cssByRefKey, visualCase.browserRefKey)) {
            throw new Error(
              `Missing CSS for browserRefKey "${visualCase.browserRefKey}" (case "${visualCase.id}")`,
            )
          }
          const vp = visualCase.viewportSize ?? { width: 4096, height: 4096 }
          const scale = visualCase.scale

          if (scale !== currentScale) {
            await context.close()
            currentViewport = vp
            currentScale = scale
            context = await browser.newContext({
              viewport: currentViewport,
              deviceScaleFactor: currentScale,
            })
            page = await context.newPage()
          } else if (vp.width !== currentViewport.width || vp.height !== currentViewport.height) {
            await page.setViewportSize(vp)
            currentViewport = vp
          }

          await page.emulateMedia({
            colorScheme: visualCase.colorScheme,
            media: visualCase.media,
          })
          await page.setContent(buildDocument(visualCase, cssByRefKey[visualCase.browserRefKey]), {
            waitUntil: 'load',
          })
          await page.evaluate(() => document.fonts.ready)
          const outFile = path.join(outputDir, `${visualCase.browserRefKey}.png`)
          const tmpFile = `${outFile}.tmp.${process.pid}`
          try {
            await page.locator('#case-root').screenshot({
              path: tmpFile,
              type: 'png',
              omitBackground: true,
              animations: 'disabled',
            })
            fs.renameSync(tmpFile, outFile)
          } catch (err) {
            try {
              fs.unlinkSync(tmpFile)
            } catch {
              // ignore cleanup errors
            }
            throw err
          }
        }
      } finally {
        await context.close()
      }
    }

    await Promise.all(Array.from({ length: concurrency }, () => worker()))
  } finally {
    await browser.close()
    await fontServer.close()
  }
}

await main()
