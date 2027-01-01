import {
  type CollectedRecord,
  filterDisplayClasses,
  pxClass,
  type VisualCase,
} from './generate-cases.effects.mts'
import { cssContainsCandidate, parseLengthPx } from './generate-cases.helpers.mts'

const FLEX_WRAP_CANDIDATES = new Set(['flex-nowrap', 'flex-wrap', 'flex-wrap-reverse'])
const GAP_CANDIDATE_RE = /^gap-(.+)$/

export function buildFlexCases(
  rec: CollectedRecord,
  theme: Record<string, string>,
  nextId: (label: string) => string,
): VisualCase[] {
  const cases: VisualCase[] = []

  // Flex-wrap
  if (rec.test === 'flex-wrap') {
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
    }
  }
  // Gap (gap-x / gap-y are handled by buildEffectsCases)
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
    }
  }
  // Flex direction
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
    }
  }
  // Flex shorthand, grow, shrink, basis, order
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
    }
  }
  // Flex/Grid Alignment: justify, items, align-content, self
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
    }
  }
  // Space-x & Space-y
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
    }
  }

  return cases
}
