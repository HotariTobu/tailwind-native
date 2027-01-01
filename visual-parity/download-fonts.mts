import crypto from 'node:crypto'
import fs from 'node:fs'
import path from 'node:path'
import { pathToFileURL } from 'node:url'

const NOTO_COMMIT = 'e0ddd89f2ace818daaa29029b6f19374b8ce4d77'
const BASE_URL = `https://raw.githubusercontent.com/notofonts/notofonts.github.io/${NOTO_COMMIT}/fonts`

const FONTS: Array<{ dir: string; file: string; sha256: string }> = [
  {
    dir: 'NotoSans/hinted/ttf',
    file: 'NotoSans-Light.ttf',
    sha256: '8bf10e8d399c5b70554eb76fe2629899a1098f1a8acb599804b76c619845ce0c',
  },
  {
    dir: 'NotoSans/hinted/ttf',
    file: 'NotoSans-Regular.ttf',
    sha256: '478c558ea716033cd60c03438f628dfa75694dcf6b5f6d505a2f05fd2b4f3823',
  },
  {
    dir: 'NotoSans/hinted/ttf',
    file: 'NotoSans-Italic.ttf',
    sha256: '467e3f89eeca4108bb8710a2b9e0cf2281ac56d5b0609211a83776d0505eecb5',
  },
  {
    dir: 'NotoSans/hinted/ttf',
    file: 'NotoSans-Medium.ttf',
    sha256: '635d93d1131d791f2576de90b3bb0f7cdf61929906e8420a61b5f7f8e76420bb',
  },
  {
    dir: 'NotoSans/hinted/ttf',
    file: 'NotoSans-SemiBold.ttf',
    sha256: 'a4e91fd530ac2b4ef5367240144ff37d7d65d66cf76f2e9a2187b93c676f92d0',
  },
  {
    dir: 'NotoSans/hinted/ttf',
    file: 'NotoSans-Bold.ttf',
    sha256: '1df075a380fc7cb898acf64c1f7b3b4dd780de3caa860178bf929de35817a913',
  },
  {
    dir: 'NotoSans/hinted/ttf',
    file: 'NotoSans-Condensed.ttf',
    sha256: '806816f70ef268abf388acdacf6b2e169f58f70c9f063515eef16a1f256eace6',
  },
  {
    dir: 'NotoSerif/hinted/ttf',
    file: 'NotoSerif-Regular.ttf',
    sha256: '19e72cd8d595fae5bd74a5206f5d938512e1183d4fed7abb1ec1be1d7efa5f88',
  },
  {
    dir: 'NotoSerif/hinted/ttf',
    file: 'NotoSerif-Italic.ttf',
    sha256: '749e80e313ef711f9373c6cce17c72297ef05490b3dcda7967d1d5d90bf1183f',
  },
  {
    dir: 'NotoSerif/hinted/ttf',
    file: 'NotoSerif-Bold.ttf',
    sha256: '96656aa5cec8f1d6fd0e804c1fad397e1a1cfa082e6642124e0bda68cd8363ce',
  },
  {
    dir: 'NotoSansMono/hinted/ttf',
    file: 'NotoSansMono-Regular.ttf',
    sha256: 'db4d43374dcaf3d613296f6305c98b6c6a6a479fafa0c59fc4b5f3d3fafbf7d0',
  },
  {
    dir: 'NotoSansMono/hinted/ttf',
    file: 'NotoSansMono-Medium.ttf',
    sha256: 'e1fd829ca27e10eb2a9ba9f096bae1b0d0cb8fb963815c5ae3957c79f708acc9',
  },
  {
    dir: 'NotoSansMono/hinted/ttf',
    file: 'NotoSansMono-SemiBold.ttf',
    sha256: '236322cb2cc625d5de370336f91af8d32a60ce18647fbc2e5486d710398e0096',
  },
  {
    dir: 'NotoSansMono/hinted/ttf',
    file: 'NotoSansMono-Bold.ttf',
    sha256: '036922e0b16d008fec7ced395a26c8bc6b110cc15cdb8b7757c433ff1864959b',
  },
]

const REQUEST_TIMEOUT_MS = 30_000
const MAX_ATTEMPTS = 3
const INITIAL_BACKOFF_MS = 500
const CONCURRENCY_LIMIT = 4

export const FONT_MANIFEST_DIGEST = crypto
  .createHash('sha256')
  .update(JSON.stringify({ commit: NOTO_COMMIT, fonts: FONTS }))
  .digest('hex')
  .slice(0, 16)

function sha256Hex(buf: Buffer): string {
  return crypto.createHash('sha256').update(buf).digest('hex')
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms))
}

async function fetchWithRetry(url: string): Promise<Buffer> {
  let lastError: unknown
  for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt++) {
    try {
      const res = await fetch(url, { signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS) })
      if (!res.ok) {
        const err = new Error(`Failed to download ${url}: HTTP ${res.status}`)
        if (res.status >= 400 && res.status < 500 && res.status !== 429) {
          throw err
        }
        lastError = err
      } else {
        return Buffer.from(await res.arrayBuffer())
      }
    } catch (err) {
      if (err instanceof Error && err.message.startsWith('Failed to download ')) {
        throw err
      }
      lastError = err
    }
    if (attempt < MAX_ATTEMPTS) {
      await sleep(INITIAL_BACKOFF_MS * 2 ** (attempt - 1))
    }
  }
  throw lastError
}

async function downloadFont(
  outDir: string,
  { dir, file, sha256 }: (typeof FONTS)[number],
): Promise<void> {
  const dest = path.join(outDir, file)
  if (fs.existsSync(dest) && sha256Hex(fs.readFileSync(dest)) === sha256) return
  const url = `${BASE_URL}/${dir}/${file}`
  const buf = await fetchWithRetry(url)
  const actual = sha256Hex(buf)
  if (actual !== sha256) {
    throw new Error(`SHA-256 mismatch for ${file}: expected ${sha256}, got ${actual}`)
  }
  const tmpDest = `${dest}.tmp.${process.pid}`
  try {
    fs.writeFileSync(tmpDest, buf)
    fs.renameSync(tmpDest, dest)
  } catch (err) {
    try {
      fs.unlinkSync(tmpDest)
    } catch {
      // ignore cleanup errors
    }
    throw err
  }
}

async function main(): Promise<void> {
  const [outDir] = process.argv.slice(2)
  if (!outDir) {
    console.error('Usage: node download-fonts.mts <output-dir>')
    process.exit(1)
  }
  fs.mkdirSync(outDir, { recursive: true })
  let cursor = 0
  const workerCount = Math.min(CONCURRENCY_LIMIT, FONTS.length)
  const worker = async () => {
    while (true) {
      const idx = cursor++
      if (idx >= FONTS.length) break
      await downloadFont(outDir, FONTS[idx])
    }
  }
  await Promise.all(Array.from({ length: workerCount }, () => worker()))
}

if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  main().catch((err) => {
    console.error(err)
    process.exit(1)
  })
}
