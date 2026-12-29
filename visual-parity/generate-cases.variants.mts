import type { CollectedRecord, ElementNode, VisualCase } from './generate-cases.effects.mts'

export interface VariantsBuildHelpers {
  nextId: (raw: string) => string
  cssContainsCandidate: (css: string, candidate: string) => boolean
}

export interface ExtendedVisualCase extends VisualCase {
  colorScheme?: 'light' | 'dark'
  media?: 'screen' | 'print'
}

function twoBoxItem(classes: string[] = []): ElementNode {
  return {
    type: 'box',
    classes,
    style: { background: '#e2e8f0' },
    children: [
      { type: 'box', style: { width: 16, height: 16, background: '#ef4444' } },
      { type: 'box', style: { width: 16, height: 16, background: '#3b82f6' } },
    ],
  }
}

export function buildVariantsCases(
  rec: CollectedRecord,
  theme: Record<string, string>,
  h: VariantsBuildHelpers,
): ExtendedVisualCase[] {
  const cases: ExtendedVisualCase[] = []

  // 1. Child variants: first, last, only, odd, even, nth, not
  if (['first', 'last', 'only', 'odd', 'even'].includes(rec.test)) {
    const candidate = `${rec.test}:flex`
    if (h.cssContainsCandidate(rec.css, candidate)) {
      const count = rec.test === 'only' ? 1 : 3
      const children: ElementNode[] = []
      for (let i = 0; i < count; i++) {
        children.push(twoBoxItem([candidate]))
      }
      cases.push({
        id: h.nextId(`tw-var-${rec.test}-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `.gap-2 { gap: 8px; } .flex-col-root { display: flex; flex-direction: column; gap: 8px; }\n${rec.css}`,
        root: {
          type: 'flex',
          classes: ['flex-col-root', 'flex', 'flex-col', 'gap-2'],
          style: { background: '#f8fafc' },
          children,
        },
      })
    }
  } else if (rec.test === 'nth') {
    for (const candidate of [
      'nth-3:flex',
      'nth-[2n+1]:flex',
      'nth-last-3:flex',
      'nth-last-[2n+1]:flex',
    ]) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      cases.push({
        id: h.nextId(`tw-var-nth-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `.flex-col-root { display: flex; flex-direction: column; gap: 4px; }\n${rec.css}`,
        root: {
          type: 'flex',
          classes: ['flex-col-root', 'flex', 'flex-col', 'gap-1'],
          style: { background: '#f8fafc' },
          children: [0, 1, 2, 3].map(() => twoBoxItem([candidate])),
        },
      })
    }
  } else if (rec.test === 'not') {
    for (const candidate of ['not-first:flex', 'not-last:flex', 'not-odd:flex', 'not-even:flex']) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      cases.push({
        id: h.nextId(`tw-var-not-${candidate}`),
        source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
        direction: 'ltr',
        theme,
        css: `.flex-col-root { display: flex; flex-direction: column; gap: 4px; }\n${rec.css}`,
        root: {
          type: 'flex',
          classes: ['flex-col-root', 'flex', 'flex-col', 'gap-1'],
          style: { background: '#f8fafc' },
          children: [0, 1, 2].map(() => twoBoxItem([candidate])),
        },
      })
    }
  }
  // 2. Direction variants: rtl, ltr
  else if (rec.test === 'rtl' || rec.test === 'ltr') {
    const candidate = `${rec.test}:flex`
    if (h.cssContainsCandidate(rec.css, candidate)) {
      for (const dir of ['ltr', 'rtl'] as const) {
        cases.push({
          id: h.nextId(`tw-var-${rec.test}-${dir}`),
          source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
          direction: dir,
          theme,
          css: rec.css,
          root: twoBoxItem([candidate]),
        })
      }
    }
  }
  // 3. Dark mode variant
  else if (rec.test === 'dark') {
    const candidate = 'dark:flex'
    if (h.cssContainsCandidate(rec.css, candidate)) {
      for (const scheme of ['light', 'dark'] as const) {
        cases.push({
          id: h.nextId(`tw-var-dark-${scheme}`),
          source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
          direction: 'ltr',
          colorScheme: scheme,
          theme,
          css: rec.css,
          root: twoBoxItem([candidate]),
        })
      }
    }
  }
  // 4. Print mode variant
  else if (rec.test === 'print') {
    const candidate = 'print:flex'
    if (h.cssContainsCandidate(rec.css, candidate)) {
      for (const media of ['screen', 'print'] as const) {
        cases.push({
          id: h.nextId(`tw-var-print-${media}`),
          source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
          direction: 'ltr',
          media,
          theme,
          css: rec.css,
          root: twoBoxItem([candidate]),
        })
      }
    }
  }
  // 5. Orientation variants: portrait, landscape
  else if (rec.test === 'portrait' || rec.test === 'landscape') {
    const candidate = `${rec.test}:flex`
    if (h.cssContainsCandidate(rec.css, candidate)) {
      for (const vp of [
        { label: 'portrait', width: 120, height: 200 },
        { label: 'landscape', width: 200, height: 120 },
      ]) {
        cases.push({
          id: h.nextId(`tw-var-${rec.test}-${vp.label}`),
          source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
          direction: 'ltr',
          viewport: { width: vp.width, height: vp.height },
          theme,
          css: rec.css,
          root: twoBoxItem([candidate]),
        })
      }
    }
  }
  // 6. Responsive breakpoints: default breakpoints, min-*, max-*
  else if (rec.test === 'default breakpoints' || rec.test === 'min-*' || rec.test === 'max-*') {
    const bpWidths: Record<string, number> = {
      sm: 640,
      md: 768,
      lg: 1024,
      xl: 1280,
      '2xl': 1536,
    }
    for (const candidate of rec.candidates) {
      if (!h.cssContainsCandidate(rec.css, candidate)) continue
      const m = /^(min-|max-)?(sm|md|lg|xl|2xl):flex$/.exec(candidate)
      if (!m) continue
      const bp = m[2]
      const threshold = bpWidths[bp]
      for (const delta of [-40, 40]) {
        const w = threshold + delta
        cases.push({
          id: h.nextId(`tw-var-bp-${candidate}-${w}`),
          source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate },
          direction: 'ltr',
          viewport: { width: w, height: 120 },
          theme,
          css: rec.css,
          root: twoBoxItem([candidate]),
        })
      }
    }
  }
  // 7. Container queries
  else if (rec.test === 'container queries') {
    const cqSpecs: {
      candidate: string
      containerClass: string
      containerCss: string
      widths: number[]
    }[] = [
      {
        candidate: '@lg:flex',
        containerClass: '@container',
        containerCss: '.\\@container { container-type: inline-size; }',
        widths: [400, 1080],
      },
      {
        candidate: '@[123px]:flex',
        containerClass: '@container',
        containerCss: '.\\@container { container-type: inline-size; }',
        widths: [100, 160],
      },
      {
        candidate: '@max-lg:flex',
        containerClass: '@container',
        containerCss: '.\\@container { container-type: inline-size; }',
        widths: [400, 1080],
      },
      {
        candidate: '@[456px]/name:flex',
        containerClass: '@container/name',
        containerCss: '.\\@container\\/name { container-type: inline-size; container-name: name; }',
        widths: [400, 500],
      },
    ]
    for (const spec of cqSpecs) {
      if (!h.cssContainsCandidate(rec.css, spec.candidate)) continue
      for (const w of spec.widths) {
        cases.push({
          id: h.nextId(`tw-var-cq-${spec.candidate}-${w}`),
          source: { kind: 'tailwind', file: rec.file, test: rec.test, candidate: spec.candidate },
          direction: 'ltr',
          theme,
          css: `.w-fit { width: fit-content; } ${spec.containerCss}\n${rec.css}`,
          root: {
            type: 'box',
            classes: [spec.containerClass],
            style: { width: w, background: '#f8fafc' },
            children: [twoBoxItem(['w-fit', spec.candidate])],
          },
        })
      }
    }
  }

  return cases
}
