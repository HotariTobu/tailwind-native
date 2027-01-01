import { type CollectedRecord, pxClass, type VisualCase } from './generate-cases.effects.mts'
import {
  cssContainsCandidate,
  parseAspectRatio,
  parseFraction,
  parseLengthPx,
} from './generate-cases.helpers.mts'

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

const WIDTH_TESTS = new Set(['width', 'inline-size'])
const HEIGHT_TESTS = new Set(['height', 'block-size'])
const MIN_WIDTH_TESTS = new Set(['min-width', 'min-inline-size'])
const MAX_WIDTH_TESTS = new Set(['max-width', 'max-inline-size'])
const MIN_HEIGHT_TESTS = new Set(['min-height', 'min-block-size'])
const MAX_HEIGHT_TESTS = new Set(['max-height', 'max-block-size'])

const VIEWPORT_WIDTH_TOKENS = new Set(['screen', 'svw', 'lvw', 'dvw'])
const VIEWPORT_HEIGHT_TOKENS = new Set(['screen', 'svh', 'lvh', 'dvh'])

export function buildSizingCases(
  rec: CollectedRecord,
  theme: Record<string, string>,
  nextId: (label: string) => string,
): VisualCase[] {
  const cases: VisualCase[] = []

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
        children: [{ kind: 'block', classes: ['w-6', 'h-6', 'bg-[#1d4ed8]', ...rec.candidates] }],
      },
    })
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
    }
  }

  return cases
}
