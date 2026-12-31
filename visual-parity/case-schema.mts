import { z } from 'zod'

export const ViewportSizeSchema = z
  .object({
    width: z.number().int().positive(),
    height: z.number().int().positive(),
  })
  .strict()

export const FragmentationSchema = z
  .object({
    avoidInside: z.boolean().optional(),
    orphans: z.number().int().positive().optional(),
    widows: z.number().int().positive().optional(),
  })
  .strict()

export const ImageAssetSchema = z.enum(['quadrant-2x1'])
export const SvgShapeSchema = z.enum(['rect', 'circle', 'even-odd-rings'])

type ParentContext =
  | 'root'
  | 'block'
  | 'flex'
  | 'grid'
  | 'stack'
  | 'zstack'
  | 'columns'
  | 'paragraph'
  | 'table'
  | 'tr'
  | 'list'
  | 'inline'

function stripVariants(cls: string): string {
  let depth = 0
  let lastColon = -1
  for (let i = 0; i < cls.length; i++) {
    const ch = cls[i]
    if (ch === '[') depth++
    else if (ch === ']') depth = Math.max(0, depth - 1)
    else if (ch === ':' && depth === 0) lastColon = i
  }
  return lastColon >= 0 ? cls.slice(lastColon + 1) : cls
}

function isArbitraryProperty(base: string): boolean {
  return base.startsWith('[') && base.endsWith(']') && base.includes(':')
}

function isCommonBoxClass(base: string): boolean {
  const b = base.startsWith('-') ? base.slice(1) : base
  if (
    b === 'block' ||
    b === 'inline' ||
    b === 'inline-block' ||
    b === 'flow-root' ||
    b === 'hidden' ||
    b === 'visible' ||
    b === 'invisible' ||
    b === 'collapse' ||
    b === 'sr-only' ||
    b === 'static' ||
    b === 'relative' ||
    b === 'absolute' ||
    b === 'fixed' ||
    b === 'sticky' ||
    b === 'isolate' ||
    b === 'isolation-auto' ||
    b === 'border' ||
    b === 'rounded' ||
    b === 'ring' ||
    b === 'outline' ||
    b === 'outline-none' ||
    b === 'outline-hidden' ||
    b === 'shadow' ||
    b === 'blur' ||
    b === 'grayscale' ||
    b === 'invert' ||
    b === 'sepia' ||
    b === 'backdrop-blur' ||
    b === 'backdrop-grayscale' ||
    b === 'backdrop-invert' ||
    b === 'backdrop-sepia' ||
    b === 'box-border' ||
    b === 'box-content' ||
    b === 'transform' ||
    b === 'transform-none' ||
    b === 'transform-3d' ||
    b === 'transform-flat' ||
    b === 'backface-visible' ||
    b === 'backface-hidden' ||
    b === '@container' ||
    b === 'bg-clip-text' ||
    b === 'bg-clip-border' ||
    b === 'bg-clip-padding' ||
    b === 'bg-clip-content'
  ) {
    return true
  }
  const prefixes = [
    'w-',
    'h-',
    'min-w-',
    'max-w-',
    'min-h-',
    'max-h-',
    'size-',
    'aspect-',
    'p-',
    'px-',
    'py-',
    'pt-',
    'pr-',
    'pb-',
    'pl-',
    'ps-',
    'pe-',
    'pbs-',
    'pbe-',
    'm-',
    'mx-',
    'my-',
    'mt-',
    'mr-',
    'mb-',
    'ml-',
    'ms-',
    'me-',
    'mbs-',
    'mbe-',
    'bg-',
    'from-',
    'via-',
    'to-',
    'border-',
    'rounded-',
    'ring-',
    'outline-',
    'shadow-',
    'inset-shadow-',
    'inset-ring-',
    'drop-shadow-',
    'opacity-',
    'blur-',
    'brightness-',
    'contrast-',
    'grayscale-',
    'hue-rotate-',
    'invert-',
    'saturate-',
    'sepia-',
    'backdrop-',
    'mix-blend-',
    'mask-',
    'rotate-',
    'scale-',
    'translate-',
    'skew-',
    'origin-',
    'perspective-',
    'inset-',
    'top-',
    'right-',
    'bottom-',
    'left-',
    'start-',
    'end-',
    'z-',
    'overflow-',
    'overscroll-',
    '@container/',
    'clip-',
    'text-',
    'accent-',
    'caret-',
    'select-',
    'pointer-events-',
    'cursor-',
  ]
  return prefixes.some((p) => b.startsWith(p))
}

