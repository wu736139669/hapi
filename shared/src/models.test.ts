import { describe, expect, test } from 'bun:test'
import {
    CLAUDE_MODEL_PRESETS,
    CLAUDE_MODEL_LABELS,
    DEFAULT_GEMINI_MODEL,
    GEMINI_MODEL_LABELS,
    GEMINI_MODEL_PRESETS,
    claudeCatalogIncludesModel,
    getClaudeEffortLevelsForModel,
    getClaudeModelChoices,
    getClaudeModelLabel,
    isClaudeModelPreset,
    resolveClaudeEffortForModel,
} from './models'
import type { ClaudeModelSummary } from './apiTypes'

describe('isClaudeModelPreset', () => {
    test('accepts valid presets', () => {
        for (const preset of CLAUDE_MODEL_PRESETS) {
            expect(isClaudeModelPreset(preset)).toBe(true)
        }
    })

    test('rejects unknown model string', () => {
        expect(isClaudeModelPreset('claude-haiku-4-5')).toBe(false)
    })

    test('rejects null and undefined', () => {
        expect(isClaudeModelPreset(null)).toBe(false)
        expect(isClaudeModelPreset(undefined)).toBe(false)
    })
})

describe('getClaudeModelLabel', () => {
    test('returns label for known presets', () => {
        expect(getClaudeModelLabel('sonnet')).toBe('Sonnet')
        expect(getClaudeModelLabel('opus')).toBe('Opus')
        expect(getClaudeModelLabel('opus[1m]')).toBeNull()
    })

    test('trims whitespace before lookup', () => {
        expect(getClaudeModelLabel('  sonnet  ')).toBe('Sonnet')
    })

    test('returns null for unknown model', () => {
        expect(getClaudeModelLabel('claude-haiku-4-5')).toBeNull()
    })

    test('returns null for empty/whitespace-only string', () => {
        expect(getClaudeModelLabel('')).toBeNull()
        expect(getClaudeModelLabel('   ')).toBeNull()
    })
})

describe('model constants consistency', () => {
    test('every CLAUDE_MODEL_PRESET has a label', () => {
        for (const preset of CLAUDE_MODEL_PRESETS) {
            expect(CLAUDE_MODEL_LABELS[preset]).toBeDefined()
        }
    })

    test('every GEMINI_MODEL_PRESET has a label', () => {
        for (const preset of GEMINI_MODEL_PRESETS) {
            expect(GEMINI_MODEL_LABELS[preset]).toBeDefined()
        }
    })

    test('DEFAULT_GEMINI_MODEL is a valid preset', () => {
        expect(GEMINI_MODEL_PRESETS).toContain(DEFAULT_GEMINI_MODEL)
    })
})

const FULL = ['low', 'medium', 'high', 'xhigh', 'max']
const NO_XHIGH = ['low', 'medium', 'high', 'max']

// Shape of a subscription account's catalog: an alias per family, older
// versions under their full ids.
const SUBSCRIPTION_CATALOG: ClaudeModelSummary[] = [
    { value: 'default', displayName: 'Default (recommended)', effortLevels: FULL },
    { value: 'opus', displayName: 'Opus 5.5', effortLevels: FULL },
    { value: 'claude-fable-5-1', displayName: 'Fable 5.1', effortLevels: FULL },
    { value: 'sonnet', displayName: 'Sonnet 5', effortLevels: FULL },
    { value: 'haiku', displayName: 'Haiku 4.5', effortLevels: [] },
    { value: 'claude-opus-4-7', displayName: 'Opus 4.7', effortLevels: FULL },
    { value: 'claude-sonnet-4-6', displayName: 'Sonnet 4.6', effortLevels: NO_XHIGH },
]

describe('claudeCatalogIncludesModel', () => {
    const catalog: ClaudeModelSummary[] = [
        { value: 'default' },
        { value: 'opus', resolvedModel: 'deepseek-flash-1017' },
        { value: 'sonnet', resolvedModel: 'deepseek-flash-1017' },
    ]

    test('accepts a row the catalog lists and both default spellings', () => {
        expect(claudeCatalogIncludesModel(catalog, 'opus')).toBe(true)
        expect(claudeCatalogIncludesModel(catalog, ' sonnet ')).toBe(true)
        expect(claudeCatalogIncludesModel(catalog, 'auto')).toBe(true)
        expect(claudeCatalogIncludesModel(catalog, 'default')).toBe(true)
        expect(claudeCatalogIncludesModel(catalog, '')).toBe(true)
        expect(claudeCatalogIncludesModel(catalog, null)).toBe(true)
    })

    test('rejects a stale model id the endpoint no longer serves', () => {
        expect(claudeCatalogIncludesModel(catalog, 'deepseek-v4.1-flash[1m]')).toBe(false)
        // The resolved id is not launchable — only the alias row is.
        expect(claudeCatalogIncludesModel(catalog, 'deepseek-flash-1017')).toBe(false)
    })

    test('treats an empty or missing catalog as unknown rather than rejecting', () => {
        expect(claudeCatalogIncludesModel([], 'opus')).toBe(false)
        expect(claudeCatalogIncludesModel(null, 'opus')).toBe(false)
        // An all-default catalog offers no concrete model.
        expect(claudeCatalogIncludesModel([{ value: 'default' }], 'opus')).toBe(false)
    })
})

