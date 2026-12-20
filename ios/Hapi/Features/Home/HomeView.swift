import HapiClient
import SwiftUI
import UIKit

/// Post-pairing home: the session list for the active hub, with the "+"
/// new-session sheet (A-M3c), the Settings sheet (A-M4e, which also switches,
/// adds and signs out of hubs), and a unified session-filter menu.
/// Degraded connections appear below navigation, not among its actions.
/// iPhone pushes the chat; iPad and foldable iPhones select a stable detail in
/// a native split that collapses to a stack when the window is compact.
/// Spawn, notification and row selection share the same opening path.
private struct NewSessionSeed: Identifiable {
    let id = UUID()
    let machineId: String?
    let directory: String
}

/// One-shot navigation target handed to a chat. `token` makes a repeat
/// request for the session already open in the split detail fire again.
private struct ChatOpenFocus: Equatable {
    let sessionId: String
    let target: ChatOpenTarget
    let token: UUID
}

struct HomeView: View {
    let session: HubSession

    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var listModel: SessionListModel
    @State private var showNewSession = false
    @State private var newSessionSeed: NewSessionSeed?
    @State private var showImportSession = false
    @State private var showSettings = false
    @State private var path: [String] = []
    @State private var tabletNavigation = SessionNavigationState()
    /// Pending request or content-search hit to reveal when the chat appears.
    /// Cleared by the chat after it hands it to its model.
    @State private var chatOpenFocus: ChatOpenFocus?
    /// Transient connection states show only after `connectionRevealDelay`:
    /// a foreground reconnect usually finishes first (Telegram-style).
    @State private var connectionStatusRevealed = false
    @State private var searchOpen = false
    @State private var newSessionPresentationID = UUID()
    @FocusState private var searchFocused: Bool
    private let connectionRevealDelay: Duration = .seconds(2)

    private var usesSplitNavigation: Bool {
        let idiom = UIDevice.current.userInterfaceIdiom
        return idiom == .pad || idiom == .mac || FoldableDevice.shared.hasHinge
    }

    /// The sidebar is visible next to the chat (not collapsed into a stack).
    private var showsSideBySide: Bool {
        usesSplitNavigation && horizontalSizeClass == .regular
    }

    /// iPhone Duo outer screen: the system moves toolbar actions into its
    /// vertical bar, leaving the top bar to the title alone.
    private var isFoldedOuterScreen: Bool {
        FoldableDevice.shared.hasHinge && horizontalSizeClass == .compact
    }

    init(session: HubSession) {
        self.session = session
        _listModel = State(initialValue: SessionListModel(session: session))
    }

