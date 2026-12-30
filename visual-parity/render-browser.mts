import fs from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const __dirname = fileURLToPath(new URL('.', import.meta.url))
const tailwindRepoRoot = process.env.VISUAL_PARITY_TAILWIND_DIR
  ? path.resolve(process.env.VISUAL_PARITY_TAILWIND_DIR)
  : path.resolve(__dirname, '../tailwindcss')
const { chromium } = await import(
  pathToFileURL(path.resolve(tailwindRepoRoot, 'node_modules/@playwright/test/index.mjs')).href
)

interface BoxStyle {
  width?: number
  height?: number
  background?: string
}

interface ElementNode {
  type: string
  columns?: number
  rowSpan?: number
  colSpan?: number
  text?: string
  image?: string
  bgImage?: string
  shape?: string
  classes?: string[]
  style?: BoxStyle
  children?: ElementNode[]
}

interface VisualCase {
  id: string
  direction?: 'ltr' | 'rtl'
  viewport?: { width: number; height: number }
  scale?: number
  colorScheme?: 'light' | 'dark'
  media?: 'screen' | 'print'
  css?: string
  root: ElementNode
}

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

function renderNode(node: ElementNode, isRoot = false): string {
  const classes = node.classes ?? []
  const styleObj = node.style ?? {}
  const styleParts: string[] = []

  if (isRoot && styleObj.width === undefined) {
    const hasWidthClass = classes.some(
      (c) => c.startsWith('w-') || c.startsWith('inline-') || c.startsWith('size-'),
    )
    if (!hasWidthClass) {
      styleParts.push('width: fit-content')
    }
  }
  if (styleObj.width !== undefined) styleParts.push(`width: ${styleObj.width}px`)
  if (styleObj.height !== undefined) styleParts.push(`height: ${styleObj.height}px`)
  if (styleObj.background !== undefined) styleParts.push(`background-color: ${styleObj.background}`)
  if (node.bgImage !== undefined)
    styleParts.push(`background-image: url('${getTestImageDataUri(node.bgImage)}')`)

  const attrs: string[] = []
  if (isRoot) attrs.push('id="case-root"')
  if (classes.length > 0) attrs.push(`class="${escapeHtml(classes.join(' '))}"`)
  if (styleParts.length > 0) attrs.push(`style="${escapeHtml(styleParts.join('; '))}"`)

  const children = node.children ?? []
  const attrStr = attrs.length > 0 ? ` ${attrs.join(' ')}` : ''
  if (node.type === 'span') {
    const textHtml = node.text !== undefined ? escapeHtml(node.text) : ''
    const childrenHtml = children.map((child) => renderNode(child)).join('')
    return `<span${attrStr}>${textHtml}${childrenHtml}</span>`
  }
  if (node.type === 'float') {
    const childrenHtml = children.map((child) => renderNode(child)).join('')
    const textHtml = node.text !== undefined ? escapeHtml(node.text) : ''
    return `<div${attrStr}>${childrenHtml}${textHtml}</div>`
  }
  if (node.type === 'ol' || node.type === 'ul' || node.type === 'li') {
    const textHtml = node.text !== undefined ? escapeHtml(node.text) : ''
    const childrenHtml = children.map((child) => renderNode(child)).join('')
    return `<${node.type}${attrStr}>${textHtml}${childrenHtml}</${node.type}>`
  }
  if (node.type === 'img') {
    const src = getTestImageDataUri(node.image ?? 'quadrant-2x1')
    return `<img src="${src}" alt=""${attrStr} />`
  }
  if (node.type === 'svg') {
    const w = styleObj.width ?? 64
    const h = styleObj.height ?? 64
    const shape = node.shape ?? 'rect'
    let inner = ''
    if (shape === 'circle') {
      const r = Math.min(w, h) / 2 - 8
      inner = `<circle cx="${w / 2}" cy="${h / 2}" r="${r}" />`
    } else if (shape === 'even-odd-rings') {
      inner = `<path d="M 8 8 H ${w - 8} V ${h - 8} H 8 Z M 20 20 H ${w - 20} V ${h - 20} H 20 Z" />`
    } else {
      inner = `<rect x="8" y="8" width="${w - 16}" height="${h - 16}" />`
    }
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}"${attrStr}>${inner}</svg>`
  }
  if (node.type === 'table') {
    const colCount = node.columns ?? 2
    const occupied = new Set<string>()
    const rows: ElementNode[][] = []
    let row = 0
    let col = 0
    for (const cell of children) {
      const rSpan = cell.rowSpan ?? 1
      const cSpan = cell.colSpan ?? 1
      while (true) {
        if (col + cSpan > colCount) {
          row += 1
          col = 0
        }
        let fits = true
        for (let dc = 0; dc < cSpan; dc++) {
          if (occupied.has(`${row},${col + dc}`)) {
            fits = false
            break
          }
        }
        if (fits) break
        col += 1
      }
      while (rows.length <= row) rows.push([])
      rows[row].push(cell)
      for (let dr = 0; dr < rSpan; dr++) {
        for (let dc = 0; dc < cSpan; dc++) {
          occupied.add(`${row + dr},${col + dc}`)
        }
      }
      col += cSpan
      if (col >= colCount) {
        row += 1
        col = 0
      }
    }
    const rowsHtml = rows.map((rowNodes) => {
      const rowCells = rowNodes.map((cell) => {
        const cClasses = cell.classes ?? []
        const cStyle = cell.style ?? {}
        const tdAttrs: string[] = []
        if (cell.rowSpan !== undefined && cell.rowSpan > 1)
          tdAttrs.push(`rowspan="${cell.rowSpan}"`)
        if (cell.colSpan !== undefined && cell.colSpan > 1)
          tdAttrs.push(`colspan="${cell.colSpan}"`)
        if (cClasses.length > 0) tdAttrs.push(`class="${escapeHtml(cClasses.join(' '))}"`)
        const tdStyle: string[] = []
        if (cStyle.width !== undefined) tdStyle.push(`width: ${cStyle.width}px`)
        if (cStyle.height !== undefined) tdStyle.push(`height: ${cStyle.height}px`)
        if (cStyle.background !== undefined) tdStyle.push(`background-color: ${cStyle.background}`)
        if (tdStyle.length > 0) tdAttrs.push(`style="${escapeHtml(tdStyle.join('; '))}"`)
        const tdAttr = tdAttrs.length > 0 ? ` ${tdAttrs.join(' ')}` : ''
        const cellHtml = (cell.children ?? []).map((child) => renderNode(child)).join('')
        return `<td${tdAttr}>${cellHtml}</td>`
      })
      return `<tr>${rowCells.join('')}</tr>`
    })
    return `<table${attrStr}><tbody>${rowsHtml.join('')}</tbody></table>`
  }

  const textHtml = node.text !== undefined ? escapeHtml(node.text) : ''
  const childrenHtml = children.map((child) => renderNode(child)).join('')
  return `<div${attrStr}>${textHtml}${childrenHtml}</div>`
}

