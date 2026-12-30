import type { ElementNode } from './case-schema.mts'

export function pxClass(prefix: 'w' | 'h', px: number): string {
  const units = px / 4
  if (Number.isInteger(units) || Number.isInteger(units * 2)) return `${prefix}-${units}`
  return `${prefix}-[${px}px]`
}

export function filterDisplayClasses(kind: 'flex' | 'grid' | 'table', classes: string[]): string[] {
  const filtered = classes.filter((c) => {
    if (kind === 'flex') return c !== 'flex' && c !== 'inline-flex'
    if (kind === 'grid') return c !== 'grid' && c !== 'inline-grid'
    return c !== 'table'
  })
  return [...new Set(filtered)]
}

export interface VisualCase {
  id: string
  source:
    | { kind: 'tailwind'; file: string; test: string; candidate: string }
    | { kind: 'extra'; file: string }
  direction: 'ltr' | 'rtl'
  viewport?: { width: number; height: number }
  scale?: number
  maxAeRatio?: number
  uaDashBandRects?: number[][]
  theme: Record<string, string>
  css: string
  root: ElementNode
}

export interface CollectedRecord {
  kind: 'run' | 'compileCss' | 'build'
  file: string
  test: string
  candidates: string[]
  input: string
  css: string
}

export interface EffectsBuildHelpers {
  nextId: (raw: string) => string
  cssContainsCandidate: (css: string, candidate: string) => boolean
  parseLengthPx: (
    raw: string,
    theme: Record<string, string>,
    extraNamespaces?: string[],
  ) => number | null
  isSupportedColorArg: (
    rest: string,
    theme: Record<string, string>,
    extraNamespaces: string[],
  ) => boolean
}

const GRADIENT_DIRECTIONS = new Set([
  'to-t',
  'to-tr',
  'to-r',
  'to-br',
  'to-b',
  'to-bl',
  'to-l',
  'to-tl',
])

const SUPPORTED_GRADIENT_INTERP = new Set(['oklab', 'srgb'])

const SUPPORTED_BLEND_MODES = new Set([
  'normal',
  'multiply',
  'screen',
  'overlay',
  'darken',
  'lighten',
  'color-dodge',
  'color-burn',
  'hard-light',
  'soft-light',
  'difference',
  'exclusion',
  'hue',
  'saturation',
  'color',
  'luminosity',
])

const SUPPORTED_ORIGINS = new Set([
  'origin-center',
  'origin-top',
  'origin-top-right',
  'origin-right',
  'origin-bottom-right',
  'origin-bottom',
  'origin-bottom-left',
  'origin-left',
  'origin-top-left',
])

function isSupportedGradientCandidate(candidate: string): boolean {
  if (candidate === 'bg-[linear-gradient(to_bottom,red,blue)]') return true
  if (candidate === 'bg-radial-[circle_at_center]') return true

  const slashIdx = candidate.indexOf('/')
  const base = slashIdx >= 0 ? candidate.slice(0, slashIdx) : candidate
  const interp = slashIdx >= 0 ? candidate.slice(slashIdx + 1) : null
  if (interp !== null && !SUPPORTED_GRADIENT_INTERP.has(interp)) return false

  if (base === 'bg-radial' || base === 'bg-conic') return true
  if (/^-?bg-conic-\d+$/.test(base)) return true
  if (base.startsWith('bg-linear-')) {
    const rest = base.slice('bg-linear-'.length)
    if (GRADIENT_DIRECTIONS.has(rest)) return true
    if (/^\d+$/.test(rest)) return true
    if (rest === '[125deg]' || rest === '[1.3rad]' || rest === '[to_bottom]') return true
    return false
  }
  if (base.startsWith('-bg-linear-')) {
    const rest = base.slice('-bg-linear-'.length)
    if (/^\d+$/.test(rest)) return true
    if (rest === '[125deg]' || rest === '[1.3rad]') return true
    return false
  }
  return false
}

