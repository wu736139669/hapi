import { describe, expect, it } from 'bun:test'
import { Hono } from 'hono'
import { MACHINE_CAPABILITIES } from '@hapi/protocol'
import { Store } from '../../store'
import type { WebAppEnv } from '../middleware/auth'
import { createUsageRoutes } from './usage'

function createApp(store: Store, namespace: string): Hono<WebAppEnv> {
    const app = new Hono<WebAppEnv>()
    app.use('*', async (c, next) => {
        c.set('namespace', namespace)
        await next()
    })
    app.route('/api', createUsageRoutes(store))
    return app
}

describe('GET /api/usage/summary', () => {
    it('returns a no-store summary for the hub owner', async () => {
        const store = new Store(':memory:')
        try {
            const response = await createApp(store, 'default').request('/api/usage/summary?range=30d')

            expect(response.status).toBe(200)
            expect(response.headers.get('cache-control')).toBe('no-store')
            const body = await response.json() as { range: { from: number | null; to: number | null }; totals: { requests: number } }
            expect(typeof body.range.from).toBe('number')
            expect(typeof body.range.to).toBe('number')
            expect(body.totals.requests).toBe(0)
        } finally {
            store.close()
        }
    })

    it('rejects non-default namespaces', async () => {
        const store = new Store(':memory:')
        try {
            const response = await createApp(store, 'tenant').request('/api/usage/summary')

            expect(response.status).toBe(403)
            expect(await response.json()).toEqual({ error: 'Usage summary is only available to the hub owner' })
        } finally {
            store.close()
        }
    })

    it('validates IANA time zones', async () => {
        const store = new Store(':memory:')
        try {
            for (const timeZone of ['America/New_York', 'Asia/Shanghai']) {
                const response = await createApp(store, 'default').request(`/api/usage/summary?timeZone=${encodeURIComponent(timeZone)}`)
                expect(response.status).toBe(200)
            }
            for (const timeZone of ['Mars/Olympus', 'x'.repeat(101)]) {
                const response = await createApp(store, 'default').request(`/api/usage/summary?timeZone=${encodeURIComponent(timeZone)}`)
                expect(response.status).toBe(400)
            }
        } finally {
            store.close()
        }
    })

    it('returns CLI account quotas across online machines on GET /api/usage/quotas', async () => {
        const store = new Store(':memory:')
        try {
            const fakeSyncEngine = {
                getOnlineMachinesByNamespace: () => [
                    {
                        id: 'machine-1',
                        active: true,
                        metadata: {
                            displayName: 'Dev Box',
                            host: 'dev-host',
                            capabilities: [MACHINE_CAPABILITIES.AgentQuotas]
                        }
                    }
                ],
                getAgentQuotas: async (_machineId: string, opts?: { refresh?: boolean }) => ({
                    fetchedAt: 1700000000000,
                    accounts: [
                        {
                            agent: 'codex' as const,
                            available: true,
                            status: 'ok' as const,
                            accountLabel: 'user@example.com',
                            planLabel: opts?.refresh ? 'Pro (Refreshed)' : 'Pro',
                            buckets: [
                                {
                                    id: 'codex-primary',
                                    label: 'Weekly (7d)',
                                    group: null,
                                    window: 'weekly',
                                    usedPercent: 18,
                                    remainingPercent: 82,
                                    resetsAt: 1700600000000
                                }
                            ],
                            updatedAt: 1700000000000
                        }
                    ]
                })
            }

            const app = new Hono<WebAppEnv>()
            app.use('*', async (c, next) => {
                c.set('namespace', 'default')
                await next()
            })
            app.route('/api', createUsageRoutes(store, undefined, () => fakeSyncEngine as never))

            const response = await app.request('/api/usage/quotas?refresh=1')
            expect(response.status).toBe(200)
            const body = await response.json() as { machines: Array<{ machineId: string; machineName: string | null; accounts: Array<{ planLabel?: string }> }> }
            expect(body.machines).toHaveLength(1)
            expect(body.machines[0]?.machineId).toBe('machine-1')
            expect(body.machines[0]?.machineName).toBe('Dev Box')
            expect(body.machines[0]?.accounts[0]?.planLabel).toBe('Pro (Refreshed)')
        } finally {
            store.close()
        }
    })

    it('includes bySession when includeSessions=1 and serves per-session totals', async () => {
        const store = new Store(':memory:')
        try {
            const sessionA = store.sessions.getOrCreateSession('tag-a', 'meta-a', 'state-a', 'default')
            const sessionB = store.sessions.getOrCreateSession('tag-b', 'meta-b', 'state-b', 'default')
            const tenantSession = store.sessions.getOrCreateSession('tag-t', 'meta-t', 'state-t', 'tenant')

            store.messages.addMessage(sessionA.id, {
                role: 'agent',
                content: {
                    type: 'output',
                    data: {
                        type: 'assistant',
                        message: {
                            id: 'msg-a1',
                            model: 'claude-sonnet-4-5',
                            usage: {
                                input_tokens: 1000,
                                output_tokens: 250,
                                cache_read_input_tokens: 400,
                                cache_creation_input_tokens: 100
                            }
                        }
                    }
                }
            })
            store.messages.addMessage(sessionB.id, {
                role: 'agent',
                content: {
                    type: 'output',
                    data: {
                        type: 'assistant',
                        message: {
                            id: 'msg-b1',
                            model: 'gpt-5',
                            usage: {
                                input_tokens: 500,
                                output_tokens: 100
                            }
                        }
                    }
                }
            })

            const summaryRes = await createApp(store, 'default').request('/api/usage/summary?range=all&includeSessions=1')
            expect(summaryRes.status).toBe(200)
            const summary = await summaryRes.json() as { bySession?: Array<{ key: string; totalTokens: number }> }
            expect(summary.bySession?.map((row) => row.key)).toEqual([sessionA.id, sessionB.id])
            expect(summary.bySession?.[0]?.totalTokens).toBe(1750)

            const sessionRes = await createApp(store, 'default').request(`/api/usage/sessions/${sessionA.id}`)
            expect(sessionRes.status).toBe(200)
            expect(sessionRes.headers.get('cache-control')).toBe('no-store')
            const sessionBody = await sessionRes.json() as {
                sessionId: string
                totals: { inputTokens: number; outputTokens: number; cacheReadTokens: number; cacheCreationTokens: number; totalTokens: number; requests: number }
                byModel: Array<{ key: string; totalTokens: number }>
            }
            expect(sessionBody.sessionId).toBe(sessionA.id)
            expect(sessionBody.totals.inputTokens).toBe(1500)
            expect(sessionBody.totals.outputTokens).toBe(250)
            expect(sessionBody.totals.cacheReadTokens).toBe(400)
            expect(sessionBody.totals.cacheCreationTokens).toBe(100)
            expect(sessionBody.totals.totalTokens).toBe(1750)
            expect(sessionBody.totals.requests).toBe(1)
            expect(sessionBody.byModel).toHaveLength(1)
            expect(sessionBody.byModel[0]?.key).toBe('claude-sonnet-4-5')

            // Cross-namespace access is rejected
            const forbiddenRes = await createApp(store, 'tenant').request(`/api/usage/sessions/${sessionA.id}`)
            expect(forbiddenRes.status).toBe(404)
            const ownTenantRes = await createApp(store, 'tenant').request(`/api/usage/sessions/${tenantSession.id}`)
            expect(ownTenantRes.status).toBe(200)
        } finally {
            store.close()
        }
    })
})
