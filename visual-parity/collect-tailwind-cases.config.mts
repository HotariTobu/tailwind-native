import path from 'node:path'
import { fileURLToPath } from 'node:url'
import baseConfig from '../tailwindcss/packages/tailwindcss/vitest.config.mts'

const __dirname = fileURLToPath(new URL('.', import.meta.url))
const tailwindPkgRoot = path.resolve(__dirname, '../tailwindcss/packages/tailwindcss')

const baseSetupFiles = baseConfig.test?.setupFiles
const inheritedSetupFiles = Array.isArray(baseSetupFiles)
  ? baseSetupFiles
  : baseSetupFiles
    ? [baseSetupFiles]
    : []

export default {
  ...baseConfig,
  root: tailwindPkgRoot,
  test: {
    ...baseConfig.test,
    testTimeout: 30_000,
    setupFiles: [...inheritedSetupFiles, path.resolve(__dirname, 'collect-tailwind-cases.mts')],
  },
}
