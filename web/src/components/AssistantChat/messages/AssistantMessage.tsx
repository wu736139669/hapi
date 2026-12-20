import {
    MessagePartPrimitive,
    MessagePrimitive,
    useAuiState,
    type PartState,
    type TextMessagePart
} from '@assistant-ui/react'
import { useMemo } from 'react'
import { Reasoning, ReasoningGroup } from '@/components/assistant-ui/reasoning'
import { HappyToolMessage } from '@/components/AssistantChat/messages/ToolMessage'
import { CliOutputBlock } from '@/components/CliOutputBlock'
import type { HappyChatMessageMetadata } from '@/lib/assistant-runtime'
import { getAssistantCopyText } from '@/components/AssistantChat/messages/assistantCopyText'
import { getConversationMessageAnchorId } from '@/chat/outline'
import { CodexReviewCard } from '@/components/AssistantChat/messages/CodexReviewCard'
import { MessageActions, isConversationHistoryBlocked } from '@/components/AssistantChat/messages/MessageActions'
import { useHappyChatContext } from '@/components/AssistantChat/context'
import {
    ExecutionProcessPanel,
    getExecutionProcessGroupPaths,
    type ExecutionProcessGroupKey
} from '@/components/AssistantChat/messages/ExecutionProcessPanel'
import { NotifySummaryText } from '@/components/AssistantChat/messages/NotifySummaryText'
import { useSessionSummaryInChat } from '@/hooks/useSessionSummaryInChat'
import { useExecutionProcess } from '@/hooks/useExecutionProcess'

function AssistantMessageParts() {
    const parts = useAuiState((s) => s.message.parts)
    const { executionProcessEnabled } = useExecutionProcess()
    const groupBy = useMemo(() => {
        const groupPaths = getExecutionProcessGroupPaths(parts, { enabled: executionProcessEnabled })
        const partIndices = new Map<PartState, number>(
            parts.map((part, index) => [part, index])
        )

        return (part: PartState): readonly ExecutionProcessGroupKey[] => {
            const partIndex = partIndices.get(part)
            if (partIndex === undefined) return []
            return groupPaths[partIndex] ?? []
        }
    }, [parts, executionProcessEnabled])

    return (
        <MessagePrimitive.GroupedParts groupBy={groupBy} indicator="never">
            {({ part, children }) => {
                switch (part.type) {
                    case 'group-execution-process':
                        return <ExecutionProcessPanel>{children}</ExecutionProcessPanel>
                    case 'group-reasoning':
                        return <ReasoningGroup>{children}</ReasoningGroup>
                    case 'text':
                        return <NotifySummaryText {...part} />
                    case 'reasoning':
                        return <Reasoning {...part} />
                    case 'tool-call':
                        return part.toolUI ?? <HappyToolMessage {...part} />
                    case 'image':
                        return <MessagePartPrimitive.Image />
                    case 'data':
                        return part.dataRendererUI
                    default:
                        return null
                }
            }}
        </MessagePrimitive.GroupedParts>
    )
}

export function HappyAssistantMessage() {
    const ctx = useHappyChatContext()
    const showSessionSummaryInChat = useSessionSummaryInChat()
    const messageId = useAuiState((s) => s.message.id)
    const elementId = getConversationMessageAnchorId(messageId)
    const sourceMessageIds = useAuiState((s) => {
        const custom = s.message.metadata.custom as Partial<HappyChatMessageMetadata> | undefined
        return custom?.sourceMessageIds
    })
    const isCliOutput = useAuiState((s) => {
        const custom = s.message.metadata.custom as Partial<HappyChatMessageMetadata> | undefined
        return custom?.kind === 'cli-output'
    })
    const codexReview = useAuiState((s) => {
        const custom = s.message.metadata.custom as Partial<HappyChatMessageMetadata> | undefined
        return custom?.kind === 'codex-review' ? custom.review : undefined
    })
    const cliText = useAuiState((s) => {
        const custom = s.message.metadata.custom as Partial<HappyChatMessageMetadata> | undefined
        if (custom?.kind !== 'cli-output') return ''
        return s.message.content.find((part): part is TextMessagePart => part.type === 'text')?.text ?? ''
    })
    const toolOnly = useAuiState((s) => {
        if (s.message.role !== 'assistant') return false
        const parts = s.message.content
        return parts.length > 0 && parts.every((part) => part.type === 'tool-call')
    })
    const copyText = useAuiState((s) => {
        if (s.message.role !== 'assistant') return ''
        return getAssistantCopyText(s.message.content, {
            stripNotifySummary: !showSessionSummaryInChat
        })
    })

    const durationMs = useAuiState(({ message }) => (message.metadata.custom as Partial<HappyChatMessageMetadata> | undefined)?.durationMs)
    const usage = useAuiState(({ message }) => (message.metadata.custom as Partial<HappyChatMessageMetadata> | undefined)?.usage)
    const messageModel = useAuiState(({ message }) => (message.metadata.custom as Partial<HappyChatMessageMetadata> | undefined)?.model)
    const turnCount = useAuiState(({ message }) => (message.metadata.custom as Partial<HappyChatMessageMetadata> | undefined)?.turnCount)
    const roundSummary = useAuiState(({ message }) => (message.metadata.custom as Partial<HappyChatMessageMetadata> | undefined)?.roundSummary)

    const metadata = { durationMs, usage, model: messageModel ?? null, turnCount, roundSummary }

    const historyLocked = isConversationHistoryBlocked(ctx.metadata)
    const history = historyLocked ? undefined : ctx.metadata?.capabilities?.conversationHistory
    const historicalForkLocalId = ctx.assistantForkPoints?.get(messageId)
    const showForkCurrent = Boolean(
        !historyLocked
        && (history?.forkCurrent || ctx.allowInactiveFork)
        && ctx.isLatestCompletedBoundary?.(messageId)
        && (!ctx.disabled || ctx.allowInactiveFork === true)
        && ctx.onForkConversation
    )
    const showHistoricalFork = Boolean(
        !showForkCurrent
        && history?.forkAtMessage
        && historicalForkLocalId
        && !ctx.disabled
        && ctx.onForkConversation
    )

    const rootClass = toolOnly
        ? 'py-1 min-w-0 max-w-full overflow-x-hidden'
        : 'px-1 min-w-0 max-w-full overflow-x-hidden'

    return (
        <MessagePrimitive.Root
            id={elementId}
            data-hapi-message-role="assistant"
            data-hapi-source-message-ids={sourceMessageIds?.join(' ') || undefined}
            className={`happy-message ${toolOnly ? '' : 'hapi-skin-assistant'} ${rootClass} scroll-mt-4`}
        >
            {isCliOutput
                ? <CliOutputBlock text={cliText} />
                : codexReview
                    ? <CodexReviewCard review={codexReview} />
                    : <AssistantMessageParts />}
            <MessageActions
                align="start"
                copyText={copyText || undefined}
                metadata={metadata}
                messageElementId={elementId}
                onBranch={!historyLocked && ctx.onBranchConversation && ctx.isLatestCompletedBoundary?.(messageId) === true
                    ? () => ctx.onBranchConversation?.() : undefined}
                showFork={showForkCurrent || showHistoricalFork}
                historyActionPending={ctx.historyActionPending}
                onFork={showForkCurrent
                    ? () => ctx.onForkConversation!()
                    : showHistoricalFork
                        ? () => ctx.onForkConversation!(historicalForkLocalId!)
                        : undefined}
            />
        </MessagePrimitive.Root>
    )
}
