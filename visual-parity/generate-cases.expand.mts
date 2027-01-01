import crypto from 'node:crypto'
import type {
  CaseViewportSize,
  ElementNode,
  VisualCase as ExpandedVisualCase,
} from './case-schema.mts'
import { FONT_MANIFEST_DIGEST } from './download-fonts.mts'

const RENDERER_VERSION = 'v2'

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

export function collectClasses(node: ElementNode, out: Set<string>): void {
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
    renderer: RENDERER_VERSION,
    fonts: FONT_MANIFEST_DIGEST,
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

export function expandCase(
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
