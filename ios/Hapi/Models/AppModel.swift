import Foundation
import HapiClient
import HapiProtocol
import Observation
import SwiftUI
import UserNotifications

/// A pairing that awaits user confirmation — from a deep link. Drives the
/// confirm sheet.
struct PendingPairing: Identifiable {
    let id = UUID()
    /// Hub URL as carried by the link (normalized during `pair`).
    let hubUrl: String
    let accessToken: String
}

/// Root application state: which hubs are paired, which one is active, and
/// the live ``HubSession`` for it. Owns the `HubRegistry` + credential store
/// and funnels every state transition (pair, switch, sign out, deep link,
/// scene phase, terminal auth failure) through one place.
@Observable @MainActor
final class AppModel {
    enum AuthState: Equatable {
        case unpaired
        case paired(activeHub: String)
    }

    /// Derived from registry + credentials; every mutation goes through the
    /// methods below so it can never drift.
    private(set) var state: AuthState = .unpaired
    /// Live session for the active hub (`nil` while unpaired).
    private(set) var session: HubSession?
    /// Paired hub origins, in pairing order (mirrors the registry, but
    /// observable so menus update).
    private(set) var hubs: [String] = []

    /// Pairing waiting for confirmation (sheet presentation).
    var pendingPairing: PendingPairing?
    /// Presents the add-hub flow from the home screen. Lives here (not view
    /// state) so a successful pair or an incoming deep link can close it.
    var showAddHub = false
    /// Origin of a hub that terminally rejected its credentials — shown as a
    /// "pair again" banner until dismissed or re-paired.
    var authFailureNotice: String?
    /// Transient informational message (alert), e.g. deep link for an
    /// already-paired hub.
    var infoNotice: String?
    /// Session targeted by a notification tap (Android
    /// `pendingOpenSessionId`): the home screen consumes it into its
    /// navigation path against the active hub (switched to the owner first,
    /// see ``openNotificationTarget(sessionId:hubUrl:)``).
    var pendingOpenSessionId: String?
    /// Specific pending request carried by the same notification tap
    /// (`requestId`); nil for a plain ready/tap-to-open push, where the chat
    /// opens at the first live request when the session has one.
    var pendingOpenRequestId: String?
    /// Incremented by `hapicompanion://sessions`; HomeView pops to the list.
    private(set) var sessionListRequest = 0

    // `let` storage is inert under @Observable (no annotation needed).
    let registry: HubRegistry
    let liveActivityPrefs: LiveActivityPrefs
    let appBadgePrefs: AppBadgePrefs
    let liveActivity: any LiveActivityControlling
    let widgetSnapshots: any WidgetSnapshotControlling
    private let credentialStore: any CredentialStoring
    private let performer: any HTTPPerforming
    private let pairingService: HubPairingService
    @ObservationIgnored private var isForeground = false
    @ObservationIgnored private var activationTask: Task<Void, Never>?
    @ObservationIgnored private var activationToken = UUID()

    init(
        registry: HubRegistry = HubRegistry(),
        credentialStore: any CredentialStoring = KeychainCredentialStore(),
        performer: any HTTPPerforming = URLSessionHTTPPerformer.shared
    ) {
        self.registry = registry
        self.credentialStore = credentialStore
        self.performer = performer
        self.pairingService = HubPairingService(
            registry: registry,
            credentialStore: credentialStore,
            performer: performer
        )
        let liveActivityPrefs = LiveActivityPrefs()
        self.liveActivityPrefs = liveActivityPrefs
        self.appBadgePrefs = AppBadgePrefs()
        self.liveActivity = LiveActivityControllerFactory.make(prefs: liveActivityPrefs)
        self.widgetSnapshots = WidgetSnapshotControllerFactory.make()
        WidgetRefreshBridge.shared.install { [weak self] in
            guard let self else { return false }
            return await self.refreshForWidget()
        }
        restore()
        // Push wiring (P3): the coordinator is a process singleton (UIKit
        // delegates outlive any model); it pulls navigation + suppression
        // state through these seams instead of holding the model.
        PushCoordinator.shared.configure(PushCoordinator.Environment(
            registry: registry,
            credentialStore: credentialStore,
            performer: performer,
            openChatSessionId: { [weak self] in self?.session?.openChatSessionId },
            activeHubKnowsSession: { [weak self] sessionId in
                self?.session?.sessionStore.sessions.contains { $0.id == sessionId } ?? false
            },
            openSession: { [weak self] sessionId, hubUrl, requestId in
                self?.openNotificationTarget(
                    sessionId: sessionId,
                    hubUrl: hubUrl,
                    requestId: requestId
                )
            }
        ))
    }

