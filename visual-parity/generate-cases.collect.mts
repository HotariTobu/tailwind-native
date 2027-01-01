import fs from 'node:fs'
import { createRequire } from 'node:module'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import type { CollectedRecord } from './generate-cases.effects.mts'

const __dirname = fileURLToPath(new URL('.', import.meta.url))
const tailwindRepoRoot = process.env.VISUAL_PARITY_TAILWIND_DIR
  ? path.resolve(process.env.VISUAL_PARITY_TAILWIND_DIR)
  : path.resolve(__dirname, '../tailwindcss')
const tailwindPkgRoot = path.resolve(tailwindRepoRoot, 'packages/tailwindcss')

const TARGET_TEST_FILES = [
  path.resolve(tailwindPkgRoot, 'src/utilities.test.ts'),
  path.resolve(tailwindPkgRoot, 'src/variants.test.ts'),
]

export type TailwindCompile = (
  input: string,
  options?: {
    base?: string
    loadStylesheet?: (
      id: string,
      base: string,
    ) => Promise<{ path: string; base: string; content: string }>
  },
) => Promise<{ build: (candidates: string[]) => string }>

interface QueuedTest {
  file: string
  name: string
  fn: () => unknown
}

interface CollectorBridge {
  describe: (name: string, fn: () => void) => void
  test: ((name: string, fn: () => unknown) => void) & {
    each: (rows: unknown[][]) => (name: string, fn: (...args: unknown[]) => unknown) => void
  }
  expect: () => unknown
  vi: {
    spyOn: (
      obj: Record<string, unknown>,
      method: string,
    ) => {
      mockImplementation: (fn: (...args: unknown[]) => unknown) => unknown
      [Symbol.dispose]: () => void
    }
  }
  record: (
    kind: 'run' | 'compileCss' | 'build',
    candidates: string[],
    input: string,
    css: string,
  ) => void
  enterRun: () => void
  exitRun: () => void
  inRun: () => boolean
}

const BRIDGE_KEY = '__twVisualParityCollector__'

function createExpectProxy(asyncMatcher: boolean): unknown {
  const proxy: unknown = new Proxy(
    {},
    {
      get(_target, prop) {
        if (prop === 'then') return undefined
        if (prop === 'not') return proxy
        if (prop === 'resolves' || prop === 'rejects') return createExpectProxy(true)
        return () => (asyncMatcher ? Promise.resolve() : undefined)
      },
    },
  )
  return proxy
}

interface ViteDevServerLike {
  ssrLoadModule: (url: string) => Promise<unknown>
  close: () => Promise<void>
}

async function createViteServer(plugins: unknown[]): Promise<ViteDevServerLike> {
  const vitestPkg = fs.realpathSync(
    path.resolve(tailwindRepoRoot, 'node_modules/vitest/package.json'),
  )
  const req = createRequire(vitestPkg)
  const vitePkg = req.resolve('vite/package.json')
  const vitePkgJson = JSON.parse(fs.readFileSync(vitePkg, 'utf8')) as {
    exports?: { '.'?: { import?: string } }
    main?: string
  }
  const viteRel = vitePkgJson.exports?.['.']?.import ?? vitePkgJson.main ?? 'dist/node/index.js'
  const viteEntry = pathToFileURL(path.resolve(path.dirname(vitePkg), viteRel)).href
  const { createServer } = (await import(viteEntry)) as {
    createServer: (config: Record<string, unknown>) => Promise<ViteDevServerLike>
  }
  return createServer({
    root: tailwindPkgRoot,
    logLevel: 'silent',
    server: { middlewareMode: true, hmr: false, watch: null },
    ssr: { noExternal: ['vitest'] },
    optimizeDeps: { noDiscovery: true },
    plugins: plugins as never,
  })
}