    var body: some View {
        @Bindable var model = model
        Group {
            if usesSplitNavigation {
                SessionSplitView(navigation: tabletNavigation, onNewSession: { presentNewSession() }) {
                    sessionList
                } detail: { sessionId in
                    chat(sessionId)
                }
            } else {
                NavigationStack(path: $path) {
                    sessionList
                        .navigationDestination(for: String.self) { sessionId in
                            chat(sessionId)
                        }
                }
            }
        }
        .background(HingeProbe())
        // The hinge is reported after the first render; carry a chat that was
        // already pushed (e.g. a cold-start notification) into the split.
        .onChange(of: usesSplitNavigation) { _, split in
            guard split else { return }
            if let sessionId = path.last { openSession(sessionId) }
            path = []
        }
        // Notification tap (P3): consume the pending target into this hub's
        // navigation path. `initial: true` covers a tap that cold-started
        // the app before this view existed.
        .onChange(of: model.pendingOpenSessionId, initial: true) { _, sessionId in
            guard let sessionId else { return }
            let requestId = model.pendingOpenRequestId
            model.pendingOpenSessionId = nil
            model.pendingOpenRequestId = nil
            openSession(sessionId, focus: requestId.map(ChatPendingFocus.request))
        }
        .onChange(of: session.sessionRemoval) { _, removal in
            guard let removal else { return }
            if usesSplitNavigation {
                tabletNavigation.remove(removal.sessionId)
            } else if let index = path.firstIndex(of: removal.sessionId) {
                // Deleted or archived elsewhere: leave the emptied chat.
                path.removeSubrange(index...)
            }
        }
        .sheet(isPresented: $model.showAddHub) {
            PairingFlowView(context: .addHub)
                .macSheetSizing()
                .hapiSheetAppearance()
        }
        .sheet(isPresented: $showNewSession, onDismiss: { newSessionSeed = nil }) {
            NewSessionView(
                session: session,
                initialMachineId: newSessionSeed?.machineId,
                initialDirectory: newSessionSeed?.directory,
                onImportLocalSession: {
                    showNewSession = false
                    showImportSession = true
                }
            ) { sessionId in
                // Navigate-replace: drop the sheet, push the fresh chat.
                showNewSession = false
                openSession(sessionId)
            }
            .id(newSessionPresentationID)
            .macSheetSizing()
            .hapiSheetAppearance()
        }
        .sheet(isPresented: $showImportSession) {
            ImportLocalSessionSheet(session: session) { sessionId in
                showImportSession = false
                openSession(sessionId)
            }
            .macSheetSizing()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(session: session) { sessionId in
                showSettings = false
                openSession(sessionId)
            }
            .macSheetSizing()
            .hapiSheetAppearance()
        }
        .focusedSceneValue(\.homeCommands, HomeCommandActions(
            newSession: { presentNewSession() },
            openSettings: { showSettings = true },
            toggleSidebar: usesSplitNavigation ? toggleSidebar : nil,
            selectAdjacentSession: usesSplitNavigation ? selectAdjacentSession : nil
        ))
    }

    private func presentNewSession(_ seed: NewSessionSeed? = nil) {
        newSessionSeed = seed
        newSessionPresentationID = UUID()
        showNewSession = true
    }

    private func toggleSidebar() {
        tabletNavigation.columnVisibility = tabletNavigation.columnVisibility == .detailOnly ? .all : .detailOnly
    }

    /// Steps through the list as shown (filters, search and expanded groups applied).
    private func selectAdjacentSession(_ offset: Int) {
        let ids = listModel.displayedSessionIds
        guard !ids.isEmpty else { return }
        let target: Int
        if let current = tabletNavigation.selectedSessionId, let index = ids.firstIndex(of: current) {
            target = index + offset
        } else {
            target = offset > 0 ? 0 : ids.count - 1
        }
        guard ids.indices.contains(target) else { return }
        openSession(ids[target])
    }

