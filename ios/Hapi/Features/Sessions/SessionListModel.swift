import Foundation
import HapiClient
import HapiProtocol
import Observation

/// Sessions whose metadata carries no machine id group under this filter id.
let unknownMachineFilterId = "__unknown__"

/// One rendered list row: the summary plus everything derived for display.
/// Visual properties are precomputed once when building the snapshot so hot
/// list cell dequeues do no string parsing, set allocation, or lookup work.
struct SessionRowUI: Identifiable, Equatable {
    let summary: SessionSummary
    /// `getSessionTitle` port: name → summary text → path tail → id prefix.
    let title: String
    /// Short project name only. Paths, machine details and the conversation
    /// summary stay out of the compact home row; `worktree` follows it.
    let project: String?
    /// Human machine label, resolved from `machineFilters`.
    let machine: String?
    /// Worktree name for directory-group rows.
    let worktree: String?
    /// Raw flavor id (`claude`, `codex`, …); labels resolve via the catalog.
    let flavor: String?
    /// Pre-resolved bundled asset name for `AgentFlavorIconContent`.
    let flavorAssetName: String?
    let unread: Bool
    /// The owner has an active public share for this session (web
    /// `sharedSessionIds`, `sessionShare.activeShort`).
    let shared: Bool
    /// Set inside a project section whose header already names this row's
    /// project (see `detailSubtitle(hasGroup:)`).
    var projectImplied: Bool

    let status: SessionRowStatus?
    let presence: SessionPresence
    let pullRequest: PullRequestBadge?
    /// Only a running job is shown; finished ones leave no trace on the row.
    let runningJob: AttachedJob?
    /// Agent work indicator. Deliberately independent of pending requests:
    /// a working session can also be waiting on approval, and the row shows
    /// both (the request symbol sits beside the title).
    var showsWorkSpinner: Bool {
        summary.thinking || (summary.active && summary.backgroundTaskCount > 0)
    }
    /// Message-content search context; replaces the project line while a
    /// content query is active (the row keeps its two-line contract).
    let contentSnippet: String?
    let contentSearchTruncated: Bool
    /// The row's detail text: short project name, then worktree when there is one.
    let subtitle: String?

    var id: String { summary.id }

    init(
        summary: SessionSummary,
        title: String,
        project: String?,
        machine: String? = nil,
        worktree: String? = nil,
        flavor: String?,
        unread: Bool,
        shared: Bool = false,
        projectImplied: Bool = false,
        contentSnippet: String? = nil,
        contentSearchTruncated: Bool = false
    ) {
        self.summary = summary
        self.title = title
        self.project = project
        self.machine = machine
        self.flavor = flavor
        self.flavorAssetName = AgentFlavorIconView.assetName(forFlavor: flavor)
        self.unread = unread
        self.shared = shared
        self.projectImplied = projectImplied
        self.status = SessionRowStatus(summary: summary)
        self.presence = SessionPresence(summary: summary)
        self.pullRequest = PullRequestBadge(summary.metadata?.primaryGithubPullRequest)
        self.runningJob = summary.runningAttachedJob
        self.contentSnippet = contentSnippet
        self.contentSearchTruncated = contentSearchTruncated

        let resolvedWorktree: String?
        if let worktree {
            let trimmed = worktree.trimmingCharacters(in: .whitespacesAndNewlines)
            resolvedWorktree = trimmed.isEmpty ? nil : trimmed
        } else if let wt = summary.metadata?.worktree {
            let name = wt.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty {
                resolvedWorktree = name
            } else {
                let path = wt.worktreePath ?? summary.metadata?.path ?? ""
                resolvedWorktree = path.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init)
            }
        } else {
            resolvedWorktree = nil
        }
        self.worktree = resolvedWorktree

        let shortProject = project
            .flatMap { $0.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) }
            .flatMap { $0.isEmpty ? nil : $0 }
        switch (shortProject, resolvedWorktree.flatMap { $0.isEmpty ? nil : $0 }) {
        case (let p?, let w?): self.subtitle = "\(p) · \(w)"
        case (let p?, nil): self.subtitle = p
        case (nil, let w?): self.subtitle = w
        case (nil, nil): self.subtitle = nil
        }
    }

    /// The detail-line text. Under a header that already names the project,
    /// the project only fills the line when nothing more specific (a worktree
    /// or a group summary) does, so it never crowds those out.
    func detailSubtitle(hasGroup: Bool) -> String? {
        guard projectImplied, worktree != nil || hasGroup else { return subtitle }
        return worktree
    }
}

/// Member summary shown on a group leader's own detail line
/// (`2 members · 1 working ›`); tapping it folds or unfolds the members.
struct SessionGroupSummaryUI: Equatable {
    let memberCount: Int
    /// False when every member is globally pinned or filtered out: the
    /// summary still says the session leads a group, without a fold toggle.
    let isExpandable: Bool
    let isExpanded: Bool
    let status: SessionGroupStatus
    let isDissolving: Bool
}

/// One nested member row displayed beneath an expanded group leader.
struct SessionMemberRowUI: Identifiable, Equatable {
    let row: SessionRowUI
    let leaderId: String
    /// The group's last member draws the separator that closes the group.
    var isLast = false

    var id: String { row.id }
}

/// Typed item rendered inside the session list's Pinned / Recent sections.
enum SessionListItem: Identifiable, Equatable {
    /// `group` is set on a leader row. `canDissolve` is precomputed with the
    /// snapshot: the context menu is built eagerly for every row, so it must
    /// not rescan all sessions per row.
    case session(SessionRowUI, group: SessionGroupSummaryUI?, canDissolve: Bool)
    case groupMember(SessionMemberRowUI)

    var id: String {
        switch self {
        case .session(let row, _, _): return row.id
        case .groupMember(let member): return member.id
        }
    }

    var sessionId: String? { id }
}

/// Non-pinned sessions grouped under one `(machine, workspace directory)` pair.
struct SessionProjectSection: Identifiable, Equatable {
    let id: String
    let title: String
    let machineLabel: String?
    let isCollapsed: Bool
    let sessionCount: Int
    let hasUnread: Bool
    let hasAttention: Bool
    let items: [SessionListItem]
}

/// Frozen or live snapshot of the rendered session list sections.
struct SessionListSnapshot: Equatable {
    let pinnedItems: [SessionListItem]
    let recentItems: [SessionListItem]
    let projectSections: [SessionProjectSection]

    init(
        pinnedItems: [SessionListItem],
        recentItems: [SessionListItem],
        projectSections: [SessionProjectSection] = []
    ) {
        self.pinnedItems = pinnedItems
        self.recentItems = recentItems
        self.projectSections = projectSections
    }

    var isEmpty: Bool { pinnedItems.isEmpty && recentItems.isEmpty }

    var displayedSessionIds: [String] {
        let body: [SessionListItem] = projectSections.isEmpty
            ? recentItems
            : projectSections.flatMap { $0.isCollapsed ? [] : $0.items }
        return (pinnedItems + body).compactMap(\.sessionId)
    }
}

/// Confirmation prompt payload for dissolving a session group.
struct GroupDissolvePrompt: Identifiable, Equatable {
    let leaderId: String
    let leaderTitle: String
    let count: Int
    let impact: GroupDissolveImpact
    let description: String

    var id: String { leaderId }
}

/// Injectable network operations for dissolving a group (`APIClient` in production,
/// store-backed or scripted fakes in tests).
struct SessionGroupDissolveOperations {
    let archiveSession: @Sendable (String) async throws -> Void
    let fetchSessions: @Sendable () async throws -> [SessionSummary]
    let refreshSessions: @MainActor @Sendable () async -> Void
}

extension SessionSummary {
    /// Work that outlives the agent (tiann/hapi#1404); web `hasRunningAttachedJob`.
    var runningAttachedJob: AttachedJob? {
        attachedJob?.isRunning == true ? attachedJob : nil
    }
}

/// The agent icon's presence badge (web `SessionRowSummary`, #2296). Every
/// state has its own mark, so none is shown by the absence of one: solid and
/// pulsing while working (blue when only background tasks run), a ring when
/// connected and waiting, a power mark when stopped or archived. A running
/// attached job counts as working even when the agent is idle or gone.
enum SessionPresence: Equatable {
    case working
    case background
    case waiting
    case stopped

    init(summary: SessionSummary) {
        // Same precedence as web: background-only before an attached job.
        if summary.active && !summary.thinking && summary.derivedToolWork != true && summary.backgroundTaskCount > 0 {
            self = .background
        } else if (summary.active && (summary.thinking || summary.derivedToolWork == true)) || summary.runningAttachedJob != nil {
            self = .working
        } else if summary.active {
            self = .waiting
        } else {
            self = .stopped
        }
    }

