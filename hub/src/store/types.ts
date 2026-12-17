import type { SessionReadState } from '@hapi/protocol'

export type StoredSession = {
    contentRevision?: number
    readState?: SessionReadState
    id: string
    tag: string | null
    namespace: string
    machineId: string | null
    createdAt: number
    updatedAt: number
    lastUserMessageAt?: number
    pinned: boolean
    globalPinned: boolean
    metadata: unknown | null
    metadataVersion: number
    agentState: unknown | null
    agentStateVersion: number
    model: string | null
    modelReasoningEffort: string | null
    effort: string | null
    serviceTier: string | null
    todos: unknown | null
    todosUpdatedAt: number | null
    teamState: unknown | null
    teamStateUpdatedAt: number | null
    active: boolean
    activeAt: number | null
    seq: number
}

export type StoredMachine = {
    id: string
    namespace: string
    createdAt: number
    updatedAt: number
    metadata: unknown | null
    metadataVersion: number
    runnerState: unknown | null
    runnerStateVersion: number
    active: boolean
    activeAt: number | null
    seq: number
}

export type MessageDeliveryState = 'indeterminate'

export type StoredMessage = {
    deliveryPending?: true
    contentRevision?: number
    id: string
    sessionId: string
    content: unknown
    createdAt: number
    seq: number
    localId: string | null
    invokedAt: number | null
    scheduledAt: number | null
    /** Omitted for ordinary queued/delivered rows; set when steer outcome is unknown. */
    deliveryState?: MessageDeliveryState
}

export type StoredUser = {
    id: number
    platform: string
    platformUserId: string
    namespace: string
    createdAt: number
}

export type StoredPushSubscription = {
    id: number
    namespace: string
    endpoint: string
    p256dh: string
    auth: string
    createdAt: number
}

export type NativeDevicePlatform = 'phone' | 'wear' | 'ios'

export type StoredLiveActivityToken = {
    id: number
    namespace: string
    deviceId: string
    sessionId: string
    /** APNs per-activity push token (hex). */
    token: string
    /** base64 of the device's 32-byte E2E push key, stored with the token. */
    pushKey: string
    createdAt: number
    updatedAt: number
}

export type StoredFcmDevice = {
    id: number
    namespace: string
    /** FCM registration token (phone/wear) or hex APNs device token (ios). */
    token: string
    platform: NativeDevicePlatform
    deviceId: string
    /**
     * base64 of the device-generated 32-byte E2E push encryption key.
     * Required for `ios`, optional for `phone` (relay capable clients),
     * null for legacy phone/Wear registrations.
     */
    pushKey: string | null
    /** Session IDs muted locally on this device (suppresses alert pushes for this device only). */
    mutedSessionIds: string[]
    createdAt: number
    updatedAt: number
}

export type StoredScratchlistEntry = {
    sessionId: string
    entryId: string
    text: string
    createdAt: number
    updatedAt: number
    attachments: import('@hapi/protocol').ScratchlistAttachmentMetadata[]
}

export type StudioAccessMode = 'view' | 'contribute'
export type StudioPostKind = 'discussion' | 'suggestion'
export type StudioPostStatus = 'open' | 'submitted' | 'dismissed'

export type StoredStudioRoom = {
    id: string
    sessionId: string
    namespace: string
    title: string
    shareToken: string
    accessMode: StudioAccessMode
    status: 'active' | 'revoked'
    createdAt: number
    updatedAt: number
}

export type StoredStudioPost = {
    id: string
    roomId: string
    guestId: string
    authorName: string
    kind: StudioPostKind
    text: string
    status: StudioPostStatus
    createdAt: number
    decidedAt: number | null
    submittedText: string | null
}

export type StoredSessionJob = {
    sessionId: string
    key: string
    label: string
    status: import('@hapi/protocol').AttachedJobStatus
    done?: number
    total?: number
    remaining?: number
    unit?: string
    detail?: string
    runId?: string
    /** Opt-in terminal wake (#1489). */
    wakeOnTerminal: boolean
    wakePrompt?: string
    /** Dedup: runId for which a wake was already claimed. */
    wakeEmittedRunId?: string
    heartbeatAt: number
    startedAt: number
    updatedAt: number
}

export type VersionedUpdateResult<T> =
    | { result: 'success'; version: number; value: T }
    | { result: 'version-mismatch'; version: number; value: T }
    | { result: 'error' }