    private var sessionList: some View {
        VStack(spacing: 0) {
            if let failedHub = model.authFailureNotice {
                authFailureBanner(failedHub: failedHub)
            }
            HomeConnectionNoticeContainer(
                session: session,
                listModel: listModel,
                showsTransientStatus: connectionStatusRevealed && !subtitleCarriesConnectionStatus
            )
            SessionListView(model: listModel, selection: usesSplitNavigation ? Binding(
                get: { tabletNavigation.selectedSessionId },
                // Native list deselection (e.g. a filter hides the row) is
                // not an authoritative removal and must not close the chat.
                set: { if let id = $0 { openSession(id) } }
            ) : nil,
                onOpenSession: { openSession($0) },
                onNewSessionInDirectory: { machineId, directory in
                    presentNewSession(NewSessionSeed(machineId: machineId, directory: directory))
                }
            )
        }
        .task(id: session.connectionState == .connected) {
            connectionStatusRevealed = false
            guard session.connectionState != .connected else { return }
            try? await Task.sleep(for: connectionRevealDelay)
            if !Task.isCancelled { connectionStatusRevealed = true }
        }
        .modifier(HomeConnectionSubtitleModifier(
            session: session,
            listModel: listModel,
            isEnabled: subtitleCarriesConnectionStatus,
            revealed: connectionStatusRevealed
        ))
        .onChange(of: tabletNavigation.selectedSessionId, initial: true) { _, sessionId in
            listModel.selectedSessionId = sessionId
        }
        .onChange(of: model.sessionListRequest) { _, _ in
            if usesSplitNavigation {
                tabletNavigation.showList()
            } else {
                path.removeAll()
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if searchOpen {
                searchOverlay
            }
        }
        .navigationTitle("Sessions")
        // Inline: it shares the toolbar row, so the list starts right below
        // and Pinned/Recent headers carry the structure.
        .navigationBarTitleDisplayMode(.inline)
        .modifier(SidebarTitleRemoval(isSidebar: showsSideBySide || isFoldedOuterScreen))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { settingsButton }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    searchOpen = true
                } label: {
                    Image(systemName: "magnifyingglass")
                }
                .accessibilityLabel("Search sessions")
            }
            // Beside Settings when the system sidebar toggle shares the
            // trailing edge, so the icons do not bunch up. Isolated in a
            // `ToolbarContent` scope so session-store updates never invalidate
            // `HomeView.body` and empty lists omit the item completely.
            HomeFilterToolbarContent(
                model: listModel,
                placement: showsSideBySide ? .topBarLeading : .topBarTrailing
            )
            ToolbarItem(placement: .topBarTrailing) { newSessionButton }
        }
    }

    /// iOS 26 puts transient status under the inline title (Mail-style), so
    /// the list never shifts. A sidebar or folded Duo has no title to carry it.
    private var subtitleCarriesConnectionStatus: Bool {
        guard #available(iOS 26.0, *) else { return false }
        return !(showsSideBySide || isFoldedOuterScreen)
    }

    private var newSessionButton: some View {
        Button { presentNewSession() } label: {
            Label("New Session", systemImage: "plus")
                .modifier(TouchTarget())
        }
        .accessibilityIdentifier("home.new-session")
    }

    private var settingsButton: some View {
        Button { showSettings = true } label: {
            Label("Settings", systemImage: "gearshape")
                .modifier(TouchTarget())
        }
        .accessibilityIdentifier("home.settings")
    }

    private var searchPrompt: LocalizedStringKey {
        listModel.searchScope == .content ? "Search messages" : "Search sessions"
    }

    private var searchScopeLabel: LocalizedStringKey {
        listModel.searchScope == .content ? "Content" : "Sessions"
    }

    private var searchOverlay: some View {
        HStack(spacing: 8) {
            Menu {
                Button {
                    listModel.searchScope = .metadata
                } label: {
                    Label("Search session names", systemImage: "textformat")
                }
                Button {
                    listModel.searchScope = .content
                } label: {
                    Label("Search message content", systemImage: "text.magnifyingglass")
                }
            } label: {
                HStack(spacing: 2) {
                    Text(searchScopeLabel)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }
            .fixedSize()
            Divider().frame(height: 16)
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(searchPrompt, text: $listModel.searchQuery)
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if listModel.contentSearchLoading {
                ProgressView().controlSize(.small)
            } else if listModel.contentSearchFailed {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .accessibilityLabel(Text("Content search failed"))
            }
            if !listModel.searchQuery.isEmpty {
                Button {
                    listModel.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            Button("Cancel") { closeSearch() }
                .font(.footnote)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(radius: 5, y: 2)
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .onAppear { searchFocused = true }
    }

    private func closeSearch() {
        searchFocused = false
        searchOpen = false
        listModel.searchQuery = ""
    }

    /// Opening a content-search hit lands on the matched message; opening a
    /// row that still has a pending request (the attention icon is part of
    /// the row) lands on that request; an explicit notification request id
    /// wins over the row's own attention.
    private func openSession(_ sessionId: String, focus: ChatPendingFocus? = nil) {
        // Capture the match before closing search clears the query/response.
        let searchTarget = listModel.contentSearchMatch(for: sessionId).map {
            ChatSearchTarget(messageId: $0.messageId, query: listModel.searchQuery)
        }
        if searchOpen {
            closeSearch()
        }
        let target: ChatOpenTarget?
        if let searchTarget {
            target = .search(searchTarget)
        } else if let focus {
            target = .pending(focus)
        } else if let pending = pendingFocusForRow(sessionId) {
            target = .pending(pending)
        } else {
            target = nil
        }
        chatOpenFocus = target.map {
            ChatOpenFocus(sessionId: sessionId, target: $0, token: UUID())
        }
        if usesSplitNavigation {
            tabletNavigation.open(sessionId)
        } else {
            listModel.openMemberListIfNeeded(forSessionId: sessionId)
            if path.last != sessionId {
                path.append(sessionId)
            }
        }
    }

    /// The row summary knows only counts/kinds; the chat resolves the exact
    /// request once its detail arrives.
    private func pendingFocusForRow(_ sessionId: String) -> ChatPendingFocus? {
        guard listModel.rows.first(where: { $0.id == sessionId })?.status != nil else {
            return nil
        }
        return .firstAvailable
    }

    private func chat(_ sessionId: String) -> some View {
        let focus = chatOpenFocus?.sessionId == sessionId ? chatOpenFocus : nil
        return ChatView(
            session: session,
            sessionId: sessionId,
            onOpenLinkedSession: { linkedId in openSession(linkedId) },
            onNavigateToSession: { superseding in
                listModel.moveLeaderState(from: sessionId, to: superseding)
                if usesSplitNavigation {
                    tabletNavigation.supersede(sessionId, with: superseding)
                } else if let last = path.indices.last, path[last] == sessionId {
                    path[last] = superseding
                }
                // A late response from a chat already left must not steal focus.
            },
            openTarget: focus?.target,
            openTargetToken: focus?.token,
            onOpenTargetConsumed: {
                // A newer target (possibly for another session) is not ours.
                if chatOpenFocus?.token == focus?.token {
                    chatOpenFocus = nil
                }
            }
        )
        .id(sessionId)
    }

    private func authFailureBanner(failedHub: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text("\(HubDisplay.host(failedHub)) rejected its stored credentials and was signed out. Pair it again from Settings.")
                .font(.footnote)
            Spacer(minLength: 0)
            Button {
                model.authFailureNotice = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.bold())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

/// A side-by-side sidebar's bar already holds settings, filter, new session and
/// the system sidebar toggle; at 320pt the inline "Sessions" title only got a
/// truncated sliver. The title stays set for VoiceOver and collapsed stacks.
private struct SidebarTitleRemoval: ViewModifier {
    let isSidebar: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.toolbar(removing: isSidebar ? .title : nil)
        } else {
            content
        }
    }
}


/// Home connection status. Transient SSE states are quiet: the iOS 26 nav
/// subtitle, else a gray line with a spinner. Only a failed list refresh
/// (cached data on screen) is amber, with when it last updated and Retry.
struct SessionConnectionNotice: View {
    @Environment(\.hapiTheme) private var theme
    @Environment(\.locale) private var locale
    let state: SSEConnectionState
    let showsCachedSessions: Bool
    var lastRefreshedAt: Date? = nil
    var showsTransientStatus = true
    var onRetry: (() -> Void)? = nil

    var message: String? {
        if showsCachedSessions { return String(localized: "Offline — showing cached sessions") }
        switch state {
        case .connected: return nil
        case .connecting: return String(localized: "Connecting…")
        case .backoff: return String(localized: "Reconnecting…")
        case .suspended: return String(localized: "Paused")
        case .idle: return String(localized: "Offline")
        }
    }

    func transientMessage(revealed: Bool) -> String? {
        revealed && !showsCachedSessions ? message : nil
    }

    var body: some View {
        if showsCachedSessions {
            offlineBanner
        } else if showsTransientStatus, let message {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.mini)
                Text(message)
            }
            .font(.footnote)
            .foregroundStyle(theme.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("home.connection-notice")
        }
    }

    private var offlineBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "icloud.slash")
                .foregroundStyle(attentionColor)
            offlineText
                .lineLimit(2)
            Spacer(minLength: 8)
            if let onRetry {
                Button("Retry", action: onRetry)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderless)
            }
        }
        .font(.footnote)
        .foregroundStyle(theme.textPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(attentionColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.connection-notice")
    }

    @ViewBuilder
    private var offlineText: some View {
        if let lastRefreshedAt {
            // Minute ticks keep "updated … ago" honest while offline.
            TimelineView(.periodic(from: .now, by: 60)) { context in
                Text("Offline · updated \(relativeAge(of: lastRefreshedAt, now: context.date))")
            }
        } else {
            Text("Offline — showing cached sessions")
        }
    }

    private func relativeAge(of date: Date, now: Date) -> String {
        CachedRelativeDateTimeFormatter.string(for: date, relativeTo: now, locale: locale)
    }

    private var attentionColor: Color {
        theme.isDark ? theme.warning : Color(hex: 0x9A6700)
    }
}