const FLEX_CONTAINER_EXACT = new Set([
  'flex-row',
  'flex-row-reverse',
  'flex-col',
  'flex-col-reverse',
  'flex-wrap',
  'flex-wrap-reverse',
  'flex-nowrap',
  'space-x-reverse',
  'space-y-reverse',
  'divide-x',
  'divide-y',
  'divide-x-reverse',
  'divide-y-reverse',
])

function isFlexContainerClass(base: string): boolean {
  if (FLEX_CONTAINER_EXACT.has(base)) return true
  const b = base.startsWith('-') ? base.slice(1) : base
  return (
    b.startsWith('justify-') ||
    b.startsWith('items-') ||
    b.startsWith('content-') ||
    b.startsWith('place-') ||
    b.startsWith('gap-') ||
    b.startsWith('space-x-') ||
    b.startsWith('space-y-') ||
    b.startsWith('divide-')
  )
}

function isGridContainerClass(base: string): boolean {
  return (
    base.startsWith('grid-cols-') ||
    base.startsWith('grid-rows-') ||
    base.startsWith('grid-flow-') ||
    base.startsWith('auto-cols-') ||
    base.startsWith('auto-rows-') ||
    base.startsWith('justify-') ||
    base.startsWith('items-') ||
    base.startsWith('content-') ||
    base.startsWith('place-') ||
    base.startsWith('gap-')
  )
}

const STACK_ALIGN_EXACT = new Set([
  'items-start',
  'items-center',
  'items-end',
  'space-x-reverse',
  'space-y-reverse',
  'divide-x',
  'divide-y',
  'divide-x-reverse',
  'divide-y-reverse',
])

function isStackContainerClass(base: string): boolean {
  if (STACK_ALIGN_EXACT.has(base)) return true
  const b = base.startsWith('-') ? base.slice(1) : base
  return (
    b.startsWith('gap-') ||
    b.startsWith('space-x-') ||
    b.startsWith('space-y-') ||
    b.startsWith('divide-')
  )
}

function isZStackContainerClass(base: string): boolean {
  return (
    base.startsWith('items-') ||
    base.startsWith('justify-') ||
    base.startsWith('place-items-') ||
    base.startsWith('place-content-')
  )
}

function isColumnsContainerClass(base: string): boolean {
  return base.startsWith('columns-') || base.startsWith('gap-') || base === 'col-gap-16'
}

const TYPOGRAPHY_EXACT = new Set([
  'truncate',
  'underline',
  'overline',
  'line-through',
  'no-underline',
  'uppercase',
  'lowercase',
  'capitalize',
  'normal-case',
  'italic',
  'not-italic',
  'tabular-nums',
  'slashed-zero',
  'oldstyle-nums',
  'diagonal-fractions',
  'stacked-fractions',
  'lining-nums',
  'proportional-nums',
  'ordinal',
  'normal-nums',
  'antialiased',
  'subpixel-antialiased',
])

function isTypographyClass(base: string): boolean {
  if (TYPOGRAPHY_EXACT.has(base)) return true
  if (base.startsWith('[tab-size:') && base.endsWith(']')) return true
  const b = base.startsWith('-') ? base.slice(1) : base
  return (
    b.startsWith('font-') ||
    b.startsWith('text-') ||
    b.startsWith('leading-') ||
    b.startsWith('tracking-') ||
    b.startsWith('line-clamp-') ||
    b.startsWith('decoration-') ||
    b.startsWith('underline-offset-') ||
    b.startsWith('whitespace-') ||
    b.startsWith('break-') ||
    b.startsWith('wrap-') ||
    b.startsWith('hyphens-') ||
    b.startsWith('indent-') ||
    b.startsWith('align-')
  )
}

