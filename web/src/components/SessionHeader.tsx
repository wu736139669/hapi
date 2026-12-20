import { isLiveLifecycleState } from '@hapi/protocol/sessionLifecycle'
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { useIsMutating, useQueryClient } from '@tanstack/react-query'
import type { Session } from '@/types/api'
import type { ApiClient } from '@/api/client'
import { isTelegramApp } from '@/hooks/useTelegram'
import { sessionArchiveMutationKey, sessionModelMutationKey, useSessionActions } from '@/hooks/mutations/useSessionActions'
import { SessionActionMenu } from '@/components/SessionActionMenu'
import { SessionExportDialog } from '@/components/SessionExportDialog'
import { RenameSessionDialog } from '@/components/RenameSessionDialog'
import { LinkPrDialog } from '@/components/LinkPrDialog'
import { ConfirmDialog } from '@/components/ui/ConfirmDialog'
import { ArchiveSessionDialog } from '@/components/ArchiveSessionDialog'
import { DeleteSessionDialog } from '@/components/DeleteSessionDialog'
import { useScratchlistCount } from '@/lib/use-scratchlist-count'
import { formatReopenError } from '@/lib/reopenError'
import { formatReasoningLabel, getReasoningEffortForFlavor } from '@/lib/codexStatusLabels'
import { retargetSharePendingTransfer } from '@/lib/sharePendingState'
import { getSessionModelLabel } from '@/lib/sessionModelLabel'
import { useTranslation } from '@/lib/use-translation'
import { AgentFlavorIcon } from '@/components/AgentFlavorIcon'
import { isFastServiceTier } from '@/components/AssistantChat/codexFastMode'
import { getSessionTitle } from '@/lib/sessionTitle'
import { getSessionProjectLabel, getSessionProjectPath } from '@/lib/sessionProjectLabel'
import { useToast } from '@/lib/toast-context'
import { queryKeys } from '@/lib/query-keys'
import { markCodexSessionsImported } from '@/lib/codexImportedSessions'
import { useFeatures } from '@/hooks/queries/useFeatures'
import { useSessionInputTranslation } from '@/hooks/useSessionInputTranslation'
import {
    DEFAULT_PR_CHIP_DISPLAY,
    getNativeSessionId,
    getNativeTranscriptImport,
    getPrimaryGithubPrRef,
    resolveGithubPrChipDisplay
} from '@hapi/protocol'
import { formatGithubPrChipDetailParts } from '@/components/SessionPrChip'
import { useMachines } from '@/hooks/queries/useMachines'
import { useGitBranch } from '@/hooks/queries/useGitBranch'
import { useMachineLabels } from '@/hooks/useMachineLabels'
import { formatAbsoluteDateTime, formatRelativeTime } from '@/lib/relativeTime'
import { useSessionHeaderMetadata } from '@/hooks/useSessionHeaderMetadata'
import { formatSessionHeaderTimestamp } from '@/lib/sessionHeaderTimestamp'
import { selectMobileSessionHeaderSecondary } from '@/lib/sessionHeaderMobileMetadata'
import { useMinuteTick } from '@/hooks/useMinuteTick'
import { useOptionalAppContext } from '@/lib/app-context'
import { SessionShareDialog } from '@/components/SessionShareDialog'
import type { SessionShare } from '@/types/api'
import { ApiError } from '@/api/client'
import { SessionForestCompanion } from '@/components/skins/ForestCompanion'

/** Same preference order as session-list chips: display label → host → short id. */
export function resolveSessionHeaderMachineLabel(
    session: Session,
    labelsById: Record<string, string>
): string | null {
    const machineId = session.metadata?.machineId?.trim() || null
    if (machineId && labelsById[machineId]) {
        return labelsById[machineId]
    }
    const host = session.metadata?.host?.trim()
    if (host) {
        return host
    }
    if (machineId) {
        return machineId.slice(0, 8)
    }
    return null
}

function FilesIcon(props: { className?: string }) {
    return (
        <svg
            xmlns="http://www.w3.org/2000/svg"
            width="18"
            height="18"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
            className={props.className}
        >
            <path d="M14 2H7a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z" />
            <path d="M14 2v6h6" />
        </svg>
    )
}

function OutlineIcon(props: { className?: string }) {
    return (
        <svg
            xmlns="http://www.w3.org/2000/svg"
            width="18"
            height="18"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
            className={props.className}
        >
            <path d="M8 6h13" />
            <path d="M8 12h13" />
            <path d="M8 18h13" />
            <path d="M3 6h.01" />
            <path d="M3 12h.01" />
            <path d="M3 18h.01" />
        </svg>
    )
}

function ConciseViewIcon(props: { className?: string }) {
    return (
        <svg
            xmlns="http://www.w3.org/2000/svg"
            width="18"
            height="18"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            strokeWidth="2"
            strokeLinecap="round"
            strokeLinejoin="round"
            className={props.className}
        >
            <path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z" />
            <path d="M8 9h8" />
            <path d="M8 13h5" />
        </svg>
    )
}

