import crypto from 'node:crypto'
import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import {
  CaseFileSchema,
  type CaseViewportSize,
  type ElementNode,
  type VisualCase as ExpandedVisualCase,
} from './case-schema.mts'
import { collectTailwindRecords, type TailwindCompile } from './generate-cases.collect.mts'
import {
  buildEffectsCases,
  filterDisplayClasses,
  pxClass,
  type VisualCase as RawVisualCase,
} from './generate-cases.effects.mts'
import { buildVariantsCases } from './generate-cases.variants.mts'

const __dirname = fileURLToPath(new URL('.', import.meta.url))
const repoRoot = path.resolve(__dirname, '..')
const tailwindRepoRoot = process.env.VISUAL_PARITY_TAILWIND_DIR
  ? path.resolve(process.env.VISUAL_PARITY_TAILWIND_DIR)
  : path.resolve(repoRoot, 'tailwindcss')
const tailwindPkgRoot = path.resolve(tailwindRepoRoot, 'packages/tailwindcss')
const extraCasesDir = path.resolve(__dirname, 'extra-cases')

const RENDERER_DIGEST = crypto
  .createHash('sha256')
  .update(fs.readFileSync(path.join(__dirname, 'render-browser.mts')))
  .update(fs.readFileSync(path.join(__dirname, 'download-fonts.mts')))
  .digest('hex')
  .slice(0, 16)

interface CollectedRecord {
  kind: 'run' | 'compileCss' | 'build'
  file: string
  test: string
  candidates: string[]
  input: string
  css: string
}

type VisualCase = RawVisualCase

const FLEX_DISQUALIFYING_PREFIXES = ['justify-', 'content-', 'place-']

const FLEX_DISQUALIFYING_EXACT = new Set([
  'flex-wrap',
  'flex-wrap-reverse',
  'flex-row-reverse',
  'flex-col-reverse',
  'items-stretch',
  'items-baseline',
])

const FLEX_CHILD_DISQUALIFYING_EXACT = new Set([
  'flex-1',
  'flex-auto',
  'flex-initial',
  'flex-none',
  'grow',
  'shrink',
  'absolute',
  'fixed',
])

const FLEX_CHILD_DISQUALIFYING_PREFIXES = [
  'grow-',
  'shrink-',
  'basis-',
  'order-',
  '-order-',
  'self-',
]

function isEquivalentFlexForStack(
  node: Extract<ElementNode, { kind: 'flex' }>,
): 'hstack' | 'vstack' | null {
  const classes = node.classes ?? []
  const hasExplicitAlign = classes.some(
    (c) => c === 'items-start' || c === 'items-center' || c === 'items-end',
  )
  if (!hasExplicitAlign) return null
  const isCol = classes.includes('flex-col')
  for (const c of classes) {
    if (c.includes(':')) return null
    if (FLEX_DISQUALIFYING_EXACT.has(c)) return null
    if (c.startsWith('divide-')) return null
    if (c !== 'justify-start' && FLEX_DISQUALIFYING_PREFIXES.some((p) => c.startsWith(p)))
      return null
    if (!isCol && (c.startsWith('h-') || c.startsWith('min-h-') || c.startsWith('size-')))
      return null
    if (isCol && (c.startsWith('w-') || c.startsWith('min-w-') || c.startsWith('size-')))
      return null
  }
  for (const child of node.children ?? []) {
    for (const c of child.classes ?? []) {
      if (FLEX_CHILD_DISQUALIFYING_EXACT.has(c)) return null
      if (FLEX_CHILD_DISQUALIFYING_PREFIXES.some((p) => c.startsWith(p))) return null
      if (
        !isCol &&
        child.kind === 'text' &&
        (c.startsWith('p-') ||
          c.startsWith('px-') ||
          c.startsWith('ps-') ||
          c.startsWith('pe-') ||
          c.startsWith('pl-') ||
          c.startsWith('pr-'))
      )
        return null
      if (
        c === 'w-full' ||
        c === 'h-full' ||
        c === 'w-screen' ||
        c === 'h-screen' ||
        c.includes('vw') ||
        c.includes('vh')
      )
        return null
    }
  }
  return isCol ? 'vstack' : 'hstack'
}

function deriveStackVariantTree(root: ElementNode): { changed: boolean; root: ElementNode } {
  let changed = false
  function walk(node: ElementNode): ElementNode {
    if (node.kind === 'flex') {
      const target = isEquivalentFlexForStack(node)
      const nextChildren = node.children?.map(walk)
      if (target) {
        changed = true
        const nextClasses = (node.classes ?? []).filter((c) => c !== 'flex-row' && c !== 'flex-col')
        return {
          kind: target,
          ...(nextClasses.length > 0 ? { classes: nextClasses } : {}),
          ...(node.bgImage ? { bgImage: node.bgImage } : {}),
          ...(nextChildren ? { children: nextChildren } : {}),
        }
      }
      return { ...node, ...(nextChildren ? { children: nextChildren } : {}) }
    }
    if (node.kind === 'hstack' || node.kind === 'vstack') {
      changed = true
      const own = node.classes ?? []
      const hasAlign = own.some((c) => c.startsWith('items-'))
      const dirClass = node.kind === 'hstack' ? 'flex-row' : 'flex-col'
      const defaultAlign = node.kind === 'hstack' ? 'items-center' : 'items-start'
      const nextClasses = [dirClass, ...(hasAlign ? [] : [defaultAlign]), ...own]
      const nextChildren = node.children?.map(walk)
      return {
        kind: 'flex',
        classes: nextClasses,
        ...(node.bgImage ? { bgImage: node.bgImage } : {}),
        ...(nextChildren ? { children: nextChildren } : {}),
      }
    }
    if ('children' in node && Array.isArray(node.children)) {
      const nextChildren = node.children.map((ch) => (typeof ch === 'string' ? ch : walk(ch)))
      return { ...node, children: nextChildren } as ElementNode
    }
    return node
  }
  const next = walk(root)
  return { changed, root: next }
}

function collectClasses(node: ElementNode, out: Set<string>): void {
  const own = node.classes ?? []
  for (const c of own) out.add(c)
  switch (node.kind) {
    case 'flex':
      out.add('flex')
      break
    case 'grid':
      out.add('grid')
      break
    case 'hstack':
      out.add('flex')
      out.add('flex-row')
      if (!own.some((c) => c.startsWith('items-'))) out.add('items-center')
      break
    case 'vstack':
      out.add('flex')
      out.add('flex-col')
      if (!own.some((c) => c.startsWith('items-'))) out.add('items-start')
      break
    case 'zstack':
      out.add('grid')
      out.add('col-start-1')
      out.add('row-start-1')
      break
    case 'paragraph':
      out.add('flow-root')
      break
    case 'table':
      out.add('table')
      break
  }
  if ('children' in node && Array.isArray(node.children)) {
    for (const ch of node.children) {
      if (typeof ch !== 'string') collectClasses(ch, out)
    }
  }
}

function normalizeForBrowserKey(node: ElementNode): unknown {
  if (node.kind === 'hstack' || node.kind === 'vstack') {
    const own = node.classes ?? []
    const hasAlign = own.some((c) => c.startsWith('items-'))
    const dirClass = node.kind === 'hstack' ? 'flex-row' : 'flex-col'
    const defaultAlign = node.kind === 'hstack' ? 'items-center' : 'items-start'
    return {
      kind: 'flex',
      classes: [dirClass, ...(hasAlign ? [] : [defaultAlign]), ...own],
      bgImage: node.bgImage,
      children: node.children?.map(normalizeForBrowserKey),
    }
  }
  if ('children' in node && Array.isArray(node.children)) {
    return {
      ...node,
      children: node.children.map((ch) =>
        typeof ch === 'string' ? ch : normalizeForBrowserKey(ch),
      ),
    }
  }
  return node
}

function computeBrowserRefKey(
  root: ElementNode,
  direction: 'ltr' | 'rtl',
  colorScheme: 'light' | 'dark',
  media: 'screen' | 'print',
  scale: number,
  viewportSize: { width: number; height: number } | undefined,
  theme: Record<string, string>,
  css: string,
): string {
  const allClasses = new Set<string>()
  collectClasses(root, allClasses)
  const usesDark = [...allClasses].some((c) => c.includes('dark:'))
  const usesPrint = [...allClasses].some((c) => c.includes('print:'))
  const payload = JSON.stringify({
    renderer: RENDERER_DIGEST,
    root: normalizeForBrowserKey(root),
    direction,
    colorScheme: usesDark ? colorScheme : 'light',
    media: usesPrint ? media : 'screen',
    scale,
    viewportSize: viewportSize ?? null,
    theme,
    css,
  })
  return crypto.createHash('sha256').update(payload).digest('hex').slice(0, 16)
}

const ORTHOGONAL_AXES: Array<{
  suffix: string
  direction: 'ltr' | 'rtl'
  colorScheme: 'light' | 'dark'
  media: 'screen' | 'print'
  scale: number
}> = [
  { suffix: '', direction: 'ltr', colorScheme: 'light', media: 'screen', scale: 1 },
  { suffix: '-rtl', direction: 'rtl', colorScheme: 'light', media: 'screen', scale: 1 },
  { suffix: '-dark', direction: 'ltr', colorScheme: 'dark', media: 'screen', scale: 1 },
  { suffix: '-print', direction: 'ltr', colorScheme: 'light', media: 'print', scale: 1 },
  { suffix: '-2x', direction: 'ltr', colorScheme: 'light', media: 'screen', scale: 2 },
]

const RESPONSIVE_VIEWPORTS: Array<{
  suffix: string
  viewportSize: { width: number; height: number }
  isBaseline?: boolean
}> = [
  { suffix: '-vp-xs', viewportSize: { width: 375, height: 667 } },
  { suffix: '-vp-sm', viewportSize: { width: 640, height: 800 } },
  { suffix: '', viewportSize: { width: 768, height: 1024 }, isBaseline: true },
  { suffix: '-vp-lg', viewportSize: { width: 1024, height: 768 } },
  { suffix: '-vp-xl', viewportSize: { width: 1280, height: 800 } },
  { suffix: '-vp-2xl', viewportSize: { width: 1536, height: 960 } },
]