    var pulses: Bool { self == .working || self == .background }

    /// Localize in the view so its locale also governs previews/specimens.
    var titleKey: String {
        switch self {
        case .working: return "Running"
        case .background: return "Background tasks running"
        case .waiting: return "Connected"
        case .stopped: return "Stopped"
        }
    }
}

struct SessionListBucketUI: Identifiable, Equatable {
    let bucket: SessionListBucket
    let rows: [SessionRowUI]

    var id: String { bucket.rawValue }
}

/// One section of the H5-style list. Pins/directories carry `rows`;
/// In-progress/Active sections carry `buckets`.
struct SessionListSectionUI: Identifiable, Equatable {
    let id: String
    let kind: SessionListGroupKind
    let directoryName: String?
    let projectPath: String?
    let machineId: String?
    let machineLabel: String?
    let rows: [SessionRowUI]
    let buckets: [SessionListBucketUI]
    let hasActive: Bool
    let hasProjectPinned: Bool

    var groupName: String { directoryName ?? "Other" }

    var totalCount: Int {
        rows.count + buckets.reduce(0) { $0 + $1.rows.count }
    }

    var defaultCollapsed: Bool {
        kind == .directory && !hasActive && !hasProjectPinned
    }

    func contains(_ sessionId: String) -> Bool {
        rows.contains { $0.id == sessionId }
            || buckets.contains { $0.rows.contains { $0.id == sessionId } }
    }
}

struct SessionListSectionSnapshot: Equatable {
    let rows: [SessionRowUI]
    let sections: [SessionListSectionUI]
    let searching: Bool
    let groupSummaries: [String: SessionGroupSummaryUI]
    let canDissolveLeaderIds: Set<String>
    let expandedMembersByLeader: [String: [SessionMemberRowUI]]
}

/// Presentation only: request totals/kinds come from the hub, independently
/// of the capped request slice and the local read watermark.
enum SessionRowStatus: Equatable {
    case needsReply(Int)
    case needsApproval(Int)
    case needsAttention(Int)

    init?(summary: SessionSummary) {
        let count = summary.pendingRequestsCount
        if count > 0 {
            let kinds = Set(summary.pendingRequestKinds)
            if kinds == [.input] {
                self = .needsReply(count)
            } else if kinds == [.permission] {
                self = .needsApproval(count)
            } else {
                self = .needsAttention(count)
            }
        } else {
            return nil
        }
    }

    /// Localize in the view so its locale also governs previews/specimens.
    var titleKey: String {
        switch self {
        case .needsReply: return "Needs reply"
        case .needsApproval: return "Needs approval"
        case .needsAttention: return "Needs attention"
        }
    }

    var count: Int {
        switch self {
        case .needsReply(let count), .needsApproval(let count), .needsAttention(let count): return count
        }
    }

    /// Unfilled attention symbols; activity is the agent icon's presence
    /// badge. Status wording/count remain available to VoiceOver.
    var symbolName: String {
        switch self {
        case .needsReply: return "bubble.left"
        case .needsApproval: return "hand.raised"
        case .needsAttention: return "exclamationmark.bubble"
        }
    }
}

/// Compact GitHub PR state for the session row (web `SessionPrChip` default
/// forge rules, without the estate-override display profile).
enum PullRequestBadgeState: Equatable {
    case merged
    case closed
    case draft
    case failing
    case pending
    case ready
    case linked
}

struct PullRequestBadge: Equatable {
    let number: Int
    let url: String
    let repo: String?
    let state: PullRequestBadgeState

    init?(_ ref: ExternalRef?) {
        guard let ref, let number = ref.number, let url = ref.url else { return nil }
        self.number = number
        self.url = url
        self.repo = ref.repo
        self.state = Self.state(for: ref)
    }

    /// Terminal open state first, then blocking forge states, then pending,
    /// then green merge/check composites — the same precedence as the web
    /// chip so a merged PR is not shown as "ready to merge".
    private static func state(for ref: ExternalRef) -> PullRequestBadgeState {
        switch ref.openState {
        case "merged": return .merged
        case "closed": return .closed
        case "draft": return .draft
        default: break
        }
        if ref.checks == "fail" || ref.merge == "conflicting" || ref.merge == "blocked" {
            return .failing
        }
        if ref.checks == "pending" || ref.merge == "unstable" || ref.merge == "behind" {
            return .pending
        }
        if ref.merge == "clean" || ref.checks == "pass" {
            return .ready
        }
        return .linked
    }

    /// `owner/repo#N`, or `#N` when the repo is missing.
    var reference: String {
        guard let repo, !repo.isEmpty else { return "#\(number)" }
        return "\(repo)#\(number)"
    }
}

struct MachineFilterUI: Identifiable, Equatable {
    /// Machine id or `unknownMachineFilterId`.
    let id: String
    let label: String
    let sessionCount: Int
    /// `CPU 12% · Mem 45%` from the latest health sample, when online.
    let healthLabel: String?
}

/// Web "Show" filter. Archived means not connected: closed sessions and ones
/// whose CLI went away. A running attached job keeps an idle session under
/// Active and out of Archived (web #1404 exception).
enum SessionListStatus: Hashable {
    case all
    case active
    case archived

    func includes(_ summary: SessionSummary) -> Bool {
        let live = summary.active || summary.runningAttachedJob != nil
        switch self {
        case .all: return true
        case .active: return live
        case .archived: return !live
        }
    }
}

/// Search scope: the local title/project/machine index, or the hub's opt-in
/// message-content index.
enum SessionSearchScope: String, Equatable {
    case metadata
    case content
}

/// Transient, per-home filters. Add future dimensions here, not to navigation.
/// Ordering is a persisted preference instead (`SessionListOrderPrefs`).
struct SessionListFilters: Equatable, Hashable {
    var machineId: String?
    var status = SessionListStatus.all
    /// Web "unread only" lens: hide sessions already read in this namespace.
    var unreadOnly = false

    var isActive: Bool { machineId != nil || status != .all || unreadOnly }
}

/// Session-list presentation state over the `HubSession` stores — the iOS
/// counterpart of the Android reference's `SessionListViewModel`: row/filter
/// derivation, refresh + offline/loaded flags, last-seen stamping, and
/// pin/archive/rename/delete/reopen forwarding (optimism lives in the
/// store). The SSE
/// subscription itself is owned by `HubSession`, not this model.
@MainActor @Observable
final class SessionListModel {
    private let sessionStore: any SessionListStoring
    private let machineStore: any MachineListStoring
    private let lastSeenStore: LastSeenStore
    private let personalPins: PersonalPinStore
    private let orderPrefs: SessionListOrderPrefs
    private let openGroupStore: SessionGroupOpenStore
    private let projectCollapseStore: ProjectGroupCollapseStore
    private let dissolveStore: SessionGroupDissolveStore
    private let dissolveOps: SessionGroupDissolveOperations
    private let nowMs: @MainActor @Sendable () -> Int
    private let usesDefaultClock: Bool
    private let hubUrl: String
    /// Reopen follows a superseding id with the composer draft (web
    /// `transferComposerDraftThenNavigate`).
    private let drafts: (any ChatDrafts)?
    /// Hub scoped message-content search; nil in tests that only exercise the
    /// local metadata index.
    private let contentSearch: ((String, [String]) async throws -> SessionContentSearchResponse)?
    /// Cross-session full-text message search seam (`GET /api/sessions/content-search`).
    private let globalContentSearch: (@Sendable (String) async throws -> SessionsContentSearchResponse)?
    /// Active public shares in this namespace (web `useSessionShares`); rows
    /// carry a "Shared" mark. Nil in tests that do not exercise shares.
    private let loadShares: (() async throws -> [SessionShare])?
    private let isLiveConnected: () -> Bool
    private(set) var sharedSessionIds: Set<String> = []