function headerToggleClass(active: boolean): string {
    return `flex h-8 w-8 items-center justify-center rounded-full transition-colors ${
        active
            ? 'bg-[var(--app-button)] text-[var(--app-button-text)] hover:opacity-90'
            : 'text-[var(--app-hint)] hover:bg-[var(--app-secondary-bg)] hover:text-[var(--app-fg)]'
    }`
}

function TerminalIcon(props: { className?: string }) {
    return (
        <svg xmlns="http://www.w3.org/2000/svg" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" className={props.className}>
            <polyline points="4 17 10 11 4 5" />
            <line x1="12" y1="19" x2="20" y2="19" />
        </svg>
    )
}

function MoreVerticalIcon(props: { className?: string }) {
    return (
        <svg
            xmlns="http://www.w3.org/2000/svg"
            width="18"
            height="18"
            viewBox="0 0 24 24"
            fill="currentColor"
            className={props.className}
        >
            <circle cx="12" cy="5" r="2" />
            <circle cx="12" cy="12" r="2" />
            <circle cx="12" cy="19" r="2" />
        </svg>
    )
}

function ModelChangingStatus() {
    const { t } = useTranslation()
    return (
        <span data-testid="session-header-model-changing" className="inline-flex items-center gap-1" title={t('session.modelChange.pendingTooltip')}>
            <span aria-hidden="true" className="h-2.5 w-2.5 shrink-0 animate-spin rounded-full border border-current border-r-transparent" />
            <span>{t('session.modelChange.pending')}</span>
        </span>
    )
}