@MainActor
private enum CachedRelativeDateTimeFormatter {
    private static var cachedLocale: Locale?
    private static let formatter: RelativeDateTimeFormatter = {
        let value = RelativeDateTimeFormatter()
        value.dateTimeStyle = .named
        return value
    }()

    static func string(for date: Date, relativeTo now: Date, locale: Locale) -> String {
        if cachedLocale != locale {
            cachedLocale = locale
            formatter.locale = locale
        }
        return formatter.localizedString(for: date, relativeTo: now)
    }
}

/// Isolates `listModel.isOffline` / `hasLoaded` / `lastRefreshedAt` reads from
/// `HomeView.body` so session-list refreshes do not re-evaluate the navigation shell.
private struct HomeConnectionNoticeContainer: View {
    let session: HubSession
    let listModel: SessionListModel
    let showsTransientStatus: Bool

    var body: some View {
        SessionConnectionNotice(
            state: session.connectionState,
            showsCachedSessions: listModel.isOffline && listModel.hasLoaded,
            lastRefreshedAt: listModel.lastRefreshedAt,
            showsTransientStatus: showsTransientStatus,
            onRetry: { Task { await listModel.refresh() } }
        )
    }
}

private struct HomeConnectionSubtitleModifier: ViewModifier {
    let session: HubSession
    let listModel: SessionListModel
    let isEnabled: Bool
    let revealed: Bool

