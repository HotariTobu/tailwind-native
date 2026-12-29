import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { collectTailwindRecords, type TailwindCompile } from './generate-cases.collect.mts'
import { buildEffectsCases } from './generate-cases.effects.mts'
import { buildVariantsCases } from './generate-cases.variants.mts'

const __dirname = fileURLToPath(new URL('.', import.meta.url))
const repoRoot = path.resolve(__dirname, '..')
const tailwindRepoRoot = process.env.VISUAL_PARITY_TAILWIND_DIR
  ? path.resolve(process.env.VISUAL_PARITY_TAILWIND_DIR)
  : path.resolve(repoRoot, 'tailwindcss')
const tailwindPkgRoot = path.resolve(tailwindRepoRoot, 'packages/tailwindcss')
const extraCasesDir = path.resolve(__dirname, 'extra-cases')

interface CollectedRecord {
  kind: 'run' | 'compileCss' | 'build'
  file: string
  test: string
  candidates: string[]
  input: string
  css: string
}

interface BoxStyle {
  width?: number
  height?: number
  background?: string
}

interface ViewportSpec {
  width: number
  height: number
}

interface ElementNode {
  type:
    | 'box'
    | 'flex'
    | 'grid'
    | 'table'
    | 'columns'
    | 'img'
    | 'svg'
    | 'text'
    | 'span'
    | 'ol'
    | 'ul'
    | 'li'
  image?: string
  bgImage?: string
  shape?: string
  text?: string
  classes?: string[]
  style?: BoxStyle
  children?: ElementNode[]
}

interface VisualCase {
  id: string
  source:
    | { kind: 'tailwind'; file: string; test: string; candidate: string }
    | { kind: 'extra'; file: string }
  direction: 'ltr' | 'rtl'
  viewport?: ViewportSpec
  scale?: number
  maxAeRatio?: number
  uaDashBandRects?: number[][]
  colorScheme?: 'light' | 'dark'
  media?: 'screen' | 'print'
  theme: Record<string, string>
  css: string
  root: ElementNode
}