function expandCase(
  baseId: string,
  source: ExpandedVisualCase['source'],
  root: ElementNode,
  viewportSize: CaseViewportSize | undefined,
  theme: Record<string, string>,
  css: string,
  maxAeRatio: number | undefined,
  uaDashBandRects: number[][] | undefined,
  defaultScale?: number,
): ExpandedVisualCase[] {
  const out: ExpandedVisualCase[] = []
  const derived = deriveStackVariantTree(root)
  const variants: Array<{ tag: string; tree: ElementNode }> = [
    { tag: '', tree: root },
    ...(derived.changed ? [{ tag: '-stack', tree: derived.root }] : []),
  ]
  const axesForBaseline =
    defaultScale !== undefined && defaultScale >= 2
      ? ORTHOGONAL_AXES.filter((axis) => axis.suffix !== '-2x')
      : ORTHOGONAL_AXES
  const viewportEntries: Array<{
    suffix: string
    viewportSize: { width: number; height: number } | undefined
    axes: typeof ORTHOGONAL_AXES
  }> =
    viewportSize === 'responsive'
      ? RESPONSIVE_VIEWPORTS.map((vp) => ({
          suffix: vp.suffix,
          viewportSize: vp.viewportSize,
          axes: vp.isBaseline ? axesForBaseline : [ORTHOGONAL_AXES[0]],
        }))
      : [{ suffix: '', viewportSize, axes: axesForBaseline }]

  for (const variant of variants) {
    for (const vpEntry of viewportEntries) {
      for (const axis of vpEntry.axes) {
        const effectiveScale =
          defaultScale !== undefined ? Math.max(axis.scale, defaultScale) : axis.scale
        const browserRefKey = computeBrowserRefKey(
          variant.tree,
          axis.direction,
          axis.colorScheme,
          axis.media,
          effectiveScale,
          vpEntry.viewportSize,
          theme,
          css,
        )
        const scaledDashRects =
          uaDashBandRects && effectiveScale !== 1
            ? uaDashBandRects.map((rect) => rect.map((v) => v * effectiveScale))
            : uaDashBandRects
        out.push({
          id: `${baseId}${variant.tag}${vpEntry.suffix}${axis.suffix}`,
          browserRefKey,
          source,
          direction: axis.direction,
          colorScheme: axis.colorScheme,
          media: axis.media,
          scale: effectiveScale,
          ...(vpEntry.viewportSize ? { viewportSize: vpEntry.viewportSize } : {}),
          ...(maxAeRatio !== undefined ? { maxAeRatio } : {}),
          ...(scaledDashRects ? { uaDashBandRects: scaledDashRects } : {}),
          theme,
          css,
          root: variant.tree,
        })
      }
    }
  }
  return out
}

function parseThemeVars(inputCss: string): Record<string, string> {
  const vars: Record<string, string> = {}
  const themeBlocks = inputCss.matchAll(/@theme\b[^{]*\{([^}]*)\}/gs)
  for (const match of themeBlocks) {
    const body = match[1] ?? ''
    for (const decl of body.matchAll(/(--[a-zA-Z0-9_-]+)\s*:\s*([^;]+);/g)) {
      vars[decl[1].trim()] = decl[2].trim()
    }
  }
  return vars
}

function sanitizeId(raw: string): string {
  return raw
    .replace(/[^a-zA-Z0-9._-]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 80)
}

function cssContainsCandidate(css: string, candidate: string): boolean {
  const escaped = candidate.replace(/[^a-zA-Z0-9_-]/g, (ch) => `\\${ch}`)
  return css.includes(`.${escaped}`)
}

function parseCssLengthValue(raw: string): number | null {
  const v = raw.trim()
  if (/^-?\d+(?:\.\d+)?px$/.test(v)) return Number.parseFloat(v)
  if (/^-?\d+(?:\.\d+)?rem$/.test(v)) return Number.parseFloat(v) * 16
  return null
}

function parseLengthPx(
  raw: string,
  theme: Record<string, string>,
  extraNamespaces: string[] = [],
): number | null {
  const bracket = /^\[(.+)\]$/.exec(raw)
  if (bracket) {
    return parseCssLengthValue(bracket[1])
  }
  if (/^\d+(?:\.\d+)?$/.test(raw)) {
    const spacingKey = `--spacing-${raw}`
    if (spacingKey in theme) {
      return parseCssLengthValue(theme[spacingKey])
    }
    const base = theme['--spacing'] ?? '0.25rem'
    const unitPx = parseCssLengthValue(base) ?? 4
    return Number.parseFloat(raw) * unitPx
  }
  for (const ns of ['spacing', ...extraNamespaces]) {
    const key = `--${ns}-${raw}`
    if (key in theme) {
      return parseCssLengthValue(theme[key])
    }
  }
  return null
}

function parseFraction(raw: string): number | null {
  const m = /^(\d+(?:\.\d+)?)\/(\d+(?:\.\d+)?)$/.exec(raw)
  if (!m) return null
  const num = Number.parseFloat(m[1])
  const den = Number.parseFloat(m[2])
  if (!Number.isFinite(num) || !Number.isFinite(den) || den <= 0) return null
  return num / den
}

function parseAspectRatio(raw: string, theme: Record<string, string>): number | null {
  const bracket = /^\[(.+)\]$/.exec(raw)
  const expr = bracket ? bracket[1].trim() : (theme[`--aspect-${raw}`] ?? raw)
  const m = /^(\d+(?:\.\d+)?)\s*\/\s*(\d+(?:\.\d+)?)$/.exec(expr)
  if (!m) return null
  const num = Number.parseFloat(m[1])
  const den = Number.parseFloat(m[2])
  if (!Number.isFinite(num) || !Number.isFinite(den) || num <= 0 || den <= 0) return null
  return num / den
}

function parseAlpha(raw: string): number | null {
  const bracket = /^\[(.+)\]$/.exec(raw)
  if (bracket) {
    const inner = bracket[1].trim()
    if (inner.endsWith('%')) {
      const n = Number.parseFloat(inner.slice(0, -1))
      return Number.isFinite(n) && n >= 0 && n <= 100 ? n : null
    }
    if (/^\d+(?:\.\d+)?$/.test(inner)) {
      const n = Number.parseFloat(inner) * 100
      return Number.isFinite(n) && n >= 0 && n <= 100 ? n : null
    }
    return null
  }
  if (/^\d+(?:\.\d+)?$/.test(raw)) {
    const n = Number.parseFloat(raw)
    return Number.isFinite(n) && n >= 0 && n <= 100 ? n : null
  }
  return null
}