export async function collectTailwindRecords(): Promise<{
  records: CollectedRecord[]
  compile: TailwindCompile
  close: () => Promise<void>
}> {
  const records: CollectedRecord[] = []
  const queue: QueuedTest[] = []
  const describeStack: string[] = []
  let loadingFile = ''
  let currentFile = ''
  let currentTest = ''
  let runDepth = 0

  const describe = (name: string, fn: () => void) => {
    describeStack.push(name)
    try {
      fn()
    } finally {
      describeStack.pop()
    }
  }

  const enqueue = (name: string, fn: () => unknown) => {
    const fullName = describeStack.length > 0 ? `${describeStack.join(' > ')} > ${name}` : name
    queue.push({ file: loadingFile, name: fullName, fn })
  }

  const test = Object.assign(enqueue, {
    each: (rows: unknown[][]) => (name: string, fn: (...args: unknown[]) => unknown) => {
      for (const row of rows) {
        const args = Array.isArray(row) ? row : [row]
        enqueue(name, () => fn(...args))
      }
    },
  })

  const vi = {
    spyOn(obj: Record<string, unknown>, method: string) {
      const original = obj[method]
      const restore = () => {
        obj[method] = original
      }
      const spy = {
        mock: { calls: [] as unknown[][] },
        mockImplementation(fn: (...args: unknown[]) => unknown) {
          obj[method] = fn
          return spy
        },
        mockRestore: restore,
        [Symbol.dispose]: restore,
      }
      return spy
    },
  }

  const syncProxy = createExpectProxy(false)
  const bridge: CollectorBridge = {
    describe,
    test,
    expect: () => syncProxy,
    vi,
    record(kind, candidates, input, css) {
      records.push({ kind, file: currentFile, test: currentTest, candidates, input, css })
    },
    enterRun() {
      runDepth += 1
    },
    exitRun() {
      runDepth -= 1
    },
    inRun() {
      return runDepth > 0
    },
  }

  const targetSet = new Set(TARGET_TEST_FILES.map((file) => path.resolve(file)))
  const realRunPath = path.resolve(tailwindPkgRoot, 'src/test-utils/run.ts')
  const realIndexPath = path.resolve(tailwindPkgRoot, 'src/index.ts')

  const VIRTUAL_VITEST = '\0tw-collect:vitest'
  const VIRTUAL_RUN = '\0tw-collect:run'
  const VIRTUAL_INDEX = '\0tw-collect:index'

  const hookPlugin = {
    name: 'tw-visual-parity-collector',
    enforce: 'pre' as const,
    resolveId(id: string, importer?: string) {
      if (id === 'vitest') return VIRTUAL_VITEST
      if (importer && targetSet.has(path.resolve(importer))) {
        if (id === './test-utils/run') return VIRTUAL_RUN
        if (id === '.') return VIRTUAL_INDEX
      }
      return null
    },
    load(id: string) {
      if (id === VIRTUAL_VITEST) {
        return `const b = globalThis[${JSON.stringify(BRIDGE_KEY)}];
export const describe = b.describe;
export const test = b.test;
export const expect = b.expect;
export const vi = b.vi;
`
      }
      if (id === VIRTUAL_RUN) {
        return `import * as actual from ${JSON.stringify(realRunPath)};
const b = globalThis[${JSON.stringify(BRIDGE_KEY)}];
export * from ${JSON.stringify(realRunPath)};
export async function run(candidates, input = '@tailwind utilities;', options) {
  b.enterRun();
  try {
    const css = await actual.run(candidates, input, options);
    b.record('run', candidates, input, css);
    return css;
  } finally {
    b.exitRun();
  }
}
export async function compileCss(cssInput, options) {
  b.enterRun();
  try {
    const css = await actual.compileCss(cssInput, options);
    b.record('compileCss', [], cssInput, css);
    return css;
  } finally {
    b.exitRun();
  }
}
`
      }
      if (id === VIRTUAL_INDEX) {
        return `import * as actual from ${JSON.stringify(realIndexPath)};
const b = globalThis[${JSON.stringify(BRIDGE_KEY)}];
export * from ${JSON.stringify(realIndexPath)};
export async function compile(input, options) {
  const compiled = await actual.compile(input, options);
  const originalBuild = compiled.build;
  return {
    ...compiled,
    build(candidates) {
      const css = originalBuild(candidates);
      if (!b.inRun()) {
        b.record('build', candidates, input, css);
      }
      return css;
    },
  };
}
`
      }
      return null
    },
  }

  process.env.NODE_ENV = 'test'
  ;(globalThis as Record<string, unknown>)[BRIDGE_KEY] = bridge

  const server = await createViteServer([hookPlugin])
  try {
    for (const file of TARGET_TEST_FILES) {
      loadingFile = path.relative(tailwindRepoRoot, file)
      await server.ssrLoadModule(file)
    }

    for (const item of queue) {
      currentFile = item.file
      currentTest = item.name
      await item.fn()
    }

    const indexMod = (await server.ssrLoadModule(realIndexPath)) as { compile: TailwindCompile }
    return {
      records,
      compile: indexMod.compile,
      close: async () => {
        delete (globalThis as Record<string, unknown>)[BRIDGE_KEY]
        await server.close()
      },
    }
  } catch (err) {
    delete (globalThis as Record<string, unknown>)[BRIDGE_KEY]
    await server.close()
    throw err
  }
}