const TABLE_EXACT = new Set([
  'table-auto',
  'table-fixed',
  'border-collapse',
  'border-separate',
  'caption-top',
  'caption-bottom',
])

function isTableContainerClass(base: string): boolean {
  return TABLE_EXACT.has(base) || base.startsWith('border-spacing-')
}

const LIST_EXACT = new Set([
  'list-disc',
  'list-decimal',
  'list-circle',
  'list-square',
  'list-none',
  'list-outside',
  'list-inside',
])

function isListContainerClass(base: string): boolean {
  return LIST_EXACT.has(base)
}

function isImageClass(base: string): boolean {
  return base.startsWith('object-')
}

function isSvgClass(base: string): boolean {
  return (
    base.startsWith('fill-') ||
    base.startsWith('stroke-') ||
    base === '[fill-rule:evenodd]' ||
    base === '[fill-rule:nonzero]'
  )
}

const FLEX_ITEM_EXACT = new Set([
  'flex-1',
  'flex-auto',
  'flex-initial',
  'flex-none',
  'grow',
  'shrink',
])

function isFlexItemClass(base: string): boolean {
  if (FLEX_ITEM_EXACT.has(base)) return true
  const b = base.startsWith('-') ? base.slice(1) : base
  return (
    b.startsWith('grow-') ||
    b.startsWith('shrink-') ||
    b.startsWith('basis-') ||
    b.startsWith('order-') ||
    b.startsWith('self-')
  )
}

function isGridItemClass(base: string): boolean {
  const b = base.startsWith('-') ? base.slice(1) : base
  return (
    b.startsWith('col-span-') ||
    b.startsWith('col-start-') ||
    b.startsWith('col-end-') ||
    b === 'col-auto' ||
    b.startsWith('row-span-') ||
    b.startsWith('row-start-') ||
    b.startsWith('row-end-') ||
    b === 'row-auto' ||
    b.startsWith('justify-self-') ||
    b.startsWith('self-') ||
    b.startsWith('place-self-') ||
    b.startsWith('order-')
  )
}

const FLOAT_CHILD_EXACT = new Set([
  'float-left',
  'float-right',
  'float-start',
  'float-end',
  'float-none',
  'clear-left',
  'clear-right',
  'clear-both',
  'clear-start',
  'clear-end',
  'clear-none',
])

function isParagraphChildClass(base: string): boolean {
  return FLOAT_CHILD_EXACT.has(base)
}

function isColumnsChildClass(base: string): boolean {
  return (
    base === 'break-inside-avoid' ||
    base === 'break-inside-auto' ||
    base.startsWith('break-before-') ||
    base.startsWith('break-after-') ||
    base === '[column-span:all]'
  )
}

function isRedundantDisplayClass(kind: string, token: string, base: string): boolean {
  if (token !== base) return false
  if (kind === 'flex' && (base === 'flex' || base === 'inline-flex')) return true
  if (kind === 'grid' && (base === 'grid' || base === 'inline-grid')) return true
  if (kind === 'table' && base === 'table') return true
  return false
}

function isAllowedClassForKind(kind: string, token: string, base: string): boolean {
  if (isRedundantDisplayClass(kind, token, base)) return false
  const hasVariant = token !== base
  if (
    hasVariant &&
    (base === 'flex' || base === 'inline-flex' || base === 'grid' || base === 'inline-grid')
  ) {
    return kind === 'block' || kind === 'flex' || kind === 'grid'
  }
  if (isCommonBoxClass(base)) return true
  switch (kind) {
    case 'block':
      return isTypographyClass(base) || isArbitraryProperty(base)
    case 'flex':
      return isFlexContainerClass(base) || isTypographyClass(base) || isArbitraryProperty(base)
    case 'grid':
      return isGridContainerClass(base) || isTypographyClass(base) || isArbitraryProperty(base)
    case 'hstack':
    case 'vstack':
      return isStackContainerClass(base) || isTypographyClass(base)
    case 'zstack':
      return isZStackContainerClass(base) || isTypographyClass(base)
    case 'columns':
      return isColumnsContainerClass(base) || isTypographyClass(base)
    case 'paragraph':
      return isColumnsContainerClass(base) || isTypographyClass(base)
    case 'table':
      return isTableContainerClass(base) || isTypographyClass(base)
    case 'tr':
    case 'th':
    case 'td':
      return isTypographyClass(base)
    case 'ul':
    case 'ol':
      return isListContainerClass(base) || isTypographyClass(base)
    case 'li':
    case 'text':
    case 'span':
      return isTypographyClass(base) || isArbitraryProperty(base)
    case 'img':
      return isImageClass(base)
    case 'svg':
      return isSvgClass(base)
    default:
      return false
  }
}