export function SessionHeader(props: {
    session: Session
    serviceTier?: string | null
    onBack: () => void
    onToggleFiles?: () => void
    filesActive?: boolean
    onToggleOutline?: () => void
    outlineActive?: boolean
    onToggleConciseView?: () => void
    conciseViewActive?: boolean
    onToggleTerminal?: () => void
    terminalActive?: boolean
    api: ApiClient | null
    baseUrl?: string
    titleSuggestionAvailable?: boolean
    canReopen?: boolean
    reopenDisabledReason?: string
    reopenHint?: string
    onSessionDeleted?: () => void
    onSessionReopened?: (newSessionId: string) => void | Promise<void>
}) {
    const { t, locale } = useTranslation()
    const isSessionGuest = useOptionalAppContext()?.isSessionGuest ?? false
    const queryClient = useQueryClient()
    const { addToast } = useToast()
    const { session, api, onSessionDeleted, onSessionReopened } = props
    const title = useMemo(() => getSessionTitle(session), [session])
    const projectPath = getSessionProjectPath(session.metadata)
    const projectLabel = projectPath ? getSessionProjectLabel(projectPath) : null
    const worktreeBranch = session.metadata?.worktree?.branch?.trim() || null
    const { preferences: headerMetadata } = useSessionHeaderMetadata()
    // Live branch of the session's working directory. Worktree sessions skip
    // the fetch — their branch is already surfaced through the worktree item.
    const gitBranch = useGitBranch(
        isSessionGuest ? null : api,
        session.id,
        !isSessionGuest && session.active === true && !worktreeBranch && headerMetadata.branch
    )
    const branchLabel = worktreeBranch ? null : gitBranch
    const modelLabel = getSessionModelLabel(session)
    const isModelChanging = useIsMutating({
        mutationKey: sessionModelMutationKey(session.id),
        exact: true,
    }) > 0
    const agentFlavor = session.metadata?.flavor ?? null
    const agentLabel = agentFlavor?.trim() || null
    const showAgentLabel = headerMetadata.agent && agentLabel !== null
    const showAgentIcon = headerMetadata.agentIcon && agentLabel !== null
    const agentIconOnly = showAgentIcon && !showAgentLabel
    const reasoningEffort = getReasoningEffortForFlavor(
        agentFlavor,
        session.modelReasoningEffort,
        session.effort
    )
    const reasoningLabel = reasoningEffort
        ? formatReasoningLabel(reasoningEffort, headerMetadata.showLabels, agentFlavor === 'dsh' ? 'reasoning' : 'effort')
        : null
    // Match expected Fast badge semantics (#1004): only explicit service tier, no effort/model heuristics.
    const showFastBadge = agentFlavor === 'codex' && isFastServiceTier(props.serviceTier ?? session.serviceTier)
    const createdAtLabel = headerMetadata.createdAt ? formatSessionHeaderTimestamp(session.createdAt, locale) : null
    const updatedAtLabel = headerMetadata.updatedAt ? formatSessionHeaderTimestamp(session.updatedAt, locale) : null
    const nativeId = getNativeSessionId(session.metadata, agentFlavor)?.trim() || null
    const nativeTranscriptImport = getNativeTranscriptImport(agentFlavor)
    const codexSessionId = nativeTranscriptImport === 'codex' ? nativeId : null
    const piSessionId = nativeTranscriptImport === 'pi' ? nativeId : null
    const dshSessionId = agentFlavor === 'dsh' ? nativeId : null
    const actionApi = isSessionGuest ? null : api
    const { machines } = useMachines(actionApi, Boolean(actionApi))
    const machineLabelsById = useMachineLabels(machines)
    const machineLabel = useMemo(
        () => resolveSessionHeaderMachineLabel(session, machineLabelsById),
        [session, machineLabelsById]
    )
    const lastActiveAt = session.activeAt || session.updatedAt || session.createdAt
    // Relative labels cross minute/hour boundaries without new patches; tick
    // once a minute so "just now" does not freeze forever on inactive sessions.
    const relativeTimeTick = useMinuteTick(headerMetadata.lastActive)
    const ageLabel = useMemo(
        () => (headerMetadata.lastActive && lastActiveAt > 0 ? formatRelativeTime(lastActiveAt, t) : null),
        [headerMetadata.lastActive, lastActiveAt, t, relativeTimeTick]
    )
    const ageAbsolute = ageLabel ? formatAbsoluteDateTime(lastActiveAt) : null
    const mobileSecondary = selectMobileSessionHeaderSecondary({
        project: headerMetadata.project && projectLabel !== null,
        model: headerMetadata.model && modelLabel !== null,
        reasoning: headerMetadata.reasoning && reasoningLabel !== null,
        machine: headerMetadata.machine && machineLabel !== null,
        lastActive: ageLabel !== null,
        updatedAt: updatedAtLabel !== null,
        createdAt: createdAtLabel !== null,
        worktree: headerMetadata.worktree && Boolean(worktreeBranch),
        branch: headerMetadata.branch && branchLabel !== null,
        fastMode: headerMetadata.fastMode && showFastBadge,
    })
    // Collaborative guests only need the session title and controls for
    // returning to the share entry point.  Machine/model/runtime details are
    // owner-facing metadata and should not leak into the shared view.
    const showMobileMetadata = !isSessionGuest && (showAgentLabel || showAgentIcon || mobileSecondary !== null)

    const [menuOpen, setMenuOpen] = useState(false)
    const [menuAnchorPoint, setMenuAnchorPoint] = useState<{ x: number; y: number }>({ x: 0, y: 0 })
    const menuId = useId()
    const menuAnchorRef = useRef<HTMLButtonElement | null>(null)
    const [renameOpen, setRenameOpen] = useState(false)
    const [linkPrOpen, setLinkPrOpen] = useState(false)
    const [exportOpen, setExportOpen] = useState(false)
    const [archiveOpen, setArchiveOpen] = useState(false)
    const [deleteOpen, setDeleteOpen] = useState(false)
    const [isSyncingCodex, setIsSyncingCodex] = useState(false)
    const [isSyncingPi, setIsSyncingPi] = useState(false)
    const [isSyncingDsh, setIsSyncingDsh] = useState(false)
    const [isCreatingStudio, setIsCreatingStudio] = useState(false)
    const [isCreatingSessionShare, setIsCreatingSessionShare] = useState(false)
    const [sessionShareOpen, setSessionShareOpen] = useState(false)
    const [sessionShare, setSessionShare] = useState<SessionShare | null>(null)
    const [sessionShareCode, setSessionShareCode] = useState<string | null>(null)
    const [sessionShareUrl, setSessionShareUrl] = useState<string | null>(null)

    const buildSessionShareUrl = (shareToken: string): string => {
        const configuredHub = props.baseUrl && props.baseUrl !== window.location.origin
            ? props.baseUrl
            : new URLSearchParams(window.location.search).get('hub')
        const shareParams = new URLSearchParams()
        if (configuredHub) shareParams.set('hub', configuredHub)
        shareParams.set('lang', locale)
        const shareQuery = shareParams.toString() ? `?${shareParams.toString()}` : ''
        return `${window.location.origin}/shared-session/${encodeURIComponent(shareToken)}${shareQuery}`
    }

    // Rehydrate an existing share after a reload. The access code is never
    // stored in the database, so it can be revoked here but is only shown
    // again when the share is created or regenerated.
    useEffect(() => {
        let cancelled = false
        setSessionShare(null)
        setSessionShareCode(null)
        setSessionShareUrl(null)
        if (!api || isSessionGuest || typeof api.getSessionShare !== 'function') return () => { cancelled = true }

        void api.getSessionShare(session.id)
            .then(({ share }) => {
                if (cancelled || !share) return
                setSessionShare(share)
                setSessionShareUrl(buildSessionShareUrl(share.shareToken))
            })
            .catch(() => {
                // A missing share is not an error for the session header.
            })

        return () => { cancelled = true }
    }, [api, isSessionGuest, locale, props.baseUrl, session.id])

    const { features } = useFeatures(actionApi)
    const githubPrAwarenessEnabled = Boolean(features?.githubPrAwareness.enabled)
    const prChipDisplay = features?.prChipDisplay
    const primaryPrRef = getPrimaryGithubPrRef(session.metadata?.externalRefs)
    const prClockTick = useMinuteTick(githubPrAwarenessEnabled && Boolean(primaryPrRef))
    const linkedPr = useMemo(() => {
        if (!githubPrAwarenessEnabled || !primaryPrRef) return null
        void prClockTick
        const nowMs = Date.now()
        const profile = prChipDisplay ?? DEFAULT_PR_CHIP_DISPLAY
        const display = resolveGithubPrChipDisplay(primaryPrRef, profile, nowMs)
        const parts = formatGithubPrChipDetailParts(primaryPrRef, display, t)
        return {
            glyph: parts.glyph,
            detail: parts.detail,
            href: primaryPrRef.url
        }
    }, [githubPrAwarenessEnabled, primaryPrRef, prChipDisplay, prClockTick, t])

    const { archiveSession, reopenSession, renameSession, upsertExternalRef, removePrimaryExternalRef, suggestSessionTitle, updateSessionSummary, setPinMode, deleteSession, isPending: isActionPending } = useSessionActions(
        actionApi,
        session.id,
        session.metadata?.flavor ?? null
    )
    const isArchiving = useIsMutating({ mutationKey: sessionArchiveMutationKey(session.id), exact: true }) > 0
    const isPending = isActionPending || isArchiving
    const [reopenError, setReopenError] = useState<string | null>(null)

    const handleSetPinMode = async (mode: 'none' | 'project' | 'global') => {
        try {
            await setPinMode(mode)
        } catch (error) {
            addToast({
                title: t('session.action.pinFailed'),
                body: error instanceof Error ? error.message : t('dialog.error.default'),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        }
    }
    const inputTranslation = useSessionInputTranslation(api, session)
    const handleToggleTranslateInput = async () => {
        try {
            await inputTranslation.toggle()
        } catch (error) {
            addToast({
                title: t('dialog.error.default'),
                body: error instanceof Error ? error.message : t('dialog.error.default'),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        }
    }
    // tiann/hapi#893: surface the scratchlist entry count in the
    // delete-confirm copy so the operator knows what cascades when they
    // confirm. Read-only hook reuses the cache filled by SessionChat -
    // no extra network when both components are mounted.
    const scratchlistCount = useScratchlistCount(session.id, api)

    const handleDelete = async () => {
        await deleteSession()
        onSessionDeleted?.()
    }

    const handleReopen = async () => {
        setReopenError(null)
        try {
            const result = await reopenSession()
            if (result.sessionId && result.sessionId !== session.id) {
                retargetSharePendingTransfer(session.id, result.sessionId)
                await onSessionReopened?.(result.sessionId)
            }
        } catch (error) {
            setReopenError(formatReopenError(error))
        }
    }

    const handleSyncCodex = async () => {
        if (!api || !codexSessionId || isSyncingCodex || session.active) return

        setIsSyncingCodex(true)
        try {
            // 中文注释：手动同步必须携带当前会话归属机器和目录；多台 runner 在线时后端不能靠猜。
            const result = await api.syncCodexSession({
                sessionIds: [codexSessionId],
                cwd: typeof session.metadata?.path === 'string' ? session.metadata.path : undefined,
                machineId: typeof session.metadata?.machineId === 'string' ? session.metadata.machineId : undefined
            })
            if (!result.success) {
                throw new Error(result.error || t('codexSync.failed.body'))
            }

            markCodexSessionsImported([codexSessionId])
            await Promise.all([
                queryClient.invalidateQueries({ queryKey: queryKeys.session(session.id) }),
                queryClient.invalidateQueries({ queryKey: queryKeys.messages(session.id) }),
                queryClient.invalidateQueries({ queryKey: queryKeys.sessions })
            ])
            addToast({
                title: t('codexSync.manual.success.title'),
                body: (result.syncedCount ?? 1) === 0
                    ? t('codexSync.manual.success.noNewMessages')
                    : t('codexSync.manual.success.body', { n: result.syncedCount ?? 1 }),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        } catch (error) {
            addToast({
                title: t('codexSync.manual.failed.title'),
                body: error instanceof Error ? error.message : t('codexSync.failed.body'),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        } finally {
            setIsSyncingCodex(false)
        }
    }

    const handleSyncPi = async () => {
        if (!api || !piSessionId || session.active || isSyncingPi) return

        setIsSyncingPi(true)
        try {
            const result = await api.importPiSessions({
                sessionIds: [piSessionId],
                cwd: typeof session.metadata?.path === 'string' ? session.metadata.path : undefined,
                machineId: typeof session.metadata?.machineId === 'string' ? session.metadata.machineId : undefined
            })
            const imported = result.results.find((item) => item.piSessionId === piSessionId)
            if (imported?.error) {
                const message = imported.error.code === 'transcript_diverged'
                    ? t('piImport.error.diverged')
                    : imported.error.code === 'session_active'
                        ? t('piImport.error.active')
                        : imported.error.message
                throw new Error(message)
            }
            if (!imported) throw new Error(result.error || t('piImport.failed.body'))

            await Promise.all([
                queryClient.invalidateQueries({ queryKey: queryKeys.session(session.id) }),
                queryClient.invalidateQueries({ queryKey: queryKeys.messages(session.id) }),
                queryClient.invalidateQueries({ queryKey: queryKeys.sessions })
            ])
            addToast({
                title: t('piImport.manual.success.title'),
                body: (imported.appended ?? 0) === 0
                    ? t('piImport.manual.success.noNewMessages')
                    : t('piImport.manual.success.body', { n: imported.appended ?? 0 }),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        } catch (error) {
            addToast({
                title: t('piImport.manual.failed.title'),
                body: error instanceof Error ? error.message : t('piImport.failed.body'),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        } finally {
            setIsSyncingPi(false)
        }
    }

    const handleSyncDsh = async () => {
        if (!api || !dshSessionId || session.active || isSyncingDsh) return

        setIsSyncingDsh(true)
        try {
            const result = await api.importDshSessions({
                sessionIds: [dshSessionId],
                cwd: typeof session.metadata?.path === 'string' ? session.metadata.path : undefined,
                machineId: typeof session.metadata?.machineId === 'string' ? session.metadata.machineId : undefined
            })
            const imported = result.results.find((item) => item.dshSessionId === dshSessionId)
            if (imported?.error) {
                const message = imported.error.code === 'transcript_diverged'
                    ? t('dshImport.error.diverged')
                    : imported.error.code === 'session_active'
                        ? t('dshImport.error.active')
                        : imported.error.message
                throw new Error(message)
            }
            if (!imported) throw new Error(result.error || t('dshImport.failed.body'))

            await Promise.all([
                queryClient.invalidateQueries({ queryKey: queryKeys.session(session.id) }),
                queryClient.invalidateQueries({ queryKey: queryKeys.messages(session.id) }),
                queryClient.invalidateQueries({ queryKey: queryKeys.sessions })
            ])
            addToast({
                title: t('dshImport.manual.success.title'),
                body: (imported.appended ?? 0) === 0
                    ? t('dshImport.manual.success.noNewMessages')
                    : t('dshImport.manual.success.body', { n: imported.appended ?? 0 }),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        } catch (error) {
            addToast({
                title: t('dshImport.manual.failed.title'),
                body: error instanceof Error ? error.message : t('dshImport.failed.body'),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        } finally {
            setIsSyncingDsh(false)
        }
    }

    const handleCreateSessionShare = async (force = false) => {
        if (!api || isCreatingSessionShare) return
        // An active share remains valid after reload, but its raw access code
        // is intentionally not recoverable (only the hash is persisted). Do
        // not rotate the share just because the code is unavailable locally.
        if (!force && sessionShare && sessionShareUrl) {
            setSessionShareOpen(true)
            return
        }
        setIsCreatingSessionShare(true)
        try {
            const result = await api.createSessionShare(session.id)
            const shareUrl = buildSessionShareUrl(result.share.shareToken)
            setSessionShare(result.share)
            setSessionShareCode(result.accessCode)
            setSessionShareUrl(shareUrl)
            setSessionShareOpen(true)
            await queryClient.invalidateQueries({ queryKey: queryKeys.sessionShares })
            await queryClient.invalidateQueries({ queryKey: queryKeys.sessions })
        } catch (error) {
            addToast({ title: t('sessionShare.createFailed'), body: error instanceof Error ? error.message : t('dialog.error.default'), sessionId: session.id, url: `/sessions/${session.id}` })
        } finally { setIsCreatingSessionShare(false) }
    }

    const handleRegenerateSessionShare = async () => {
        if (!api || isCreatingSessionShare) return
        if (!window.confirm(t('sessionShare.regenerateConfirm'))) return
        await handleCreateSessionShare(true)
    }

    const handleRevokeSessionShare = async () => {
        if (!api || !sessionShare) return
        try {
            await api.revokeSessionShare(sessionShare.id)
            setSessionShareOpen(false)
            setSessionShare(null)
            setSessionShareCode(null)
            setSessionShareUrl(null)
            await queryClient.invalidateQueries({ queryKey: queryKeys.sessionShares })
            await queryClient.invalidateQueries({ queryKey: queryKeys.sessions })
            addToast({
                title: t('sessionShare.revoke'),
                body: t('sessionShare.revoked'),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        } catch (error) {
            addToast({
                title: t('sessionShare.revokeFailed'),
                body: error instanceof Error ? error.message : t('dialog.error.default'),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        }
    }

    const handleCreateStudio = async () => {
        if (!api || isCreatingStudio) return
        setIsCreatingStudio(true)
        try {
            const result = await api.createStudio({ sessionId: session.id, title })
            window.location.assign(`/studios/${result.room.id}`)
        } catch (error) {
            addToast({
                title: t('studio.owner.createFailed'),
                body: error instanceof ApiError ? error.message : t('studio.owner.createFailed'),
                sessionId: session.id,
                url: `/sessions/${session.id}`
            })
        } finally {
            setIsCreatingStudio(false)
        }
    }

    const handleMenuToggle = () => {
        if (!menuOpen && menuAnchorRef.current) {
            const rect = menuAnchorRef.current.getBoundingClientRect()
            setMenuAnchorPoint({ x: rect.left + rect.width / 2, y: rect.bottom })
        }
        setMenuOpen((open) => !open)
    }

    // In Telegram, don't render header (Telegram provides its own)
    if (isTelegramApp()) {
        return null
    }

    return (
        <>
            <div className="hapi-skin-header bg-[var(--app-bg)] pt-[var(--route-safe-area-top,env(safe-area-inset-top))]">
                <div className="mx-auto w-full max-w-content flex items-center gap-2 p-3">
                    {/* Guest shares have no session list to return to. */}
                    {!isSessionGuest ? (
                        <button
                            type="button"
                            onClick={props.onBack}
                            aria-label={t('common.back')}
                            className="flex h-8 w-8 items-center justify-center rounded-full text-[var(--app-hint)] transition-colors hover:bg-[var(--app-secondary-bg)] hover:text-[var(--app-fg)]"
                        >
                            <svg
                                xmlns="http://www.w3.org/2000/svg"
                                width="20"
                                height="20"
                                viewBox="0 0 24 24"
                                fill="none"
                                stroke="currentColor"
                                strokeWidth="2"
                                strokeLinecap="round"
                                strokeLinejoin="round"
                            >
                                <polyline points="15 18 9 12 15 6" />
                            </svg>
                        </button>
                    ) : null}

                    {/* Session info - two lines: title and path */}
                    <SessionForestCompanion session={props.session} />
                    <div className="min-w-0 flex-1">
                        <div className="truncate font-semibold">
                            {title}
                        </div>
                        {showMobileMetadata ? (
                            <div className="flex min-w-0 flex-nowrap items-center gap-2 overflow-hidden text-xs text-[var(--app-hint)] sm:hidden">
                                {showAgentLabel || showAgentIcon ? (
                                    <span
                                        role={agentIconOnly ? 'img' : undefined}
                                        aria-label={agentIconOnly ? agentLabel ?? undefined : undefined}
                                        className={`inline-flex shrink-0 items-center gap-1 ${agentIconOnly ? '-mr-1' : ''}`}
                                    >
                                        {showAgentIcon ? (
                                            <AgentFlavorIcon
                                                flavor={session.metadata?.flavor}
                                                className="h-3.5 w-3.5 shrink-0 -translate-y-px"
                                                data-testid="session-header-agent-icon"
                                            />
                                        ) : null}
                                        {showAgentLabel ? agentLabel : null}
                                    </span>
                                ) : null}
                                {mobileSecondary === 'project' && projectLabel ? <span className="truncate" title={projectPath ?? undefined}>{headerMetadata.showLabels ? `${t('session.item.project')}: ` : ''}{projectLabel}</span> : null}
                                {mobileSecondary === 'model' && modelLabel ? <span className="inline-flex truncate items-center gap-1.5">{headerMetadata.showLabels ? `${t(modelLabel.key)}: ` : ''}{modelLabel.value}{isModelChanging ? <ModelChangingStatus /> : null}</span> : null}
                                {mobileSecondary === 'reasoning' && reasoningLabel ? <span className="truncate">{reasoningLabel}</span> : null}
                                {mobileSecondary === 'machine' && machineLabel ? <span className="truncate">{headerMetadata.showLabels ? `${t('session.item.machine')}: ` : ''}{machineLabel}</span> : null}
                                {mobileSecondary === 'lastActive' && ageLabel ? <span className="truncate" title={ageAbsolute ?? undefined}>{ageLabel}</span> : null}
                                {mobileSecondary === 'updatedAt' && updatedAtLabel ? <span className="truncate">{headerMetadata.showLabels ? `${t('session.header.updatedAt')}: ` : ''}{updatedAtLabel}</span> : null}
                                {mobileSecondary === 'createdAt' && createdAtLabel ? <span className="truncate">{headerMetadata.showLabels ? `${t('session.header.createdAt')}: ` : ''}{createdAtLabel}</span> : null}
                                {mobileSecondary === 'worktree' && worktreeBranch ? <span className="truncate">{headerMetadata.showLabels ? `${t('session.item.worktree')}: ` : ''}{worktreeBranch}</span> : null}
                                {mobileSecondary === 'branch' && branchLabel ? <span className="truncate">{headerMetadata.showLabels ? `${t('session.item.branch')}: ` : ''}{branchLabel}</span> : null}
                                {mobileSecondary === 'fastMode' ? <span className="truncate text-[#34C759]">fast</span> : null}
                            </div>
                        ) : null}
                        {!isSessionGuest ? (
                            <div className="hidden flex-wrap items-center gap-x-3 gap-y-0.5 text-xs text-[var(--app-hint)] sm:flex">
                                {showAgentLabel || showAgentIcon ? (
                                    <span
                                        role={agentIconOnly ? 'img' : undefined}
                                        aria-label={agentIconOnly ? agentLabel ?? undefined : undefined}
                                        className={`inline-flex items-center gap-1 ${agentIconOnly ? '-mr-2' : ''}`}
                                    >
                                        {showAgentIcon ? (
                                            <AgentFlavorIcon
                                                flavor={session.metadata?.flavor}
                                                className="h-3.5 w-3.5 shrink-0 -translate-y-px"
                                                data-testid="session-header-agent-icon"
                                            />
                                        ) : null}
                                        {showAgentLabel ? agentLabel : null}
                                    </span>
                                ) : null}
                                {headerMetadata.project && projectLabel ? (
                                    <span data-testid="session-header-project" className="max-w-[12rem] truncate" title={projectPath ?? undefined}>
                                        {headerMetadata.showLabels ? `${t('session.item.project')}: ` : ''}{projectLabel}
                                    </span>
                                ) : null}
                                {headerMetadata.machine && machineLabel ? (
                                    <span data-testid="session-header-machine" className="max-w-[12rem] truncate" title={machineLabel}>
                                        {headerMetadata.showLabels ? `${t('session.item.machine')}: ` : ''}{machineLabel}
                                    </span>
                                ) : null}
                                {ageLabel ? (
                                    <span data-testid="session-header-age" title={ageAbsolute ?? undefined}>
                                        {ageLabel}
                                    </span>
                                ) : null}
                                {headerMetadata.model && modelLabel ? (
                                    <span className="inline-flex items-center gap-1.5">
                                        <span>{headerMetadata.showLabels ? `${t(modelLabel.key)}: ` : ''}{modelLabel.value}</span>
                                        {isModelChanging ? <ModelChangingStatus /> : null}
                                    </span>
                                ) : null}
                                {headerMetadata.reasoning && reasoningLabel ? (
                                    <span data-testid="session-header-reasoning">
                                        {reasoningLabel}
                                    </span>
                                ) : null}
                                {headerMetadata.fastMode && showFastBadge ? (
                                    <span data-testid="session-header-fast" className="text-[#34C759]">
                                        fast
                                    </span>
                                ) : null}
                                {createdAtLabel ? <span>{headerMetadata.showLabels ? `${t('session.header.createdAt')}: ` : ''}{createdAtLabel}</span> : null}
                                {updatedAtLabel ? <span>{headerMetadata.showLabels ? `${t('session.header.updatedAt')}: ` : ''}{updatedAtLabel}</span> : null}
                                {headerMetadata.worktree && worktreeBranch ? (
                                    <span>{headerMetadata.showLabels ? `${t('session.item.worktree')}: ` : ''}{worktreeBranch}</span>
                                ) : null}
                                {headerMetadata.branch && branchLabel ? (
                                    <span data-testid="session-header-branch" className="max-w-[16rem] truncate" title={branchLabel}>
                                        {headerMetadata.showLabels ? `${t('session.item.branch')}: ` : ''}{branchLabel}
                                    </span>
                                ) : null}
                            </div>
                        ) : null}
                    </div>

                    {props.onToggleFiles ? (
                        <button
                            type="button"
                            onClick={props.onToggleFiles}
                            className={headerToggleClass(props.filesActive ?? false)}
                            title={props.filesActive ? t('session.view.returnToChat') : t('session.title')}
                            aria-label={props.filesActive ? t('session.view.returnToChat') : t('session.title')}
                            aria-pressed={props.filesActive ?? false}
                        >
                            <FilesIcon />
                        </button>
                    ) : null}

                    {props.onToggleConciseView ? (
                        <button
                            type="button"
                            onClick={props.onToggleConciseView}
                            className={headerToggleClass(props.conciseViewActive ?? false)}
                            title={props.conciseViewActive ? t('session.conciseView.disable') : t('session.conciseView.enable')}
                            aria-label={props.conciseViewActive ? t('session.conciseView.disable') : t('session.conciseView.enable')}
                            aria-pressed={props.conciseViewActive ?? false}
                        >
                            <ConciseViewIcon />
                        </button>
                    ) : null}

                    {props.onToggleOutline ? (
                        <button
                            type="button"
                            onClick={props.onToggleOutline}
                            className={headerToggleClass(props.outlineActive ?? false)}
                            title={props.outlineActive ? t('session.outline.close') : t('session.outline.open')}
                            aria-label={props.outlineActive ? t('session.outline.close') : t('session.outline.open')}
                            aria-pressed={props.outlineActive ?? false}
                        >
                            <OutlineIcon />
                        </button>
                    ) : null}

                    {!isSessionGuest && props.onToggleTerminal ? (
                        <button
                            type="button"
                            onClick={props.onToggleTerminal}
                            className={headerToggleClass(props.terminalActive ?? false)}
                            title="Terminal"
                            aria-label="Terminal"
                            aria-pressed={props.terminalActive ?? false}
                        >
                            <TerminalIcon />
                        </button>
                    ) : null}

                    {!isSessionGuest ? <button
                        type="button"
                        onClick={handleMenuToggle}
                        onPointerDown={(e) => e.stopPropagation()}
                        ref={menuAnchorRef}
                        aria-haspopup="menu"
                        aria-expanded={menuOpen}
                        aria-controls={menuOpen ? menuId : undefined}
                        className="flex h-8 w-8 items-center justify-center rounded-full text-[var(--app-hint)] transition-colors hover:bg-[var(--app-secondary-bg)] hover:text-[var(--app-fg)]"
                        title={t('session.more')}
                    >
                        <MoreVerticalIcon />
                    </button> : null}
                </div>
            </div>

            {!isSessionGuest ? <SessionActionMenu
                isOpen={menuOpen}
                onClose={() => setMenuOpen(false)}
                sessionId={session.id}
                sessionTitle={title}
                sessionActive={session.active}
                canArchive={session.active || isLiveLifecycleState(session.metadata?.lifecycleState)}
                sessionPinned={Boolean(session.pinned)}
                sessionGlobalPinned={Boolean(session.globalPinned)}
                onRename={() => setRenameOpen(true)}
                onLinkPr={githubPrAwarenessEnabled ? () => setLinkPrOpen(true) : undefined}
                linkedPr={linkedPr}
                readTarget={session}
                onToggleTranslateInput={inputTranslation.visible ? () => void handleToggleTranslateInput() : undefined}
                translateInputEnabled={inputTranslation.enabled}
                onSetPinMode={api ? (mode) => void handleSetPinMode(mode) : undefined}
                onExport={() => setExportOpen(true)}
                onStudio={api ? () => void handleCreateStudio() : undefined}
                onSessionShare={api ? () => void handleCreateSessionShare() : undefined}
                onSyncCodex={api && codexSessionId && !session.active ? handleSyncCodex : undefined}
                onSyncPi={api && piSessionId && !session.active ? handleSyncPi : undefined}
                onSyncDsh={api && dshSessionId && !session.active ? handleSyncDsh : undefined}
                onArchive={() => setArchiveOpen(true)}
                onReopen={props.canReopen === false ? undefined : handleReopen}
                reopenDisabledReason={props.reopenDisabledReason}
                reopenHint={props.reopenHint}
                onDelete={() => setDeleteOpen(true)}
                anchorPoint={menuAnchorPoint}
                menuId={menuId}
            /> : null}

            <SessionShareDialog isOpen={sessionShareOpen} share={sessionShare} accessCode={sessionShareCode} shareUrl={sessionShareUrl} onClose={() => setSessionShareOpen(false)} onRegenerate={api ? () => { void handleRegenerateSessionShare() } : undefined} isRegenerating={isCreatingSessionShare} onRevoke={api && sessionShare ? () => { void handleRevokeSessionShare() } : undefined} />

            {reopenError ? (
                <ConfirmDialog
                    isOpen={true}
                    onClose={() => setReopenError(null)}
                    title={t('dialog.reopen.errorTitle')}
                    description={reopenError}
                    confirmLabel={t('dialog.reopen.dismiss')}
                    confirmingLabel={t('dialog.reopen.dismiss')}
                    onConfirm={async () => setReopenError(null)}
                    isPending={false}
                    centerTitle
                />
            ) : null}

            <RenameSessionDialog
                isOpen={renameOpen}
                onClose={() => setRenameOpen(false)}
                currentName={title}
                currentTitleLocked={session.metadata?.titleLocked === true}
                sessionId={session.id}
                onRename={renameSession}
                onSuggestTitle={api && props.titleSuggestionAvailable ? suggestSessionTitle : undefined}
                onUpdateSummary={api && props.titleSuggestionAvailable ? updateSessionSummary : undefined}
                isPending={isPending}
            />

            <LinkPrDialog
                isOpen={linkPrOpen}
                onClose={() => setLinkPrOpen(false)}
                currentPrimaryLabel={primaryPrRef ? `${primaryPrRef.repo}#${primaryPrRef.number}` : null}
                onUpsert={upsertExternalRef}
                onRemovePrimary={primaryPrRef ? removePrimaryExternalRef : undefined}
                isPending={isPending}
            />

            <SessionExportDialog
                isOpen={exportOpen}
                onClose={() => setExportOpen(false)}
                sessionId={session.id}
                api={api}
            />

            <ArchiveSessionDialog
                isOpen={archiveOpen}
                onClose={() => setArchiveOpen(false)}
                sessionId={session.id}
                sessionName={title}
                active={session.active}
                onConfirm={archiveSession}
                isPending={isPending}
            />

            <DeleteSessionDialog
                api={api}
                isOpen={deleteOpen}
                sessionId={session.id}
                onClose={() => setDeleteOpen(false)}
                description={
                    scratchlistCount > 0
                        ? `${t('dialog.delete.description', { name: title })} ${t(
                            scratchlistCount === 1
                                ? 'dialog.delete.scratchlist.one'
                                : 'dialog.delete.scratchlist.other',
                            { n: String(scratchlistCount) }
                        )}`
                        : t('dialog.delete.description', { name: title })
                }
                onConfirm={handleDelete}
                isPending={isPending}
            />
        </>
    )
}