export function buildEffectsCases(
  rec: CollectedRecord,
  theme: Record<string, string>,
  h: EffectsBuildHelpers,
): VisualCase[] {
  const cases: VisualCase[] = []

  // 1. gap-x / gap-y
  if (rec.test === 'gap-x' || rec.test === 'gap-y') {
    const isX = rec.test === 'gap-x'
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      const arg = candidate.slice(6)
      const px = h.parseLengthPx(arg, theme)
      if (px === null || px < 0 || px > 64) continue
      cases.push({
        id: h.nextId(`tw-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `.flex { display: flex; } .flex-wrap { flex-wrap: wrap; }\n${rec.css}`,
        root: {
          kind: 'flex',
          classes: [isX ? 'w-16' : 'w-13', 'bg-slate-100', 'flex-wrap', candidate],
          children: [
            { kind: 'block', classes: ['w-5', 'h-4', 'bg-red-500'] },
            { kind: 'block', classes: ['w-5', 'h-4', 'bg-[#22c55e]'] },
            { kind: 'block', classes: ['w-5', 'h-4', 'bg-blue-500'] },
            { kind: 'block', classes: ['w-5', 'h-4', 'bg-amber-500'] },
          ],
        },
      })
    }
  }
  // 2. space-x-reverse / space-y-reverse
  else if (rec.test === 'space-x-reverse' || rec.test === 'space-y-reverse') {
    const isX = rec.test === 'space-x-reverse'
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      const helperCss = isX
        ? `.flex { display: flex; } .flex-row-reverse { flex-direction: row-reverse; } :where(.space-x-4 > :not(:last-child)) { --tw-space-x-reverse: 0; margin-inline-start: calc(16px * var(--tw-space-x-reverse)); margin-inline-end: calc(16px * calc(1 - var(--tw-space-x-reverse))); }`
        : `.flex { display: flex; } .flex-col-reverse { flex-direction: column-reverse; } :where(.space-y-4 > :not(:last-child)) { --tw-space-y-reverse: 0; margin-block-start: calc(16px * var(--tw-space-y-reverse)); margin-block-end: calc(16px * calc(1 - var(--tw-space-y-reverse))); }`
      cases.push({
        id: h.nextId(`tw-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `${helperCss}\n${rec.css}`,
        root: {
          kind: 'flex',
          classes: filterDisplayClasses('flex', [
            'bg-slate-100',
            ...(isX
              ? ['flex', 'flex-row-reverse', 'space-x-4', candidate]
              : ['flex', 'flex-col-reverse', 'space-y-4', candidate]),
          ]),
          children: [
            { kind: 'block', classes: ['w-5', 'h-5', 'bg-red-500'] },
            { kind: 'block', classes: ['w-5', 'h-5', 'bg-[#22c55e]'] },
            { kind: 'block', classes: ['w-5', 'h-5', 'bg-blue-500'] },
          ],
        },
      })
    }
  }
  // 3. overflow-x / overflow-y
  else if (rec.test === 'overflow-x' || rec.test === 'overflow-y') {
    const isX = rec.test === 'overflow-x'
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (
        !candidate.endsWith('-hidden') &&
        !candidate.endsWith('-clip') &&
        !candidate.endsWith('-visible')
      )
        continue
      cases.push({
        id: h.nextId(`tw-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `.p-\\[16px\\] { padding: 16px; }\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-white', 'p-[16px]'],
          children: [
            {
              kind: 'block',
              classes: ['w-8', 'h-8', 'bg-slate-100', candidate],
              children: [
                {
                  kind: 'block',
                  classes: [isX ? 'w-12' : 'w-6', isX ? 'h-6' : 'h-12', 'bg-blue-500'],
                },
              ],
            },
          ],
        },
      })
    }
  }
  // 4. bg-clip
  else if (rec.test === 'bg-clip') {
    for (const candidate of rec.candidates) {
      if (!['bg-clip-border', 'bg-clip-padding', 'bg-clip-content'].includes(candidate)) continue
      cases.push({
        id: h.nextId(`tw-bg-clip-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `.p-\\[8px\\] { padding: 8px; } .border-\\[6px\\] { border-width: 6px; border-style: solid; } .border-\\[\\#1d4ed8\\]\\/50 { border-color: rgba(29, 78, 216, 0.5); } .bg-\\[\\#ef4444\\] { background-color: #ef4444; }\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-white', 'p-[8px]'],
          children: [
            {
              kind: 'block',
              classes: [
                'w-16',
                'h-12',
                'p-[8px]',
                'border-[6px]',
                'border-[#1d4ed8]/50',
                'bg-[#ef4444]',
                candidate,
              ],
            },
          ],
        },
      })
    }
  }
  // 5. bg-origin
  else if (rec.test === 'bg-origin') {
    for (const candidate of rec.candidates) {
      if (!['bg-origin-border', 'bg-origin-padding', 'bg-origin-content'].includes(candidate))
        continue
      cases.push({
        id: h.nextId(`tw-bg-origin-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: 0.015,
        theme,
        css: `.p-\\[10px\\] { padding: 10px; } .border-\\[6px\\] { border-width: 6px; border-style: solid; } .border-\\[\\#1d4ed8\\]\\/50 { border-color: rgba(29, 78, 216, 0.5); } .bg-linear-to-r-srgb { background-image: linear-gradient(to right in srgb, #ef4444 0%, #3b82f6 100%); }\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-white', 'p-[10px]'],
          children: [
            {
              kind: 'block',
              classes: [
                'w-18',
                'h-14',
                'p-[10px]',
                'border-[6px]',
                'border-[#1d4ed8]/50',
                'bg-linear-to-r-srgb',
                candidate,
              ],
            },
          ],
        },
      })
    }
  }
  // 6. bg gradients
  else if (rec.test === 'bg') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (!isSupportedGradientCandidate(candidate)) continue
      const isDirect = candidate === 'bg-[linear-gradient(to_bottom,red,blue)]'
      const helperCss = isDirect
        ? ''
        : `.from-red-fixed { --tw-gradient-from: #ef4444; --tw-gradient-from-position: 0%; --tw-gradient-to-position: 100%; --tw-gradient-stops: var(--tw-gradient-position), var(--tw-gradient-from) var(--tw-gradient-from-position), var(--tw-gradient-to) var(--tw-gradient-to-position); } .to-blue-fixed { --tw-gradient-to: #3b82f6; --tw-gradient-from-position: 0%; --tw-gradient-to-position: 100%; --tw-gradient-stops: var(--tw-gradient-position), var(--tw-gradient-from) var(--tw-gradient-from-position), var(--tw-gradient-to) var(--tw-gradient-to-position); }`
      cases.push({
        id: h.nextId(`tw-bg-grad-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: 0.025,
        theme,
        css: `${helperCss}\n${rec.css}`,
        root: {
          kind: 'block',
          classes: [
            'w-16',
            'h-12',
            ...(isDirect ? [candidate] : [candidate, 'from-red-fixed', 'to-blue-fixed']),
          ],
        },
      })
    }
  }
  // 7. from / via / to gradient stops
  else if (rec.test === 'from' || rec.test === 'via' || rec.test === 'to') {
    const prefix = `${rec.test}-`
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (!candidate.startsWith(prefix)) continue
      const arg = candidate.slice(prefix.length)
      if (!h.isSupportedColorArg(arg, theme, [])) continue
      const helperClasses: string[] = ['bg-linear-to-r-oklab']
      let helperCss = `.bg-linear-to-r-oklab { --tw-gradient-position: to right in oklab; background-image: linear-gradient(var(--tw-gradient-stops)); }`
      if (rec.test !== 'from') {
        helperClasses.push('from-slate-fixed')
        helperCss += ` .from-slate-fixed { --tw-gradient-from: #22c55e; --tw-gradient-stops: var(--tw-gradient-via-stops, var(--tw-gradient-position), var(--tw-gradient-from) var(--tw-gradient-from-position), var(--tw-gradient-to) var(--tw-gradient-to-position)); }`
      }
      if (rec.test !== 'to') {
        helperClasses.push('to-blue-fixed')
        helperCss += ` .to-blue-fixed { --tw-gradient-to: #3b82f6; --tw-gradient-stops: var(--tw-gradient-via-stops, var(--tw-gradient-position), var(--tw-gradient-from) var(--tw-gradient-from-position), var(--tw-gradient-to) var(--tw-gradient-to-position)); }`
      }
      helperClasses.push(candidate)
      cases.push({
        id: h.nextId(`tw-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: 0.025,
        theme,
        css: `${helperCss}\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['w-16', 'h-8', 'bg-white'],
          children: [{ kind: 'block', classes: ['w-16', 'h-8', ...helperClasses] }],
        },
      })
    }
  }
  // 8. shadow (outer box-shadow)
  else if (rec.test === 'shadow') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (candidate.includes('var(') || candidate === 'shadow-inherit') continue
      const arg = candidate.slice('shadow-'.length)
      const isPresetOrArb =
        arg === 'none' ||
        arg === 'sm' ||
        arg === 'xl' ||
        arg === 'sm/25' ||
        arg === 'sm/12.5' ||
        arg === '[12px_12px_#0088cc]' ||
        arg === '[12px_12px_#0088cc]/25' ||
        arg === '[10px_10px]' ||
        arg === '[10px_10px]/25'
      const isColor = !isPresetOrArb && h.isSupportedColorArg(arg, theme, ['box-shadow-color'])
      if (!isPresetOrArb && !isColor) continue
      const isZeroBlur =
        arg === 'none' || arg.startsWith('[12px_12px') || arg.startsWith('[10px_10px')
      const baseClasses = isColor ? ['shadow-base-hard', candidate] : [candidate]
      const baseCss = isColor
        ? '.shadow-base-hard { --tw-shadow: 6px 6px 0px 0px var(--tw-shadow-color, #000000); box-shadow: var(--tw-inset-shadow), var(--tw-inset-ring-shadow), var(--tw-ring-offset-shadow), var(--tw-ring-shadow), var(--tw-shadow); }'
        : ''
      cases.push({
        id: h.nextId(`tw-shadow-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: isZeroBlur || isColor ? 0 : 0.04,
        theme,
        css: `.p-\\[36px\\] { padding: 36px; } ${baseCss}\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-white', 'p-[36px]'],
          children: [{ kind: 'block', classes: ['w-12', 'h-9', 'bg-[#dbeafe]', ...baseClasses] }],
        },
      })
    }
  }
  // 9. inset-shadow
  else if (rec.test === 'inset-shadow') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (candidate.includes('var(') || candidate === 'inset-shadow-inherit') continue
      const arg = candidate === 'inset-shadow' ? '' : candidate.slice('inset-shadow-'.length)
      const isPresetOrArb =
        arg === '' ||
        arg === 'none' ||
        arg === 'sm' ||
        arg === 'sm/25' ||
        arg === 'sm/12.5' ||
        arg === '[12px_12px_#0088cc]' ||
        arg === '[12px_12px_#0088cc]/25' ||
        arg === '[10px_10px]' ||
        arg === '[10px_10px]/25'
      const isColor =
        !isPresetOrArb && arg !== '' && h.isSupportedColorArg(arg, theme, ['box-shadow-color'])
      if (!isPresetOrArb && !isColor) continue
      const isZeroBlur =
        arg === 'none' || arg.startsWith('[12px_12px') || arg.startsWith('[10px_10px')
      const baseClasses = isColor ? ['inset-shadow-base-hard', candidate] : [candidate]
      const baseCss = isColor
        ? '.inset-shadow-base-hard { --tw-inset-shadow: inset 6px 6px 0px 0px var(--tw-inset-shadow-color, #000000); box-shadow: var(--tw-inset-shadow), var(--tw-inset-ring-shadow), var(--tw-ring-offset-shadow), var(--tw-ring-shadow), var(--tw-shadow); }'
        : ''
      cases.push({
        id: h.nextId(`tw-inset-shadow-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: isZeroBlur || isColor ? 0 : 0.04,
        theme,
        css: `.p-\\[12px\\] { padding: 12px; } ${baseCss}\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-white', 'p-[12px]'],
          children: [{ kind: 'block', classes: ['w-14', 'h-11', 'bg-[#dbeafe]', ...baseClasses] }],
        },
      })
    }
  }
  // 10. filter (blur, brightness, contrast, grayscale, hue-rotate, invert, saturate, sepia, drop-shadow)
  else if (rec.test === 'filter') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (candidate.includes('var(')) continue
      const supported =
        candidate === 'filter-none' ||
        candidate === 'blur-none' ||
        candidate === 'blur-[4px]' ||
        candidate === 'brightness-50' ||
        candidate === 'brightness-[1.23]' ||
        candidate === 'contrast-50' ||
        candidate === 'contrast-[1.23]' ||
        candidate === 'grayscale' ||
        candidate === 'grayscale-0' ||
        candidate === 'hue-rotate-15' ||
        candidate === 'hue-rotate-[45deg]' ||
        candidate === '-hue-rotate-15' ||
        candidate === '-hue-rotate-[45deg]' ||
        candidate === 'invert' ||
        candidate === 'invert-0' ||
        candidate === 'saturate-0' ||
        candidate === 'saturate-[1.75]' ||
        candidate === 'sepia' ||
        candidate === 'sepia-0' ||
        candidate === 'sepia-[50%]' ||
        candidate === 'drop-shadow' ||
        candidate === 'drop-shadow/25' ||
        candidate === 'drop-shadow/12.5' ||
        candidate === 'drop-shadow-xl' ||
        candidate === 'drop-shadow-[0_0_red]' ||
        candidate === 'drop-shadow-red-500' ||
        candidate === 'drop-shadow-red-500/50' ||
        candidate === 'drop-shadow-none'
      if (!supported) continue

      const isDropColor =
        candidate === 'drop-shadow-red-500' || candidate === 'drop-shadow-red-500/50'
      const isBlurOrShadow =
        candidate.startsWith('blur-[') ||
        (candidate === 'blur-none' && Boolean(theme['--blur-none'])) ||
        (candidate.startsWith('drop-shadow') &&
          candidate !== 'drop-shadow-none' &&
          candidate !== 'drop-shadow-[0_0_red]')
      const isColorMatrix =
        candidate.startsWith('hue-rotate') ||
        candidate.startsWith('-hue-rotate') ||
        candidate.startsWith('saturate') ||
        candidate.startsWith('sepia') ||
        candidate.startsWith('grayscale') ||
        candidate.startsWith('contrast') ||
        candidate.startsWith('brightness') ||
        candidate.startsWith('invert')
      const baseCss = isDropColor
        ? '.drop-shadow-base { --tw-drop-shadow-size: drop-shadow(6px 6px 0px var(--tw-drop-shadow-color, #000000)); --tw-drop-shadow: var(--tw-drop-shadow-size); filter: var(--tw-blur,) var(--tw-brightness,) var(--tw-contrast,) var(--tw-grayscale,) var(--tw-hue-rotate,) var(--tw-invert,) var(--tw-saturate,) var(--tw-sepia,) var(--tw-drop-shadow,); }'
        : ''
      cases.push({
        id: h.nextId(`tw-filter-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: isBlurOrShadow ? 0.05 : isColorMatrix ? 0.02 : 0,
        theme,
        css: `.p-\\[20px\\] { padding: 20px; } .flex { display: flex; } ${baseCss}\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-white', 'p-[20px]'],
          children: [
            {
              kind: 'flex',
              classes: filterDisplayClasses(
                'flex',
                isDropColor ? ['flex', 'drop-shadow-base', candidate] : ['flex', candidate],
              ),
              children: [
                { kind: 'block', classes: ['w-5', 'h-8', 'bg-red-500'] },
                { kind: 'block', classes: ['w-5', 'h-8', 'bg-[#22c55e]'] },
                { kind: 'block', classes: ['w-5', 'h-8', 'bg-blue-500'] },
              ],
            },
          ],
        },
      })
    }
  }
  // 11. mix-blend
  else if (rec.test === 'mix-blend') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      const mode = candidate.slice('mix-blend-'.length)
      if (!SUPPORTED_BLEND_MODES.has(mode)) continue
      cases.push({
        id: h.nextId(`tw-mix-blend-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: 0.02,
        theme,
        css: `.flex { display: flex; } .relative { position: relative; } .isolate { isolation: isolate; } .absolute { position: absolute; } .top-0 { top: 0; } .left-0 { left: 0; } .top-4 { top: 16px; } .left-4 { left: 16px; }\n${rec.css}`,
        root: {
          kind: 'flex',
          classes: ['w-16', 'h-16', 'bg-slate-50', 'relative', 'isolate'],
          children: [
            {
              kind: 'block',
              classes: ['w-10', 'h-10', 'bg-red-500', 'absolute', 'top-0', 'left-0'],
            },
            {
              kind: 'block',
              classes: ['w-10', 'h-10', 'bg-blue-500', 'absolute', 'top-4', 'left-4', candidate],
            },
          ],
        },
      })
    }
  }
  // 12. mask
  else if (rec.test === 'mask') {
    for (const candidate of rec.candidates) {
      if (candidate !== 'mask-none' && candidate !== 'mask-[linear-gradient(#ffff,#0000)]') continue
      cases.push({
        id: h.nextId(`tw-mask-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: candidate === 'mask-none' ? 0 : 0.02,
        theme,
        css: rec.css,
        root: {
          kind: 'block',
          classes: ['w-16', 'h-12', 'bg-white'],
          children: [{ kind: 'block', classes: ['w-16', 'h-12', 'bg-[#1d4ed8]', candidate] }],
        },
      })
    }
  }
  // 13. translate / translate-x / translate-y
  else if (rec.test === 'translate' || rec.test === 'translate-x' || rec.test === 'translate-y') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate) || candidate.includes('var(')) continue
      const neg = candidate.startsWith('-')
      const body = neg ? candidate.slice(1) : candidate
      const arg =
        rec.test === 'translate'
          ? body.slice('translate-'.length)
          : body.slice(`${rec.test}-`.length)
      const ok = arg === '1/2' || arg === 'full' || arg === 'px' || arg === '[123px]'
      if (!ok) continue
      const pad = arg === '[123px]' ? 140 : 40
      cases.push({
        id: h.nextId(`tw-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `.p-\\[${pad}px\\] { padding: ${pad}px; }\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-slate-100', `p-[${pad}px]`],
          children: [{ kind: 'block', classes: ['w-8', 'h-6', 'bg-[#1d4ed8]', candidate] }],
        },
      })
    }
  }
  // 14. rotate / rotate-x / rotate-y / rotate-z
  else if (
    rec.test === 'rotate' ||
    rec.test === 'rotate-x' ||
    rec.test === 'rotate-y' ||
    rec.test === 'rotate-z'
  ) {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (candidate.includes('var') || candidate.includes('_')) continue
      cases.push({
        id: h.nextId(`tw-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: 0.018,
        theme,
        css: `.p-\\[24px\\] { padding: 24px; }\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-slate-100', 'p-[24px]'],
          children: [{ kind: 'block', classes: ['w-9', 'h-6', 'bg-[#1d4ed8]', candidate] }],
        },
      })
    }
  }
  // 15. scale / scale-x / scale-y
  else if (rec.test === 'scale' || rec.test === 'scale-x' || rec.test === 'scale-y') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (candidate.includes('_')) continue
      const pad = candidate.includes('400') ? 60 : 36
      cases.push({
        id: h.nextId(`tw-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `.p-\\[${pad}px\\] { padding: ${pad}px; } .flex { display: flex; }\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-slate-100', `p-[${pad}px]`],
          children: [
            {
              kind: 'flex',
              classes: ['w-6', 'h-5', candidate],
              children: [
                { kind: 'block', classes: ['w-3', 'h-5', 'bg-red-500'] },
                { kind: 'block', classes: ['w-3', 'h-5', 'bg-[#1d4ed8]'] },
              ],
            },
          ],
        },
      })
    }
  }
  // 16. skew / skew-x / skew-y
  else if (rec.test === 'skew' || rec.test === 'skew-x' || rec.test === 'skew-y') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (candidate.includes('123deg')) continue // near-90deg extreme shear causes huge bounding box clip differences
      cases.push({
        id: h.nextId(`tw-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: 0.015,
        theme,
        css: `.p-\\[24px\\] { padding: 24px; }\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-slate-100', 'p-[24px]'],
          children: [{ kind: 'block', classes: ['w-9', 'h-6', 'bg-[#1d4ed8]', candidate] }],
        },
      })
    }
  }
  // 17. origin
  else if (rec.test === 'origin') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate) || !SUPPORTED_ORIGINS.has(candidate)) continue
      cases.push({
        id: h.nextId(`tw-origin-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: 0.015,
        theme,
        css: `.p-\\[32px\\] { padding: 32px; } .rotate-45 { rotate: 45deg; }\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-slate-100', 'p-[32px]'],
          children: [
            { kind: 'block', classes: ['w-8', 'h-5', 'bg-[#1d4ed8]', 'rotate-45', candidate] },
          ],
        },
      })
    }
  }
  // 18. perspective
  else if (rec.test === 'perspective') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      cases.push({
        id: h.nextId(`tw-perspective-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio: 0.02,
        theme,
        css: `.p-\\[24px\\] { padding: 24px; } .rotate-y-45 { transform: rotateY(45deg); }\n${rec.css}`,
        root: {
          kind: 'block',
          classes: ['bg-slate-100', 'p-[24px]', candidate],
          children: [{ kind: 'block', classes: ['w-10', 'h-7', 'bg-[#1d4ed8]', 'rotate-y-45'] }],
        },
      })
    }
  }
  // 19. table-layout / border-collapse / border-spacing
  else if (
    rec.test === 'table-layout' ||
    rec.test === 'border-collapse' ||
    rec.test === 'border-spacing' ||
    rec.test === 'border-spacing-x' ||
    rec.test === 'border-spacing-y'
  ) {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (candidate.includes('123px')) continue
      const extraClasses =
        rec.test === 'border-collapse'
          ? ['border-spacing-2', candidate]
          : rec.test.startsWith('border-spacing')
            ? ['border-separate', candidate]
            : ['border-separate', candidate]
      const extraCss =
        rec.test === 'border-collapse'
          ? '.border-spacing-2 { border-spacing: 8px; }'
          : '.border-separate { border-collapse: separate; }'
      const isFixed = candidate === 'table-fixed'
      cases.push({
        id: h.nextId(`tw-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        maxAeRatio:
          rec.test === 'border-collapse' && candidate === 'border-collapse' ? 0.015 : undefined,
        theme,
        css: `table { border-spacing: 0; } td { padding: 0; } ${extraCss}\n${rec.css}`,
        root: {
          kind: 'table',
          classes: filterDisplayClasses('table', ['w-30', 'bg-slate-100', ...extraClasses]),
          children: isFixed
            ? [
                {
                  kind: 'tr',
                  children: [
                    {
                      kind: 'td',
                      classes: ['w-11', 'border-2', 'border-slate-800', 'bg-red-500'],
                      children: [{ kind: 'block', classes: ['h-5'] }],
                    },
                    {
                      kind: 'td',
                      classes: ['border-2', 'border-slate-800', 'bg-[#22c55e]'],
                      children: [{ kind: 'block', classes: ['h-5'] }],
                    },
                  ],
                },
                {
                  kind: 'tr',
                  children: [
                    {
                      kind: 'td',
                      classes: ['border-2', 'border-slate-800', 'bg-blue-500'],
                      children: [{ kind: 'block', classes: ['h-5'] }],
                    },
                    {
                      kind: 'td',
                      classes: ['border-2', 'border-slate-800', 'bg-amber-500'],
                      children: [{ kind: 'block', classes: ['h-5'] }],
                    },
                  ],
                },
              ]
            : [
                {
                  kind: 'tr',
                  children: [
                    {
                      kind: 'td',
                      classes: ['border-2', 'border-slate-800', 'bg-red-500'],
                      children: [{ kind: 'block', classes: ['w-6.5', 'h-5'] }],
                    },
                    {
                      kind: 'td',
                      classes: ['border-2', 'border-slate-800', 'bg-[#22c55e]'],
                      children: [{ kind: 'block', classes: ['w-14', 'h-5'] }],
                    },
                  ],
                },
                {
                  kind: 'tr',
                  children: [
                    {
                      kind: 'td',
                      classes: ['border-2', 'border-slate-800', 'bg-blue-500'],
                      children: [{ kind: 'block', classes: ['w-6.5', 'h-5'] }],
                    },
                    {
                      kind: 'td',
                      classes: ['border-2', 'border-slate-800', 'bg-amber-500'],
                      children: [{ kind: 'block', classes: ['w-6.5', 'h-5'] }],
                    },
                  ],
                },
              ],
        },
      })
    }
  }
  // 20. columns
  else if (rec.test === 'columns') {
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      if (!['columns-auto', 'columns-4', 'columns-3xs'].includes(candidate)) continue
      const width = candidate === 'columns-3xs' ? 600 : candidate === 'columns-auto' ? 182 : 180
      cases.push({
        id: h.nextId(`tw-columns-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `.col-gap-16 { column-gap: 16px; } .w-full { width: 100%; } .break-inside-avoid { break-inside: avoid; }\n${rec.css}`,
        root: {
          kind: 'columns',
          classes: [pxClass('w', width), 'bg-slate-100', 'col-gap-16', candidate],
          children: [
            { kind: 'block', classes: ['h-5', 'bg-red-500', 'w-full', 'break-inside-avoid'] },
            { kind: 'block', classes: ['h-5', 'bg-[#22c55e]', 'w-full', 'break-inside-avoid'] },
            { kind: 'block', classes: ['h-5', 'bg-blue-500', 'w-full', 'break-inside-avoid'] },
            { kind: 'block', classes: ['h-5', 'bg-amber-500', 'w-full', 'break-inside-avoid'] },
          ],
        },
      })
    }
  }

  return cases
}