function buildDocument(visualCase: VisualCase): string {
  const direction = visualCase.direction ?? 'ltr'
  const css = visualCase.css ?? ''
  const rootHtml = renderNode(visualCase.root, true)
  return `<!doctype html>
<html dir="${escapeHtml(direction)}">
<head>
<meta charset="utf-8">
<style>
*, *::before, *::after { box-sizing: border-box; }
html, body { margin: 0; padding: 0; background: transparent; color: #000000; }
ol, ul { margin: 0; padding: 0; }
img { display: block; }
${css}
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
  fs.rmSync(outputDir, { recursive: true, force: true })
  fs.mkdirSync(outputDir, { recursive: true })

  const manifest = JSON.parse(fs.readFileSync(casesPath, 'utf8')) as { cases: VisualCase[] }
  const cases = manifest.cases
  const concurrency = Math.max(1, Math.min(4, os.cpus().length, cases.length))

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
          if (idx >= cases.length) break
          const visualCase = cases[idx]
          const vp = visualCase.viewport ?? { width: 4096, height: 4096 }
          const scale = visualCase.scale ?? 1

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
            colorScheme: visualCase.colorScheme ?? 'light',
            media: visualCase.media ?? 'screen',
          })
          await page.setContent(buildDocument(visualCase), { waitUntil: 'load' })
          await page.locator('#case-root').screenshot({
            path: path.join(outputDir, `${visualCase.id}.png`),
            omitBackground: true,
            animations: 'disabled',
          })
        }
      } finally {
        await context.close()
      }
    }

    await Promise.all(Array.from({ length: concurrency }, () => worker()))
  } finally {
    await browser.close()
  }
}

await main()
