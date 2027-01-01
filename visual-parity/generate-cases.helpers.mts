export function parseThemeVars(inputCss: string): Record<string, string> {
  const vars: Record<string, string> = {}
  const themeBlocks = inputCss.matchAll(/@theme\b[^{]*\{([^}]*)\}/gs)
  for (const match of themeBlocks) {
    const body = match[1] ?? ''
    for (const decl of body.matchAll(/(--[a-zA-Z0-9_-]+)\s*:\s*([^;]+);/g)) {
      vars[decl[1].trim()] = decl[2].trim()
    }
  }
  return vars
}

export function sanitizeId(raw: string): string {
  return raw
    .replace(/[^a-zA-Z0-9._-]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 80)
}

export function cssContainsCandidate(css: string, candidate: string): boolean {
  const escaped = candidate.replace(/[^a-zA-Z0-9_-]/g, (ch) => `\\${ch}`)
  return css.includes(`.${escaped}`)
}

export function parseCssLengthValue(raw: string): number | null {
  const v = raw.trim()
  if (/^-?\d+(?:\.\d+)?px$/.test(v)) return Number.parseFloat(v)
  if (/^-?\d+(?:\.\d+)?rem$/.test(v)) return Number.parseFloat(v) * 16
  return null
}

export function parseLengthPx(
  raw: string,
  theme: Record<string, string>,
  extraNamespaces: string[] = [],
): number | null {
  const bracket = /^\[(.+)\]$/.exec(raw)
  if (bracket) {
    return parseCssLengthValue(bracket[1])
  }
  if (/^\d+(?:\.\d+)?$/.test(raw)) {
    const spacingKey = `--spacing-${raw}`
    if (spacingKey in theme) {
      return parseCssLengthValue(theme[spacingKey])
    }
    const base = theme['--spacing'] ?? '0.25rem'
    const unitPx = parseCssLengthValue(base) ?? 4
    return Number.parseFloat(raw) * unitPx
  }
  for (const ns of ['spacing', ...extraNamespaces]) {
    const key = `--${ns}-${raw}`
    if (key in theme) {
      return parseCssLengthValue(theme[key])
    }
  }
  return null
}

export function parseFraction(raw: string): number | null {
  const m = /^(\d+(?:\.\d+)?)\/(\d+(?:\.\d+)?)$/.exec(raw)
  if (!m) return null
  const num = Number.parseFloat(m[1])
  const den = Number.parseFloat(m[2])
  if (!Number.isFinite(num) || !Number.isFinite(den) || den <= 0) return null
  return num / den
}

export function parseAspectRatio(raw: string, theme: Record<string, string>): number | null {
  const bracket = /^\[(.+)\]$/.exec(raw)
  const expr = bracket ? bracket[1].trim() : (theme[`--aspect-${raw}`] ?? raw)
  const m = /^(\d+(?:\.\d+)?)\s*\/\s*(\d+(?:\.\d+)?)$/.exec(expr)
  if (!m) return null
  const num = Number.parseFloat(m[1])
  const den = Number.parseFloat(m[2])
  if (!Number.isFinite(num) || !Number.isFinite(den) || num <= 0 || den <= 0) return null
  return num / den
}

export function parseAlpha(raw: string): number | null {
  const bracket = /^\[(.+)\]$/.exec(raw)
  if (bracket) {
    const inner = bracket[1].trim()
    if (inner.endsWith('%')) {
      const n = Number.parseFloat(inner.slice(0, -1))
      return Number.isFinite(n) && n >= 0 && n <= 100 ? n : null
    }
    if (/^\d+(?:\.\d+)?$/.test(inner)) {
      const n = Number.parseFloat(inner) * 100
      return Number.isFinite(n) && n >= 0 && n <= 100 ? n : null
    }
    return null
  }
  if (/^\d+(?:\.\d+)?$/.test(raw)) {
    const n = Number.parseFloat(raw)
    return Number.isFinite(n) && n >= 0 && n <= 100 ? n : null
  }
  return null
}

export function isSupportedColorArg(
  rest: string,
  theme: Record<string, string>,
  extraNamespaces: string[],
): boolean {
  const slashIdx = rest.indexOf('/')
  const base = slashIdx >= 0 ? rest.slice(0, slashIdx) : rest
  const alphaRaw = slashIdx >= 0 ? rest.slice(slashIdx + 1) : null
  if (alphaRaw !== null && parseAlpha(alphaRaw) === null) return false

  if (base === 'transparent' || base === 'black' || base === 'white' || base === 'current')
    return true
  if (/^\[#[0-9a-fA-F]{6}\]$/.test(base)) return true
  if (base === '[black]' || base === '[white]') return true
  for (const ns of [...extraNamespaces, 'color']) {
    if (`--${ns}-${base}` in theme) return true
  }
  return false
}

export function isSupportedBgColorCandidate(
  candidate: string,
  theme: Record<string, string>,
): boolean {
  if (!candidate.startsWith('bg-')) return false
  return isSupportedColorArg(candidate.slice(3), theme, ['background-color'])
}

export function parseLineWidthPx(
  raw: string | undefined,
  theme: Record<string, string>,
  defaultVar: string,
): number | null {
  if (!raw) {
    const def = theme[defaultVar]
    return def ? parseCssLengthValue(def) : 1
  }
  if (/^\d+$/.test(raw)) return Number.parseInt(raw, 10)
  const bracket = /^\[(.+)\]$/.exec(raw)
  if (bracket) {
    const inner = bracket[1].trim()
    if (inner === 'thin') return 1
    if (inner === 'medium') return 3
    if (inner === 'thick') return 5
    if (/^\d+(?:\.\d+)?$/.test(inner)) return Number.parseFloat(inner)
    return parseCssLengthValue(inner)
  }
  return null
}