    // MARK: - Cold-start restore

    /// Activates the stored selection — or the first registered hub that
    /// still has credentials (a registry entry whose Keychain record is gone
    /// is skipped rather than presented as paired-but-dead).
    private func restore() {
        hubs = registry.hubs
        let candidates = [registry.activeHub].compactMap { $0 } + hubs
        for hub in candidates where hasCredentials(for: hub) {
            registry.setActiveHub(hub)
            activate(hub: hub)
            return
        }
        widgetSnapshots.clear()
        state = .unpaired
        updateAppBadge()
    }

    // MARK: - Pairing

    /// Full pairing sequence (normalize → `/health` → `/api/auth` → persist,
    /// see ``HubPairingService``); on success the hub becomes active with a
    /// live session. Throws ``PairingFailure`` for the confirm sheet's error
    /// states.
    @discardableResult
    func pair(hubUrl: String, accessToken: String) async throws -> PairedHub {
        let paired = try await pairingService.pair(rawHubUrl: hubUrl, accessToken: accessToken)
        didPair(paired)
        return paired
    }

    /// Sign-in with a native passkey in one system sheet (self-issued
    /// challenge → hub from the passkey, or the given `hubUrl` → health →
    /// verify); the hub is then authenticated by its passkey session. Throws
    /// ``PairingFailure``, or `PasskeyError.canceled` when the user dismissed
    /// the sheet.
    @discardableResult
    func signInWithPasskey(hubUrl: String? = nil) async throws -> PairedHub {
        let paired = try await pairingService.signInWithPasskey(
            rawHubUrl: hubUrl,
            authenticator: PlatformPasskeyAuthenticator()
        )
        didPair(paired)
        return paired
    }

    private func didPair(_ paired: PairedHub) {
        authFailureNotice = nil
        // Close whichever pairing surface was up; the state flip below swaps
        // the root to the home screen.
        pendingPairing = nil
        showAddHub = false
        activate(hub: paired.hubUrl)
        // Android timing: the notification-permission prompt fires only once
        // a hub is actually paired — then this hub registers for push.
        PushCoordinator.shared.hubPaired(paired.hubUrl)
    }

    /// Selects another paired hub, rebuilding the session for it.
    func switchHub(to hub: String) {
        guard registry.setActiveHub(hub) else { return }
        if case .paired(let current) = state, current == hub, session != nil {
            return
        }
        activate(hub: hub)
    }

    /// Unpairs a hub: credentials deleted, registry entry dropped. When it
    /// was the active hub, the next registered hub takes over (or the app
    /// falls back to the pairing flow).
    func signOut(hub: String) {
        let wasActive = state == .paired(activeHub: hub)
        if wasActive {
            // End + unregister while the old hub's API still works.
            liveActivity.detach()
            widgetSnapshots.clear()
            session?.shutdown()
            session = nil
            updateAppBadge()
        }
        // Best-effort push unregister, ordered before the credential wipe
        // below (the coordinator snapshots the record synchronously, so the
        // detached DELETE cannot lose the race).
        PushCoordinator.shared.hubWillSignOut(hub)
        let nextActive = pairingService.unpair(hubUrl: hub)
        hubs = registry.hubs
        guard wasActive else { return }
        if let nextActive {
            activate(hub: nextActive)
        } else {
            state = .unpaired
        }
    }

    /// Notification tap: a located owning hub becomes active first, so the
    /// new home screen consumes the target (`HomeView` is keyed by hub).
    func openNotificationTarget(
        sessionId: String,
        hubUrl: String?,
        requestId: String? = nil
    ) {
        if let hubUrl, registry.hubs.contains(hubUrl), hasCredentials(for: hubUrl) {
            switchHub(to: hubUrl)
        }
        pendingOpenRequestId = requestId
        pendingOpenSessionId = sessionId
    }

    // MARK: - Deep links (hapicompanion://bind)

    /// Routes a parsed bind link: already-paired hubs just switch (with a
    /// notice), everything else goes through the confirm sheet — which covers
    /// both the initial pairing and the add-another-hub case.
    /// Returns `false` when the link's hub URL is unusable.
    @discardableResult
    func handleBindLink(_ link: BindLink) -> Bool {
        guard let normalized = HubURLNormalization.normalize(link.hubUrl) else {
            return false
        }
        if registry.hubs.contains(normalized), hasCredentials(for: normalized) {
            // Re-pairing with a *rotated* token still requires an explicit
            // sign-out first; silently replacing stored credentials from any
            // scanned link would be an easy way to hijack a pairing.
            switchHub(to: normalized)
            infoNotice = String(
                format: String(localized: "Already paired with %@ — switched to it."),
                HubDisplay.host(normalized)
            )
            return true
        }
        // The confirm sheet is presented from the root; make room for it.
        showAddHub = false
        pendingPairing = PendingPairing(
            hubUrl: link.hubUrl,
            accessToken: link.accessToken
        )
        return true
    }

