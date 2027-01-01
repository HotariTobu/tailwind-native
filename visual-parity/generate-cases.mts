import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { CaseFileSchema, type VisualCase as ExpandedVisualCase } from './case-schema.mts'
import { buildBordersCases } from './generate-cases.borders.mts'
import { collectTailwindRecords, type TailwindCompile } from './generate-cases.collect.mts'
import {
  buildEffectsCases,
  type CollectedRecord,
  type VisualCase as RawVisualCase,
} from './generate-cases.effects.mts'
import { collectClasses, expandCase } from './generate-cases.expand.mts'
import { buildFlexCases } from './generate-cases.flex.mts'
import { buildGridCases } from './generate-cases.grid.mts'
import {
  cssContainsCandidate,
  isSupportedColorArg,
  parseLengthPx,
  parseThemeVars,
  sanitizeId,
} from './generate-cases.helpers.mts'
import { buildLayoutCases } from './generate-cases.layout.mts'
import { buildSizingCases } from './generate-cases.sizing.mts'
import { buildVariantsCases } from './generate-cases.variants.mts'

const __dirname = fileURLToPath(new URL('.', import.meta.url))
const repoRoot = path.resolve(__dirname, '..')
const tailwindRepoRoot = process.env.VISUAL_PARITY_TAILWIND_DIR
  ? path.resolve(process.env.VISUAL_PARITY_TAILWIND_DIR)
  : path.resolve(repoRoot, 'tailwindcss')
const tailwindPkgRoot = path.resolve(tailwindRepoRoot, 'packages/tailwindcss')
const extraCasesDir = path.resolve(__dirname, 'extra-cases')

const UTILITY_CASE_BUILDERS = [
  buildSizingCases,
  buildBordersCases,
  buildFlexCases,
  buildGridCases,
  buildLayoutCases,
]

function buildTailwindCases(records: CollectedRecord[]): {
  cases: RawVisualCase[]
  unmapped: { file: string; test: string; candidates: string[] }[]
} {
  const cases: RawVisualCase[] = []
  const unmapped: { file: string; test: string; candidates: string[] }[] = []
  let seq = 1

  const nextId = (label: string) => `${String(seq++).padStart(4, '0')}-${sanitizeId(label)}`

  for (const rec of records) {
    if (!rec.css.trim()) continue
    const theme = parseThemeVars(rec.input)
    let mappedAny = false

    if (rec.file === 'packages/tailwindcss/src/utilities.test.ts') {
      for (const build of UTILITY_CASE_BUILDERS) {
        const built = build(rec, theme, nextId)
        if (built.length > 0) {
          cases.push(...built)
          mappedAny = true
          break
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