function isSupportedColorArg(
  rest: string,
  theme: Record<string, string>,
  extraNamespaces: string[],
): boolean {
  const slashIdx = rest.indexOf('/')
  const base = slashIdx >= 0 ? rest.slice(0, slashIdx) : rest
  const alphaRaw = slashIdx >= 0 ? rest.slice(slashIdx + 1) : null
  if (alphaRaw !== null && parseAlpha(alphaRaw) === null) return false

  if (base === 'transparent' || base === 'black' || base === 'white' || base === 'current')
    return true
  if (/^\[#[0-9a-fA-F]{6}\]$/.test(base)) return true
  if (base === '[black]' || base === '[white]') return true
  for (const ns of [...extraNamespaces, 'color']) {
    if (`--${ns}-${base}` in theme) return true
  }
  return false
}

function isSupportedBgColorCandidate(candidate: string, theme: Record<string, string>): boolean {
  if (!candidate.startsWith('bg-')) return false
  return isSupportedColorArg(candidate.slice(3), theme, ['background-color'])
}

function parseLineWidthPx(
  raw: string | undefined,
  theme: Record<string, string>,
  defaultVar: string,
): number | null {
  if (!raw) {
    const def = theme[defaultVar]
    return def ? parseCssLengthValue(def) : 1
  }
  if (/^\d+$/.test(raw)) return Number.parseInt(raw, 10)
  const bracket = /^\[(.+)\]$/.exec(raw)
  if (bracket) {
    const inner = bracket[1].trim()
    if (inner === 'thin') return 1
    if (inner === 'medium') return 3
    if (inner === 'thick') return 5
    if (/^\d+(?:\.\d+)?$/.test(inner)) return Number.parseFloat(inner)
    return parseCssLengthValue(inner)
  }
  return null
}

const ROUNDED_TESTS = new Set([
  'rounded',
  'rounded-s',
  'rounded-e',
  'rounded-t',
  'rounded-r',
  'rounded-b',
  'rounded-l',
  'rounded-ss',
  'rounded-se',
  'rounded-ee',
  'rounded-es',
  'rounded-tl',
  'rounded-tr',
  'rounded-br',
  'rounded-bl',
])

const BORDER_SIDE_TESTS: Record<string, { prefix: string; cssWidth: string }> = {
  'border-*': { prefix: 'border', cssWidth: 'border-width: 4px; border-style: solid;' },
  'border-x-*': {
    prefix: 'border-x',
    cssWidth: 'border-inline-width: 4px; border-inline-style: solid;',
  },
  'border-y-*': {
    prefix: 'border-y',
    cssWidth: 'border-block-width: 4px; border-block-style: solid;',
  },
  'border-s-*': {
    prefix: 'border-s',
    cssWidth: 'border-inline-start-width: 4px; border-inline-start-style: solid;',
  },
  'border-e-*': {
    prefix: 'border-e',
    cssWidth: 'border-inline-end-width: 4px; border-inline-end-style: solid;',
  },
  'border-bs-*': {
    prefix: 'border-bs',
    cssWidth: 'border-block-start-width: 4px; border-block-start-style: solid;',
  },
  'border-be-*': {
    prefix: 'border-be',
    cssWidth: 'border-block-end-width: 4px; border-block-end-style: solid;',
  },
  'border-t-*': { prefix: 'border-t', cssWidth: 'border-top-width: 4px; border-top-style: solid;' },
  'border-r-*': {
    prefix: 'border-r',
    cssWidth: 'border-right-width: 4px; border-right-style: solid;',
  },
  'border-b-*': {
    prefix: 'border-b',
    cssWidth: 'border-bottom-width: 4px; border-bottom-style: solid;',
  },
  'border-l-*': {
    prefix: 'border-l',
    cssWidth: 'border-left-width: 4px; border-left-style: solid;',
  },
}

const LINE_STYLES = new Set(['solid', 'dashed', 'dotted', 'double', 'none', 'hidden'])

const PADDING_TESTS = new Set(['p', 'px', 'py', 'pt', 'pr', 'pb', 'pl', 'ps', 'pe', 'pbs', 'pbe'])
const PADDING_CANDIDATE_RE = /^(p|px|py|pt|pr|pb|pl|ps|pe|pbs|pbe)-(.+)$/

const MARGIN_TESTS = new Set([
  'margin',
  'mx',
  'my',
  'mt',
  'mr',
  'mb',
  'ml',
  'ms',
  'me',
  'mbs',
  'mbe',
])
const MARGIN_CANDIDATE_RE = /^(-?)(m|mx|my|mt|mr|mb|ml|ms|me|mbs|mbe)-(.+)$/

const FLEX_WRAP_CANDIDATES = new Set(['flex-nowrap', 'flex-wrap', 'flex-wrap-reverse'])
const GAP_CANDIDATE_RE = /^gap-(.+)$/

const WIDTH_TESTS = new Set(['width', 'inline-size'])
const HEIGHT_TESTS = new Set(['height', 'block-size'])
const MIN_WIDTH_TESTS = new Set(['min-width', 'min-inline-size'])
const MAX_WIDTH_TESTS = new Set(['max-width', 'max-inline-size'])
const MIN_HEIGHT_TESTS = new Set(['min-height', 'min-block-size'])
const MAX_HEIGHT_TESTS = new Set(['max-height', 'max-block-size'])

const VIEWPORT_WIDTH_TOKENS = new Set(['screen', 'svw', 'lvw', 'dvw'])
const VIEWPORT_HEIGHT_TOKENS = new Set(['screen', 'svh', 'lvh', 'dvh'])

function buildTailwindCases(records: CollectedRecord[]): {
  cases: VisualCase[]
  unmapped: { file: string; test: string; candidates: string[] }[]
} {
  const cases: VisualCase[] = []
  const unmapped: { file: string; test: string; candidates: string[] }[] = []
  let seq = 1

  const nextId = (label: string) => `${String(seq++).padStart(4, '0')}-${sanitizeId(label)}`

  for (const rec of records) {
    if (!rec.css.trim()) continue
    const theme = parseThemeVars(rec.input)
    let mappedAny = false

    if (rec.file === 'packages/tailwindcss/src/utilities.test.ts') {
      // 1. Padding
      if (PADDING_TESTS.has(rec.test)) {
        for (const candidate of rec.candidates) {
          const match = PADDING_CANDIDATE_RE.exec(candidate)
          if (!match) continue
          const px = parseLengthPx(match[2], theme)
          if (px === null || !Number.isFinite(px) || px < 0) continue

          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: rec.css,
            root: {
              kind: 'block',
              classes: ['bg-[#dbeafe]', candidate],
              children: [{ kind: 'block', classes: ['w-6', 'h-6', 'bg-[#1d4ed8]'] }],
            },
          })
          mappedAny = true
        }
      }
      // 2. Spacing utilities (fractional 0.25x & --spacing-* vs --container-*)
      else if (
        rec.test ===
        'spacing utilities > only multiples of 0.25 with no trailing zeroes are supported with the spacing multiplier'
      ) {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          const match = PADDING_CANDIDATE_RE.exec(candidate)
          if (!match) continue
          const px = parseLengthPx(match[2], theme)
          if (px === null || !Number.isFinite(px) || px < 0) continue
          cases.push({
            id: nextId(`tw-spacing-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: rec.css,
            root: {
              kind: 'block',
              classes: ['bg-[#dbeafe]', candidate],
              children: [{ kind: 'block', classes: ['w-6', 'h-6', 'bg-[#1d4ed8]'] }],
            },
          })
          mappedAny = true
        }
      } else if (
        rec.test ===
        'spacing utilities > --spacing-* variables take precedence over --container-* variables'
      ) {
        for (const candidate of rec.candidates) {
          if (candidate === 'w-sm') {
            cases.push({
              id: nextId(`tw-spacing-precedence-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: rec.css,
              root: { kind: 'block', classes: ['h-6', 'bg-[#1d4ed8]', candidate] },
            })
            mappedAny = true
          } else if (candidate === 'max-w-sm') {
            cases.push({
              id: nextId(`tw-spacing-precedence-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-24', 'h-12', 'bg-slate-100'],
                children: [{ kind: 'block', classes: ['w-20', 'h-6', 'bg-[#1d4ed8]', candidate] }],
              },
            })
            mappedAny = true
          } else if (candidate === 'min-w-sm') {
            cases.push({
              id: nextId(`tw-spacing-precedence-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['bg-slate-100'],
                children: [
                  {
                    kind: 'block',
                    classes: ['h-6', 'bg-[#1d4ed8]', candidate],
                    children: [{ kind: 'block', classes: ['w-1', 'h-6', 'bg-blue-500'] }],
                  },
                ],
              },
            })
            mappedAny = true
          }
        }
      }
      // 3. Margins
      else if (MARGIN_TESTS.has(rec.test)) {
        for (const candidate of rec.candidates) {
          const match = MARGIN_CANDIDATE_RE.exec(candidate)
          if (!match) continue
          const isNeg = match[1] === '-'
          const arg = match[3]

          if (arg === 'auto' && !isNeg) {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-24', 'h-16', 'bg-slate-100'],
                children: [{ kind: 'block', classes: ['w-6', 'h-6', 'bg-[#1d4ed8]', candidate] }],
              },
            })
            mappedAny = true
            continue
          }

          const px = parseLengthPx(arg, theme)
          if (px === null || !Number.isFinite(px) || px < 0) continue

          if (!isNeg) {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['bg-slate-100'],
                children: [{ kind: 'block', classes: ['w-6', 'h-6', 'bg-[#1d4ed8]', candidate] }],
              },
            })
            mappedAny = true
          } else if (px <= 20) {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; } .p-\\[24px\\] { padding: 24px; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['bg-slate-100', 'p-[24px]'],
                children: [{ kind: 'block', classes: ['w-8', 'h-8', 'bg-[#1d4ed8]', candidate] }],
              },
            })
            mappedAny = true
          }
        }
      } else if (rec.test === 'margin sort order') {
        cases.push({
          id: nextId('tw-margin-sort-order'),
          source: {
            kind: 'tailwind',
            file: rec.file,
            test: rec.test,
            candidate: rec.candidates.join(' '),
          },
          direction: 'ltr',
          theme,
          css: `.flex { display: flex; }\n${rec.css}`,
          root: {
            kind: 'flex',
            classes: ['bg-slate-100'],
            children: [
              { kind: 'block', classes: ['w-6', 'h-6', 'bg-[#1d4ed8]', ...rec.candidates] },
            ],
          },
        })
        mappedAny = true
      }
      // 4. Box Sizing
      else if (rec.test === 'box-sizing') {
        for (const candidate of rec.candidates) {
          if (candidate !== 'box-border' && candidate !== 'box-content') continue
          cases.push({
            id: nextId(`tw-box-sizing-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.p-\\[8px\\] { padding: 8px; }\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['w-12', 'h-8', 'bg-[#dbeafe]', candidate, 'p-[8px]'],
              children: [{ kind: 'block', classes: ['w-4', 'h-4', 'bg-[#1d4ed8]'] }],
            },
          })
          mappedAny = true
        }
      }
      // 5. Aspect Ratio
      else if (rec.test === 'aspect-ratio') {
        for (const candidate of rec.candidates) {
          if (!candidate.startsWith('aspect-')) continue
          const arg = candidate.slice(7)
          const ratio = parseAspectRatio(arg, theme)
          if (ratio === null) continue
          const widthMap: Record<string, number> = {
            'aspect-video': 144,
            'aspect-[10/9]': 90,
            'aspect-4/3': 96,
            'aspect-8.5/11': 170,
          }
          const width = widthMap[candidate] ?? 96
          cases.push({
            id: nextId(`tw-aspect-ratio-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: rec.css,
            root: { kind: 'block', classes: [pxClass('w', width), 'bg-[#1d4ed8]', candidate] },
          })
          mappedAny = true
        }
      }
      // 6. Width & Inline-size
      else if (WIDTH_TESTS.has(rec.test)) {
        const prefix = rec.test === 'width' ? 'w-' : 'inline-'
        for (const candidate of rec.candidates) {
          if (!candidate.startsWith(prefix)) continue
          const arg = candidate.slice(prefix.length)
          if (VIEWPORT_WIDTH_TOKENS.has(arg)) {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              viewport: { width: 240, height: 160 },
              theme,
              css: rec.css,
              root: { kind: 'block', classes: ['h-6', 'bg-[#1d4ed8]', candidate] },
            })
            mappedAny = true
          } else if (arg === 'full' || parseFraction(arg) !== null) {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-24', 'h-12', 'bg-slate-100'],
                children: [{ kind: 'block', classes: ['h-6', 'bg-[#1d4ed8]', candidate] }],
              },
            })
            mappedAny = true
          } else if (arg === 'auto' || arg === 'max') {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-24', 'h-12', 'bg-slate-100'],
                children: [
                  {
                    kind: 'block',
                    classes: ['bg-[#dbeafe]', candidate],
                    children: [{ kind: 'block', classes: ['w-7', 'h-6', 'bg-[#1d4ed8]'] }],
                  },
                ],
              },
            })
            mappedAny = true
          } else {
            const px = parseLengthPx(arg, theme, ['width', 'container'])
            if (px === null || px < 0) continue
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: rec.css,
              root: { kind: 'block', classes: ['h-6', 'bg-[#1d4ed8]', candidate] },
            })
            mappedAny = true
          }
        }
      }
      // 7. Height & Block-size
      else if (HEIGHT_TESTS.has(rec.test)) {
        const prefix = rec.test === 'height' ? 'h-' : 'block-'
        for (const candidate of rec.candidates) {
          if (!candidate.startsWith(prefix)) continue
          const arg = candidate.slice(prefix.length)
          if (VIEWPORT_HEIGHT_TOKENS.has(arg)) {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              viewport: { width: 240, height: 160 },
              theme,
              css: rec.css,
              root: { kind: 'block', classes: ['w-6', 'bg-[#1d4ed8]', candidate] },
            })
            mappedAny = true
          } else if (arg === 'full' || parseFraction(arg) !== null) {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-24', 'h-16', 'bg-slate-100'],
                children: [{ kind: 'block', classes: ['w-6', 'bg-[#1d4ed8]', candidate] }],
              },
            })
            mappedAny = true
          } else if (arg === 'auto' || arg === 'max') {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-24', 'h-16', 'bg-slate-100'],
                children: [
                  {
                    kind: 'block',
                    classes: ['bg-[#dbeafe]', candidate],
                    children: [{ kind: 'block', classes: ['w-6', 'h-7', 'bg-[#1d4ed8]'] }],
                  },
                ],
              },
            })
            mappedAny = true
          } else {
            const px = parseLengthPx(arg, theme, ['height'])
            if (px === null || px < 0) continue
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: rec.css,
              root: { kind: 'block', classes: ['w-6', 'bg-[#1d4ed8]', candidate] },
            })
            mappedAny = true
          }
        }
      }
      // 8. Size
      else if (rec.test === 'size') {
        for (const candidate of rec.candidates) {
          if (!candidate.startsWith('size-')) continue
          const arg = candidate.slice(5)
          if (arg === 'full' || parseFraction(arg) !== null) {
            cases.push({
              id: nextId(`tw-size-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-24', 'h-16', 'bg-slate-100'],
                children: [{ kind: 'block', classes: ['bg-[#1d4ed8]', candidate] }],
              },
            })
            mappedAny = true
          } else if (arg === 'auto' || arg === 'max') {
            cases.push({
              id: nextId(`tw-size-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-24', 'h-16', 'bg-slate-100'],
                children: [
                  {
                    kind: 'block',
                    classes: ['bg-[#dbeafe]', candidate],
                    children: [{ kind: 'block', classes: ['w-7', 'h-5', 'bg-[#1d4ed8]'] }],
                  },
                ],
              },
            })
            mappedAny = true
          } else {
            const px = parseLengthPx(arg, theme)
            if (px === null || px < 0) continue
            cases.push({
              id: nextId(`tw-size-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: rec.css,
              root: { kind: 'block', classes: ['bg-[#1d4ed8]', candidate] },
            })
            mappedAny = true
          }
        }
      }
      // 9. Min-width & Min-inline-size
      else if (MIN_WIDTH_TESTS.has(rec.test)) {
        const prefix = rec.test === 'min-width' ? 'min-w-' : 'min-inline-'
        for (const candidate of rec.candidates) {
          if (!candidate.startsWith(prefix)) continue
          const arg = candidate.slice(prefix.length)
          const px = parseLengthPx(arg, theme, ['container'])
          if (px === null || px < 0) continue
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['bg-slate-100'],
              children: [
                {
                  kind: 'block',
                  classes: ['bg-[#dbeafe]', candidate],
                  children: [{ kind: 'block', classes: ['w-0.5', 'h-6', 'bg-[#1d4ed8]'] }],
                },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 10. Max-width & Max-inline-size
      else if (MAX_WIDTH_TESTS.has(rec.test)) {
        const prefix = rec.test === 'max-width' ? 'max-w-' : 'max-inline-'
        for (const candidate of rec.candidates) {
          if (!candidate.startsWith(prefix)) continue
          const arg = candidate.slice(prefix.length)
          if (arg === 'none') {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-24', 'h-12', 'bg-slate-100'],
                children: [{ kind: 'block', classes: ['w-20', 'h-6', 'bg-[#1d4ed8]', candidate] }],
              },
            })
            mappedAny = true
            continue
          }
          const px = parseLengthPx(arg, theme, ['container'])
          if (px === null || px < 0) continue
          const targetW = px > 100 ? px + 64 : 80
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: [pxClass('w', targetW + 16), 'h-12', 'bg-slate-100'],
              children: [
                {
                  kind: 'block',
                  classes: [pxClass('w', targetW), 'h-6', 'bg-[#1d4ed8]', candidate],
                },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 11. Min-height & Min-block-size
      else if (MIN_HEIGHT_TESTS.has(rec.test)) {
        const prefix = rec.test === 'min-height' ? 'min-h-' : 'min-block-'
        for (const candidate of rec.candidates) {
          if (!candidate.startsWith(prefix)) continue
          const arg = candidate.slice(prefix.length)
          if (VIEWPORT_HEIGHT_TOKENS.has(arg)) {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              viewport: { width: 240, height: 160 },
              theme,
              css: rec.css,
              root: {
                kind: 'block',
                classes: ['bg-[#dbeafe]', candidate],
                children: [{ kind: 'block', classes: ['w-6', 'h-2', 'bg-[#1d4ed8]'] }],
              },
            })
            mappedAny = true
            continue
          }
          const px = parseLengthPx(arg, theme)
          if (px === null || px < 0) continue
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['bg-slate-100'],
              children: [
                {
                  kind: 'block',
                  classes: ['bg-[#dbeafe]', candidate],
                  children: [{ kind: 'block', classes: ['w-6', 'h-0.5', 'bg-[#1d4ed8]'] }],
                },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 12. Max-height & Max-block-size
      else if (MAX_HEIGHT_TESTS.has(rec.test)) {
        const prefix = rec.test === 'max-height' ? 'max-h-' : 'max-block-'
        for (const candidate of rec.candidates) {
          if (!candidate.startsWith(prefix)) continue
          const arg = candidate.slice(prefix.length)
          if (arg === 'none') {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['w-16', 'h-24', 'bg-slate-100'],
                children: [{ kind: 'block', classes: ['w-6', 'h-20', 'bg-[#1d4ed8]', candidate] }],
              },
            })
            mappedAny = true
            continue
          }
          if (VIEWPORT_HEIGHT_TOKENS.has(arg)) {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              viewport: { width: 240, height: 160 },
              theme,
              css: rec.css,
              root: { kind: 'block', classes: ['w-6', 'h-55', 'bg-[#1d4ed8]', candidate] },
            })
            mappedAny = true
            continue
          }
          const px = parseLengthPx(arg, theme)
          if (px === null || px < 0) continue
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['w-16', 'h-24', 'bg-slate-100'],
              children: [{ kind: 'block', classes: ['w-6', 'h-20', 'bg-[#1d4ed8]', candidate] }],
            },
          })
          mappedAny = true
        }
      }
      // 13. Background colors
      else if (rec.test === 'bg') {
        for (const candidate of rec.candidates) {
          if (!isSupportedBgColorCandidate(candidate, theme)) continue
          cases.push({
            id: nextId(`tw-bg-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.p-\\[8px\\] { padding: 8px; }\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['bg-white', 'p-[8px]'],
              children: [{ kind: 'block', classes: ['w-8', 'h-8', candidate] }],
            },
          })
          mappedAny = true
        }
      }
      // 14. Opacity
      else if (rec.test === 'opacity') {
        for (const candidate of rec.candidates) {
          const match = /^opacity-(\d+(?:\.\d+)?)$/.exec(candidate)
          if (!match) continue
          cases.push({
            id: nextId(`tw-opacity-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.p-\\[8px\\] { padding: 8px; }\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['bg-white', 'p-[8px]'],
              children: [{ kind: 'block', classes: ['w-8', 'h-8', 'bg-[#1d4ed8]', candidate] }],
            },
          })
          mappedAny = true
        }
      }
      // 14.5 Rounded corners
      else if (ROUNDED_TESTS.has(rec.test)) {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          const isNone = candidate.endsWith('-none')
          const isSm = candidate.endsWith('-sm')
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            maxAeRatio: isNone ? undefined : isSm ? 0.0003 : 0.0012,
            theme,
            css: `.p-\\[8px\\] { padding: 8px; }\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['bg-white', 'p-[8px]'],
              children: [{ kind: 'block', classes: ['w-12', 'h-8', 'bg-[#1d4ed8]', candidate] }],
            },
          })
          mappedAny = true
        }
      }
      // 14.6 Borders (all sides, custom default width, styles)
      else if (
        rec.test in BORDER_SIDE_TESTS ||
        rec.test === 'border with custom default border width'
      ) {
        const info = BORDER_SIDE_TESTS[rec.test] ?? BORDER_SIDE_TESTS['border-*']
        const prefix = info.prefix
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate !== prefix && !candidate.startsWith(`${prefix}-`)) continue
          const arg = candidate === prefix ? '' : candidate.slice(prefix.length + 1)
          const widthPx = parseLineWidthPx(arg, theme, '--default-border-width')
          if (widthPx !== null && widthPx >= 0) {
            const boxSize = widthPx > 20 ? widthPx * 2 + 24 : 48
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: rec.css,
              root: {
                kind: 'block',
                classes: [pxClass('w', boxSize), pxClass('h', boxSize), 'bg-[#dbeafe]', candidate],
              },
            })
            mappedAny = true
          } else if (arg && isSupportedColorArg(arg, theme, ['border-color'])) {
            const baseWidthClass = `${prefix}-4`
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.p-\\[8px\\] { padding: 8px; } .${baseWidthClass} { ${info.cssWidth} }\n${rec.css}`,
              root: {
                kind: 'block',
                classes: ['bg-white', 'p-[8px]'],
                children: [
                  {
                    kind: 'block',
                    classes: ['w-12', 'h-12', 'bg-[#dbeafe]', baseWidthClass, candidate],
                  },
                ],
              },
            })
            mappedAny = true
          }
        }
      } else if (rec.test === 'border-style') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          const styleName = candidate.slice('border-'.length)
          if (!LINE_STYLES.has(styleName)) continue
          const isUaDash = styleName === 'dashed' || styleName === 'dotted'
          cases.push({
            id: nextId(`tw-border-style-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            uaDashBandRects: isUaDash
              ? [
                  [0, 0, 60, 6],
                  [0, 42, 60, 48],
                  [0, 0, 6, 48],
                  [54, 0, 60, 48],
                ]
              : undefined,
            theme,
            css: `.border-6 { border-width: 6px; }\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['w-15', 'h-12', 'bg-[#dbeafe]', 'border-6', candidate],
            },
          })
          mappedAny = true
        }
      }
      // 14.7 Outline & Outline-offset
      else if (rec.test === 'outline') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          const arg = candidate === 'outline' ? '' : candidate.slice('outline-'.length)
          const isStyle = LINE_STYLES.has(arg)
          const widthPx = isStyle ? null : parseLineWidthPx(arg, theme, '--default-outline-width')
          const isColor =
            !isStyle &&
            widthPx === null &&
            arg !== '' &&
            isSupportedColorArg(arg, theme, ['outline-color'])
          if (!isStyle && widthPx === null && !isColor) continue

          const classes = widthPx !== null ? [candidate] : ['outline-6', candidate]
          const baseCss =
            widthPx !== null
              ? ''
              : '.outline-6 { outline-style: var(--tw-outline-style); outline-width: 6px; }'
          const isFractionalWidth = widthPx !== null && !Number.isInteger(widthPx)
          const isUaDash = arg === 'dashed' || arg === 'dotted'
          cases.push({
            id: nextId(`tw-outline-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            scale: isFractionalWidth ? 2 : undefined,
            // Blink floors non-integer outline-width >= 1px (e.g. 1.5px -> 1px) even at DPR=2,
            // while native renderers accurately draw 1.5pt (3 device px).
            maxAeRatio: isFractionalWidth ? 0.012 : undefined,
            uaDashBandRects: isUaDash
              ? [
                  [18, 18, 78, 24],
                  [18, 60, 78, 66],
                  [18, 18, 24, 66],
                  [72, 18, 78, 66],
                ]
              : undefined,
            theme,
            css: `.p-\\[24px\\] { padding: 24px; } ${baseCss}\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['bg-white', 'p-[24px]'],
              children: [{ kind: 'block', classes: ['w-12', 'h-9', 'bg-[#dbeafe]', ...classes] }],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'outline-offset') {
        for (const candidate of rec.candidates) {
          if (!/^-?outline-offset-\d+$/.test(candidate)) continue
          cases.push({
            id: nextId(`tw-outline-offset-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.p-\\[24px\\] { padding: 24px; } .outline-2 { outline-style: solid; outline-width: 2px; }\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['bg-white', 'p-[24px]'],
              children: [
                { kind: 'block', classes: ['w-12', 'h-9', 'bg-[#dbeafe]', 'outline-2', candidate] },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 14.8 Ring & Inset-ring
      else if (rec.test === 'ring' || rec.test === 'inset-ring') {
        const isInset = rec.test === 'inset-ring'
        const prefix = isInset ? 'inset-ring' : 'ring'
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          const arg = candidate === prefix ? '' : candidate.slice(prefix.length + 1)
          const isInsetFlag = !isInset && candidate === 'ring-inset'
          const widthPx = isInsetFlag
            ? null
            : parseLineWidthPx(
                arg,
                theme,
                isInset ? '--default-inset-ring-width' : '--default-ring-width',
              )
          const isColor =
            !isInsetFlag &&
            widthPx === null &&
            arg !== '' &&
            isSupportedColorArg(arg, theme, [`${prefix}-color`])
          if (!isInsetFlag && widthPx === null && !isColor) continue

          const classes = widthPx !== null ? [candidate] : [`${prefix}-4`, candidate]
          const baseCss =
            widthPx !== null
              ? ''
              : isInset
                ? '.inset-ring-4 { --tw-inset-ring-shadow: inset 0 0 0 4px var(--tw-inset-ring-color, currentcolor); box-shadow: var(--tw-inset-shadow), var(--tw-inset-ring-shadow), var(--tw-ring-offset-shadow), var(--tw-ring-shadow), var(--tw-shadow); }'
                : '.ring-4 { --tw-ring-shadow: var(--tw-ring-inset,) 0 0 0 calc(4px + var(--tw-ring-offset-width)) var(--tw-ring-color, currentcolor); box-shadow: var(--tw-inset-shadow), var(--tw-inset-ring-shadow), var(--tw-ring-offset-shadow), var(--tw-ring-shadow), var(--tw-shadow); }'
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.p-\\[24px\\] { padding: 24px; } ${baseCss}\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['bg-white', 'p-[24px]'],
              children: [{ kind: 'block', classes: ['w-12', 'h-9', 'bg-[#dbeafe]', ...classes] }],
            },
          })
          mappedAny = true
        }
      }
      // 14.9 Divide
      else if (
        rec.test === 'divide-x' ||
        rec.test === 'divide-x with custom default border width' ||
        rec.test === 'divide-y' ||
        rec.test === 'divide-y with custom default border width' ||
        rec.test === 'divide-x-reverse' ||
        rec.test === 'divide-y-reverse' ||
        rec.test === 'divide-style' ||
        rec.test === 'divide-color'
      ) {
        const isY = rec.test.startsWith('divide-y')
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (rec.test === 'divide-style') {
            const styleName = candidate.slice('divide-'.length)
            if (!LINE_STYLES.has(styleName)) continue
          } else if (rec.test === 'divide-color') {
            const arg = candidate.slice('divide-'.length)
            if (!isSupportedColorArg(arg, theme, ['border-color'])) continue
          }
          const isBig = candidate.endsWith('-123')
          const cellW = !isY && isBig ? 140 : 32
          const cellH = rec.test === 'divide-style' ? 48 : isY && isBig ? 140 : 24
          const needsBaseWidth =
            rec.test === 'divide-x-reverse' ||
            rec.test === 'divide-y-reverse' ||
            rec.test === 'divide-style' ||
            rec.test === 'divide-color'
          const baseClasses: string[] = isY ? ['flex', 'flex-col'] : ['flex']
          let baseCss = isY
            ? '.flex { display: flex; } .flex-col { flex-direction: column; }'
            : '.flex { display: flex; }'
          if (needsBaseWidth) {
            if (isY) {
              baseClasses.push('divide-y-6')
              baseCss +=
                ' :where(.divide-y-6 > :not(:last-child)) { --tw-divide-y-reverse: 0; border-width: 0; border-style: solid; border-color: currentColor; border-bottom-style: var(--tw-border-style, solid); border-top-style: var(--tw-border-style, solid); border-top-width: calc(6px * var(--tw-divide-y-reverse)); border-bottom-width: calc(6px * calc(1 - var(--tw-divide-y-reverse))); }'
            } else {
              baseClasses.push('divide-x-6')
              baseCss +=
                ' :where(.divide-x-6 > :not(:last-child)) { --tw-divide-x-reverse: 0; border-width: 0; border-style: solid; border-color: currentColor; border-inline-style: var(--tw-border-style, solid); border-inline-start-width: calc(6px * var(--tw-divide-x-reverse)); border-inline-end-width: calc(6px * calc(1 - var(--tw-divide-x-reverse))); }'
            }
          }
          baseClasses.push(candidate)
          const isUaDash =
            rec.test === 'divide-style' &&
            (candidate === 'divide-dashed' || candidate === 'divide-dotted')
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            uaDashBandRects: isUaDash
              ? [
                  [26, 0, 32, cellH],
                  [58, 0, 64, cellH],
                ]
              : undefined,
            theme,
            css: `${baseCss}\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: filterDisplayClasses('flex', ['bg-white', ...baseClasses]),
              children: [
                {
                  kind: 'block',
                  classes: [pxClass('w', cellW), pxClass('h', cellH), 'bg-[#dbeafe]'],
                },
                {
                  kind: 'block',
                  classes: [pxClass('w', cellW), pxClass('h', cellH), 'bg-[#bfdbfe]'],
                },
                {
                  kind: 'block',
                  classes: [pxClass('w', cellW), pxClass('h', cellH), 'bg-[#93c5fd]'],
                },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 15. Flex-wrap
      else if (rec.test === 'flex-wrap') {
        for (const candidate of rec.candidates) {
          if (!FLEX_WRAP_CANDIDATES.has(candidate)) continue
          cases.push({
            id: nextId(`tw-flex-wrap-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['w-24', 'bg-slate-100', candidate],
              children: [
                { kind: 'block', classes: ['w-10', 'h-5', 'bg-red-500'] },
                { kind: 'block', classes: ['w-10', 'h-5', 'bg-[#22c55e]'] },
                { kind: 'block', classes: ['w-10', 'h-5', 'bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 16. Gap (gap-x / gap-y are handled by buildEffectsCases)
      else if (rec.test === 'gap') {
        for (const candidate of rec.candidates) {
          const match = GAP_CANDIDATE_RE.exec(candidate)
          if (!match) continue
          const px = parseLengthPx(match[1], theme)
          if (px === null || !Number.isFinite(px) || px < 0) continue

          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .flex-wrap { flex-wrap: wrap; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['w-24', 'bg-slate-100', 'flex-wrap', candidate],
              children: [
                { kind: 'block', classes: ['w-8', 'h-5', 'bg-red-500'] },
                { kind: 'block', classes: ['w-8', 'h-5', 'bg-[#22c55e]'] },
                { kind: 'block', classes: ['w-8', 'h-5', 'bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 17. Flex direction
      else if (rec.test === 'flex-direction') {
        for (const candidate of rec.candidates) {
          if (!['flex-row', 'flex-row-reverse', 'flex-col', 'flex-col-reverse'].includes(candidate))
            continue
          cases.push({
            id: nextId(`tw-flex-direction-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['w-24', 'h-24', 'bg-slate-100', candidate],
              children: [
                { kind: 'block', classes: ['w-6', 'h-4', 'bg-red-500'] },
                { kind: 'block', classes: ['w-6', 'h-4', 'bg-[#22c55e]'] },
                { kind: 'block', classes: ['w-6', 'h-4', 'bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 18. Flex shorthand, grow, shrink, basis, order
      else if (rec.test === 'flex') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          const isOverflow = candidate === 'flex-initial' || candidate === 'flex-none'
          const isRatio = candidate === 'flex-99' || candidate === 'flex-[123]'
          const containerW = isRatio ? 200 : 120
          cases.push({
            id: nextId(`tw-flex-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .flex-1 { flex: 1; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: [pxClass('w', containerW), 'h-8', 'bg-slate-100'],
              children: isRatio
                ? [
                    { kind: 'block', classes: ['h-5', 'bg-red-500', candidate] },
                    { kind: 'block', classes: ['h-5', 'bg-blue-500', 'flex-1'] },
                  ]
                : isOverflow
                  ? [
                      { kind: 'block', classes: ['w-15', 'h-5', 'bg-red-500', candidate] },
                      { kind: 'block', classes: ['w-20', 'h-5', 'bg-blue-500'] },
                    ]
                  : [
                      { kind: 'block', classes: ['w-7.5', 'h-5', 'bg-red-500', candidate] },
                      { kind: 'block', classes: ['w-7.5', 'h-5', 'bg-blue-500'] },
                    ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'flex-grow') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          cases.push({
            id: nextId(`tw-flex-grow-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .grow { flex-grow: 1; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['w-40', 'h-8', 'bg-slate-100'],
              children: [
                { kind: 'block', classes: ['w-6', 'h-5', 'bg-red-500', candidate] },
                { kind: 'block', classes: ['w-6', 'h-5', 'bg-blue-500', 'grow'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'flex-shrink') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          cases.push({
            id: nextId(`tw-flex-shrink-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['w-24', 'h-8', 'bg-slate-100'],
              children: [
                { kind: 'block', classes: ['w-16', 'h-5', 'bg-red-500', candidate] },
                { kind: 'block', classes: ['w-16', 'h-5', 'bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'flex-basis') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          const arg = candidate.slice('basis-'.length)
          const px = parseLengthPx(arg, theme, ['container'])
          const containerW = px !== null && px > 144 ? Math.ceil(px) + 48 : 144
          cases.push({
            id: nextId(`tw-flex-basis-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .shrink-0 { flex-shrink: 0; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: [pxClass('w', containerW), 'h-8', 'bg-slate-100'],
              children: [
                {
                  kind: 'block',
                  classes: ['h-5', 'bg-red-500', 'shrink-0', candidate],
                  children: [{ kind: 'block', classes: ['w-6', 'h-5', 'bg-[#1d4ed8]'] }],
                },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'order') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate.includes('var(')) continue
          cases.push({
            id: nextId(`tw-order-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .order-2 { order: 2; } .order-10 { order: 10; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['w-24', 'h-8', 'bg-slate-100'],
              children: [
                { kind: 'block', classes: ['w-6', 'h-5', 'bg-red-500', 'order-2'] },
                { kind: 'block', classes: ['w-6', 'h-5', 'bg-[#22c55e]', candidate] },
                { kind: 'block', classes: ['w-6', 'h-5', 'bg-blue-500', 'order-10'] },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 19. Flex/Grid Alignment: justify, items, align-content, self
      else if (rec.test === 'justify') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          const isSafe = candidate.endsWith('-safe')
          const containerW = isSafe ? 48 : 120
          cases.push({
            id: nextId(`tw-justify-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .shrink-0 { flex-shrink: 0; } .overflow-hidden { overflow: hidden; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: filterDisplayClasses('flex', [
                pxClass('w', containerW),
                'h-8',
                'bg-slate-100',
                ...(isSafe ? ['flex', 'overflow-hidden', candidate] : ['flex', candidate]),
              ]),
              children: [
                { kind: 'block', classes: ['w-6', 'h-5', 'bg-red-500', 'shrink-0'] },
                { kind: 'block', classes: ['w-6', 'h-5', 'bg-[#22c55e]', 'shrink-0'] },
                { kind: 'block', classes: ['w-6', 'h-5', 'bg-blue-500', 'shrink-0'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'items') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate.includes('baseline')) continue
          const isSafe = candidate.endsWith('-safe')
          cases.push({
            id: nextId(`tw-items-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .overflow-hidden { overflow: hidden; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: filterDisplayClasses('flex', [
                'w-24',
                isSafe ? 'h-6' : 'h-16',
                'bg-slate-100',
                ...(isSafe ? ['flex', 'overflow-hidden', candidate] : ['flex', candidate]),
              ]),
              children:
                candidate === 'items-stretch'
                  ? [
                      {
                        kind: 'block',
                        classes: ['bg-red-500'],
                        children: [{ kind: 'block', classes: ['w-6', 'h-4', 'bg-[#b91c1c]'] }],
                      },
                      { kind: 'block', classes: ['w-6', 'h-8', 'bg-blue-500'] },
                    ]
                  : [
                      { kind: 'block', classes: ['w-6', isSafe ? 'h-10' : 'h-4', 'bg-red-500'] },
                      { kind: 'block', classes: ['w-6', 'h-8', 'bg-blue-500'] },
                    ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'align-content') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate.includes('baseline')) continue
          const isSafe = candidate.endsWith('-safe')
          cases.push({
            id: nextId(`tw-align-content-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .flex-wrap { flex-wrap: wrap; } .overflow-hidden { overflow: hidden; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: filterDisplayClasses('flex', [
                'w-18',
                isSafe ? 'h-6' : 'h-23',
                'bg-slate-100',
                ...(isSafe
                  ? ['flex', 'flex-wrap', 'overflow-hidden', candidate]
                  : ['flex', 'flex-wrap', candidate]),
              ]),
              children: [
                { kind: 'block', classes: ['w-8', 'h-4', 'bg-red-500'] },
                { kind: 'block', classes: ['w-8', 'h-4', 'bg-[#22c55e]'] },
                { kind: 'block', classes: ['w-8', 'h-4', 'bg-blue-500'] },
                { kind: 'block', classes: ['w-8', 'h-4', 'bg-amber-500'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'self') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate.includes('baseline')) continue
          const isSafe = candidate.endsWith('-safe')
          cases.push({
            id: nextId(`tw-self-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .items-start { align-items: flex-start; } .overflow-hidden { overflow: hidden; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: filterDisplayClasses('flex', [
                'w-24',
                isSafe ? 'h-6' : 'h-16',
                'bg-slate-100',
                ...(isSafe ? ['flex', 'items-start', 'overflow-hidden'] : ['flex', 'items-start']),
              ]),
              children: [
                { kind: 'block', classes: ['w-6', 'h-4', 'bg-red-500'] },
                candidate === 'self-stretch'
                  ? {
                      kind: 'block',
                      classes: ['bg-blue-500', candidate],
                      children: [{ kind: 'block', classes: ['w-6', 'h-4', 'bg-[#1d4ed8]'] }],
                    }
                  : {
                      kind: 'block',
                      classes: ['w-6', isSafe ? 'h-10' : 'h-5', 'bg-blue-500', candidate],
                    },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 20. Space-x & Space-y
      else if (rec.test === 'space-x' || rec.test === 'space-y') {
        const isY = rec.test === 'space-y'
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate.includes('var(')) continue
          const isRev = candidate.endsWith('-reverse')
          const baseClasses = isY ? ['flex', 'flex-col'] : ['flex']
          let baseCss = isY
            ? '.flex { display: flex; } .flex-col { flex-direction: column; } .p-\\[16px\\] { padding: 16px; }'
            : '.flex { display: flex; } .p-\\[16px\\] { padding: 16px; }'
          if (isRev) {
            if (isY) {
              baseClasses.push('space-y-4')
              baseCss +=
                ' :where(.space-y-4 > :not(:last-child)) { --tw-space-y-reverse: 0; margin-block-start: calc(16px * var(--tw-space-y-reverse)); margin-block-end: calc(16px * calc(1 - var(--tw-space-y-reverse))); }'
            } else {
              baseClasses.push('space-x-4')
              baseCss +=
                ' :where(.space-x-4 > :not(:last-child)) { --tw-space-x-reverse: 0; margin-inline-start: calc(16px * var(--tw-space-x-reverse)); margin-inline-end: calc(16px * calc(1 - var(--tw-space-x-reverse))); }'
            }
          }
          baseClasses.push(candidate)
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `${baseCss}\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['bg-white', 'p-[16px]'],
              children: [
                {
                  kind: 'flex',
                  classes: filterDisplayClasses('flex', ['bg-slate-100', ...baseClasses]),
                  children: [
                    { kind: 'block', classes: ['w-6', 'h-5', 'bg-red-500'] },
                    { kind: 'block', classes: ['w-6', 'h-5', 'bg-[#22c55e]'] },
                    { kind: 'block', classes: ['w-6', 'h-5', 'bg-blue-500'] },
                  ],
                },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 21. Grid: grid-cols, grid-rows, grid-flow, auto-cols, auto-rows, col*, row*, place-*, justify-items, justify-self
      else if (rec.test === 'grid-cols') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate === 'grid-cols-subgrid') {
            cases.push({
              id: nextId(`tw-grid-cols-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.grid { display: grid; } .grid-cols-3 { grid-template-columns: repeat(3, minmax(0, 1fr)); } .col-span-2 { grid-column: span 2 / span 2; } .gap-2 { gap: 8px; }\n${rec.css}`,
              root: {
                kind: 'grid',
                classes: ['w-34', 'bg-slate-100', 'grid-cols-3', 'gap-2'],
                children: [
                  { kind: 'block', classes: ['h-5', 'bg-red-500'] },
                  {
                    kind: 'grid',
                    classes: ['bg-[#dbeafe]', 'col-span-2', candidate],
                    children: [
                      { kind: 'block', classes: ['h-5', 'bg-[#22c55e]'] },
                      { kind: 'block', classes: ['h-5', 'bg-blue-500'] },
                    ],
                  },
                ],
              },
            })
            mappedAny = true
            continue
          }
          const is99 = candidate === 'grid-cols-99'
          const width = is99 ? 198 : candidate === 'grid-cols-12' ? 120 : 160
          cases.push({
            id: nextId(`tw-grid-cols-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.grid { display: grid; }\n${rec.css}`,
            root: {
              kind: 'grid',
              classes: [pxClass('w', width), 'bg-slate-100', candidate],
              children: [
                { kind: 'block', classes: ['h-5', 'bg-red-500'] },
                { kind: 'block', classes: ['h-5', 'bg-[#22c55e]'] },
                { kind: 'block', classes: ['h-5', 'bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'grid-rows') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate === 'grid-rows-subgrid') {
            cases.push({
              id: nextId(`tw-grid-rows-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.grid { display: grid; } .grid-cols-2 { grid-template-columns: repeat(2, minmax(0, 1fr)); } .grid-rows-3 { grid-template-rows: repeat(3, minmax(0, 1fr)); } .row-span-2 { grid-row: span 2 / span 2; } .gap-2 { gap: 8px; }\n${rec.css}`,
              root: {
                kind: 'grid',
                classes: ['w-24', 'h-26.5', 'bg-slate-100', 'grid-cols-2', 'grid-rows-3', 'gap-2'],
                children: [
                  { kind: 'block', classes: ['bg-red-500'] },
                  {
                    kind: 'grid',
                    classes: ['bg-[#dbeafe]', 'row-span-2', candidate],
                    children: [
                      { kind: 'block', classes: ['bg-[#22c55e]'] },
                      { kind: 'block', classes: ['bg-blue-500'] },
                    ],
                  },
                ],
              },
            })
            mappedAny = true
            continue
          }
          const is99 = candidate === 'grid-rows-99'
          const height = is99 ? 198 : candidate === 'grid-rows-12' ? 120 : 160
          cases.push({
            id: nextId(`tw-grid-rows-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.grid { display: grid; } .grid-cols-2 { grid-template-columns: repeat(2, minmax(0, 1fr)); }\n${rec.css}`,
            root: {
              kind: 'grid',
              classes: ['w-24', pxClass('h', height), 'bg-slate-100', 'grid-cols-2', candidate],
              children: [
                { kind: 'block', classes: ['bg-red-500'] },
                { kind: 'block', classes: ['bg-[#22c55e]'] },
                { kind: 'block', classes: ['bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'grid-flow') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          cases.push({
            id: nextId(`tw-grid-flow-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.grid { display: grid; } .grid-cols-3 { grid-template-columns: repeat(3, minmax(0, 1fr)); } .grid-rows-2 { grid-template-rows: repeat(2, minmax(0, 1fr)); } .col-span-2 { grid-column: span 2 / span 2; }\n${rec.css}`,
            root: {
              kind: 'grid',
              classes: ['w-30', 'h-16', 'bg-slate-100', 'grid-cols-3', 'grid-rows-2', candidate],
              children: [
                { kind: 'block', classes: ['bg-red-500', 'col-span-2'] },
                { kind: 'block', classes: ['bg-[#22c55e]', 'col-span-2'] },
                { kind: 'block', classes: ['bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'auto-cols' || rec.test === 'auto-rows') {
        const isCols = rec.test === 'auto-cols'
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: isCols
              ? `.grid { display: grid; } .grid-flow-col { grid-auto-flow: column; }\n${rec.css}`
              : `.grid { display: grid; } .grid-flow-row { grid-auto-flow: row; }\n${rec.css}`,
            root: {
              kind: 'grid',
              classes: [
                ...(isCols ? ['w-40', 'h-8', 'bg-slate-100'] : ['w-16', 'h-40', 'bg-slate-100']),
                isCols ? 'grid-flow-col' : 'grid-flow-row',
                candidate,
              ],
              children: [
                {
                  kind: 'block',
                  classes: ['bg-red-500'],
                  children: [{ kind: 'block', classes: ['w-5', 'h-4', 'bg-[#b91c1c]'] }],
                },
                {
                  kind: 'block',
                  classes: ['bg-blue-500'],
                  children: [{ kind: 'block', classes: ['w-8', 'h-6', 'bg-[#1d4ed8]'] }],
                },
              ],
            },
          })
          mappedAny = true
        }
      } else if (
        ['col', 'col-start', 'col-end', 'row', 'row-start', 'row-end'].includes(rec.test)
      ) {
        const isRow = rec.test.startsWith('row')
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (
            candidate.includes('var(') ||
            candidate.includes('custom') ||
            candidate.includes('123') ||
            candidate.includes('99')
          )
            continue
          const needsMany =
            candidate.includes('17') || candidate.includes('11') || candidate.includes('12')
          const count = needsMany ? 18 : 6
          const trackClass = isRow ? `grid-rows-${count}` : `grid-cols-${count}`
          const trackCss = isRow
            ? `.${trackClass} { grid-template-rows: repeat(${count}, minmax(0, 1fr)); }`
            : `.${trackClass} { grid-template-columns: repeat(${count}, minmax(0, 1fr)); }`
          const size = needsMany ? 180 : 120
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.grid { display: grid; } ${trackCss}\n${rec.css}`,
            root: {
              kind: 'grid',
              classes: [
                ...(isRow
                  ? ['w-12', pxClass('h', size), 'bg-slate-100']
                  : [pxClass('w', size), 'h-12', 'bg-slate-100']),
                trackClass,
              ],
              children: [
                { kind: 'block', classes: ['bg-red-500', candidate] },
                { kind: 'block', classes: ['bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'place-content') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate.includes('baseline')) continue
          const isSafe = candidate.endsWith('-safe')
          cases.push({
            id: nextId(`tw-place-content-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.grid { display: grid; } .grid-cols-\\[24px_24px\\] { grid-template-columns: 24px 24px; } .grid-rows-\\[16px_16px\\] { grid-template-rows: 16px 16px; } .overflow-hidden { overflow: hidden; }\n${rec.css}`,
            root: {
              kind: 'grid',
              classes: filterDisplayClasses('grid', [
                ...(isSafe ? ['w-8', 'h-6', 'bg-slate-100'] : ['w-24', 'h-20', 'bg-slate-100']),
                ...(isSafe
                  ? [
                      'grid',
                      'grid-cols-[24px_24px]',
                      'grid-rows-[16px_16px]',
                      'overflow-hidden',
                      candidate,
                    ]
                  : ['grid', 'grid-cols-[24px_24px]', 'grid-rows-[16px_16px]', candidate]),
              ]),
              children: [
                { kind: 'block', classes: ['w-6', 'h-4', 'bg-red-500'] },
                { kind: 'block', classes: ['w-6', 'h-4', 'bg-[#22c55e]'] },
                { kind: 'block', classes: ['w-6', 'h-4', 'bg-blue-500'] },
                { kind: 'block', classes: ['w-6', 'h-4', 'bg-amber-500'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'place-items' || rec.test === 'justify-items') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate.includes('baseline')) continue
          const isSafe = candidate.endsWith('-safe')
          const isStretch = candidate.endsWith('-stretch')
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.grid { display: grid; } .grid-cols-2 { grid-template-columns: repeat(2, minmax(0, 1fr)); } .overflow-hidden { overflow: hidden; }\n${rec.css}`,
            root: {
              kind: 'grid',
              classes: filterDisplayClasses('grid', [
                ...(isSafe ? ['w-12', 'h-6', 'bg-slate-100'] : ['w-24', 'h-16', 'bg-slate-100']),
                ...(isSafe
                  ? ['grid', 'grid-cols-2', 'overflow-hidden', candidate]
                  : ['grid', 'grid-cols-2', candidate]),
              ]),
              children: isStretch
                ? [
                    {
                      kind: 'block',
                      classes: ['bg-red-500'],
                      children: [{ kind: 'block', classes: ['w-4', 'h-4', 'bg-[#b91c1c]'] }],
                    },
                    {
                      kind: 'block',
                      classes: ['bg-blue-500'],
                      children: [{ kind: 'block', classes: ['w-4', 'h-4', 'bg-[#1d4ed8]'] }],
                    },
                  ]
                : [
                    {
                      kind: 'block',
                      classes: [isSafe ? 'w-8' : 'w-5', isSafe ? 'h-8' : 'h-5', 'bg-red-500'],
                    },
                    { kind: 'block', classes: ['w-5', 'h-5', 'bg-blue-500'] },
                  ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'place-self' || rec.test === 'justify-self') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          if (candidate.includes('baseline')) continue
          const isSafe = candidate.endsWith('-safe')
          const isStretch = candidate.endsWith('-stretch') || candidate.endsWith('-auto')
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.grid { display: grid; } .grid-cols-2 { grid-template-columns: repeat(2, minmax(0, 1fr)); } .overflow-hidden { overflow: hidden; }\n${rec.css}`,
            root: {
              kind: 'grid',
              classes: filterDisplayClasses('grid', [
                ...(isSafe ? ['w-12', 'h-6', 'bg-slate-100'] : ['w-24', 'h-16', 'bg-slate-100']),
                ...(isSafe ? ['grid', 'grid-cols-2', 'overflow-hidden'] : ['grid', 'grid-cols-2']),
              ]),
              children: [
                isStretch
                  ? {
                      kind: 'block',
                      classes: ['bg-red-500', candidate],
                      children: [{ kind: 'block', classes: ['w-4', 'h-4', 'bg-[#b91c1c]'] }],
                    }
                  : {
                      kind: 'block',
                      classes: [
                        isSafe ? 'w-8' : 'w-5',
                        isSafe ? 'h-8' : 'h-5',
                        'bg-red-500',
                        candidate,
                      ],
                    },
                { kind: 'block', classes: ['w-5', 'h-5', 'bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 22. Visibility, Display, Isolation, Overflow, Z-index, Position, Inset*
      else if (rec.test === 'visibility') {
        for (const candidate of rec.candidates) {
          if (!['visible', 'invisible', 'collapse'].includes(candidate)) continue
          cases.push({
            id: nextId(`tw-visibility-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['bg-slate-100'],
              children: [
                { kind: 'block', classes: ['w-6', 'h-6', 'bg-red-500'] },
                { kind: 'block', classes: ['w-6', 'h-6', 'bg-[#22c55e]', candidate] },
                { kind: 'block', classes: ['w-6', 'h-6', 'bg-blue-500'] },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'display') {
        for (const candidate of rec.candidates) {
          if (!['block', 'flex', 'grid', 'hidden'].includes(candidate)) continue
          if (candidate === 'hidden') {
            cases.push({
              id: nextId('tw-display-hidden'),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.flex { display: flex; }\n${rec.css}`,
              root: {
                kind: 'flex',
                classes: ['bg-slate-100'],
                children: [
                  { kind: 'block', classes: ['w-6', 'h-6', 'bg-red-500'] },
                  { kind: 'block', classes: ['w-6', 'h-6', 'bg-[#22c55e]', 'hidden'] },
                  { kind: 'block', classes: ['w-6', 'h-6', 'bg-blue-500'] },
                ],
              },
            })
          } else {
            cases.push({
              id: nextId(`tw-display-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: rec.css,
              root: {
                kind: candidate === 'flex' ? 'flex' : candidate === 'grid' ? 'grid' : 'block',
                classes:
                  candidate === 'block'
                    ? ['w-18', 'bg-slate-100', 'block']
                    : ['w-18', 'bg-slate-100'],
                children: [
                  { kind: 'block', classes: ['w-6', 'h-5', 'bg-red-500'] },
                  { kind: 'block', classes: ['w-6', 'h-5', 'bg-blue-500'] },
                ],
              },
            })
          }
          mappedAny = true
        }
      } else if (rec.test === 'isolation') {
        for (const candidate of rec.candidates) {
          if (!['isolate', 'isolation-auto'].includes(candidate)) continue
          cases.push({
            id: nextId(`tw-isolation-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: rec.css,
            root: { kind: 'block', classes: ['w-12', 'h-8', 'bg-[#1d4ed8]', candidate] },
          })
          mappedAny = true
        }
      } else if (rec.test === 'overflow') {
        for (const candidate of rec.candidates) {
          if (
            !candidate.endsWith('-hidden') &&
            !candidate.endsWith('-clip') &&
            !candidate.endsWith('-visible')
          )
            continue
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.p-\\[16px\\] { padding: 16px; }\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['w-24', 'h-20', 'bg-white', 'p-[16px]'],
              children: [
                {
                  kind: 'block',
                  classes: ['w-10', 'h-8', 'bg-[#dbeafe]', candidate],
                  children: [{ kind: 'block', classes: ['w-16', 'h-12', 'bg-[#1d4ed8]'] }],
                },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'z-index') {
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate) || candidate.includes('var(')) continue
          cases.push({
            id: nextId(`tw-z-index-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .relative { position: relative; } .isolate { isolation: isolate; } .absolute { position: absolute; } .top-0 { top: 0; } .left-0 { left: 0; } .top-4 { top: 16px; } .left-4 { left: 16px; } .z-0 { z-index: 0; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['w-16', 'h-16', 'bg-slate-100', 'relative', 'isolate'],
              children: [
                {
                  kind: 'block',
                  classes: ['w-8', 'h-8', 'bg-red-500', 'absolute', 'top-4', 'left-4', candidate],
                },
                {
                  kind: 'block',
                  classes: ['w-8', 'h-8', 'bg-[#1d4ed8]', 'absolute', 'top-0', 'left-0', 'z-0'],
                },
              ],
            },
          })
          mappedAny = true
        }
      } else if (rec.test === 'position') {
        for (const candidate of rec.candidates) {
          if (!['static', 'relative', 'absolute'].includes(candidate)) continue
          cases.push({
            id: nextId(`tw-position-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .relative { position: relative; } .top-4 { top: 16px; } .left-4 { left: 16px; }\n${rec.css}`,
            root: {
              kind: 'flex',
              classes: ['w-24', 'h-16', 'bg-slate-100', 'relative'],
              children: [
                { kind: 'block', classes: ['w-6', 'h-6', 'bg-red-500'] },
                {
                  kind: 'block',
                  classes: [
                    'w-6',
                    'h-6',
                    'bg-[#1d4ed8]',
                    ...(candidate === 'static' ? [candidate] : [candidate, 'top-4', 'left-4']),
                  ],
                },
              ],
            },
          })
          mappedAny = true
        }
      } else if (
        [
          'inset',
          'inset-x',
          'inset-y',
          'inset-s',
          'inset-e',
          'inset-bs',
          'inset-be',
          'top',
          'right',
          'bottom',
          'left',
        ].includes(rec.test)
      ) {
        const prefix = rec.test
        for (const candidate of rec.candidates) {
          if (!cssContainsCandidate(rec.css, candidate)) continue
          const isNeg = candidate.startsWith('-')
          const body = isNeg ? candidate.slice(1) : candidate
          if (!body.startsWith(`${prefix}-`)) continue
          const arg = body.slice(prefix.length + 1)
          if (arg === 'auto') {
            cases.push({
              id: nextId(`tw-${rec.test}-${candidate}`),
              source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
              direction: 'ltr',
              theme,
              css: `.p-\\[24px\\] { padding: 24px; } .flex { display: flex; } .relative { position: relative; } .absolute { position: absolute; }\n${rec.css}`,
              root: {
                kind: 'block',
                classes: ['bg-white', 'p-[24px]'],
                children: [
                  {
                    kind: 'flex',
                    classes: ['w-24', 'h-16', 'bg-slate-100', 'relative'],
                    children: [
                      {
                        kind: 'block',
                        classes: ['w-6', 'h-5', 'bg-[#1d4ed8]', 'absolute', candidate],
                      },
                    ],
                  },
                ],
              },
            })
            mappedAny = true
            continue
          }
          const px = parseLengthPx(arg, theme)
          if (px === null || px < 0 || px > 24) continue
          // For inset / inset-x / inset-y, both opposite edges are set so omit that axis size so it stretches cleanly
          const stretchesX = prefix === 'inset' || prefix === 'inset-x'
          const stretchesY = prefix === 'inset' || prefix === 'inset-y'
          const childClasses = ['bg-[#1d4ed8]']
          if (!stretchesX) childClasses.push('w-6')
          if (!stretchesY) childClasses.push('h-5')
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.p-\\[24px\\] { padding: 24px; } .flex { display: flex; } .relative { position: relative; } .absolute { position: absolute; }\n${rec.css}`,
            root: {
              kind: 'block',
              classes: ['bg-white', 'p-[24px]'],
              children: [
                {
                  kind: 'flex',
                  classes: ['w-24', 'h-16', 'bg-slate-100', 'relative'],
                  children: [{ kind: 'block', classes: [...childClasses, 'absolute', candidate] }],
                },
              ],
            },
          })
          mappedAny = true
        }
      }
      const effectCases = buildEffectsCases(rec, theme, {
        nextId,
        cssContainsCandidate,
        parseLengthPx,
        isSupportedColorArg,
      })
      if (effectCases.length > 0) {
        cases.push(...effectCases)
        mappedAny = true
      }
    } else if (rec.file === 'packages/tailwindcss/src/variants.test.ts') {
      const varCases = buildVariantsCases(rec, theme, {
        nextId,
        cssContainsCandidate,
      })
      if (varCases.length > 0) {
        cases.push(...varCases)
        mappedAny = true
      }
    }

    if (!mappedAny) {
      unmapped.push({ file: rec.file, test: rec.test, candidates: rec.candidates })
    }
  }

  return { cases, unmapped }
}

type IsolatedCssBuilder = (
  candidates: Iterable<string>,
  theme?: Record<string, string>,
) => Promise<string>

function createIsolatedCssBuilder(compile: TailwindCompile): IsolatedCssBuilder {
  const stylesheetCache = new Map<string, string>()
  const cssCache = new Map<string, string>()

  const loadStylesheet = async (id: string, base: string) => {
    const clean = id.startsWith('tailwindcss/') ? id.slice('tailwindcss/'.length) : id
    const target = path.resolve(base, clean)
    let content = stylesheetCache.get(target)
    if (content === undefined) {
      content = fs.readFileSync(target, 'utf8')
      stylesheetCache.set(target, content)
    }
    return {
      path: target,
      base: path.dirname(target),
      content,
    }
  }

  return async (candidates: Iterable<string>, theme: Record<string, string> = {}) => {
    const sortedCandidates = [...new Set(candidates)].sort()
    const sortedThemeEntries = Object.entries(theme).sort(([a], [b]) => a.localeCompare(b))
    const cacheKey = JSON.stringify([sortedThemeEntries, sortedCandidates])
    const cached = cssCache.get(cacheKey)
    if (cached !== undefined) return cached

    const themeEntries = sortedThemeEntries.map(([k, v]) => `  ${k}: ${v};`).join('\n')
    const inputCss = [
      '@import "tailwindcss/theme.css";',
      '@import "tailwindcss/utilities.css";',
      themeEntries ? `@theme {\n${themeEntries}\n}` : '',
    ]
      .filter(Boolean)
      .join('\n')

    const compiled = await compile(inputCss, {
      base: tailwindPkgRoot,
      loadStylesheet,
    })
    const css = compiled.build(sortedCandidates)
    cssCache.set(cacheKey, css)
    return css
  }
}

async function buildExtraCases(
  startSeq: number,
  buildCss: IsolatedCssBuilder,
): Promise<ExpandedVisualCase[]> {
  if (!fs.existsSync(extraCasesDir)) return []
  const files = fs
    .readdirSync(extraCasesDir)
    .filter((name) => name.endsWith('.json'))
    .sort()
  if (files.length === 0) return []

  const results: ExpandedVisualCase[] = []
  let seq = startSeq

  for (const file of files) {
    const fullPath = path.join(extraCasesDir, file)
    const raw = JSON.parse(fs.readFileSync(fullPath, 'utf8'))
    const parsed = CaseFileSchema.safeParse(raw)
    if (!parsed.success) {
      throw new Error(
        `Invalid extra-case "${file}":\n${JSON.stringify(parsed.error.issues, null, 2)}`,
      )
    }
    const spec = parsed.data
    const candidates = new Set<string>()
    collectClasses(spec.root, candidates)

    const css = await buildCss(candidates, spec.theme ?? {})
    const baseName = file.replace(/\.json$/, '')
    const baseId = `${String(seq++).padStart(4, '0')}-${sanitizeId(`extra-${baseName}`)}`
    const expanded = expandCase(
      baseId,
      { kind: 'extra', file: path.relative(repoRoot, fullPath).split(path.sep).join('/') },
      spec.root,
      spec.viewportSize,
      spec.theme ?? {},
      css,
      spec.maxAeRatio,
      undefined,
    )
    results.push(...expanded)
  }

  return results
}

async function main() {
  const [outputPath] = process.argv.slice(2)
  if (!outputPath) {
    console.error('Usage: node generate-cases.mts <cases.json>')
    process.exit(1)
  }

  const session = await collectTailwindRecords()
  let allCases: ExpandedVisualCase[]
  let tailwindCasesCount: number
  let extraCasesCount: number
  let unmapped: Array<{ file: string; test: string; candidates: string[] }>
  try {
    const { cases: rawTailwindCases, unmapped: unmappedRecords } = buildTailwindCases(
      session.records,
    )
    const buildCss = createIsolatedCssBuilder(session.compile)
    const tailwindCases: ExpandedVisualCase[] = []
    for (const tc of rawTailwindCases) {
      const candidates = new Set<string>()
      collectClasses(tc.root, candidates)
      const helperCss = await buildCss(candidates)
      const combinedCss = `${helperCss}\n${tc.css}`
      const expanded = expandCase(
        tc.id,
        tc.source,
        tc.root,
        tc.viewport,
        tc.theme ?? {},
        combinedCss,
        tc.maxAeRatio,
        tc.uaDashBandRects,
        tc.scale,
      )
      tailwindCases.push(...expanded)
    }
    const extraCases = await buildExtraCases(rawTailwindCases.length + 1, buildCss)
    allCases = [...tailwindCases, ...extraCases]
    tailwindCasesCount = tailwindCases.length
    extraCasesCount = extraCases.length
    unmapped = unmappedRecords
  } finally {
    await session.close()
  }

  const cssByRefKey: Record<string, string> = {}
  const strippedCases = allCases.map(({ css, ...rest }) => {
    if (!(rest.browserRefKey in cssByRefKey)) {
      cssByRefKey[rest.browserRefKey] = css
    }
    return rest
  })
  const uniqueBrowserRefs = Object.keys(cssByRefKey).length
  const outDir = path.dirname(path.resolve(outputPath))
  fs.mkdirSync(outDir, { recursive: true })
  fs.writeFileSync(path.join(outDir, 'browser-css.json'), JSON.stringify(cssByRefKey))
  fs.writeFileSync(
    outputPath,
    JSON.stringify(
      {
        version: 2,
        cases: strippedCases,
        stats: {
          tailwindCollectedRecords: session.records.length,
          tailwindVisualCases: tailwindCasesCount,
          extraVisualCases: extraCasesCount,
          uniqueBrowserRefs,
          unmappedTailwindRecords: unmapped.length,
        },
        unmapped: unmapped.map(({ file, test }) => ({ file, test })),
      },
      null,
      2,
    ),
  )

  console.error(
    `Generated ${allCases.length} visual cases (${tailwindCasesCount} from Tailwind CSS, ${extraCasesCount} extra; ${uniqueBrowserRefs} unique browser refs; ${unmapped.length} Tailwind CSS records unmapped).`,
  )
}

await main()