function isAllowedChildClassInParent(parent: ParentContext, base: string): boolean {
  if (parent === 'flex' && isFlexItemClass(base)) return true
  if (parent === 'grid' && isGridItemClass(base)) return true
  if (parent === 'paragraph' && isParagraphChildClass(base)) return true
  if (parent === 'columns' && isColumnsChildClass(base)) return true
  return false
}

const ClassTokenSchema = z
  .string()
  .min(1, 'Class token must not be empty')
  .refine((s) => !/\s/.test(s), 'Class token must not contain whitespace')

function makeClassesSchema() {
  return z
    .array(ClassTokenSchema)
    .optional()
    .superRefine((classes, ctx) => {
      if (!classes) return
      const seen = new Set<string>()
      for (let i = 0; i < classes.length; i++) {
        const token = classes[i]
        if (seen.has(token)) {
          ctx.addIssue({
            code: 'custom',
            path: [i],
            message: `Duplicate class "${token}"`,
          })
        }
        seen.add(token)
      }
    })
}

export type SpanNode = {
  kind: 'span'
  classes?: string[]
  children: Array<string | SpanNode>
}

export const SpanNodeSchema: z.ZodType<SpanNode> = z.lazy(() =>
  z
    .object({
      kind: z.literal('span'),
      classes: makeClassesSchema(),
      children: z.array(z.union([z.string(), SpanNodeSchema])).min(1),
    })
    .strict(),
)

export type TableCellNode = {
  kind: 'th' | 'td'
  classes?: string[]
  rowSpan?: number
  colSpan?: number
  children: Array<string | ElementNode>
}

export type TableRowNode = {
  kind: 'tr'
  classes?: string[]
  children: TableCellNode[]
}

export type ListItemNode = {
  kind: 'li'
  classes?: string[]
  children: Array<string | ElementNode>
}

export type ElementNode =
  | { kind: 'block'; classes?: string[]; bgImage?: 'quadrant-2x1'; children?: ElementNode[] }
  | { kind: 'flex'; classes?: string[]; bgImage?: 'quadrant-2x1'; children?: ElementNode[] }
  | { kind: 'grid'; classes?: string[]; bgImage?: 'quadrant-2x1'; children?: ElementNode[] }
  | { kind: 'hstack'; classes?: string[]; bgImage?: 'quadrant-2x1'; children?: ElementNode[] }
  | { kind: 'vstack'; classes?: string[]; bgImage?: 'quadrant-2x1'; children?: ElementNode[] }
  | { kind: 'zstack'; classes?: string[]; bgImage?: 'quadrant-2x1'; children?: ElementNode[] }
  | { kind: 'columns'; classes?: string[]; children: ElementNode[] }
  | {
      kind: 'paragraph'
      classes?: string[]
      fragmentation?: z.infer<typeof FragmentationSchema>
      children: Array<string | ElementNode>
    }
  | { kind: 'table'; classes?: string[]; children: TableRowNode[] }
  | TableRowNode
  | TableCellNode
  | { kind: 'ul' | 'ol'; classes?: string[]; children: ListItemNode[] }
  | ListItemNode
  | { kind: 'text'; classes?: string[]; children: Array<string | SpanNode> }
  | SpanNode
  | { kind: 'img'; image?: 'quadrant-2x1'; classes?: string[] }
  | { kind: 'svg'; shape?: 'rect' | 'circle' | 'even-odd-rings'; classes?: string[] }

