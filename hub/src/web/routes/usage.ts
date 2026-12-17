import { Hono } from 'hono'
import { MACHINE_CAPABILITIES } from '@hapi/protocol'
import type {
    SessionUsageResponse,
    UsageMachineQuotasEntry,
    UsageQuotasResponse,
    UsageSummaryResponse
} from '@hapi/protocol/apiTypes'
import type { WebAppEnv } from '../middleware/auth'
import type { Store } from '../../store'
import type { SyncEngine } from '../../sync/syncEngine'
import { getSessionUsage, getUsageSummary } from '../../sync/usageService'

export function createUsageRoutes(
    store: Store,
    refreshUsage?: () => Promise<void>,
    getSyncEngine?: () => SyncEngine | null
): Hono<WebAppEnv> {
    const app = new Hono<WebAppEnv>()

    app.get('/usage/summary', async (c) => {
        if (c.get('namespace') !== 'default') {
            return c.json({ error: 'Usage summary is only available to the hub owner' }, 403)
        }
        const range = c.req.query('range')
        const timeZone = c.req.query('timeZone') ?? 'UTC'
        if (timeZone.length > 100) {
            return c.json({ error: 'Invalid timeZone' }, 400)
        }
        try {
            new Intl.DateTimeFormat('en-US', { timeZone })
        } catch {
            return c.json({ error: 'Invalid timeZone' }, 400)
        }
        // Refresh OpenCode snapshots on demand (debounced by the job): the
        // scan runs in a child process, so waiting here never blocks the hub,
        // and the first page open after a quiet period shows fresh numbers.
        if (refreshUsage) {
            try {
                await refreshUsage()
            } catch {
                // A failed refresh leaves the previous snapshot in place.
            }
        }
        const includeSessionsQuery = c.req.query('includeSessions')
        const includeBySession = includeSessionsQuery === '1' || includeSessionsQuery === 'true'
        const response: UsageSummaryResponse = getUsageSummary(
            store,
            c.get('namespace'),
            range,
            timeZone,
            { includeBySession }
        )
        c.header('Cache-Control', 'no-store')
        return c.json(response)
    })

    app.get('/usage/sessions/:sessionId', async (c) => {
        const sessionId = c.req.param('sessionId')
        const namespace = c.get('namespace')
        const existing = store.sessions.getSession(sessionId)
        if (existing && existing.namespace !== namespace) {
            return c.json({ error: 'Session not found' }, 404)
        }
        if (!existing && namespace !== 'default') {
            return c.json({ error: 'Session not found' }, 404)
        }
        if (refreshUsage) {
            try {
                await refreshUsage()
            } catch {
                // Keep previous snapshot on refresh error.
            }
        }
        const response: SessionUsageResponse = getSessionUsage(store, namespace, sessionId)
        c.header('Cache-Control', 'no-store')
        return c.json(response)
    })

    app.get('/usage/quotas', async (c) => {
        if (c.get('namespace') !== 'default') {
            return c.json({ error: 'Usage quotas are only available to the hub owner' }, 403)
        }
        const engine = getSyncEngine?.() ?? null
        const updatedAt = Date.now()
        if (!engine) {
            const emptyResponse: UsageQuotasResponse = { machines: [], updatedAt }
            c.header('Cache-Control', 'no-store')
            return c.json(emptyResponse)
        }

        const refreshQuery = c.req.query('refresh')
        const refresh = refreshQuery === '1' || refreshQuery === 'true'
        const onlineMachines = engine.getOnlineMachinesByNamespace('default')

        const machines: UsageMachineQuotasEntry[] = await Promise.all(
            onlineMachines.map(async (machine): Promise<UsageMachineQuotasEntry> => {
                const machineName = machine.metadata?.displayName?.trim()
                    || machine.metadata?.host?.trim()
                    || machine.id
                const supported = Boolean(machine.metadata?.capabilities?.includes(MACHINE_CAPABILITIES.AgentQuotas))
                if (!supported) {
                    return {
                        machineId: machine.id,
                        machineName,
                        supported: false,
                        accounts: [],
                        fetchedAt: null
                    }
                }
                try {
                    const result = await engine.getAgentQuotas(machine.id, { refresh })
                    return {
                        machineId: machine.id,
                        machineName,
                        supported: true,
                        accounts: result.accounts,
                        fetchedAt: result.fetchedAt
                    }
                } catch (error) {
                    return {
                        machineId: machine.id,
                        machineName,
                        supported: true,
                        accounts: [],
                        fetchedAt: null,
                        error: error instanceof Error ? error.message : 'Failed to fetch quotas'
                    }
                }
            })
        )

        const response: UsageQuotasResponse = {
            machines,
            updatedAt: Date.now()
        }
        c.header('Cache-Control', 'no-store')
        return c.json(response)
    })

    return app
}