interface ExtraCaseFile {
  id?: string
  direction?: 'ltr' | 'rtl'
  viewport?: ViewportSpec
  scale?: number
  maxAeRatio?: number
  colorScheme?: 'light' | 'dark'
  media?: 'screen' | 'print'
  theme?: Record<string, string>
  root: ElementNode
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

function collectClasses(node: ElementNode, out: Set<string>) {
  for (const cls of node.classes ?? []) {
    out.add(cls)
  }
  for (const child of node.children ?? []) {
    collectClasses(child, out)
  }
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
const GAP_TESTS = new Set(['gap', 'gap-x', 'gap-y'])
const GAP_CANDIDATE_RE = /^(gap|gap-x|gap-y)-(.+)$/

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
              type: 'box',
              classes: [candidate],
              style: { background: '#dbeafe' },
              children: [{ type: 'box', style: { width: 24, height: 24, background: '#1d4ed8' } }],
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
              type: 'box',
              classes: [candidate],
              style: { background: '#dbeafe' },
              children: [{ type: 'box', style: { width: 24, height: 24, background: '#1d4ed8' } }],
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
              root: {
                type: 'box',
                classes: [candidate],
                style: { height: 24, background: '#1d4ed8' },
              },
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 96, height: 48, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { width: 80, height: 24, background: '#1d4ed8' },
                  },
                ],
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
                type: 'flex',
                classes: ['flex'],
                style: { background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { height: 24, background: '#1d4ed8' },
                    children: [
                      { type: 'box', style: { width: 4, height: 24, background: '#3b82f6' } },
                    ],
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 96, height: 64, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { width: 24, height: 24, background: '#1d4ed8' },
                  },
                ],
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
                type: 'flex',
                classes: ['flex'],
                style: { background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { width: 24, height: 24, background: '#1d4ed8' },
                  },
                ],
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
                type: 'flex',
                classes: ['flex', 'p-[24px]'],
                style: { background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { width: 32, height: 32, background: '#1d4ed8' },
                  },
                ],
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
            type: 'flex',
            classes: ['flex'],
            style: { background: '#f1f5f9' },
            children: [
              {
                type: 'box',
                classes: rec.candidates,
                style: { width: 24, height: 24, background: '#1d4ed8' },
              },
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
              type: 'box',
              classes: [candidate, 'p-[8px]'],
              style: { width: 48, height: 32, background: '#dbeafe' },
              children: [{ type: 'box', style: { width: 16, height: 16, background: '#1d4ed8' } }],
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
            root: {
              type: 'box',
              classes: [candidate],
              style: { width, background: '#1d4ed8' },
            },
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
              root: {
                type: 'box',
                classes: [candidate],
                style: { height: 24, background: '#1d4ed8' },
              },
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 96, height: 48, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { height: 24, background: '#1d4ed8' },
                  },
                ],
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 96, height: 48, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { background: '#dbeafe' },
                    children: [
                      { type: 'box', style: { width: 28, height: 24, background: '#1d4ed8' } },
                    ],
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
              root: {
                type: 'box',
                classes: [candidate],
                style: { height: 24, background: '#1d4ed8' },
              },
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
              root: {
                type: 'box',
                classes: [candidate],
                style: { width: 24, background: '#1d4ed8' },
              },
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 96, height: 64, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { width: 24, background: '#1d4ed8' },
                  },
                ],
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 96, height: 64, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { background: '#dbeafe' },
                    children: [
                      { type: 'box', style: { width: 24, height: 28, background: '#1d4ed8' } },
                    ],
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
              root: {
                type: 'box',
                classes: [candidate],
                style: { width: 24, background: '#1d4ed8' },
              },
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 96, height: 64, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { background: '#1d4ed8' },
                  },
                ],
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 96, height: 64, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { background: '#dbeafe' },
                    children: [
                      { type: 'box', style: { width: 28, height: 20, background: '#1d4ed8' } },
                    ],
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
              root: {
                type: 'box',
                classes: [candidate],
                style: { background: '#1d4ed8' },
              },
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
              type: 'flex',
              classes: ['flex'],
              style: { background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { background: '#dbeafe' },
                  children: [
                    { type: 'box', style: { width: 2, height: 24, background: '#1d4ed8' } },
                  ],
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 96, height: 48, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { width: 80, height: 24, background: '#1d4ed8' },
                  },
                ],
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
              type: 'flex',
              classes: ['flex'],
              style: { width: targetW + 16, height: 48, background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: targetW, height: 24, background: '#1d4ed8' },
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
                type: 'box',
                classes: [candidate],
                style: { background: '#dbeafe' },
                children: [{ type: 'box', style: { width: 24, height: 8, background: '#1d4ed8' } }],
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
              type: 'flex',
              classes: ['flex'],
              style: { background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { background: '#dbeafe' },
                  children: [
                    { type: 'box', style: { width: 24, height: 2, background: '#1d4ed8' } },
                  ],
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
                type: 'flex',
                classes: ['flex'],
                style: { width: 64, height: 96, background: '#f1f5f9' },
                children: [
                  {
                    type: 'box',
                    classes: [candidate],
                    style: { width: 24, height: 80, background: '#1d4ed8' },
                  },
                ],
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
              root: {
                type: 'box',
                classes: [candidate],
                style: { width: 24, height: 220, background: '#1d4ed8' },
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
              type: 'flex',
              classes: ['flex'],
              style: { width: 64, height: 96, background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: 24, height: 80, background: '#1d4ed8' },
                },
              ],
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
              type: 'box',
              classes: ['p-[8px]'],
              style: { background: '#ffffff' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: 32, height: 32 },
                },
              ],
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
              type: 'box',
              classes: ['p-[8px]'],
              style: { background: '#ffffff' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: 32, height: 32, background: '#1d4ed8' },
                },
              ],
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
              type: 'box',
              classes: ['p-[8px]'],
              style: { background: '#ffffff' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: 48, height: 32, background: '#1d4ed8' },
                },
              ],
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
                type: 'box',
                classes: [candidate],
                style: { width: boxSize, height: boxSize, background: '#dbeafe' },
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
                type: 'box',
                classes: ['p-[8px]'],
                style: { background: '#ffffff' },
                children: [
                  {
                    type: 'box',
                    classes: [baseWidthClass, candidate],
                    style: { width: 48, height: 48, background: '#dbeafe' },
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
              type: 'box',
              classes: ['border-6', candidate],
              style: { width: 60, height: 48, background: '#dbeafe' },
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
              type: 'box',
              classes: ['p-[24px]'],
              style: { background: '#ffffff' },
              children: [
                {
                  type: 'box',
                  classes,
                  style: { width: 48, height: 36, background: '#dbeafe' },
                },
              ],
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
              type: 'box',
              classes: ['p-[24px]'],
              style: { background: '#ffffff' },
              children: [
                {
                  type: 'box',
                  classes: ['outline-2', candidate],
                  style: { width: 48, height: 36, background: '#dbeafe' },
                },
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
              type: 'box',
              classes: ['p-[24px]'],
              style: { background: '#ffffff' },
              children: [
                {
                  type: 'box',
                  classes,
                  style: { width: 48, height: 36, background: '#dbeafe' },
                },
              ],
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
              type: 'flex',
              classes: baseClasses,
              style: { background: '#ffffff' },
              children: [
                { type: 'box', style: { width: cellW, height: cellH, background: '#dbeafe' } },
                { type: 'box', style: { width: cellW, height: cellH, background: '#bfdbfe' } },
                { type: 'box', style: { width: cellW, height: cellH, background: '#93c5fd' } },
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
              type: 'flex',
              classes: ['flex', candidate],
              style: { width: 96, background: '#f1f5f9' },
              children: [
                { type: 'box', style: { width: 40, height: 20, background: '#ef4444' } },
                { type: 'box', style: { width: 40, height: 20, background: '#22c55e' } },
                { type: 'box', style: { width: 40, height: 20, background: '#3b82f6' } },
              ],
            },
          })
          mappedAny = true
        }
      }
      // 16. Gap
      else if (GAP_TESTS.has(rec.test)) {
        for (const candidate of rec.candidates) {
          const match = GAP_CANDIDATE_RE.exec(candidate)
          if (!match) continue
          const px = parseLengthPx(match[2], theme)
          if (px === null || !Number.isFinite(px) || px < 0) continue

          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.flex { display: flex; } .flex-wrap { flex-wrap: wrap; }\n${rec.css}`,
            root: {
              type: 'flex',
              classes: ['flex', 'flex-wrap', candidate],
              style: { width: 96, background: '#f1f5f9' },
              children: [
                { type: 'box', style: { width: 32, height: 20, background: '#ef4444' } },
                { type: 'box', style: { width: 32, height: 20, background: '#22c55e' } },
                { type: 'box', style: { width: 32, height: 20, background: '#3b82f6' } },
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
              type: 'flex',
              classes: ['flex', candidate],
              style: { width: 96, height: 96, background: '#f1f5f9' },
              children: [
                { type: 'box', style: { width: 24, height: 16, background: '#ef4444' } },
                { type: 'box', style: { width: 24, height: 16, background: '#22c55e' } },
                { type: 'box', style: { width: 24, height: 16, background: '#3b82f6' } },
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
              type: 'flex',
              classes: ['flex'],
              style: { width: containerW, height: 32, background: '#f1f5f9' },
              children: isRatio
                ? [
                    {
                      type: 'box',
                      classes: [candidate],
                      style: { height: 20, background: '#ef4444' },
                    },
                    {
                      type: 'box',
                      classes: ['flex-1'],
                      style: { height: 20, background: '#3b82f6' },
                    },
                  ]
                : isOverflow
                  ? [
                      {
                        type: 'box',
                        classes: [candidate],
                        style: { width: 60, height: 20, background: '#ef4444' },
                      },
                      { type: 'box', style: { width: 80, height: 20, background: '#3b82f6' } },
                    ]
                  : [
                      {
                        type: 'box',
                        classes: [candidate],
                        style: { width: 30, height: 20, background: '#ef4444' },
                      },
                      { type: 'box', style: { width: 30, height: 20, background: '#3b82f6' } },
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
              type: 'flex',
              classes: ['flex'],
              style: { width: 160, height: 32, background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: 24, height: 20, background: '#ef4444' },
                },
                {
                  type: 'box',
                  classes: ['grow'],
                  style: { width: 24, height: 20, background: '#3b82f6' },
                },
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
              type: 'flex',
              classes: ['flex'],
              style: { width: 96, height: 32, background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: 64, height: 20, background: '#ef4444' },
                },
                { type: 'box', style: { width: 64, height: 20, background: '#3b82f6' } },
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
              type: 'flex',
              classes: ['flex'],
              style: { width: containerW, height: 32, background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: ['shrink-0', candidate],
                  style: { height: 20, background: '#ef4444' },
                  children: [
                    { type: 'box', style: { width: 24, height: 20, background: '#1d4ed8' } },
                  ],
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
              type: 'flex',
              classes: ['flex'],
              style: { width: 96, height: 32, background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: ['order-2'],
                  style: { width: 24, height: 20, background: '#ef4444' },
                },
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: 24, height: 20, background: '#22c55e' },
                },
                {
                  type: 'box',
                  classes: ['order-10'],
                  style: { width: 24, height: 20, background: '#3b82f6' },
                },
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
              type: 'flex',
              classes: isSafe ? ['flex', 'overflow-hidden', candidate] : ['flex', candidate],
              style: { width: containerW, height: 32, background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: ['shrink-0'],
                  style: { width: 24, height: 20, background: '#ef4444' },
                },
                {
                  type: 'box',
                  classes: ['shrink-0'],
                  style: { width: 24, height: 20, background: '#22c55e' },
                },
                {
                  type: 'box',
                  classes: ['shrink-0'],
                  style: { width: 24, height: 20, background: '#3b82f6' },
                },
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
              type: 'flex',
              classes: isSafe ? ['flex', 'overflow-hidden', candidate] : ['flex', candidate],
              style: { width: 96, height: isSafe ? 24 : 64, background: '#f1f5f9' },
              children:
                candidate === 'items-stretch'
                  ? [
                      {
                        type: 'box',
                        style: { background: '#ef4444' },
                        children: [
                          { type: 'box', style: { width: 24, height: 16, background: '#b91c1c' } },
                        ],
                      },
                      { type: 'box', style: { width: 24, height: 32, background: '#3b82f6' } },
                    ]
                  : [
                      {
                        type: 'box',
                        style: { width: 24, height: isSafe ? 40 : 16, background: '#ef4444' },
                      },
                      { type: 'box', style: { width: 24, height: 32, background: '#3b82f6' } },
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
              type: 'flex',
              classes: isSafe
                ? ['flex', 'flex-wrap', 'overflow-hidden', candidate]
                : ['flex', 'flex-wrap', candidate],
              style: { width: 72, height: isSafe ? 24 : 96, background: '#f1f5f9' },
              children: [
                { type: 'box', style: { width: 32, height: 16, background: '#ef4444' } },
                { type: 'box', style: { width: 32, height: 16, background: '#22c55e' } },
                { type: 'box', style: { width: 32, height: 16, background: '#3b82f6' } },
                { type: 'box', style: { width: 32, height: 16, background: '#f59e0b' } },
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
              type: 'flex',
              classes: isSafe
                ? ['flex', 'items-start', 'overflow-hidden']
                : ['flex', 'items-start'],
              style: { width: 96, height: isSafe ? 24 : 64, background: '#f1f5f9' },
              children: [
                { type: 'box', style: { width: 24, height: 16, background: '#ef4444' } },
                candidate === 'self-stretch'
                  ? {
                      type: 'box',
                      classes: [candidate],
                      style: { background: '#3b82f6' },
                      children: [
                        { type: 'box', style: { width: 24, height: 16, background: '#1d4ed8' } },
                      ],
                    }
                  : {
                      type: 'box',
                      classes: [candidate],
                      style: { width: 24, height: isSafe ? 40 : 20, background: '#3b82f6' },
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
              type: 'box',
              classes: ['p-[16px]'],
              style: { background: '#ffffff' },
              children: [
                {
                  type: 'flex',
                  classes: baseClasses,
                  style: { background: '#f1f5f9' },
                  children: [
                    { type: 'box', style: { width: 24, height: 20, background: '#ef4444' } },
                    { type: 'box', style: { width: 24, height: 20, background: '#22c55e' } },
                    { type: 'box', style: { width: 24, height: 20, background: '#3b82f6' } },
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
                type: 'grid',
                classes: ['grid', 'grid-cols-3', 'gap-2'],
                style: { width: 136, background: '#f1f5f9' },
                children: [
                  { type: 'box', style: { height: 20, background: '#ef4444' } },
                  {
                    type: 'grid',
                    classes: ['grid', 'col-span-2', candidate],
                    style: { background: '#dbeafe' },
                    children: [
                      { type: 'box', style: { height: 20, background: '#22c55e' } },
                      { type: 'box', style: { height: 20, background: '#3b82f6' } },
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
              type: 'grid',
              classes: ['grid', candidate],
              style: { width, background: '#f1f5f9' },
              children: [
                { type: 'box', style: { height: 20, background: '#ef4444' } },
                { type: 'box', style: { height: 20, background: '#22c55e' } },
                { type: 'box', style: { height: 20, background: '#3b82f6' } },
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
                type: 'grid',
                classes: ['grid', 'grid-cols-2', 'grid-rows-3', 'gap-2'],
                style: { width: 96, height: 106, background: '#f1f5f9' },
                children: [
                  { type: 'box', style: { background: '#ef4444' } },
                  {
                    type: 'grid',
                    classes: ['grid', 'row-span-2', candidate],
                    style: { background: '#dbeafe' },
                    children: [
                      { type: 'box', style: { background: '#22c55e' } },
                      { type: 'box', style: { background: '#3b82f6' } },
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
              type: 'grid',
              classes: ['grid', 'grid-cols-2', candidate],
              style: { width: 96, height, background: '#f1f5f9' },
              children: [
                { type: 'box', style: { background: '#ef4444' } },
                { type: 'box', style: { background: '#22c55e' } },
                { type: 'box', style: { background: '#3b82f6' } },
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
              type: 'grid',
              classes: ['grid', 'grid-cols-3', 'grid-rows-2', candidate],
              style: { width: 120, height: 64, background: '#f1f5f9' },
              children: [
                { type: 'box', classes: ['col-span-2'], style: { background: '#ef4444' } },
                { type: 'box', classes: ['col-span-2'], style: { background: '#22c55e' } },
                { type: 'box', style: { background: '#3b82f6' } },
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
              type: 'grid',
              classes: ['grid', isCols ? 'grid-flow-col' : 'grid-flow-row', candidate],
              style: isCols
                ? { width: 160, height: 32, background: '#f1f5f9' }
                : { width: 64, height: 160, background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  style: { background: '#ef4444' },
                  children: [
                    { type: 'box', style: { width: 20, height: 16, background: '#b91c1c' } },
                  ],
                },
                {
                  type: 'box',
                  style: { background: '#3b82f6' },
                  children: [
                    { type: 'box', style: { width: 32, height: 24, background: '#1d4ed8' } },
                  ],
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
              type: 'grid',
              classes: ['grid', trackClass],
              style: isRow
                ? { width: 48, height: size, background: '#f1f5f9' }
                : { width: size, height: 48, background: '#f1f5f9' },
              children: [
                { type: 'box', classes: [candidate], style: { background: '#ef4444' } },
                { type: 'box', style: { background: '#3b82f6' } },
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
              type: 'grid',
              classes: isSafe
                ? [
                    'grid',
                    'grid-cols-[24px_24px]',
                    'grid-rows-[16px_16px]',
                    'overflow-hidden',
                    candidate,
                  ]
                : ['grid', 'grid-cols-[24px_24px]', 'grid-rows-[16px_16px]', candidate],
              style: isSafe
                ? { width: 32, height: 24, background: '#f1f5f9' }
                : { width: 96, height: 72, background: '#f1f5f9' },
              children: [
                { type: 'box', style: { width: 24, height: 16, background: '#ef4444' } },
                { type: 'box', style: { width: 24, height: 16, background: '#22c55e' } },
                { type: 'box', style: { width: 24, height: 16, background: '#3b82f6' } },
                { type: 'box', style: { width: 24, height: 16, background: '#f59e0b' } },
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
              type: 'grid',
              classes: isSafe
                ? ['grid', 'grid-cols-2', 'overflow-hidden', candidate]
                : ['grid', 'grid-cols-2', candidate],
              style: isSafe
                ? { width: 48, height: 24, background: '#f1f5f9' }
                : { width: 96, height: 64, background: '#f1f5f9' },
              children: isStretch
                ? [
                    {
                      type: 'box',
                      style: { background: '#ef4444' },
                      children: [
                        { type: 'box', style: { width: 16, height: 16, background: '#b91c1c' } },
                      ],
                    },
                    {
                      type: 'box',
                      style: { background: '#3b82f6' },
                      children: [
                        { type: 'box', style: { width: 16, height: 16, background: '#1d4ed8' } },
                      ],
                    },
                  ]
                : [
                    {
                      type: 'box',
                      style: {
                        width: isSafe ? 32 : 20,
                        height: isSafe ? 32 : 20,
                        background: '#ef4444',
                      },
                    },
                    { type: 'box', style: { width: 20, height: 20, background: '#3b82f6' } },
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
              type: 'grid',
              classes: isSafe
                ? ['grid', 'grid-cols-2', 'overflow-hidden']
                : ['grid', 'grid-cols-2'],
              style: isSafe
                ? { width: 48, height: 24, background: '#f1f5f9' }
                : { width: 96, height: 64, background: '#f1f5f9' },
              children: [
                isStretch
                  ? {
                      type: 'box',
                      classes: [candidate],
                      style: { background: '#ef4444' },
                      children: [
                        { type: 'box', style: { width: 16, height: 16, background: '#b91c1c' } },
                      ],
                    }
                  : {
                      type: 'box',
                      classes: [candidate],
                      style: {
                        width: isSafe ? 32 : 20,
                        height: isSafe ? 32 : 20,
                        background: '#ef4444',
                      },
                    },
                { type: 'box', style: { width: 20, height: 20, background: '#3b82f6' } },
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
              type: 'flex',
              classes: ['flex'],
              style: { background: '#f1f5f9' },
              children: [
                { type: 'box', style: { width: 24, height: 24, background: '#ef4444' } },
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: 24, height: 24, background: '#22c55e' },
                },
                { type: 'box', style: { width: 24, height: 24, background: '#3b82f6' } },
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
                type: 'flex',
                classes: ['flex'],
                style: { background: '#f1f5f9' },
                children: [
                  { type: 'box', style: { width: 24, height: 24, background: '#ef4444' } },
                  {
                    type: 'box',
                    classes: ['hidden'],
                    style: { width: 24, height: 24, background: '#22c55e' },
                  },
                  { type: 'box', style: { width: 24, height: 24, background: '#3b82f6' } },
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
                type: candidate === 'flex' ? 'flex' : candidate === 'grid' ? 'grid' : 'box',
                classes: [candidate],
                style: { width: 72, background: '#f1f5f9' },
                children: [
                  { type: 'box', style: { width: 24, height: 20, background: '#ef4444' } },
                  { type: 'box', style: { width: 24, height: 20, background: '#3b82f6' } },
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
            root: {
              type: 'box',
              classes: [candidate],
              style: { width: 48, height: 32, background: '#1d4ed8' },
            },
          })
          mappedAny = true
        }
      } else if (
        rec.test === 'overflow' ||
        rec.test === 'overflow-x' ||
        rec.test === 'overflow-y'
      ) {
        for (const candidate of rec.candidates) {
          if (
            !candidate.endsWith('-hidden') &&
            !candidate.endsWith('-clip') &&
            !candidate.endsWith('-visible')
          )
            continue
          if (rec.test !== 'overflow') continue // Native overflowHidden clips both axes uniformly
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.p-\\[16px\\] { padding: 16px; }\n${rec.css}`,
            root: {
              type: 'box',
              classes: ['p-[16px]'],
              style: { width: 96, height: 80, background: '#ffffff' },
              children: [
                {
                  type: 'box',
                  classes: [candidate],
                  style: { width: 40, height: 32, background: '#dbeafe' },
                  children: [
                    { type: 'box', style: { width: 64, height: 48, background: '#1d4ed8' } },
                  ],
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
              type: 'flex',
              classes: ['flex', 'relative', 'isolate'],
              style: { width: 64, height: 64, background: '#f1f5f9' },
              children: [
                {
                  type: 'box',
                  classes: ['absolute', 'top-4', 'left-4', candidate],
                  style: { width: 32, height: 32, background: '#ef4444' },
                },
                {
                  type: 'box',
                  classes: ['absolute', 'top-0', 'left-0', 'z-0'],
                  style: { width: 32, height: 32, background: '#1d4ed8' },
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
              type: 'flex',
              classes: ['flex', 'relative'],
              style: { width: 96, height: 64, background: '#f1f5f9' },
              children: [
                { type: 'box', style: { width: 24, height: 24, background: '#ef4444' } },
                {
                  type: 'box',
                  classes: candidate === 'static' ? [candidate] : [candidate, 'top-4', 'left-4'],
                  style: { width: 24, height: 24, background: '#1d4ed8' },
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
                type: 'box',
                classes: ['p-[24px]'],
                style: { background: '#ffffff' },
                children: [
                  {
                    type: 'flex',
                    classes: ['flex', 'relative'],
                    style: { width: 96, height: 64, background: '#f1f5f9' },
                    children: [
                      {
                        type: 'box',
                        classes: ['absolute', candidate],
                        style: { width: 24, height: 20, background: '#1d4ed8' },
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
          const childStyle: BoxStyle = { background: '#1d4ed8' }
          if (!stretchesX) childStyle.width = 24
          if (!stretchesY) childStyle.height = 20
          cases.push({
            id: nextId(`tw-${rec.test}-${candidate}`),
            source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
            direction: 'ltr',
            theme,
            css: `.p-\\[24px\\] { padding: 24px; } .flex { display: flex; } .relative { position: relative; } .absolute { position: absolute; }\n${rec.css}`,
            root: {
              type: 'box',
              classes: ['p-[24px]'],
              style: { background: '#ffffff' },
              children: [
                {
                  type: 'flex',
                  classes: ['flex', 'relative'],
                  style: { width: 96, height: 64, background: '#f1f5f9' },
                  children: [{ type: 'box', classes: ['absolute', candidate], style: childStyle }],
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

async function buildExtraCases(startSeq: number, compile: TailwindCompile): Promise<VisualCase[]> {
  if (!fs.existsSync(extraCasesDir)) return []
  const files = fs
    .readdirSync(extraCasesDir)
    .filter((name) => name.endsWith('.json'))
    .sort()
  if (files.length === 0) return []

  const results: VisualCase[] = []
  let seq = startSeq

  for (const file of files) {
    const fullPath = path.join(extraCasesDir, file)
    const spec = JSON.parse(fs.readFileSync(fullPath, 'utf8')) as ExtraCaseFile
    const candidates = new Set<string>()
    collectClasses(spec.root, candidates)

    const themeEntries = Object.entries(spec.theme ?? {})
      .map(([k, v]) => `  ${k}: ${v};`)
      .join('\n')
    const inputCss = [
      '@import "tailwindcss/theme.css";',
      '@import "tailwindcss/utilities.css";',
      themeEntries ? `@theme {\n${themeEntries}\n}` : '',
    ]
      .filter(Boolean)
      .join('\n')

    const compiled = await compile(inputCss, {
      base: tailwindPkgRoot,
      async loadStylesheet(id, base) {
        const clean = id.startsWith('tailwindcss/') ? id.slice('tailwindcss/'.length) : id
        const target = path.resolve(base, clean)
        return {
          path: target,
          base: path.dirname(target),
          content: fs.readFileSync(target, 'utf8'),
        }
      },
    })

    const css = compiled.build([...candidates])
    const baseName = spec.id ?? file.replace(/\.json$/, '')
    results.push({
      id: `${String(seq++).padStart(4, '0')}-${sanitizeId(`extra-${baseName}`)}`,
      source: { kind: 'extra', file: path.relative(repoRoot, fullPath).split(path.sep).join('/') },
      direction: spec.direction ?? 'ltr',
      viewport: spec.viewport,
      scale: spec.scale,
      maxAeRatio: spec.maxAeRatio,
      colorScheme: spec.colorScheme,
      media: spec.media,
      theme: spec.theme ?? {},
      css,
      root: spec.root,
    })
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
  let allCases: VisualCase[]
  let tailwindCasesCount: number
  let extraCasesCount: number
  let unmapped: Array<{ file: string; test: string; candidates: string[] }>
  try {
    const { cases: tailwindCases, unmapped: unmappedRecords } = buildTailwindCases(session.records)
    const extraCases = await buildExtraCases(tailwindCases.length + 1, session.compile)
    allCases = [...tailwindCases, ...extraCases]
    tailwindCasesCount = tailwindCases.length
    extraCasesCount = extraCases.length
    unmapped = unmappedRecords
  } finally {
    await session.close()
  }

  fs.mkdirSync(path.dirname(path.resolve(outputPath)), { recursive: true })
  fs.writeFileSync(
    outputPath,
    JSON.stringify(
      {
        version: 1,
        cases: allCases,
        stats: {
          tailwindCollectedRecords: session.records.length,
          tailwindVisualCases: tailwindCasesCount,
          extraVisualCases: extraCasesCount,
          unmappedTailwindRecords: unmapped.length,
        },
        unmapped: unmapped.map(({ file, test }) => ({ file, test })),
      },
      null,
      2,
    ),
  )

  console.error(
    `Generated ${allCases.length} visual cases (${tailwindCasesCount} from Tailwind CSS, ${extraCasesCount} extra; ${unmapped.length} Tailwind CSS records unmapped).`,
  )
}

await main()
