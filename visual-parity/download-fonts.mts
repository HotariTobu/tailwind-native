import crypto from 'node:crypto'
import fs from 'node:fs'
import path from 'node:path'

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

function sha256Hex(buf: Buffer): string {
  return crypto.createHash('sha256').update(buf).digest('hex')
}

async function main(): Promise<void> {
  const [outDir] = process.argv.slice(2)
  if (!outDir) {
    console.error('Usage: node download-fonts.mts <output-dir>')
    process.exit(1)
  }
  fs.mkdirSync(outDir, { recursive: true })
  await Promise.all(
    FONTS.map(async ({ dir, file, sha256 }) => {
      const dest = path.join(outDir, file)
      if (fs.existsSync(dest) && sha256Hex(fs.readFileSync(dest)) === sha256) return
      const url = `${BASE_URL}/${dir}/${file}`
      const res = await fetch(url)
      if (!res.ok) {
        throw new Error(`Failed to download ${url}: HTTP ${res.status}`)
      }
      const buf = Buffer.from(await res.arrayBuffer())
      const actual = sha256Hex(buf)
      if (actual !== sha256) {
        throw new Error(`SHA-256 mismatch for ${file}: expected ${sha256}, got ${actual}`)
      }
      fs.writeFileSync(dest, buf)
    }),
  )
}

main().catch((err) => {
  console.error(err)
  process.exit(1)
})
