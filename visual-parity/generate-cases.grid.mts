import {
  type CollectedRecord,
  filterDisplayClasses,
  pxClass,
  type VisualCase,
} from './generate-cases.effects.mts'
import { cssContainsCandidate } from './generate-cases.helpers.mts'

export function buildGridCases(
  rec: CollectedRecord,
  theme: Record<string, string>,
  nextId: (label: string) => string,
): VisualCase[] {
  const cases: VisualCase[] = []

  // Grid: grid-cols, grid-rows, grid-flow, auto-cols, auto-rows, col*, row*, place-*, justify-items, justify-self
  if (rec.test === 'grid-cols') {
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
    }
  } else if (['col', 'col-start', 'col-end', 'row', 'row-start', 'row-end'].includes(rec.test)) {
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
    }
  }

  return cases
}