    func body(content: Content) -> some View {
        let message: String? = if isEnabled && revealed {
            SessionConnectionNotice(
                state: session.connectionState,
                showsCachedSessions: listModel.isOffline && listModel.hasLoaded,
                lastRefreshedAt: listModel.lastRefreshedAt,
                showsTransientStatus: false
            ).transientMessage(revealed: true)
        } else {
            nil
        }
        content.modifier(ConnectionSubtitle(message: message))
    }
}

private struct HomeFilterToolbarContent: ToolbarContent {
    let model: SessionListModel
    let placement: ToolbarItemPlacement

    var body: some ToolbarContent {
        if model.showsFilterMenu {
            ToolbarItem(placement: placement) {
                SessionFilterMenu(model: model)
            }
        }
    }
}

/// iOS 26 navigation subtitle. Always applied (empty when connected) so the
/// session list keeps one identity as the connection state changes.
private struct ConnectionSubtitle: ViewModifier {
    let message: String?

    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.navigationSubtitle(Text(verbatim: message ?? ""))
        } else {
            content
        }
    }
}

/// 44pt touch slots; Mac toolbar buttons use the system's pointer sizing.
private struct TouchTarget: ViewModifier {
    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        content
        #else
        content.frame(minWidth: 44, minHeight: 44)
        #endif
    }
}
