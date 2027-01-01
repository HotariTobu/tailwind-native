import {
  type CollectedRecord,
  filterDisplayClasses,
  pxClass,
  type VisualCase,
} from './generate-cases.effects.mts'
import {
  cssContainsCandidate,
  isSupportedBgColorCandidate,
  isSupportedColorArg,
  parseLineWidthPx,
} from './generate-cases.helpers.mts'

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

export function buildBordersCases(
  rec: CollectedRecord,
  theme: Record<string, string>,
  nextId: (label: string) => string,
): VisualCase[] {
  const cases: VisualCase[] = []

  // Background colors
  if (rec.test === 'bg') {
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
    }
  }
  // Opacity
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
    }
  }
  // Rounded corners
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
    }
  }
  // Borders (all sides, custom default width, styles)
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
    }
  }
  // Outline & Outline-offset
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
    }
  }
  // Ring & Inset-ring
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
    }
  }
  // Divide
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
    }
  }

  return cases
}