const TableCellSchema: z.ZodType<TableCellNode> = z.lazy(() =>
  z.discriminatedUnion('kind', [
    z
      .object({
        kind: z.literal('th'),
        classes: makeClassesSchema(),
        rowSpan: z.number().int().positive().optional(),
        colSpan: z.number().int().positive().optional(),
        children: z.array(z.union([z.string(), ElementNodeSchema])),
      })
      .strict(),
    z
      .object({
        kind: z.literal('td'),
        classes: makeClassesSchema(),
        rowSpan: z.number().int().positive().optional(),
        colSpan: z.number().int().positive().optional(),
        children: z.array(z.union([z.string(), ElementNodeSchema])),
      })
      .strict(),
  ]),
)

const TableRowSchema: z.ZodType<TableRowNode> = z.lazy(() =>
  z
    .object({
      kind: z.literal('tr'),
      classes: makeClassesSchema(),
      children: z.array(TableCellSchema).min(1),
    })
    .strict(),
)

const ListItemSchema: z.ZodType<ListItemNode> = z.lazy(() =>
  z
    .object({
      kind: z.literal('li'),
      classes: makeClassesSchema(),
      children: z.array(z.union([z.string(), ElementNodeSchema])),
    })
    .strict(),
)

export const ElementNodeSchema: z.ZodType<ElementNode> = z.lazy(() =>
  z.discriminatedUnion('kind', [
    z
      .object({
        kind: z.literal('block'),
        classes: makeClassesSchema(),
        bgImage: ImageAssetSchema.optional(),
        children: z.array(ElementNodeSchema).optional(),
      })
      .strict(),
    z
      .object({
        kind: z.literal('flex'),
        classes: makeClassesSchema(),
        bgImage: ImageAssetSchema.optional(),
        children: z.array(ElementNodeSchema).optional(),
      })
      .strict(),
    z
      .object({
        kind: z.literal('grid'),
        classes: makeClassesSchema(),
        bgImage: ImageAssetSchema.optional(),
        children: z.array(ElementNodeSchema).optional(),
      })
      .strict(),
    z
      .object({
        kind: z.literal('hstack'),
        classes: makeClassesSchema(),
        bgImage: ImageAssetSchema.optional(),
        children: z.array(ElementNodeSchema).optional(),
      })
      .strict(),
    z
      .object({
        kind: z.literal('vstack'),
        classes: makeClassesSchema(),
        bgImage: ImageAssetSchema.optional(),
        children: z.array(ElementNodeSchema).optional(),
      })
      .strict(),
    z
      .object({
        kind: z.literal('zstack'),
        classes: makeClassesSchema(),
        bgImage: ImageAssetSchema.optional(),
        children: z.array(ElementNodeSchema).optional(),
      })
      .strict(),
    z
      .object({
        kind: z.literal('columns'),
        classes: makeClassesSchema(),
        children: z.array(ElementNodeSchema).min(1),
      })
      .strict(),
    z
      .object({
        kind: z.literal('paragraph'),
        classes: makeClassesSchema(),
        fragmentation: FragmentationSchema.optional(),
        children: z.array(z.union([z.string(), ElementNodeSchema])).min(1),
      })
      .strict(),
    z
      .object({
        kind: z.literal('table'),
        classes: makeClassesSchema(),
        children: z.array(TableRowSchema).min(1),
      })
      .strict(),
    z
      .object({
        kind: z.literal('ul'),
        classes: makeClassesSchema(),
        children: z.array(ListItemSchema).min(1),
      })
      .strict(),
    z
      .object({
        kind: z.literal('ol'),
        classes: makeClassesSchema(),
        children: z.array(ListItemSchema).min(1),
      })
      .strict(),
    z
      .object({
        kind: z.literal('text'),
        classes: makeClassesSchema(),
        children: z.array(z.union([z.string(), SpanNodeSchema])).min(1),
      })
      .strict(),
    z
      .object({
        kind: z.literal('img'),
        image: ImageAssetSchema.optional(),
        classes: makeClassesSchema(),
      })
      .strict(),
    z
      .object({
        kind: z.literal('svg'),
        shape: SvgShapeSchema.optional(),
        classes: makeClassesSchema(),
      })
      .strict(),
  ]),
)

