import Foundation
import HapiClient
import HapiProtocol
import Observation

/// Sessions whose metadata carries no machine id group under this filter id.
let unknownMachineFilterId = "__unknown__"

/// One rendered list row: the summary plus everything derived for display.
struct SessionRowUI: Identifiable, Equatable {
    let summary: SessionSummary
    /// `getSessionTitle` port: name → summary text → path tail → id prefix.
    let title: String
    /// Short project name only. Paths, machine/worktree details and the
    /// conversation summary stay out of the compact home row.
    let project: String?
    /// Human machine label, resolved from `machineFilters`.
    let machine: String?
    /// Worktree name for directory-group rows.
    let worktree: String?
    /// Raw flavor id (`claude`, `codex`, …); labels resolve via the catalog.
    let flavor: String?
    let unread: Bool
    /// The owner has an active public share for this session (web
    /// `sharedSessionIds`, `sessionShare.activeShort`).
    let shared: Bool

    var id: String { summary.id }
    var status: SessionRowStatus? { SessionRowStatus(summary: summary) }
    var presence: SessionPresence { SessionPresence(summary: summary) }
    var pullRequest: PullRequestBadge? {
        PullRequestBadge(summary.metadata?.primaryGithubPullRequest)
    }
    /// Only a running job is shown; finished ones leave no trace on the row.
    var runningJob: AttachedJob? { summary.runningAttachedJob }
    /// Agent work indicator. Deliberately independent of pending requests:
    /// a working session can also be waiting on approval, and the row shows
    /// both (the request symbol sits beside the title).
    var showsWorkSpinner: Bool {
        summary.thinking || (summary.active && summary.backgroundTaskCount > 0)
    }
    /// Message-content search context; replaces the project line while a
    /// content query is active (the row keeps its two-line contract).
    var contentSnippet: String?
    var contentSearchTruncated: Bool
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
        if summary.active && !summary.thinking && summary.backgroundTaskCount > 0 {
            self = .background
        } else if (summary.active && summary.thinking) || summary.runningAttachedJob != nil {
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

struct SessionListSnapshot: Equatable {
    let rows: [SessionRowUI]
    let sections: [SessionListSectionUI]
    let searching: Bool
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
    private let hubUrl: String
    /// Reopen follows a superseding id with the composer draft (web
    /// `transferComposerDraftThenNavigate`).
    private let drafts: (any ChatDrafts)?
    /// Hub message-content search; nil in tests that only exercise the local
    /// metadata index.
    private let contentSearch: ((String, [String]) async throws -> SessionContentSearchResponse)?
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
    /// Text search (`.searchable`); ranks by relevance while non-blank.
    var searchQuery = "" {
        didSet {
            if searchQuery != oldValue { scheduleContentSearch() }
        }
    }
    var searchScope: SessionSearchScope = .metadata {
        didSet {
            if searchScope != oldValue { scheduleContentSearch(immediate: true) }
        }
    }
    private(set) var contentSearchResponse: SessionContentSearchResponse?
    private(set) var contentSearchLoading = false
    private(set) var contentSearchFailed = false
    @ObservationIgnored private var contentSearchTask: Task<Void, Never>?
    @ObservationIgnored private var contentSearchGeneration = 0
    /// The split detail's session stays listed under the unread lens.
    var selectedSessionId: String?
    private(set) var isRefreshing = false
    /// Last refresh failed — show the offline state over snapshot data.
    private(set) var isOffline = false
    /// Last successful list fetch, for the offline notice's "updated …".
    private(set) var lastRefreshedAt: Date?
    private(set) var hasRefreshedOnce = false
    @ObservationIgnored private var hasAttemptedRefresh = false
    /// Transient row-action failure for an alert.
    var actionError: String?

    convenience init(session: HubSession) {
        let api = session.api
        self.init(
            sessionStore: session.sessionStore, machineStore: session.machineStore,
            lastSeenStore: session.lastSeenStore, orderPrefs: .shared, hubUrl: session.hubUrl,
            drafts: UserDefaultsChatDrafts(scope: session.hubUrl),
            contentSearch: { query, sessionIds in
                try await api.searchSessionContent(
                    query: query,
                    sessionIds: sessionIds,
                    limit: min(100, max(50, sessionIds.count))
                )
            },
            loadShares: { try await api.sessionShares() },
            isLiveConnected: { [weak session] in session?.connectionState == .connected }
        )
    }

    /// Without `orderPrefs` the order is in memory only, so tests never read
    /// or write the host app's stored choice.
    init(
        sessionStore: any SessionListStoring,
        machineStore: any MachineListStoring,
        lastSeenStore: LastSeenStore,
        personalPins: PersonalPinStore = .shared,
        orderPrefs: SessionListOrderPrefs? = nil,
        hubUrl: String,
        drafts: (any ChatDrafts)? = nil,
        contentSearch: ((String, [String]) async throws -> SessionContentSearchResponse)? = nil,
        loadShares: (() async throws -> [SessionShare])? = nil,
        isLiveConnected: @escaping () -> Bool = { false }
    ) {
        self.sessionStore = sessionStore
        self.machineStore = machineStore
        self.lastSeenStore = lastSeenStore
        self.personalPins = personalPins
        self.orderPrefs = orderPrefs ?? SessionListOrderPrefs(defaults: nil)
        self.hubUrl = hubUrl
        self.drafts = drafts
        self.contentSearch = contentSearch
        self.loadShares = loadShares
        self.isLiveConnected = isLiveConnected
    }

    // MARK: - Derived state

    /// True once either the snapshot or a refresh produced a list.
    var hasLoaded: Bool {
        hasRefreshedOnce || !sessionStore.sessions.isEmpty
    }

    /// All session groups, including historical / unidentified machines.
    /// The online roster is only a source of labels, never filter membership.
    var machineFilterIds: Set<String> {
        if let store = sessionStore as? SessionListStore {
            return store.machineFilterIds
        }
        return Set(sessionStore.sessions.map { $0.metadata?.machineId ?? unknownMachineFilterId })
    }

    /// Counts are pre-filter. Names, not live counts, determine menu order.
    var machineFilters: [MachineFilterUI] {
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
        return counts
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
    }

    func setStatus(_ status: SessionListStatus) {
        filters.status = status
    }

    func setSort(_ sort: SessionListSort) {
        orderPrefs.setSort(sort)
    }

    func setActiveFirst(_ enabled: Bool) {
        orderPrefs.setActiveFirst(enabled)
    }

    /// Content not yet read by a client in this namespace.
    var unreadCount: Int {
        let readState = lastSeenStore.state
        let followedTails = lastSeenStore.followedTails
        return sessionStore.sessions.filter {
            LastSeenStore.isUnread($0, state: readState, followedTails: followedTails)
        }.count
    }

    /// Capture the observed heads; concurrent output must remain unread.
    func markAllRead() {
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
        guard let summary = sessionStore.sessions.first(where: { $0.id == sessionId }) else { return }
        Task {
            await lastSeenStore.markSeen(sessionId: summary.id,
                revision: summary.contentRevision ?? 0, serverState: summary.readState)
            if let error = lastSeenStore.persistenceError { actionError = error }
        }
    }

    func selectMachine(_ id: String?) {
        filters.machineId = id
        reconcileFilters()
    }

    func clearFilters() {
        filters = SessionListFilters()
    }

    /// Clear the stored pick as well, so a vanished group cannot resurrect it.
    func reconcileFilters() {
        if filters.machineId != activeMachineFilter {
            filters.machineId = nil
        }
    }

    /// Machine filter → status → unread lens (both keep the selected
    /// session) → order. Text search ranks by relevance instead, with the base
    /// order as tie-break as on web, keeping pin sections so the Pinned header
    /// still applies.
    var rows: [SessionRowUI] {
        if isContentSearchActive { return contentSearchRows() }
        let readState = lastSeenStore.state
        let followedTails = lastSeenStore.followedTails
        var visible = filteredSessions()
        if isSearching {
            let labels = Dictionary(uniqueKeysWithValues: machineFilters.map { ($0.id, $0.label) })
            if let index = SessionListSearch.scoreIndex(sessions: visible, query: searchQuery, machineLabel: { id in
                labels[id ?? unknownMachineFilterId] ?? ""
            }) {
                visible = SessionListSearch.rank(visible, by: index)
            }
        } else if order != .base {
            // The store already keeps the base order.
            visible = sortSessionSummaries(visible, order: order)
        }
        let machineLabels = Dictionary(uniqueKeysWithValues: machineFilters.map { ($0.id, $0.label) })
        return visible.map { summary in
            makeRow(
                summary,
                machineLabels: machineLabels,
                unread: LastSeenStore.isUnread(summary, state: readState, followedTails: followedTails)
            )
        }
    }

    /// Machine → status → unread lens. Text ranking is applied on top; the
    /// content-search request is scoped to the same visible set.
    private func filteredSessions() -> [SessionSummary] {
        let readState = lastSeenStore.state
        let followedTails = lastSeenStore.followedTails
        let activeFilter = activeMachineFilter
        let status = filters.status
        var visible = sessionStore.sessions.filter { summary in
            if let activeFilter, (summary.metadata?.machineId ?? unknownMachineFilterId) != activeFilter {
                return false
            }
            return status.includes(summary) || summary.id == selectedSessionId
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
        let worktree = summary.metadata?.worktree?.name
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return SessionRowUI(
            summary: summary,
            title: Self.sessionTitle(summary),
            project: Self.projectLabel(summary),
            machine: summary.metadata?.machineId.flatMap { machineLabels[$0] }
                ?? machineLabels[unknownMachineFilterId],
            worktree: worktree?.isEmpty == false ? worktree : nil,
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
        let machineLabels = Dictionary(uniqueKeysWithValues: machineFilters.map { ($0.id, $0.label) })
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

    var snapshot: SessionListSnapshot {
        let visibleRows = rows
        return SessionListSnapshot(
            rows: visibleRows,
            sections: isSearching ? [] : groupedSections(from: visibleRows),
            searching: isSearching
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
        guard let path = summary.metadata?.worktree?.basePath ?? summary.metadata?.path else { return nil }
        let components = path
            .split(whereSeparator: { $0 == "/" || $0 == "\\" })
            .map(String.init)
        guard !components.isEmpty else { return nil }
        return components.suffix(2).joined(separator: "/")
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
        let store = sessionStore
        Task {
            do {
                try await store.setPinMode(sessionId: sessionId, mode: mode)
            } catch {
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
        let store = sessionStore
        Task {
            do {
                try await store.archiveSession(sessionId: sessionId)
            } catch {
                self.actionError = String(
                    format: String(localized: "Archive failed: %@"),
                    error.localizedDescription
                )
            }
        }
    }

    /// `PATCH /sessions/:id` with a store-side optimistic name.
    func renameSession(sessionId: String, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let store = sessionStore
        Task {
            do {
                try await store.renameSession(sessionId: sessionId, name: trimmed)
            } catch {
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
        let store = sessionStore
        Task {
            do {
                try await store.deleteSession(sessionId: sessionId)
            } catch {
                self.actionError = isActiveSessionConflict(error)
                    ? String(localized: "Active sessions can't be deleted — archive first")
                    : String(format: String(localized: "Delete failed: %@"), error.localizedDescription)
            }
        }
    }

    /// `POST /sessions/:id/reopen`, then open the (possibly superseding)
    /// session, carrying its composer draft along.
    func reopenSession(sessionId: String, onReopened: @escaping @MainActor (String) -> Void) {
        let store = sessionStore
        Task {
            do {
                let response = try await store.reopenSession(sessionId: sessionId)
                if response.sessionId != sessionId {
                    self.drafts?.move(fromSessionId: sessionId, toSessionId: response.sessionId)
                }
                onReopened(response.sessionId)
            } catch {
                self.actionError = formatReopenError(error)
                    ?? String(localized: "Failed to reopen session")
            }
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
