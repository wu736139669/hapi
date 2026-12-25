/**
 * Bounds `agentState.completedRequests` so long-running sessions (especially
 * auto-approved ACP sessions whose tool titles carry full shell scripts) do
 * not accumulate multi-megabyte `agentState` payloads that bloat SQLite rows
 * and trip SSE backpressure limits.
 *
 * Pending `requests`, non-approved entries (`denied` / `canceled`), and
 * answered questions (`answers != null`) are preserved ahead of routine
 * `approved` entries.
 */

export const MAX_APPROVED_COMPLETED_REQUESTS = 200
export const MAX_PROTECTED_COMPLETED_REQUESTS = 500
export const MAX_COMPLETED_TOOL_NAME_CHARS = 512
export const MAX_COMPLETED_ARGUMENTS_CHARS = 4096

type GenericRecord = Record<string, unknown>

function isPlainRecord(value: unknown): value is GenericRecord {
    return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function isProtectedCompletedEntry(entry: GenericRecord): boolean {
    if (entry.answers !== undefined && entry.answers !== null) {
        return true
    }
    return entry.status !== 'approved'
}

function completedEntryTimestamp(entry: GenericRecord): number {
    if (typeof entry.completedAt === 'number' && Number.isFinite(entry.completedAt)) {
        return entry.completedAt
    }
    if (typeof entry.createdAt === 'number' && Number.isFinite(entry.createdAt)) {
        return entry.createdAt
    }
    return 0
}

function isOversizedArguments(value: unknown): boolean {
    if (value === undefined || value === null) {
        return false
    }
    if (typeof value === 'string') {
        return value.length > MAX_COMPLETED_ARGUMENTS_CHARS
    }
    try {
        const serialized = JSON.stringify(value)
        return typeof serialized === 'string' && serialized.length > MAX_COMPLETED_ARGUMENTS_CHARS
    } catch {
        return true
    }
}

function compactApprovedEntry(entry: GenericRecord): { value: GenericRecord; changed: boolean } {
    let changed = false
    let nextTool = entry.tool
    if (typeof entry.tool === 'string' && entry.tool.length > MAX_COMPLETED_TOOL_NAME_CHARS) {
        nextTool = `${entry.tool.slice(0, MAX_COMPLETED_TOOL_NAME_CHARS)}…`
        changed = true
    }

    let nextArguments = entry.arguments
    if (isOversizedArguments(entry.arguments)) {
        nextArguments = { _truncated: true }
        changed = true
    }

    if (!changed) {
        return { value: entry, changed: false }
    }

    return {
        value: {
            ...entry,
            tool: nextTool,
            arguments: nextArguments
        },
        changed: true
    }
}

type IndexedEntry = {
    id: string
    raw: unknown
    ts: number
    order: number
}

function selectNewest(entries: IndexedEntry[], limit: number): Set<string> {
    if (entries.length <= limit) {
        return new Set(entries.map((entry) => entry.id))
    }
    const sorted = entries.slice().sort((a, b) => {
        if (b.ts !== a.ts) {
            return b.ts - a.ts
        }
        return b.order - a.order
    })
    const keep = new Set<string>()
    for (let i = 0; i < limit; i++) {
        const item = sorted[i]
        if (item) {
            keep.add(item.id)
        }
    }
    return keep
}

export function compactAgentState<T>(agentState: T): T {
    if (!isPlainRecord(agentState)) {
        return agentState
    }

    const completed = agentState.completedRequests
    if (!isPlainRecord(completed)) {
        return agentState
    }

    const entries = Object.entries(completed)
    if (entries.length === 0) {
        return agentState
    }

    const protectedEntries: IndexedEntry[] = []
    const approvedEntries: IndexedEntry[] = []

    for (let i = 0; i < entries.length; i++) {
        const pair = entries[i]
        if (!pair) continue
        const [id, raw] = pair
        if (!isPlainRecord(raw)) {
            protectedEntries.push({ id, raw, ts: 0, order: i })
            continue
        }
        const indexed: IndexedEntry = {
            id,
            raw,
            ts: completedEntryTimestamp(raw),
            order: i
        }
        if (isProtectedCompletedEntry(raw)) {
            protectedEntries.push(indexed)
        } else {
            approvedEntries.push(indexed)
        }
    }

    const keepProtected = selectNewest(protectedEntries, MAX_PROTECTED_COMPLETED_REQUESTS)
    const keepApproved = selectNewest(approvedEntries, MAX_APPROVED_COMPLETED_REQUESTS)
    let changed = keepProtected.size !== protectedEntries.length || keepApproved.size !== approvedEntries.length

    const nextCompleted: GenericRecord = {}
    for (const [id, raw] of entries) {
        if (keepProtected.has(id)) {
            nextCompleted[id] = raw
            continue
        }
        if (!keepApproved.has(id)) {
            continue
        }
        if (isPlainRecord(raw)) {
            const compacted = compactApprovedEntry(raw)
            if (compacted.changed) {
                changed = true
            }
            nextCompleted[id] = compacted.value
        } else {
            nextCompleted[id] = raw
        }
    }

    if (!changed) {
        return agentState
    }

    return {
        ...agentState,
        completedRequests: nextCompleted
    } as T
}
