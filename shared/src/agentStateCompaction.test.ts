import { describe, expect, it } from 'bun:test'
import {
    compactAgentState,
    MAX_APPROVED_COMPLETED_REQUESTS,
    MAX_COMPLETED_ARGUMENTS_CHARS,
    MAX_COMPLETED_TOOL_NAME_CHARS
} from './agentStateCompaction'

describe('compactAgentState', () => {
    it('returns the exact same reference when already within limits', () => {
        const state = {
            controlledByUser: false,
            requests: { p1: { tool: 'Bash', arguments: { command: 'ls' }, createdAt: 100 } },
            completedRequests: {
                c1: { tool: 'Bash', arguments: { command: 'echo ok' }, createdAt: 100, completedAt: 101, status: 'approved' }
            }
        }
        expect(compactAgentState(state)).toBe(state)
    })

    it('truncates oversized tool names and arguments on routine approved entries while preserving answered and denied entries', () => {
        const hugeScript = 'x'.repeat(MAX_COMPLETED_ARGUMENTS_CHARS + 500)
        const hugeTitle = 't'.repeat(MAX_COMPLETED_TOOL_NAME_CHARS + 100)
        const state = {
            requests: { p1: { tool: hugeTitle, arguments: { cmd: hugeScript }, createdAt: 1 } },
            completedRequests: {
                approvedHuge: {
                    tool: hugeTitle,
                    arguments: { cmd: hugeScript },
                    createdAt: 10,
                    completedAt: 11,
                    status: 'approved'
                },
                answeredQuestion: {
                    tool: 'ask_question',
                    arguments: { questions: [{ text: hugeScript }] },
                    answers: { 0: ['Yes'] },
                    createdAt: 12,
                    completedAt: 13,
                    status: 'approved'
                },
                deniedLarge: {
                    tool: hugeTitle,
                    arguments: { cmd: hugeScript },
                    createdAt: 14,
                    completedAt: 15,
                    status: 'denied'
                }
            }
        }

        const compacted = compactAgentState(state)
        expect(compacted).not.toBe(state)
        // Pending requests are untouched.
        expect(compacted.requests.p1.tool).toBe(hugeTitle)
        // Routine approved entry is compacted.
        expect(compacted.completedRequests.approvedHuge.tool).toBe(`${'t'.repeat(MAX_COMPLETED_TOOL_NAME_CHARS)}…`)
        expect(compacted.completedRequests.approvedHuge.arguments).toEqual({ _truncated: true })
        // Answered question and denied entries stay intact.
        expect(compacted.completedRequests.answeredQuestion).toBe(state.completedRequests.answeredQuestion)
        expect(compacted.completedRequests.deniedLarge).toBe(state.completedRequests.deniedLarge)
    })

    it('prunes oldest routine approved entries to the cap while retaining protected entries', () => {
        const completedRequests: Record<string, Record<string, unknown>> = {
            oldQuestion: {
                tool: 'ask_question',
                arguments: {},
                answers: { 0: ['A'] },
                createdAt: 1,
                completedAt: 1,
                status: 'approved'
            },
            oldDenied: {
                tool: 'Bash',
                arguments: { command: 'rm -rf' },
                createdAt: 2,
                completedAt: 2,
                status: 'denied'
            }
        }
        const totalApproved = MAX_APPROVED_COMPLETED_REQUESTS + 50
        for (let i = 0; i < totalApproved; i++) {
            completedRequests[`ok-${i}`] = {
                tool: 'Read',
                arguments: { path: `/tmp/${i}` },
                createdAt: 100 + i,
                completedAt: 100 + i,
                status: 'approved'
            }
        }

        const compacted = compactAgentState({ completedRequests })
        const keys = Object.keys(compacted.completedRequests)
        expect(keys).toHaveLength(MAX_APPROVED_COMPLETED_REQUESTS + 2)
        expect(compacted.completedRequests.oldQuestion).toBeDefined()
        expect(compacted.completedRequests.oldDenied).toBeDefined()
        expect(compacted.completedRequests['ok-0']).toBeUndefined()
        expect(compacted.completedRequests['ok-49']).toBeUndefined()
        expect(compacted.completedRequests['ok-50']).toBeDefined()
        expect(compacted.completedRequests[`ok-${totalApproved - 1}`]).toBeDefined()
    })
})
