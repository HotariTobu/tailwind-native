import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { expect, vi } from 'vitest'

const __dirname = fileURLToPath(new URL('.', import.meta.url))
const tailwindRepoRoot = path.resolve(__dirname, '../tailwindcss')
const outputPath = process.env.TW_TAILWIND_CASES_JSONL

let runDepth = 0

function record(kind: 'run' | 'compileCss' | 'build', candidates: string[], input: string, css: string) {
  if (!outputPath) return
  const state = expect.getState()
  const file = state.testPath ? path.relative(tailwindRepoRoot, state.testPath) : ''
  const test = state.currentTestName ?? ''
  const entry = { kind, file, test, candidates, input, css }
  fs.appendFileSync(outputPath, `${JSON.stringify(entry)}\n`)
}

vi.mock('../tailwindcss/packages/tailwindcss/src/test-utils/run.ts', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../tailwindcss/packages/tailwindcss/src/test-utils/run.ts')>()

  return {
    ...actual,
    async run(
      candidates: string[],
      input = '@tailwind utilities;',
      options?: Parameters<typeof actual.run>[2],
    ) {
      runDepth += 1
      try {
        const css = await actual.run(candidates, input, options)
        record('run', candidates, input, css)
        return css
      } finally {
        runDepth -= 1
      }
    },
    async compileCss(
      cssInput: string,
      options?: Parameters<typeof actual.compileCss>[1],
    ) {
      runDepth += 1
      try {
        const css = await actual.compileCss(cssInput, options)
        record('compileCss', [], cssInput, css)
        return css
      } finally {
        runDepth -= 1
      }
    },
  }
})

vi.mock('../tailwindcss/packages/tailwindcss/src/index.ts', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../tailwindcss/packages/tailwindcss/src/index.ts')>()

  return {
    ...actual,
    async compile(
      input: Parameters<typeof actual.compile>[0],
      options?: Parameters<typeof actual.compile>[1],
    ) {
      const compiled = await actual.compile(input, options)
      const originalBuild = compiled.build
      return {
        ...compiled,
        build(candidates: string[]) {
          const css = originalBuild(candidates)
          if (runDepth === 0) {
            record('build', candidates, input, css)
          }
          return css
        },
      }
    },
  }
})