    /// Live Activity tap-through (`hapicompanion://sessions/<id>[?hub=]`).
    /// Reuses the notification-tap route: switch to the owning hub only when
    /// it is paired, then let the home screen consume `pendingOpenSessionId`.
    @discardableResult
    func handleSessionLink(_ link: SessionLink) -> Bool {
        let hub = link.hubUrl.flatMap { HubURLNormalization.normalize($0) }
        openNotificationTarget(sessionId: link.sessionId, hubUrl: hub)
        return true
    }

    /// Blank-area home-widget tap: return to the session list for the active
    /// hub instead of opening whichever session happened to be first.
    func openSessionList() {
        pendingOpenSessionId = nil
        pendingOpenRequestId = nil
        sessionListRequest += 1
    }

    // MARK: - App lifecycle

    /// Forwarded from the scene: foreground starts/resumes the active
    /// session's SSE, background suspends it.
    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            isForeground = true
            session?.enterForeground()
            liveActivity.appDidBecomeActive()
            if let session {
                widgetSnapshots.update(session.sessionStore.sessions, unreadSessionIds: Self.unreadSessionIds(for: session), hubUrl: session.hubUrl)
                widgetSnapshots.flush()
                widgetSnapshots.reloadNow()
            } else {
                widgetSnapshots.clear()
            }
            updateAppBadge()
            // Re-registers every hub when the APNs token arrives — the
            // cheap-upsert healing pass (Android registrar `start()`).
            PushCoordinator.shared.appDidBecomeActive(isPaired: state != .unpaired)
        case .background:
            isForeground = false
            liveActivity.appDidBackground()
            widgetSnapshots.flush()
            session?.enterBackground()
        case .inactive:
            break // transitional; no connection changes
        @unknown default:
            break
        }
    }

    /// Settings toggle. The coordinator owns ending/starting activities so
    /// the pref and the live activities never disagree.
    func setLiveActivitiesEnabled(_ enabled: Bool) {
        liveActivity.setEnabled(enabled)
    }

    /// Settings toggle; turning it off clears the icon immediately.
    func setAppIconBadgeEnabled(_ enabled: Bool) {
        appBadgePrefs.setEnabled(enabled)
        updateAppBadge()
    }

    /// Unread sessions across the active hub, matching the widget's read
    /// watermark. Other paired hubs are dormant until switched to, so their
    /// unread rows are not in memory here.
    private func updateAppBadge() {
        let count: Int
        if appBadgePrefs.enabled, let session {
            count = Self.unreadSessionIds(for: session).count
        } else {
            count = 0
        }
        UNUserNotificationCenter.current().setBadgeCount(count) { _ in }
    }

    /// Background/silent-push refresh for the Home Screen widget. Fetches the
    /// active hub's list, rewrites the App Group snapshot, and waits for the
    /// write before the background task completes.
    @MainActor
    func refreshForWidget() async -> Bool {
        // A silent push can cold-launch the app before AppModel finishes
        // restoring the active hub. Wait briefly instead of wiping the last
        // good snapshot.
        for _ in 0..<10 where session == nil {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard let session else {
            return false
        }
        do {
            try await session.sessionStore.refresh()
            widgetSnapshots.update(session.sessionStore.sessions, unreadSessionIds: Self.unreadSessionIds(for: session), hubUrl: session.hubUrl)
            updateAppBadge()
            await widgetSnapshots.flushAndWait()
            return true
        } catch {
            // The cached snapshot is still better than an empty widget; the
            // next app/silent wake retries.
            widgetSnapshots.update(session.sessionStore.sessions, unreadSessionIds: Self.unreadSessionIds(for: session), hubUrl: session.hubUrl)
            updateAppBadge()
            await widgetSnapshots.flushAndWait()
            return false
        }
    }

    // MARK: - Internals

    /// Builds (and starts, when foregrounded) the session for `hub`,
    /// replacing any previous one.
    private func activate(hub: String) {
        if let current = session, current.hubUrl != hub {
            // End the old hub's activities and unregister their tokens while
            // its API is still live; the new hub gets a fresh registration.
            liveActivity.detach()
        }
        let previousStore = session?.lastSeenStore
        session?.shutdown()
        session = nil
        updateAppBadge()
        let token = UUID()
        activationToken = token
        if previousStore?.isPersisting == true || activationTask != nil {
            let previousActivation = activationTask
            activationTask = Task { [weak self] in
                await previousActivation?.value
                await previousStore?.flushPersistence()
                guard let self, self.activationToken == token else { return }
                self.activationTask = nil
                guard self.registry.activeHub == hub else { return }
                self.buildSession(hub: hub)
            }
            return
        }
        buildSession(hub: hub)
    }

    private static func unreadSessionIds(for session: HubSession) -> Set<String> {
        let state = session.lastSeenStore.state
        let followedTails = session.lastSeenStore.followedTails
        return Set(session.sessionStore.sessions.compactMap { summary in
            LastSeenStore.isUnread(summary, state: state, followedTails: followedTails)
                ? summary.id
                : nil
        })
    }

    private func buildSession(hub: String) {
        guard let newSession = HubSession(
            hubUrl: hub,
            credentialStore: credentialStore,
            performer: performer
        ) else {
            // Unreachable for registry-normalized origins; fail closed.
            widgetSnapshots.clear()
            state = .unpaired
            updateAppBadge()
            return
        }
        newSession.onTerminalAuthFailure = { [weak self] in
            self?.handleTerminalAuthFailure(for: hub)
        }
        newSession.lastSeenStore.onChange = { [weak self, weak newSession] in
            guard let self, let newSession, self.session === newSession else { return }
            self.widgetSnapshots.update(
                newSession.sessionStore.sessions,
                unreadSessionIds: Self.unreadSessionIds(for: newSession),
                hubUrl: newSession.hubUrl
            )
            self.updateAppBadge()
        }
        newSession.sessionStore.onSessionsChanged = { [weak self, weak newSession] sessions in
            // A refresh that lands after a hub switch must not repopulate the
            // new hub's coordinator with the old hub's sessions.
            guard let self, let newSession, self.session === newSession else { return }
            self.liveActivity.sessionsChanged(sessions)
            self.widgetSnapshots.update(sessions, unreadSessionIds: Self.unreadSessionIds(for: newSession), hubUrl: newSession.hubUrl)
            self.updateAppBadge()
        }
        session = newSession
        state = .paired(activeHub: hub)
        hubs = registry.hubs
        liveActivity.attach(to: newSession)
        widgetSnapshots.update(newSession.sessionStore.sessions, unreadSessionIds: Self.unreadSessionIds(for: newSession), hubUrl: newSession.hubUrl)
        updateAppBadge()
        if isForeground {
            newSession.enterForeground()
        }
    }

    /// The hub rejected the stored access token (`POST /api/auth` → 401):
    /// per the auth contract that is terminal — the token was rotated or
    /// revoked, so the dead credentials are removed and the UI drops to
    /// pairing (or the next hub) with a banner.
    private func handleTerminalAuthFailure(for hub: String) {
        liveActivity.detach()
        widgetSnapshots.clear()
        session = nil // the session shut itself down before calling back
        updateAppBadge()
        authFailureNotice = hub
        // No JWT left to authenticate a push unregister; just drop the hub
        // from the status row (the hub prunes dead tokens itself).
        PushCoordinator.shared.hubRemoved(hub)
        let nextActive = pairingService.unpair(hubUrl: hub)
        hubs = registry.hubs
        if let nextActive {
            activate(hub: nextActive)
        } else {
            state = .unpaired
        }
    }

    private func hasCredentials(for hub: String) -> Bool {
        (try? credentialStore.credentials(forHub: hub)) != nil
    }
}

/// Presentation helpers shared by the pairing and home screens.
enum HubDisplay {
    /// `https://hub.example.com:8005` → `hub.example.com:8005` (the scheme is
    /// noise in tight UI; the full origin stays available for detail rows).
    static func host(_ origin: String) -> String {
        guard let components = URLComponents(string: origin), let host = components.host else {
            return origin
        }
        if let port = components.port {
            return "\(host):\(port)"
        }
        return host
    }

    /// `tok_9f8abc123:default` → `tok_…ault`; never reveals more than the
    /// edges, and short tokens mask entirely.
    static func maskedToken(_ token: String) -> String {
        guard token.count > 10 else {
            return String(repeating: "•", count: max(4, token.count))
        }
        return "\(token.prefix(4))…\(token.suffix(4))"
    }
}