    /// Not persisted: a new home / hub starts with all sessions.
    private(set) var filters = SessionListFilters() {
        didSet {
            if filters != oldValue, isContentSearchActive {
                scheduleContentSearch(immediate: true)
            }
        }
    }
    /// Text search (`.searchable` / search overlay); ranks by relevance while non-blank.
    var searchQuery = "" {
        didSet {
            if searchQuery != oldValue {
                interactionVersion += 1
                scheduleContentSearch()
            }
            reconcileFilterMemberOverrides()
            if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 {
                contentSearchResults = []
                isSearchingContent = false
            }
        }
    }
    var searchScope: SessionSearchScope = .metadata {
        didSet {
            if searchScope != oldValue {
                interactionVersion += 1
                scheduleContentSearch(immediate: true)
            }
        }
    }
    private(set) var contentSearchResponse: SessionContentSearchResponse?
    private(set) var contentSearchLoading = false
    private(set) var contentSearchFailed = false
    @ObservationIgnored private var contentSearchTask: Task<Void, Never>?
    @ObservationIgnored private var contentSearchGeneration = 0
    /// Full-text message matches returned by the hub for `searchQuery` (metadata scope).
    private(set) var contentSearchResults: [SessionContentSearchHit] = []
    private(set) var isSearchingContent = false
    /// Bumps on explicit user-driven list interactions (filter, sort, search,
    /// expand/collapse, row actions) so scroll-deferred live updates never
    /// delay direct user feedback.
    private(set) var interactionVersion = 0
    /// The split detail's session stays listed under the unread lens and opens its group.
    var selectedSessionId: String? {
        didSet {
            guard selectedSessionId != oldValue, let id = selectedSessionId else { return }
            revealSelectedMemberIfNeeded(sessionId: id)
        }
    }
    /// Explicit in-memory member list overrides for the non-filtered view.
    private var memberListOverrides: [String: Bool] = [:]
    /// Transient fold overrides made while search/unread/machine filtering is active.
    private var filterMemberListOverrides: [String: Bool] = [:]
    /// Leaders whose group dissolve is currently running.
    private(set) var dissolvingLeaderIds: Set<String> = []
    private(set) var isRefreshing = false
    /// Last refresh failed — show the offline state over snapshot data.
    private(set) var isOffline = false
    /// Last successful list fetch, for the offline notice's "updated …".
    private(set) var lastRefreshedAt: Date?
    private(set) var hasRefreshedOnce = false
    @ObservationIgnored private var hasAttemptedRefresh = false
    /// Transient row-action failure for an alert.
    var actionError: String?
    /// Custom title for `actionError` (defaults to "Action failed" when nil).
    var actionErrorTitle: String?

    // MARK: Memoization caches (production stores expose O(1) revisions)

    @ObservationIgnored private var cachedMachineIds: (sessionsRevision: Int, ids: Set<String>)?
    @ObservationIgnored private var cachedMachineFilters: (sessionsRevision: Int, machinesRevision: Int, filters: [MachineFilterUI], labelsById: [String: String])?
    @ObservationIgnored private var cachedUnreadCount: (sessionsRevision: Int, lastSeenRevision: Int, count: Int)?
    @ObservationIgnored private var cachedGroupedList: (key: GroupedListCacheKey, value: ComputedList)?

    private struct GroupedListCacheKey: Equatable {
        let sessionsRevision: Int
        let machinesRevision: Int
        let lastSeenRevision: Int
        let filters: SessionListFilters
        let searchQuery: String
        let selectedSessionId: String?
        let order: SessionListOrder
        let openLeaderIds: Set<String>
        let collapsedKeys: Set<String>
        let unconfirmedByLeader: [String: Set<String>]
        let memberListOverrides: [String: Bool]
        let filterMemberListOverrides: [String: Bool]
        let dissolvingLeaderIds: Set<String>
        let sharedSessionIds: Set<String>
        let nowMinute: Int
    }

    private var sessionsRevision: Int? {
        (sessionStore as? SessionListStore)?.listRevision
    }

    private var machinesRevision: Int? {
        (machineStore as? MachineStore)?.listRevision
    }

    convenience init(session: HubSession) {
        let scope = session.groupStateScope
        let api = session.api
        let sessionStore = session.sessionStore
        self.init(
            sessionStore: sessionStore,
            machineStore: session.machineStore,
            lastSeenStore: session.lastSeenStore,
            orderPrefs: .shared,
            openGroupStore: SessionGroupOpenStore(scope: scope),
            projectCollapseStore: ProjectGroupCollapseStore(scope: scope),
            dissolveStore: SessionGroupDissolveStore(scope: scope),
            dissolveOps: SessionGroupDissolveOperations(
                archiveSession: { id in try await api.archiveSession(id: id) },
                fetchSessions: { try await api.listSessions() },
                refreshSessions: { try? await sessionStore.refresh() }
            ),
            hubUrl: session.hubUrl,
            drafts: UserDefaultsChatDrafts(scope: session.hubUrl),
            contentSearch: { query, sessionIds in
                try await api.searchSessionContent(
                    query: query,
                    sessionIds: sessionIds,
                    limit: min(100, max(50, sessionIds.count))
                )
            },
            globalContentSearch: { query in
                try await api.searchSessionsContent(query: query, limit: 30)
            },
            loadShares: { try await api.sessionShares() },
            isLiveConnected: { [weak session] in session?.connectionState == .connected }
        )
    }

    /// Without `orderPrefs` / group stores the preferences stay in memory only,
    /// so tests never read or write the host app's stored choices.
    init(
        sessionStore: any SessionListStoring,
        machineStore: any MachineListStoring,
        lastSeenStore: LastSeenStore,
        personalPins: PersonalPinStore = .shared,
        orderPrefs: SessionListOrderPrefs? = nil,
        openGroupStore: SessionGroupOpenStore? = nil,
        projectCollapseStore: ProjectGroupCollapseStore? = nil,
        dissolveStore: SessionGroupDissolveStore? = nil,
        dissolveOps: SessionGroupDissolveOperations? = nil,
        nowMs: (@MainActor @Sendable () -> Int)? = nil,
        hubUrl: String,
        drafts: (any ChatDrafts)? = nil,
        contentSearch: ((String, [String]) async throws -> SessionContentSearchResponse)? = nil,
        globalContentSearch: (@Sendable (String) async throws -> SessionsContentSearchResponse)? = nil,
        loadShares: (() async throws -> [SessionShare])? = nil,
        isLiveConnected: @escaping () -> Bool = { false }
    ) {
        self.sessionStore = sessionStore
        self.machineStore = machineStore
        self.lastSeenStore = lastSeenStore
        self.personalPins = personalPins
        self.orderPrefs = orderPrefs ?? SessionListOrderPrefs(defaults: nil)
        self.openGroupStore = openGroupStore ?? SessionGroupOpenStore(scope: hubUrl, defaults: nil)
        self.projectCollapseStore = projectCollapseStore ?? ProjectGroupCollapseStore(scope: hubUrl, defaults: nil)
        self.dissolveStore = dissolveStore ?? SessionGroupDissolveStore(scope: hubUrl, defaults: nil)
        self.dissolveOps = dissolveOps ?? SessionGroupDissolveOperations(
            archiveSession: { @MainActor id in try await sessionStore.archiveSession(sessionId: id) },
            fetchSessions: { @MainActor in
                try await sessionStore.refresh()
                return sessionStore.sessions
            },
            refreshSessions: { try? await sessionStore.refresh() }
        )
        self.usesDefaultClock = (nowMs == nil)
        self.nowMs = nowMs ?? { Int(Date().timeIntervalSince1970 * 1000) }
        self.hubUrl = hubUrl
        self.drafts = drafts
        self.contentSearch = contentSearch
        self.globalContentSearch = globalContentSearch
        self.loadShares = loadShares
        self.isLiveConnected = isLiveConnected
    }