function validateNodeClassesRecursive(
  node: ElementNode,
  parent: ParentContext,
  path: Array<string | number>,
  ctx: z.RefinementCtx,
): void {
  const classes = node.classes ?? []
  const hasVariantFlex = classes.some((t) => {
    const b = stripVariants(t)
    return t !== b && (b === 'flex' || b === 'inline-flex')
  })
  const hasVariantGrid = classes.some((t) => {
    const b = stripVariants(t)
    return t !== b && (b === 'grid' || b === 'inline-grid')
  })
  for (let i = 0; i < classes.length; i++) {
    const token = classes[i]
    const base = stripVariants(token)
    if (isRedundantDisplayClass(node.kind, token, base)) {
      ctx.addIssue({
        code: 'custom',
        path: [...path, 'classes', i],
        message: `Redundant display class "${token}" on kind "${node.kind}"`,
      })
      continue
    }
    const allowed =
      isAllowedClassForKind(node.kind, token, base) ||
      isAllowedChildClassInParent(parent, base) ||
      (node.kind === 'block' && hasVariantFlex && isFlexContainerClass(base)) ||
      (node.kind === 'block' && hasVariantGrid && isGridContainerClass(base))
    if (!allowed) {
      ctx.addIssue({
        code: 'custom',
        path: [...path, 'classes', i],
        message: `Class "${token}" is not allowed on kind "${node.kind}" (parent: "${parent}")`,
      })
    }
  }

  const nextParent: ParentContext =
    node.kind === 'flex' || (node.kind === 'block' && hasVariantFlex)
      ? 'flex'
      : node.kind === 'grid' || (node.kind === 'block' && hasVariantGrid)
        ? 'grid'
        : node.kind === 'hstack' || node.kind === 'vstack'
          ? 'stack'
          : node.kind === 'zstack'
            ? 'zstack'
            : node.kind === 'columns'
              ? 'columns'
              : node.kind === 'paragraph'
                ? 'paragraph'
                : node.kind === 'table'
                  ? 'table'
                  : node.kind === 'tr'
                    ? 'tr'
                    : node.kind === 'ul' || node.kind === 'ol'
                      ? 'list'
                      : node.kind === 'text' || node.kind === 'span'
                        ? 'inline'
                        : 'block'

  if ('children' in node && Array.isArray(node.children)) {
    for (let i = 0; i < node.children.length; i++) {
      const child = node.children[i]
      if (typeof child !== 'string') {
        validateNodeClassesRecursive(child, nextParent, [...path, 'children', i], ctx)
      }
    }
  }
}

export const CaseViewportSizeSchema = z.union([ViewportSizeSchema, z.literal('responsive')])

export type CaseViewportSize = z.infer<typeof CaseViewportSizeSchema>

export const CaseFileSchema = z
  .object({
    viewportSize: CaseViewportSizeSchema.optional(),
    theme: z.record(z.string(), z.string()).optional(),
    maxAeRatio: z.number().positive().max(1).optional(),
    root: ElementNodeSchema,
  })
  .strict()
  .superRefine((data, ctx) => {
    validateNodeClassesRecursive(data.root, 'root', ['root'], ctx)
  })

export type CaseFile = z.infer<typeof CaseFileSchema>

export const DirectionSchema = z.enum(['ltr', 'rtl'])
export const ColorSchemeSchema = z.enum(['light', 'dark'])
export const MediaSchema = z.enum(['screen', 'print'])

export interface VisualCase {
  id: string
  browserRefKey: string
  source:
    | { kind: 'tailwind'; file: string; test: string; candidate: string }
    | { kind: 'extra'; file: string }
  direction: 'ltr' | 'rtl'
  colorScheme: 'light' | 'dark'
  media: 'screen' | 'print'
  scale: number
  viewportSize?: { width: number; height: number }
  maxAeRatio?: number
  uaDashBandRects?: number[][]
  theme: Record<string, string>
  css: string
  root: ElementNode
}