describe('getClaudeModelChoices', () => {
    test('lists the CLI picker rows with their display names, splitting each family\'s newest from the rest', () => {
        expect(getClaudeModelChoices(SUBSCRIPTION_CATALOG)).toEqual([
            { value: 'opus', label: 'Opus 5.5', section: 'main' },
            { value: 'claude-fable-5-1', label: 'Fable 5.1', section: 'main' },
            { value: 'sonnet', label: 'Sonnet 5', section: 'main' },
            { value: 'haiku', label: 'Haiku 4.5', section: 'main' },
            { value: 'claude-opus-4-7', label: 'Opus 4.7', section: 'other' },
            { value: 'claude-sonnet-4-6', label: 'Sonnet 4.6', section: 'other' },
        ])
    })

    test('reads the family from full ids and variants, keeping the CLI order within each section', () => {
        const choices = getClaudeModelChoices([
            { value: 'opus', displayName: 'Opus 5.5' },
            { value: 'claude-haiku-4-5-20251001', displayName: 'Haiku 4.5' },
            { value: 'opus[1m]', displayName: 'Opus 5.5 (1M)' },
            { value: 'claude-sonnet-5-5', displayName: 'Sonnet 5.5' },
            { value: 'claude-sonnet-4-6', displayName: 'Sonnet 4.6' },
        ])
        expect(choices.map((choice) => [choice.value, choice.section])).toEqual([
            ['opus', 'main'],
            ['claude-haiku-4-5-20251001', 'main'],
            ['claude-sonnet-5-5', 'main'],
            ['opus[1m]', 'other'],
            ['claude-sonnet-4-6', 'other'],
        ])
    })

    test('leaves the default row to the caller, which stores it as no model', () => {
        const choices = getClaudeModelChoices(SUBSCRIPTION_CATALOG)
        expect(choices.some((choice) => choice.value === 'default')).toBe(false)
    })

    test('falls back to the value when the CLI gives no display name', () => {
        expect(getClaudeModelChoices([{ value: 'claude-custom' }])).toEqual([
            { value: 'claude-custom', label: 'claude-custom', section: 'main' },
        ])
    })

    test('lists each value once when a custom endpoint reports duplicate rows', () => {
        const choices = getClaudeModelChoices([
            { value: 'deepseek-v4.1-flash[1m]', displayName: 'deepseek-v4.1-flash[1m]' },
            { value: 'deepseek-v4.1-flash', displayName: 'deepseek-v4.1-flash' },
            { value: 'deepseek-v4.1-flash[1m]', displayName: 'deepseek-v4.1-flash[1m]' },
            { value: 'deepseek-v4.1-flash[1m]' },
        ])
        expect(choices.map((choice) => choice.value)).toEqual([
            'deepseek-v4.1-flash[1m]',
            'deepseek-v4.1-flash',
        ])
    })
})

describe('getClaudeEffortLevelsForModel', () => {
    test('reads the default row for the session default', () => {
        expect(getClaudeEffortLevelsForModel(null, SUBSCRIPTION_CATALOG)).toEqual(FULL)
    })

    test('reads the listed row for an alias or a full id', () => {
        expect(getClaudeEffortLevelsForModel('haiku', SUBSCRIPTION_CATALOG)).toEqual([])
        expect(getClaudeEffortLevelsForModel('claude-sonnet-4-6', SUBSCRIPTION_CATALOG)).toEqual(NO_XHIGH)
    })

    test('is unknown for a model the catalog does not list, or without a catalog', () => {
        expect(getClaudeEffortLevelsForModel('claude-opus-4-1', SUBSCRIPTION_CATALOG)).toBeUndefined()
        expect(getClaudeEffortLevelsForModel('opus', null)).toBeUndefined()
    })
})

describe('resolveClaudeEffortForModel', () => {
    test('keeps an effort the next model supports', () => {
        expect(resolveClaudeEffortForModel('max', 'claude-sonnet-4-6', SUBSCRIPTION_CATALOG)).toBe('max')
    })

    test('clears an effort level the next model does not offer', () => {
        expect(resolveClaudeEffortForModel('xhigh', 'claude-sonnet-4-6', SUBSCRIPTION_CATALOG)).toBeNull()
    })

    test('clears any effort when the next model has no effort control', () => {
        expect(resolveClaudeEffortForModel('low', 'haiku', SUBSCRIPTION_CATALOG)).toBeNull()
    })

    test('keeps the effort when support is unknown', () => {
        expect(resolveClaudeEffortForModel('xhigh', 'claude-opus-4-1', SUBSCRIPTION_CATALOG)).toBe('xhigh')
        expect(resolveClaudeEffortForModel('xhigh', 'haiku', null)).toBe('xhigh')
    })

    test('leaves an unset effort unset', () => {
        expect(resolveClaudeEffortForModel(null, 'haiku', SUBSCRIPTION_CATALOG)).toBeNull()
    })
})