    /// Debounced cross-session message search driven by `.task(id: model.searchQuery)`.
    func runContentSearch() async {
        guard searchScope == .metadata else {
            contentSearchResults = []
            isSearchingContent = false
            return
        }
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, let globalContentSearch else {
            contentSearchResults = []
            isSearchingContent = false
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        isSearchingContent = true
        defer { isSearchingContent = false }
        do {
            let response = try await globalContentSearch(trimmed)
            guard !Task.isCancelled else { return }
            contentSearchResults = response.results
        } catch {
            guard !Task.isCancelled else { return }
            contentSearchResults = []
        }
    }

    // MARK: - Derived state

    /// True once either the snapshot or a refresh produced a list.
    var hasLoaded: Bool {
        hasRefreshedOnce || !sessionStore.sessions.isEmpty
    }

    /// All session groups, including historical / unidentified machines.
    /// The online roster is only a source of labels, never filter membership.
    var machineFilterIds: Set<String> {
        if let rev = sessionsRevision {
            if let cached = cachedMachineIds, cached.sessionsRevision == rev {
                return cached.ids
            }
            let ids = Set(sessionStore.sessions.map { $0.metadata?.machineId ?? unknownMachineFilterId })
            cachedMachineIds = (rev, ids)
            return ids
        }
        return Set(sessionStore.sessions.map { $0.metadata?.machineId ?? unknownMachineFilterId })
    }

    /// Counts are pre-filter. Names, not live counts, determine menu order.
    var machineFilters: [MachineFilterUI] {
        resolveMachineFilters().filters
    }

    private func resolveMachineFilters() -> (filters: [MachineFilterUI], labelsById: [String: String]) {
        if let sRev = sessionsRevision, let mRev = machinesRevision {
            if let cached = cachedMachineFilters,
               cached.sessionsRevision == sRev,
               cached.machinesRevision == mRev {
                return (cached.filters, cached.labelsById)
            }
            let computed = buildMachineFilters()
            cachedMachineFilters = (sRev, mRev, computed.filters, computed.labelsById)
            return computed
        }
        return buildMachineFilters()
    }

    private func buildMachineFilters() -> (filters: [MachineFilterUI], labelsById: [String: String]) {
        var counts: [String: Int] = [:]
        for summary in sessionStore.sessions {
            let id = summary.metadata?.machineId ?? unknownMachineFilterId
            counts[id, default: 0] += 1
        }
        var names: [String: String] = [:]
        var healths: [String: String] = [:]
        for machine in machineStore.machines where counts[machine.id] != nil {
            guard let metadata = machine.metadata else { continue }
            let displayName = metadata.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let host = metadata.host.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = displayName.isEmpty ? host : displayName
            if !name.isEmpty { names[machine.id] = name }
            let parts: [String] = [
                machine.health?.cpuPercent.map { "CPU \(Int($0))%" },
                machine.health?.memoryPercent.map { "Mem \(Int($0))%" },
            ].compactMap { $0 }
            if !parts.isEmpty { healths[machine.id] = parts.joined(separator: " · ") }
        }
        let nameCounts = Dictionary(grouping: names.values, by: { $0.lowercased() }).mapValues(\.count)
        var labelsById: [String: String] = [:]
        labelsById.reserveCapacity(counts.count)
        let filters = counts
            .map { entry in
                let id = entry.key
                let label: String
                if id == unknownMachineFilterId {
                    label = String(localized: "Unknown machine")
                } else if let name = names[id] {
                    label = nameCounts[name.lowercased(), default: 0] > 1
                        ? "\(name) · \(id.prefix(8))" : name
                } else {
                    label = String(format: String(localized: "Machine · %@"), String(id.prefix(8)))
                }
                labelsById[id] = label
                return MachineFilterUI(
                    id: id,
                    label: label,
                    sessionCount: entry.value,
                    healthLabel: healths[id]
                )
            }
            .sorted { lhs, rhs in
                func rank(_ id: String) -> Int {
                    id == unknownMachineFilterId ? 2 : (names[id] == nil ? 1 : 0)
                }
                if rank(lhs.id) != rank(rhs.id) { return rank(lhs.id) < rank(rhs.id) }
                let order = lhs.label.localizedStandardCompare(rhs.label)
                return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
            }
        return (filters, labelsById)
    }

    /// The menu also holds sorting, the status/unread filters and Mark All
    /// as Read; an applied filter keeps it reachable over an empty list.
    var showsFilterMenu: Bool {
        !sessionStore.sessions.isEmpty || filters.status != .all || filters.unreadOnly
    }

    var showsMachineFilter: Bool {
        machineFilterIds.count >= 2
    }

    var hasActiveFilters: Bool {
        activeMachineFilter != nil || filters.status != .all || filters.unreadOnly
    }

    var order: SessionListOrder { orderPrefs.order }
    var collapsedProjectIds: Set<String> { projectCollapseStore.collapsedKeys }

    /// Filters or a non-default order: the menu button is tinted.
    var isCustomized: Bool { hasActiveFilters || !order.isDefault }

    var isContentSearchActive: Bool {
        searchScope == .content
            && !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var isSearching: Bool {
        if searchScope == .content { return isContentSearchActive }
        return !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The hub match behind a content-search row (nil in metadata scope).
    func contentSearchMatch(for sessionId: String) -> SessionContentMatch? {
        guard isContentSearchActive else { return nil }
        return contentSearchResponse?.results.first { $0.session.id == sessionId }?.match
    }

    /// The hub may omit content hidden by an indexing optimization.
    var contentSearchIncomplete: Bool {
        isContentSearchActive && contentSearchResponse?.hasPotentiallyIncompleteResults == true
    }

    /// Never render an invalid filter, even before the view reconciles it.
    var activeMachineFilter: String? {
        guard let machineId = filters.machineId else { return nil }
        let ids = machineFilterIds
        guard ids.count >= 2, ids.contains(machineId) else {
            return nil
        }
        return machineId
    }

    var filterSummary: String? {
        var parts: [String] = []
        switch filters.status {
        case .all: break
        case .active: parts.append(String(localized: "Active only"))
        case .archived: parts.append(String(localized: "Archived only"))
        }
        if filters.unreadOnly {
            parts.append(String(localized: "Unread only"))
        }
        if let id = activeMachineFilter,
           let machine = machineFilters.first(where: { $0.id == id }) {
            parts.append(String(format: String(localized: "Machine: %@"), machine.label))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    func setUnreadOnly(_ enabled: Bool) {
        filters.unreadOnly = enabled
        interactionVersion += 1
        reconcileFilterMemberOverrides()
    }

    func setStatus(_ status: SessionListStatus) {
        filters.status = status
        interactionVersion += 1
    }

    func setSort(_ sort: SessionListSort) {
        orderPrefs.setSort(sort)
        interactionVersion += 1
    }

    func setActiveFirst(_ enabled: Bool) {
        orderPrefs.setActiveFirst(enabled)
        interactionVersion += 1
    }

    func toggleProjectSection(_ sectionId: String) {
        projectCollapseStore.toggle(sectionId)
        interactionVersion += 1
    }

    /// Content not yet read by a client in this namespace.
    var unreadCount: Int {
        if let sRev = sessionsRevision {
            let lRev = lastSeenStore.revision
            if let cached = cachedUnreadCount,
               cached.sessionsRevision == sRev,
               cached.lastSeenRevision == lRev {
                return cached.count
            }
            let readState = lastSeenStore.state
            let followedTails = lastSeenStore.followedTails
            let count = sessionStore.sessions.reduce(into: 0) { total, summary in
                if LastSeenStore.isUnread(summary, state: readState, followedTails: followedTails) {
                    total += 1
                }
            }
            cachedUnreadCount = (sRev, lRev, count)
            return count
        }
        let readState = lastSeenStore.state
        let followedTails = lastSeenStore.followedTails
        return sessionStore.sessions.reduce(into: 0) { total, summary in
            if LastSeenStore.isUnread(summary, state: readState, followedTails: followedTails) {
                total += 1
            }
        }
    }

    /// Capture the observed heads; concurrent output must remain unread.
    func markAllRead() {
        interactionVersion += 1
        let observed = sessionStore.sessions
        Task {
            for summary in observed {
                await lastSeenStore.markSeen(sessionId: summary.id,
                    revision: summary.contentRevision ?? 0, serverState: summary.readState)
            }
            if let error = lastSeenStore.persistenceError { actionError = error }
        }
    }

    /// Swipe action: mark the observed head of one session as read.
    func markRead(sessionId: String) {
        interactionVersion += 1
        guard let summary = sessionStore.sessions.first(where: { $0.id == sessionId }) else { return }
        Task {
            await lastSeenStore.markSeen(sessionId: summary.id,
                revision: summary.contentRevision ?? 0, serverState: summary.readState)
            if let error = lastSeenStore.persistenceError { actionError = error }
        }
    }

    func selectMachine(_ id: String?) {
        filters.machineId = id
        interactionVersion += 1
        reconcileFilters()
    }

    func clearFilters() {
        filters = SessionListFilters()
        interactionVersion += 1
        reconcileFilterMemberOverrides()
    }

    /// Clear the stored pick as well, so a vanished group cannot resurrect it.
    func reconcileFilters() {
        if filters.machineId != activeMachineFilter {
            filters.machineId = nil
        }
        reconcileFilterMemberOverrides()
    }

    /// Filters that can surface matching members under a non-matching leader
    /// automatically open member lists while active.
    private var isAutoExpandingMemberLists: Bool {
        isSearching || filters.unreadOnly || activeMachineFilter != nil
    }

    private func reconcileFilterMemberOverrides() {
        if !isAutoExpandingMemberLists && !filterMemberListOverrides.isEmpty {
            filterMemberListOverrides.removeAll()
        }
    }

    private func revealSelectedMemberIfNeeded(sessionId: String) {
        guard let summary = sessionStore.sessions.first(where: { $0.id == sessionId }) else { return }
        let projectKey = ProjectGroupIdentity.groupKey(
            machineId: summary.metadata?.machineId,
            path: Self.projectPathKey(summary)
        )
        projectCollapseStore.expand(projectKey)
        guard summary.globalPinned != true,
              let leaderId = summary.metadata?.groupLeaderId,
              !leaderId.isEmpty,
              leaderId != sessionId
        else { return }
        if memberListOverrides[leaderId] == false {
            memberListOverrides.removeValue(forKey: leaderId)
        }
        if filterMemberListOverrides[leaderId] == false {
            filterMemberListOverrides.removeValue(forKey: leaderId)
        }
    }

    /// Ensure a member's group opens when navigating to that session (e.g.
    /// from a chat citation link or notification on iPhone stack navigation).
    func openMemberListIfNeeded(forSessionId sessionId: String) {
        guard let summary = sessionStore.sessions.first(where: { $0.id == sessionId }) else { return }
        let projectKey = ProjectGroupIdentity.groupKey(
            machineId: summary.metadata?.machineId,
            path: Self.projectPathKey(summary)
        )
        projectCollapseStore.expand(projectKey)
        guard summary.globalPinned != true,
              let leaderId = summary.metadata?.groupLeaderId,
              !leaderId.isEmpty,
              leaderId != sessionId
        else { return }
        openMemberList(leaderId: leaderId)
    }

    func openMemberList(leaderId: String) {
        interactionVersion += 1
        if isAutoExpandingMemberLists {
            filterMemberListOverrides[leaderId] = true
            return
        }
        openGroupStore.setOpen(true, leaderId: leaderId)
        memberListOverrides[leaderId] = true
    }

    func toggleMemberList(leaderId: String, currentlyOpen: Bool) {
        interactionVersion += 1
        if isAutoExpandingMemberLists {
            filterMemberListOverrides[leaderId] = !currentlyOpen
            return
        }
        openGroupStore.setOpen(!currentlyOpen, leaderId: leaderId)
        memberListOverrides[leaderId] = !currentlyOpen
    }

    private func isMemberListOpen(leaderId: String, visibleMembers: [SessionSummary]) -> Bool {
        if isAutoExpandingMemberLists {
            return filterMemberListOverrides[leaderId] ?? true
        }
        if let override = memberListOverrides[leaderId] {
            return override
        }
        return openGroupStore.isOpen(leaderId)
            || visibleMembers.contains { $0.id == selectedSessionId }
    }

    private struct ComputedList {
        let topLevel: [SessionRowUI]
        let snapshot: SessionListSnapshot
        let groupSummaries: [String: SessionGroupSummaryUI]
        let canDissolveLeaderIds: Set<String>
        let expandedMembersByLeader: [String: [SessionMemberRowUI]]
    }

    /// Machine → status → unread lens. Scopes the hub content-search request.
    private func filteredSessions() -> [SessionSummary] {
        let readState = lastSeenStore.state
        let followedTails = lastSeenStore.followedTails
        let activeFilter = activeMachineFilter
        let status = filters.status
        var visible = sessionStore.sessions.filter { summary in
            status.includes(summary) || summary.id == selectedSessionId
        }
        if let activeFilter {
            visible = visible.filter { ($0.metadata?.machineId ?? unknownMachineFilterId) == activeFilter }
        }
        if filters.unreadOnly {
            visible = visible.filter { summary in
                summary.id == selectedSessionId
                    || LastSeenStore.isUnread(summary, state: readState, followedTails: followedTails)
            }
        }
        return visible
    }

    private func makeRow(
        _ summary: SessionSummary,
        machineLabels: [String: String],
        unread: Bool,
        snippet: String? = nil,
        truncated: Bool = false
    ) -> SessionRowUI {
        SessionRowUI(
            summary: summary,
            title: Self.sessionTitle(summary),
            project: Self.projectLabel(summary),
            machine: summary.metadata?.machineId.flatMap { machineLabels[$0] }
                ?? machineLabels[unknownMachineFilterId],
            flavor: summary.metadata?.flavor,
            unread: unread,
            shared: sharedSessionIds.contains(summary.id),
            contentSnippet: snippet,
            contentSearchTruncated: truncated
        )
    }

    /// Server-ordered content hits. The response's own summaries replace the
    /// locally cached rows (a hit may be older than the capped local list),
    /// while the configured filters were already applied to the request's id
    /// scope.
    private func contentSearchRows() -> [SessionRowUI] {
        guard let response = contentSearchResponse else { return [] }
        let readState = lastSeenStore.state
        let followedTails = lastSeenStore.followedTails
        let machineLabels = resolveMachineFilters().labelsById
        return response.results.map { result in
            makeRow(
                result.session,
                machineLabels: machineLabels,
                unread: LastSeenStore.isUnread(result.session, state: readState, followedTails: followedTails),
                snippet: result.match.snippet,
                truncated: result.match.truncated
            )
        }
    }

    private func computeGroupedList() -> ComputedList {
        let now = nowMs()
        if usesDefaultClock, let sRev = sessionsRevision, let mRev = machinesRevision {
            let key = GroupedListCacheKey(
                sessionsRevision: sRev,
                machinesRevision: mRev,
                lastSeenRevision: lastSeenStore.revision,
                filters: filters,
                searchQuery: searchQuery,
                selectedSessionId: selectedSessionId,
                order: order,
                openLeaderIds: openGroupStore.openLeaderIds,
                collapsedKeys: projectCollapseStore.collapsedKeys,
                unconfirmedByLeader: dissolveStore.unconfirmedByLeader,
                memberListOverrides: memberListOverrides,
                filterMemberListOverrides: filterMemberListOverrides,
                dissolvingLeaderIds: dissolvingLeaderIds,
                sharedSessionIds: sharedSessionIds,
                nowMinute: now / 60_000
            )
            if let cached = cachedGroupedList, cached.key == key {
                return cached.value
            }
            let result = buildGroupedList(now: now)
            cachedGroupedList = (key, result)
            return result
        }
        return buildGroupedList(now: now)
    }

    private func buildGroupedList(now: Int) -> ComputedList {
        let readState = lastSeenStore.state
        let followedTails = lastSeenStore.followedTails
        let activeFilter = activeMachineFilter
        let status = filters.status
        let allKnown = sessionStore.sessions

        // Status filter (Show: All / Active / Archived) scopes the `known` pool:
        // if a leader is hidden by Show, its visible members become ordinary rows.
        let statusSessions = allKnown.filter { summary in
            status.includes(summary) || summary.id == selectedSessionId
        }

        var filtered = statusSessions
        if let activeFilter {
            filtered = filtered.filter { ($0.metadata?.machineId ?? unknownMachineFilterId) == activeFilter }
        }
        if filters.unreadOnly {
            filtered = filtered.filter { summary in
                summary.id == selectedSessionId
                    || LastSeenStore.isUnread(summary, state: readState, followedTails: followedTails)
            }
        }

        let machineLabelsById = resolveMachineFilters().labelsById
        let rawSearchIndex: SessionListSearch.ScoreIndex?
        let visible: [SessionSummary]
        if isSearching && !isContentSearchActive,
           let index = SessionListSearch.scoreIndex(sessions: filtered, query: searchQuery, machineLabel: { id in
               machineLabelsById[id ?? unknownMachineFilterId] ?? ""
           }) {
            rawSearchIndex = index
            visible = filtered.filter { index.matches($0.id) }
        } else {
            rawSearchIndex = nil
            visible = filtered
        }

        let layout = SessionGroups.layout(known: statusSessions, visible: visible)
        let allMembersByLeader = SessionGroups.collectMembers(from: allKnown)

        let orderedTopLevel: [SessionSummary]
        if let rawSearchIndex {
            let boosted = SessionGroups.boostSearchScores(rawSearchIndex, layout: layout)
            orderedTopLevel = SessionListSearch.rank(layout.topLevel, by: boosted)
        } else {
            orderedTopLevel = sortSessionSummaries(layout.topLevel, order: order)
        }

        let pinnedBoundary = orderedTopLevel.prefix { $0.globalPinned == true || $0.pinned == true }.count
        let isUnread: (SessionSummary) -> Bool = { summary in
            LastSeenStore.isUnread(summary, state: readState, followedTails: followedTails)
        }

        var topLevelRows: [SessionRowUI] = []
        topLevelRows.reserveCapacity(orderedTopLevel.count)
        var pinnedItems: [SessionListItem] = []
        var recentItems: [SessionListItem] = []
        var groupSummaries: [String: SessionGroupSummaryUI] = [:]
        var canDissolveLeaderIds: Set<String> = []
        var expandedMembersByLeader: [String: [SessionMemberRowUI]] = [:]

        for (index, summary) in orderedTopLevel.enumerated() {
            let row = makeRow(
                summary,
                machineLabels: machineLabelsById,
                unread: isUnread(summary)
            )
            topLevelRows.append(row)

            let visibleMembers = layout.membersByLeader[summary.id] ?? []
            let allMembers = allMembersByLeader[summary.id] ?? []
            let canDissolve: Bool
            if allMembers.isEmpty {
                canDissolve = false
            } else {
                let unconfirmed = dissolveStore.unconfirmedIds(forLeaderId: summary.id)
                canDissolve = !SessionGroups.dissolveTargets(
                    leader: summary,
                    allMembers: allMembers,
                    unconfirmed: unconfirmed
                ).live.isEmpty
            }
            if canDissolve {
                canDissolveLeaderIds.insert(summary.id)
            }

            let isDissolving = dissolvingLeaderIds.contains(summary.id)
            var group: SessionGroupSummaryUI?
            var memberItems: [SessionListItem] = []
            var memberUIs: [SessionMemberRowUI] = []
            if !visibleMembers.isEmpty {
                let isOpen = isMemberListOpen(leaderId: summary.id, visibleMembers: visibleMembers)
                group = SessionGroupSummaryUI(
                    memberCount: visibleMembers.count,
                    isExpandable: true,
                    isExpanded: isOpen,
                    status: SessionGroups.summarizeMembers(visibleMembers, isUnread: isUnread, nowMs: now),
                    isDissolving: isDissolving
                )
                if isOpen {
                    let sortedMembers = SessionGroups.sortMembers(
                        visibleMembers,
                        order: order,
                        searchScores: rawSearchIndex
                    )
                    for (memberIndex, member) in sortedMembers.enumerated() {
                        let memberRow = makeRow(
                            member,
                            machineLabels: machineLabelsById,
                            unread: isUnread(member)
                        )
                        let memberUI = SessionMemberRowUI(
                            row: memberRow,
                            leaderId: summary.id,
                            isLast: memberIndex == sortedMembers.count - 1
                        )
                        memberUIs.append(memberUI)
                        memberItems.append(.groupMember(memberUI))
                    }
                    if !memberUIs.isEmpty {
                        expandedMembersByLeader[summary.id] = memberUIs
                    }
                }
            } else if !allMembers.isEmpty && canDissolve {
                // Every member is pinned elsewhere or filtered out: the leader
                // still says it leads a group, and the menu keeps Dissolve.
                group = SessionGroupSummaryUI(
                    memberCount: allMembers.count,
                    isExpandable: false,
                    isExpanded: false,
                    status: SessionGroupStatus(),
                    isDissolving: isDissolving
                )
            }
            if let group {
                groupSummaries[summary.id] = group
            }

            let itemsForRow: [SessionListItem] = [
                .session(row, group: group, canDissolve: canDissolve)
            ] + memberItems

            if index < pinnedBoundary {
                pinnedItems.append(contentsOf: itemsForRow)
            } else {
                recentItems.append(contentsOf: itemsForRow)
            }
        }

        var projectSections: [SessionProjectSection] = []
        if !isSearching && !recentItems.isEmpty {
            var orderKeys: [String] = []
            var metaByKey: [String: (machineId: String?, path: String?)] = [:]
            var itemsByKey: [String: [SessionListItem]] = [:]
            var activeProjectKey = ProjectGroupIdentity.groupKey(machineId: nil, path: nil)

            for item in recentItems {
                switch item {
                case .session(var row, let group, let canDissolve):
                    let machineId = row.summary.metadata?.machineId
                    let path = Self.projectPathKey(row.summary)
                    let key = ProjectGroupIdentity.groupKey(machineId: machineId, path: path)
                    activeProjectKey = key
                    if itemsByKey[key] == nil {
                        orderKeys.append(key)
                        metaByKey[key] = (machineId: machineId, path: path)
                    }
                    row.projectImplied = true
                    itemsByKey[key, default: []].append(.session(row, group: group, canDissolve: canDissolve))
                case .groupMember(let member):
                    // Keep expanded group members attached directly beneath their
                    // leader; one from another project keeps its project label.
                    var row = member.row
                    row.projectImplied = ProjectGroupIdentity.groupKey(
                        machineId: row.summary.metadata?.machineId,
                        path: Self.projectPathKey(row.summary)
                    ) == activeProjectKey
                    itemsByKey[activeProjectKey, default: []].append(
                        .groupMember(SessionMemberRowUI(row: row, leaderId: member.leaderId, isLast: member.isLast))
                    )
                }
            }

            let titles = ProjectGroupIdentity.disambiguatedTitles(
                for: orderKeys.map { key in
                    let meta = metaByKey[key]
                    return (key: key, machineId: meta?.machineId, path: meta?.path)
                },
                otherLabel: String(localized: "Other")
            )

            projectSections = orderKeys.compactMap { key in
                guard let items = itemsByKey[key], !items.isEmpty else { return nil }
                let meta = metaByKey[key]
                let machineLabel: String? = meta?.machineId.flatMap { id in
                    if let resolved = machineLabelsById[id] { return resolved }
                    let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : String(trimmed.prefix(8))
                }
                var count = 0
                var hasUnread = false
                var hasAttention = false
                for item in items {
                    switch item {
                    case .session(let row, let group, _):
                        count += 1
                        if let group, !group.isExpanded {
                            count += group.memberCount
                        }
                        if row.unread || (group?.status.unread ?? 0) > 0 { hasUnread = true }
                        if (row.summary.active && row.summary.pendingRequestsCount > 0)
                            || (group?.status.waiting ?? 0) > 0 {
                            hasAttention = true
                        }
                    case .groupMember(let member):
                        count += 1
                        if member.row.unread { hasUnread = true }
                        if member.row.summary.active && member.row.summary.pendingRequestsCount > 0 {
                            hasAttention = true
                        }
                    }
                }
                let isCollapsed = !filters.unreadOnly && projectCollapseStore.isCollapsed(key)
                return SessionProjectSection(
                    id: key,
                    title: titles[key] ?? String(localized: "Other"),
                    machineLabel: machineLabel,
                    isCollapsed: isCollapsed,
                    sessionCount: count,
                    hasUnread: hasUnread,
                    hasAttention: hasAttention,
                    items: items
                )
            }
        }

        return ComputedList(
            topLevel: topLevelRows,
            snapshot: SessionListSnapshot(
                pinnedItems: pinnedItems,
                recentItems: recentItems,
                projectSections: projectSections
            ),
            groupSummaries: groupSummaries,
            canDissolveLeaderIds: canDissolveLeaderIds,
            expandedMembersByLeader: expandedMembersByLeader
        )
    }

    /// Top-level rows (ungrouped sessions, globally pinned members, and leaders).
    var rows: [SessionRowUI] {
        if isContentSearchActive { return contentSearchRows() }
        return computeGroupedList().topLevel
    }

    /// Full rendered sections, including group member bars and expanded members.
    var listSnapshot: SessionListSnapshot {
        computeGroupedList().snapshot
    }

    /// Session ids in visual display order for keyboard stepping (⌘⌥↑/↓).
    var displayedSessionIds: [String] {
        listSnapshot.displayedSessionIds
    }

    /// Debounced hub content search over the currently visible sessions. The
    /// generation guard keeps a slow response for an older query from
    /// replacing a newer one.
    private func scheduleContentSearch(immediate: Bool = false) {
        contentSearchTask?.cancel()
        contentSearchGeneration += 1
        let generation = contentSearchGeneration
        guard isContentSearchActive, let contentSearch else {
            contentSearchResponse = nil
            contentSearchLoading = false
            contentSearchFailed = false
            return
        }
        contentSearchResponse = nil
        contentSearchFailed = false
        contentSearchLoading = true
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let sessionIds = filteredSessions().map(\.id)
        guard !sessionIds.isEmpty else {
            contentSearchResponse = SessionContentSearchResponse(
                results: [],
                hasPotentiallyIncompleteResults: false
            )
            contentSearchLoading = false
            return
        }
        contentSearchTask = Task { [weak self] in
            if !immediate {
                try? await Task.sleep(for: .milliseconds(300))
            }
            guard !Task.isCancelled else { return }
            do {
                let response = try await contentSearch(query, sessionIds)
                guard let self, !Task.isCancelled,
                      self.contentSearchGeneration == generation else { return }
                self.contentSearchResponse = response
                self.contentSearchLoading = false
                self.contentSearchFailed = false
            } catch {
                guard let self, !Task.isCancelled,
                      self.contentSearchGeneration == generation else { return }
                self.contentSearchResponse = nil
                self.contentSearchLoading = false
                self.contentSearchFailed = true
            }
        }
    }

    /// Distinct existing group names for the quick-pick group menu.
    var existingGroupNames: [String] {
        let names = sessionStore.sessions.compactMap { summary -> String? in
            let name = summary.metadata?.group?.trimmingCharacters(in: .whitespacesAndNewlines)
            return name?.isEmpty == false ? name : nil
        }
        return Array(Set(names)).sorted()
    }

    /// H5-style grouped sections. Search stays flat (the view uses `rows`).
    var sections: [SessionListSectionUI] {
        isSearching ? [] : groupedSections(from: rows)
    }

    var sectionSnapshot: SessionListSectionSnapshot {
        if isContentSearchActive {
            return SessionListSectionSnapshot(
                rows: contentSearchRows(),
                sections: [],
                searching: true,
                groupSummaries: [:],
                canDissolveLeaderIds: [],
                expandedMembersByLeader: [:]
            )
        }
        let computed = computeGroupedList()
        return SessionListSectionSnapshot(
            rows: computed.topLevel,
            sections: isSearching ? [] : groupedSections(from: computed.topLevel),
            searching: isSearching,
            groupSummaries: computed.groupSummaries,
            canDissolveLeaderIds: computed.canDissolveLeaderIds,
            expandedMembersByLeader: computed.expandedMembersByLeader
        )
    }

    private func groupedSections(from visibleRows: [SessionRowUI]) -> [SessionListSectionUI] {
        let rowById = Dictionary(uniqueKeysWithValues: visibleRows.map { ($0.id, $0) })
        let machineLabels = Dictionary(uniqueKeysWithValues: machineFilters.map { ($0.id, $0.label) })
        return SessionListGrouping.groups(
            sessions: visibleRows.map(\.summary),
            personalPinned: personalPins.sessionIds
        ).map { group in
            let machineLabel = machineLabels[group.machineId ?? unknownMachineFilterId]
            return SessionListSectionUI(
                id: group.id,
                kind: group.kind,
                directoryName: group.displayName,
                projectPath: group.projectPath,
                machineId: group.machineId,
                machineLabel: machineLabel,
                rows: group.sessions.compactMap { rowById[$0.id] },
                buckets: group.buckets.map { bucket in
                    SessionListBucketUI(
                        bucket: bucket.bucket,
                        rows: bucket.sessions.compactMap { rowById[$0.id] }
                    )
                },
                hasActive: group.hasActive,
                hasProjectPinned: group.hasProjectPinned
            )
        }
    }

    func isPersonallyPinned(_ sessionId: String) -> Bool {
        personalPins.contains(sessionId)
    }

    func togglePersonalPin(sessionId: String) {
        personalPins.toggle(sessionId)
    }

    /// The sort contract puts globalPinned/pinned rows first; this boundary
    /// index is where the pinned section ends.
    static func pinnedCount(of rows: [SessionRowUI]) -> Int {
        rows.prefix { $0.summary.globalPinned == true || $0.summary.pinned == true }.count
    }

    /// Use the worktree's owning project, not its temporary checkout name.
    /// Web `getGroupDisplayName`: the last two path components, so a
    /// session's second line reads like the H5 sidebar (`Projects/hapi`).
    static func projectLabel(_ summary: SessionSummary) -> String? {
        guard let path = projectPathKey(summary) else { return nil }
        let components = path
            .split(whereSeparator: { $0 == "/" || $0 == "\\" })
            .map(String.init)
        guard !components.isEmpty else { return nil }
        return components.suffix(2).joined(separator: "/")
    }

    private static func projectPathKey(_ summary: SessionSummary) -> String? {
        summary.metadata?.worktree?.basePath ?? summary.metadata?.path
    }

    // MARK: - Group dissolve

    /// Every member of one leader in a single pass; `collectMembers` builds the
    /// map for every leader and is meant for whole-list layout.
    private func allMembers(ofLeader leaderId: String) -> [SessionSummary] {
        sessionStore.sessions.filter { session in
            session.id != leaderId && session.metadata?.groupLeaderId == leaderId
        }
    }

    func canDissolveGroup(leaderId: String) -> Bool {
        guard let leader = sessionStore.sessions.first(where: { $0.id == leaderId }) else { return false }
        let allMembers = self.allMembers(ofLeader: leaderId)
        guard !allMembers.isEmpty else { return false }
        let unconfirmed = dissolveStore.unconfirmedIds(forLeaderId: leaderId)
        return !SessionGroups.dissolveTargets(leader: leader, allMembers: allMembers, unconfirmed: unconfirmed).live.isEmpty
    }

    func dissolvePrompt(forLeaderId leaderId: String) -> GroupDissolvePrompt? {
        guard !dissolvingLeaderIds.contains(leaderId),
              let leader = sessionStore.sessions.first(where: { $0.id == leaderId })
        else { return nil }
        let allMembers = self.allMembers(ofLeader: leaderId)
        guard !allMembers.isEmpty else { return nil }
        let unconfirmed = dissolveStore.unconfirmedIds(forLeaderId: leaderId)
        let targets = SessionGroups.dissolveTargets(leader: leader, allMembers: allMembers, unconfirmed: unconfirmed)
        guard !targets.live.isEmpty else { return nil }
        let title = Self.sessionTitle(leader)
        let impact = SessionGroups.summarizeDissolve(targets.live, nowMs: nowMs())
        let description = Self.dissolveDescription(leaderTitle: title, count: targets.live.count, impact: impact)
        return GroupDissolvePrompt(
            leaderId: leaderId,
            leaderTitle: title,
            count: targets.live.count,
            impact: impact,
            description: description
        )
    }

    func dissolveGroup(leaderId: String) {
        interactionVersion += 1
        guard !dissolvingLeaderIds.contains(leaderId),
              let leader = sessionStore.sessions.first(where: { $0.id == leaderId })
        else { return }
        let allMembers = self.allMembers(ofLeader: leaderId)
        guard !allMembers.isEmpty else { return }

        dissolvingLeaderIds.insert(leaderId)
        let dissolveStore = self.dissolveStore
        let ops = self.dissolveOps
        let nowMs = self.nowMs
        Task {
            defer { self.dissolvingLeaderIds.remove(leaderId) }
            let outcome = await GroupDissolver.dissolve(
                leader: leader,
                allMembers: allMembers,
                store: dissolveStore,
                archiveSession: ops.archiveSession,
                fetchSessions: ops.fetchSessions,
                refreshSessions: ops.refreshSessions,
                nowMs: nowMs
            )
            if let message = Self.dissolveFailureMessage(for: outcome) {
                self.actionErrorTitle = String(localized: "Archive could not be confirmed")
                self.actionError = message
            }
        }
    }

    static func dissolveDescription(leaderTitle: String, count: Int, impact: GroupDissolveImpact) -> String {
        var parts: [String] = [
            String(
                format: String(localized: "Archive the %lld running sessions of the group led by “%@”?"),
                Int64(count),
                leaderTitle
            )
        ]
        if impact.working > 0 {
            parts.append(String(format: String(localized: "%lld still working."), Int64(impact.working)))
        }
        if impact.waiting > 0 {
            parts.append(String(format: String(localized: "%lld waiting for your answer."), Int64(impact.waiting)))
        }
        if impact.worktree > 0 {
            parts.append(String(
                format: String(localized: "%lld in a worktree: check for unmerged changes first."),
                Int64(impact.worktree)
            ))
        }
        return parts.joined(separator: " ")
    }

    static func dissolveFailureMessage(for outcome: GroupDissolver.Outcome) -> String? {
        switch outcome {
        case .nothingToDissolve, .succeeded:
            return nil
        case .membersFailed(let failed, let total):
            return String(
                format: String(localized: "%lld of %lld members not archived. The leader is still running."),
                Int64(failed),
                Int64(total)
            )
        case .uncheckedMembers:
            return String(localized: "Could not check the group for new members. The leader is still running.")
        case .membersRunning(let count):
            return String(
                format: String(localized: "%lld members are running. The leader is still running; review the group and dissolve it again."),
                Int64(count)
            )
        case .leaderFailed(let total):
            return String(
                format: String(localized: "%lld of %lld sessions not archived."),
                Int64(1),
                Int64(total)
            )
        }
    }

    // MARK: - Actions

    /// A split sidebar can disappear/reappear just because the window
    /// collapses. Fetch once per home, not once per layout transition;
    /// global SSE recovery and explicit pull-to-refresh still fetch normally.
    func refreshOnFirstAppearance() async {
        guard !hasAttemptedRefresh else { return }
        hasAttemptedRefresh = true
        // The sidebar's SwiftUI task is cancelled when it collapses. The
        // initial fetch belongs to the model, not that transient presentation.
        await Task { await self.refresh() }.value
    }

    /// Pull-to-refresh / initial load. Coalesces concurrent calls.
    /// Returning from a pushed chat unfreezes the live snapshot immediately;
    /// skip the redundant REST refresh when global SSE stayed connected and
    /// kept `sessionStore`/`machineStore`/`lastSeenStore` up to date.
    func refreshIfNeededOnReturn() async {
        guard !hasRefreshedOnce || isOffline || !isLiveConnected() else { return }
        await refresh()
    }

    func refresh() async {
        guard !isRefreshing else { return }
        hasAttemptedRefresh = true
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            try await sessionStore.refresh()
            reconcileFilters()
            isOffline = false
            lastRefreshedAt = Date()
            hasRefreshedOnce = true
            do { try await machineStore.refresh() }
            catch { actionError = error.localizedDescription }
            await refreshShares()
        } catch {
            isOffline = true
        }
    }

    /// Shares are a secondary ornament, not the list itself: a failed fetch
    /// keeps the previous marks instead of surfacing an error.
    private func refreshShares() async {
        guard let loadShares else { return }
        guard let shares = try? await loadShares() else { return }
        sharedSessionIds = Set(shares.map(\.sessionId))
    }

    /// `PUT /sessions/:id/pin` with store-side optimistic re-sort; failures
    /// surface on `actionError`.
    func setPinMode(sessionId: String, mode: SessionPinMode) {
        interactionVersion += 1
        let returningLeaderId: String?
        if mode != .global,
           let summary = sessionStore.sessions.first(where: { $0.id == sessionId }),
           summary.globalPinned == true,
           let leaderId = summary.metadata?.groupLeaderId,
           !leaderId.isEmpty,
           leaderId != sessionId {
            returningLeaderId = leaderId
        } else {
            returningLeaderId = nil
        }
        let store = sessionStore
        Task {
            do {
                try await store.setPinMode(sessionId: sessionId, mode: mode)
                if let returningLeaderId {
                    self.openMemberList(leaderId: returningLeaderId)
                }
            } catch {
                self.actionErrorTitle = nil
                self.actionError = String(
                    format: String(localized: "Pin failed: %@"),
                    error.localizedDescription
                )
            }
        }
    }

    /// `PUT /sessions/:id/group` with store-side optimistic group.
    func setGroup(sessionId: String, group: String?) {
        let store = sessionStore
        Task {
            do {
                try await store.setGroup(sessionId: sessionId, group: group)
            } catch {
                self.actionError = String(
                    format: String(localized: "Group failed: %@"),
                    error.localizedDescription
                )
            }
        }
    }

    /// Rename every session in a group to a new group name.
    func renameGroup(from: String, to: String) {
        let members = sessionStore.sessions.filter { $0.metadata?.group == from }
        Task {
            for session in members {
                do {
                    try await sessionStore.setGroup(sessionId: session.id, group: to)
                } catch {
                    self.actionError = String(
                        format: String(localized: "Group failed: %@"),
                        error.localizedDescription
                    )
                    return
                }
            }
        }
    }

    /// Remove every session from a group.
    func dissolveGroup(_ name: String) {
        let members = sessionStore.sessions.filter { $0.metadata?.group == name }
        Task {
            for session in members {
                do {
                    try await sessionStore.setGroup(sessionId: session.id, group: nil)
                } catch {
                    self.actionError = String(
                        format: String(localized: "Group failed: %@"),
                        error.localizedDescription
                    )
                    return
                }
            }
        }
    }

    /// `POST /sessions/:id/archive` with store-side optimistic removal;
    /// failures surface on `actionError`.
    func archiveSession(sessionId: String) {
        interactionVersion += 1
        let store = sessionStore
        Task {
            do {
                try await store.archiveSession(sessionId: sessionId)
            } catch {
                self.actionErrorTitle = nil
                self.actionError = String(
                    format: String(localized: "Archive failed: %@"),
                    error.localizedDescription
                )
            }
        }
    }

    /// `PATCH /sessions/:id` with a store-side optimistic name.
    func renameSession(sessionId: String, name: String) {
        interactionVersion += 1
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let store = sessionStore
        Task {
            do {
                try await store.renameSession(sessionId: sessionId, name: trimmed)
            } catch {
                self.actionErrorTitle = nil
                self.actionError = String(
                    format: String(localized: "Rename failed: %@"),
                    error.localizedDescription
                )
            }
        }
    }

    /// `DELETE /sessions/:id` (inactive sessions only) with store-side
    /// optimistic removal; a 409 means it became active again.
    func deleteSession(sessionId: String) {
        interactionVersion += 1
        let store = sessionStore
        Task {
            do {
                try await store.deleteSession(sessionId: sessionId)
            } catch {
                self.actionErrorTitle = nil
                self.actionError = isActiveSessionConflict(error)
                    ? String(localized: "Active sessions can't be deleted — archive first")
                    : String(format: String(localized: "Delete failed: %@"), error.localizedDescription)
            }
        }
    }

    /// `POST /sessions/:id/reopen`, then open the (possibly superseding)
    /// session, carrying its composer draft along.
    func reopenSession(sessionId: String, onReopened: @escaping @MainActor (String) -> Void) {
        interactionVersion += 1
        let store = sessionStore
        Task {
            do {
                let response = try await store.reopenSession(sessionId: sessionId)
                if response.sessionId != sessionId {
                    self.drafts?.move(fromSessionId: sessionId, toSessionId: response.sessionId)
                    self.moveLeaderState(from: sessionId, to: response.sessionId)
                }
                onReopened(response.sessionId)
            } catch {
                self.actionErrorTitle = nil
                self.actionError = formatReopenError(error)
                    ?? String(localized: "Failed to reopen session")
            }
        }
    }

    func moveLeaderState(from oldId: String, to newId: String) {
        guard oldId != newId else { return }
        openGroupStore.move(from: oldId, to: newId)
        dissolveStore.moveLeader(from: oldId, to: newId)
        if let override = memberListOverrides.removeValue(forKey: oldId) {
            memberListOverrides[newId] = override
        }
        if let filterOverride = filterMemberListOverrides.removeValue(forKey: oldId) {
            filterMemberListOverrides[newId] = filterOverride
        }
    }

    // MARK: - Helpers

    /// `getSessionTitle` (`web/src/lib/sessionTitle.ts`): name → summary
    /// text → path tail → id prefix.
    static func sessionTitle(_ summary: SessionSummary) -> String {
        SessionListSearch.sessionTitle(summary)
    }
}

/// Which relative-age bucket a timestamp falls in (web
/// `formatRelativeTime`): under a minute, minutes, hours, days, or an
/// absolute date once it is a week old. Pure so tests do not depend on the
/// host locale's translations.
enum RelativeAgeBucket: Equatable {
    case justNow
    case minutes(Int)
    case hours(Int)
    case days(Int)
    case absolute

    init(now: Date, thenEpochMs: Int) {
        // Wire rows can carry seconds, not milliseconds (web treats < 1e12 as s).
        let thenMs = thenEpochMs < 1_000_000_000_000 ? thenEpochMs * 1000 : thenEpochMs
        let delta = Int(now.timeIntervalSince1970 * 1000) - thenMs
        guard delta >= 60_000 else {
            self = .justNow
            return
        }
        let minutes = delta / 60_000
        if minutes < 60 {
            self = .minutes(minutes)
            return
        }
        let hours = minutes / 60
        if hours < 24 {
            self = .hours(hours)
            return
        }
        let days = hours / 24
        self = days < 7 ? .days(days) : .absolute
    }
}

/// Compact relative-age label for list rows, matching web
/// `formatRelativeTime`: just now, `5 min ago`, `3 hours ago`, `2 days ago`,
/// then an absolute `yyyy/MM/dd` date. Minute granularity is deliberate: it
/// is why sub-minute `activeAt` churn can be dropped as render-irrelevant
/// (`sse.md#keep-alive-noise`).
func formatRelativeAge(now: Date, thenEpochMs: Int) -> String {
    switch RelativeAgeBucket(now: now, thenEpochMs: thenEpochMs) {
    case .justNow:
        return String(localized: "now")
    case .minutes(let minutes):
        return String(format: String(localized: "%lld min ago"), minutes)
    case .hours(let hours):
        return String(format: String(localized: "%lld hours ago"), hours)
    case .days(let days):
        return String(format: String(localized: "%lld days ago"), days)
    case .absolute:
        let thenMs = thenEpochMs < 1_000_000_000_000 ? thenEpochMs * 1000 : thenEpochMs
        let date = Date(timeIntervalSince1970: Double(thenMs) / 1000)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy/MM/dd"
        return formatter.string(from: date)
    }
}

/// Non-localized relative-age units (`"5m"`, `"3h"`, `"2d"`); nil under 1 minute
/// so hot list rows can render `Text("now")` directly without a bundle lookup.
func formatRelativeAgeUnits(deltaMs: Int) -> String? {
    if deltaMs < 60_000 { return nil }
    let minutes = deltaMs / 60_000
    if minutes < 60 { return "\(minutes)m" }
    let hours = minutes / 60
    if hours < 24 { return "\(hours)h" }
    let days = hours / 24
    if days < 7 { return "\(days)d" }
    let weeks = days / 7
    if weeks < 5 { return "\(weeks)w" }
    let months = days / 30
    if months < 12 { return "\(months)mo" }
    return "\(days / 365)y"
}
