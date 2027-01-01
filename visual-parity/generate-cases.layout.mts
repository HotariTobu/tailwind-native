import type { CollectedRecord, VisualCase } from './generate-cases.effects.mts'
import { cssContainsCandidate, parseLengthPx } from './generate-cases.helpers.mts'

const INSET_TESTS = new Set([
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
])

export function buildLayoutCases(
  rec: CollectedRecord,
  theme: Record<string, string>,
  nextId: (label: string) => string,
): VisualCase[] {
  const cases: VisualCase[] = []

  // Visibility, Display, Isolation, Overflow, Z-index, Position, Inset*
  if (rec.test === 'visibility') {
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
              candidate === 'block' ? ['w-18', 'bg-slate-100', 'block'] : ['w-18', 'bg-slate-100'],
            children: [
              { kind: 'block', classes: ['w-6', 'h-5', 'bg-red-500'] },
              { kind: 'block', classes: ['w-6', 'h-5', 'bg-blue-500'] },
            ],
          },
        })
      }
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
    }
  } else if (INSET_TESTS.has(rec.test)) {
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
    }
  }

  return cases
}
