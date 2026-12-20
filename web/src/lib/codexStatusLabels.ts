import { showsDefaultEffortLabel, supportsEffort, usesSessionModelReasoningEffort } from '@hapi/protocol'

/** Labels shared by SessionHeader and composer StatusBar for supported reasoning providers. */

export function formatCompactReasoningLabel(effort?: string | null): string {
    const normalized = effort?.trim().toLowerCase()
    if (!normalized || normalized === 'default') return 'default'
    return normalized
}

export function formatReasoningLabel(effort?: string | null, showLabel = true, label = 'effort'): string {
    const value = formatCompactReasoningLabel(effort)
    return showLabel ? `${label} ${value}` : value
}

/**
 * Status metadata comes from different session fields by agent protocol:
 * Codex/DSH/OpenCode publish model reasoning effort; the other effort-capable
 * flavors publish effort.
 */
export function getReasoningEffortForFlavor(
    agentFlavor: string | null | undefined,
    modelReasoningEffort?: string | null,
    effort?: string | null
): string | null {
    if (usesSessionModelReasoningEffort(agentFlavor) || agentFlavor === 'dsh') {
        return modelReasoningEffort?.trim() || null
    }
    if (supportsEffort(agentFlavor)) {
        return effort?.trim() || null
    }
    return null
}

export function shouldShowReasoningStatusLabel(
    agentFlavor: string | null | undefined,
    reasoningEffort?: string | null
): boolean {
    if (showsDefaultEffortLabel(agentFlavor) || agentFlavor === 'dsh') return true
    return supportsEffort(agentFlavor) && Boolean(reasoningEffort?.trim())
}
