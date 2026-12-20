import HapiClient
import HapiProtocol
import HapiUI
import SwiftUI
import UIKit
import UserNotifications

/// Settings-home state (A-M4e): the owner gate for the usage/storage entries
/// and the About hub probe. Appearance/language live in their prefs stores;
/// this model only carries what needs async loading. Android reference:
/// `feature/settings/SettingsViewModel.kt`.
@MainActor @Observable
final class SettingsModel {
    enum HubInfoState {
        case loading
        case loaded(HubHealthResponse)
        case failed(String?)
    }

    /// True when the active hub's JWT namespace is `OwnerGate.ownerNamespace`.
    /// Starts false (fail closed) until the gate resolves.
    private(set) var isOwner = false
    private(set) var cursorRetry: Bool?
    /// Nil until loaded, and on hubs that do not advertise the setting.
    private(set) var followUpDefault: MessageDeliveryMode?
    private(set) var cursorRetryPending = false
    private(set) var cursorRetryError: String?
    private(set) var hubInfo: HubInfoState = .loading

    var hubUrl: String { session.hubUrl }

    private let session: HubSession
    private var registry: HubRegistry?
    private var started = false

    init(session: HubSession) {
        self.session = session
    }

    func start(registry: HubRegistry? = nil) {
        if let registry { self.registry = registry }
        guard !started else { return }
        started = true
        Task { await self.loadOwnerGate() }
        Task { await self.loadHubInfo() }
    }

    func retryHubInfo() {
        hubInfo = .loading
        Task { await self.loadHubInfo() }
    }

    /// Reads the current JWT (loading the persisted one, refreshing when
    /// stale) and peeks its `ns` claim — the Android `currentJwt()` +
    /// `isOwnerNamespace` shape. Any failure leaves the gate closed.
    private func loadOwnerGate() async {
        let jwt = try? await session.authManager.validToken()
        isOwner = OwnerGate.isOwnerNamespace(jwt: jwt)
        if isOwner { await updateCursorRetry() }
    }

    func updateCursorRetry(_ enabled: Bool? = nil, followUp: MessageDeliveryMode? = nil) async {
        guard isOwner, !cursorRetryPending else { return }
        if let enabled, cursorRetry == nil || cursorRetry == enabled { return }
        if let followUp, followUpDefault == nil || followUpDefault == followUp { return }
        cursorRetryPending = true
        defer { cursorRetryPending = false }
        do {
            let settings: HubSettingsResponse
            if let enabled { settings = try await session.api.setCursorAutoRetry(enabled) }
            else if let followUp { settings = try await session.api.setFollowUpDefault(followUp) }
            else { settings = try await session.api.hubSettings() }
            cursorRetry = settings.autoBridgeTransientModelErrors
            followUpDefault = settings.followUpDefault
            cursorRetryError = nil
        } catch is CancellationError {
            return
        } catch {
            cursorRetry = nil
            followUpDefault = nil
            let status = (error as? APIError)?.status
            if status == 403 || status == 404 { cursorRetryError = nil }
            else {
                if enabled != nil || followUp != nil, let settings = try? await session.api.hubSettings() {
                    cursorRetry = settings.autoBridgeTransientModelErrors
                    followUpDefault = settings.followUpDefault
                }
                cursorRetryError = error.localizedDescription
            }
        }
    }

    private func loadHubInfo() async {
        do {
            let health = try await session.api.health()
            if let hubId = health.hubId {
                registry?.setHubId(hubId, for: session.hubUrl)
            }
            hubInfo = .loaded(health)
        } catch is CancellationError {
            // View dismissed mid-flight; nothing to show.
        } catch {
            hubInfo = .failed(error.localizedDescription)
        }
    }
}

/// Settings home (A-M4e), presented as a sheet off the home toolbar: Hubs
/// (switch / add / sign out), Machines (health / runner restart), Appearance
/// (theme mode), Language (persist-only until M5), the owner-only
/// Usage/Storage entries, and About (app/protocol versions + hub health).
struct SettingsView: View {
    @State private var model: SettingsModel
    @State private var languagePrefs: LanguagePrefs
    @AppStorage(ReadingPrefs.autoExpandReasoningKey) private var autoExpandReasoning = false
    @State private var confirmSignOut = false
    @State private var copiedDiagnostics = false
    @Environment(AppModel.self) private var appModel
    @Environment(ThemePrefs.self) private var themePrefs
    @Environment(DisplayPrefs.self) private var displayPrefs
    @Environment(\.hapiTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private let session: HubSession
    private let onOpenSession: ((String) -> Void)?

    init(session: HubSession, onOpenSession: ((String) -> Void)? = nil) {
        _model = State(initialValue: SettingsModel(session: session))
        _languagePrefs = State(initialValue: LanguagePrefs())
        self.session = session
        self.onOpenSession = onOpenSession
    }

    var body: some View {
        NavigationStack {
            List {
                hubsSection
                machinesSection
                appearanceSection
                languageSection
                notificationsSection
                if model.isOwner {
                    followUpSection
                    cursorRetrySection
                    insightsSection
                }
                aboutSection
                signOutSection
            }
            .scrollContentBackground(theme.hasCustomSkin ? .hidden : .automatic)
            .background {
                HapiCanvasBackground()
                    .opacity(theme.hasCustomSkin ? 1 : 0)
                    .ignoresSafeArea()
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
            .task {
                model.start(registry: appModel.registry)
                PushCoordinator.shared.refreshStatus()
            }
        }
        // The sheet is its own presentation; re-apply the explicit override
        // so it does not fall back to the system scheme.
        .preferredColorScheme(themePrefs.mode.preferredColorScheme(for: themePrefs.skin))
    }

    // MARK: - Sections

    /// Every action here except Passkeys leaves Settings: switching or signing
    /// out replaces the home screen (it is keyed by hub), and pairing opens
    /// from home. Passkeys manages the active hub's passkeys in place.
    private var hubsSection: some View {
        Section("Hubs") {
            ForEach(appModel.hubs, id: \.self) { hub in
                let isActive = hub == session.hubUrl
                Button {
                    guard !isActive else { return }
                    dismiss()
                    appModel.switchHub(to: hub)
                } label: {
                    HStack {
                        Text(HubDisplay.host(hub))
                            .foregroundStyle(Color.primary)
                        Spacer()
                        if isActive {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                        }
                    }
                }
                .accessibilityAddTraits(isActive ? .isSelected : [])
            }
            NavigationLink {
                PasskeysView(session: session)
            } label: {
                detailRow(title: "Passkeys", detail: "Sign in to this hub without the access token")
            }
            .accessibilityIdentifier("settings.passkeys")
            Button("Add Hub…") {
                // Pairing opens from home, where an incoming bind link can
                // close it to make room for the root confirm sheet.
                dismiss()
                appModel.showAddHub = true
            }
        }
    }

    private var machinesSection: some View {
        Section {
            NavigationLink {
                MachinesView(session: session)
            } label: {
                detailRow(
                    title: "Machines & runners",
                    detail: "Health, version and runner restart"
                )
            }
            .accessibilityIdentifier("settings.machines")
        }
    }

    private var signOutSection: some View {
        Section {
            Button("Sign Out…", role: .destructive) {
                confirmSignOut = true
            }
            .confirmationDialog(
                "Sign out of \(HubDisplay.host(session.hubUrl))?",
                isPresented: $confirmSignOut,
                titleVisibility: .visible
            ) {
                Button("Sign Out", role: .destructive) {
                    dismiss()
                    appModel.signOut(hub: session.hubUrl)
                }
            } message: {
                Text("Removes the stored access token for this hub. Pair again to reconnect.")
            }
        }
    }

    /// Hidden on hubs that do not advertise the setting; load and write
    /// errors surface in `cursorRetrySection`, which shares the request.
    @ViewBuilder private var followUpSection: some View {
        if let mode = model.followUpDefault {
            Section {
                Picker("Follow-up default", selection: Binding(
                    get: { mode },
                    set: { value in Task { await model.updateCursorRetry(followUp: value) } }
                )) {
                    Text("Steer").tag(MessageDeliveryMode.steer)
                    Text("Queue").tag(MessageDeliveryMode.queue)
                }
                .disabled(model.cursorRetryPending)
            }
        }
    }

    @ViewBuilder private var cursorRetrySection: some View {
        if let enabled = model.cursorRetry {
            Section {
                Toggle("Automatically retry transient model errors once", isOn: Binding(
                    get: { enabled },
                    set: { value in Task { await model.updateCursorRetry(value) } }
                ))
                .disabled(model.cursorRetryPending)
            } header: { Text(verbatim: "Cursor") }
              footer: {
                  if let error = model.cursorRetryError { Text(error) }
              }
        } else if let error = model.cursorRetryError {
            Section {
                Text(error).foregroundStyle(.secondary)
                Button("Retry") { Task { await model.updateCursorRetry() } }.disabled(model.cursorRetryPending)
            } header: { Text("Automatically retry transient model errors once") }
        }
    }

    private var appearanceSection: some View {
        Section {
            NavigationLink {
                SkinGalleryView()
            } label: {
                skinSummaryRow
            }
            Picker("Theme", selection: themeBinding) {
                ForEach(ThemeMode.allCases, id: \.self) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            Picker("List text size", selection: listFontScaleBinding) {
                ForEach(DisplayPrefs.listFontScales, id: \.self) { scale in
                    Text(verbatim: "\(Int((scale * 100).rounded()))%").tag(scale)
                }
            }
            Picker("Code & terminal text size", selection: codeFontSizeBinding) {
                ForEach(DisplayPrefs.codeFontSizes, id: \.self) { size in
                    Text(verbatim: "\(Int(size)) pt").tag(size)
                }
            }
            Toggle("Auto-expand reasoning", isOn: $autoExpandReasoning)
        } header: {
            Text("Appearance")
        } footer: {
            Text("List size affects the session list only; code size affects CLI output, code blocks and diffs.")
        }
    }

    private var skinSummaryRow: some View {
        let activeTheme = themePrefs.mode.hapiTheme(
            systemColorScheme: colorScheme,
            skin: themePrefs.skin
        )
        return HStack(spacing: 10) {
            HStack(spacing: -4) {
                Circle()
                    .fill(activeTheme.background)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(Color.secondary.opacity(0.28), lineWidth: 0.75))
                Circle()
                    .fill(activeTheme.accent)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.75))
                Circle()
                    .fill(activeTheme.accentSecondary)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.75))
            }
            Text("Skin")
            Spacer(minLength: 8)
            Text(themePrefs.skin.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    private var listFontScaleBinding: Binding<Double> {
        Binding(
            get: { displayPrefs.listFontScale },
            set: { displayPrefs.setListFontScale($0) }
        )
    }

    private var codeFontSizeBinding: Binding<Double> {
        Binding(
            get: { displayPrefs.codeFontSize },
            set: { displayPrefs.setCodeFontSize($0) }
        )
    }

    private var themeBinding: Binding<ThemeMode> {
        Binding(
            get: { themePrefs.mode },
            set: {
                HapiHaptics.selection()
                themePrefs.setMode($0)
            }
        )
    }

    private var languageSection: some View {
        Section {
            Picker("App language", selection: languageBinding) {
                ForEach(AppLanguage.allCases, id: \.self) { language in
                    Text(Self.pickerLabel(for: language)).tag(language)
                }
            }
        } header: {
            Text("Language")
        } footer: {
            Text("Applies after the app is relaunched.")
        }
    }

    /// Explicit languages show their native names (package data); the
    /// follow-system row is UI copy localized here (the package stays
    /// language-free).
    private static func pickerLabel(for language: AppLanguage) -> String {
        language == .system ? String(localized: "Follow system") : language.displayName
    }

    /// SwiftUI has no supported in-place locale swap without replumbing every
    /// scene, so an explicit pick writes the standard `AppleLanguages`
    /// override (applied by the OS on next launch) and "Follow system"
    /// removes it — the footer says a relaunch is needed.
    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { languagePrefs.language },
            set: { language in
                languagePrefs.setLanguage(language)
                switch language {
                case .system:
                    UserDefaults.standard.removeObject(forKey: "AppleLanguages")
                case .english:
                    UserDefaults.standard.set(["en"], forKey: "AppleLanguages")
                case .simplifiedChinese:
                    UserDefaults.standard.set(["zh-Hans"], forKey: "AppleLanguages")
                case .russian:
                    UserDefaults.standard.set(["ru"], forKey: "AppleLanguages")
                }
            }
        )
    }

    /// Push status (P3): permission state, how many paired hubs currently
    /// hold this install's device registration, and a manual re-register
    /// escape hatch (iOS has no background retry queue — the next app start
    /// or token rotation heals registrations too).
    private var notificationsSection: some View {
        let push = PushCoordinator.shared
        return Section {
            LabeledContent("Push notifications", value: permissionLabel(push.authorizationStatus))
            if push.authorizationStatus == .denied {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Text("Enable in system settings…")
                        .font(.callout)
                }
            } else {
                LabeledContent(
                    "Registered hubs",
                    value: "\(push.registeredHubs.count) / \(push.pairedHubs.count)"
                )
                Toggle("Permission requests", isOn: pushPrefBinding(\.permissionRequest))
                Toggle("Input requests", isOn: pushPrefBinding(\.inputRequest))
                Toggle("Ready for input", isOn: pushPrefBinding(\.ready))
                Toggle("Model errors", isOn: pushPrefBinding(\.modelError))
                Button("Re-register push") {
                    PushCoordinator.shared.reregisterAll()
                }
            }
            Toggle(
                "Live Activities",
                isOn: Binding(
                    get: { appModel.liveActivityPrefs.enabled },
                    set: { appModel.setLiveActivitiesEnabled($0) }
                )
            )
            Toggle(
                "App icon badge",
                isOn: Binding(
                    get: { appModel.appBadgePrefs.enabled },
                    set: { appModel.setAppIconBadgeEnabled($0) }
                )
            )
        } header: {
            Text("Notifications")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let problem = push.lastRegistrationProblem {
                    Text(problem)
                } else {
                    Text("Pushes are end-to-end encrypted; only this device can read them.")
                }
                Text("Live Activities show running sessions on the Lock Screen; their content is end-to-end encrypted too.")
                Text("The app icon badge shows the number of unread sessions on the active hub.")
            }
        }
    }

    private func pushPrefBinding(
        _ keyPath: WritableKeyPath<PushNotificationPreferences, Bool>
    ) -> Binding<Bool> {
        Binding(
            get: { PushCoordinator.shared.preferences[keyPath: keyPath] },
            set: { newValue in
                var updated = PushCoordinator.shared.preferences
                updated[keyPath: keyPath] = newValue
                PushCoordinator.shared.updatePreferences(updated)
            }
        )
    }

    private func permissionLabel(_ status: UNAuthorizationStatus) -> String {
        switch status {
        case .authorized, .provisional, .ephemeral:
            String(localized: "Enabled")
        case .denied:
            String(localized: "Denied")
        default:
            String(localized: "Not requested")
        }
    }

    /// Owner-only dashboards — hidden unless the JWT namespace is `default`
    /// (the endpoints 403 for everyone else anyway; this just avoids
    /// dead-end rows).
    private var insightsSection: some View {
        Section("Insights") {
            NavigationLink {
                UsageView(session: session, onOpenSession: onOpenSession)
            } label: {
                detailRow(title: "Usage", detail: "Token usage across agents and models")
            }
            NavigationLink {
                StorageView(api: session.api)
            } label: {
                detailRow(title: "Storage", detail: "Hub database size on disk")
            }
        }
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("App version", value: appVersion)
            LabeledContent("Protocol version", value: String(ProtocolVersion.supported))
            hubRow
            Button {
                let report = DiagnosticsCoordinator.shared.buildReport(
                    appModel: appModel,
                    hubInfo: model.hubInfo
                )
                UIPasteboard.general.string = report
                copiedDiagnostics = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.5))
                    copiedDiagnostics = false
                }
            } label: {
                HStack {
                    Text(copiedDiagnostics ? "Diagnostics copied" : "Copy diagnostics")
                    Spacer()
                    Image(systemName: copiedDiagnostics ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(copiedDiagnostics ? Color.green : Color.secondary)
                }
            }
            .accessibilityIdentifier("settings-copy-diagnostics")
            PrivacyPolicyLink()
        }
    }

    private var hubRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("Hub", value: HubDisplay.host(model.hubUrl))
            Text(model.hubUrl)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            switch model.hubInfo {
            case .loading:
                Text("Checking hub…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .loaded(let health):
                Text("Status: \(health.status) · protocol v\(health.protocolVersion, specifier: "%lld")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .failed:
                Button {
                    model.retryHubInfo()
                } label: {
                    Text("Hub unreachable — tap to retry.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func detailRow(title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        return short ?? "—"
    }
}

// MARK: - Shared dashboard states

/// Shared owner-gate/error body for both dashboards (usage + storage).
/// 403 means the hub rejected a non-owner namespace — explain, don't retry.
struct DashboardErrorView: View {
    @Environment(\.hapiTheme) private var theme
    let isForbidden: Bool
    let message: String?
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(isForbidden
                ? String(localized: "This dashboard is only available to the hub owner (default namespace).")
                : String(localized: "Could not load this dashboard."))
                .font(.subheadline)
            if !isForbidden, let message, !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !isForbidden {
                Button("Retry", action: onRetry)
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            theme.hasCustomSkin
                ? AnyShapeStyle(theme.surface.opacity(theme.isDark ? 0.84 : 0.90))
                : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }
}

/// Rounded card container shared by the dashboard screens.
struct DashboardCard<Content: View>: View {
    @Environment(\.hapiTheme) private var theme
    let title: LocalizedStringKey?
    let content: Content

    init(title: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            theme.hasCustomSkin
                ? AnyShapeStyle(theme.surface.opacity(theme.isDark ? 0.84 : 0.90))
                : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }
}

// MARK: - Dedicated Skin Gallery (Sticky Live Preview + Category Filters)

struct SkinGalleryView: View {
    @Environment(ThemePrefs.self) private var themePrefs
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.hapiTheme) private var theme
    @State private var selectedCategory: ThemeSkin.Category = .all

    private var filteredSkins: [ThemeSkin] {
        switch selectedCategory {
        case .all: return ThemeSkin.allCases
        case .game: return ThemeSkin.allCases.filter { $0.category == .game }
        case .nature: return ThemeSkin.allCases.filter { $0.category == .nature }
        case .eyeCare: return ThemeSkin.allCases.filter { $0.category == .eyeCare }
        }
    }

    private var skinRows: [[ThemeSkin]] {
        let items = filteredSkins
        return stride(from: 0, to: items.count, by: 2).map { start in
            Array(items[start..<min(start + 2, items.count)])
        }
    }

    private var themeModeBinding: Binding<ThemeMode> {
        Binding(
            get: { themePrefs.mode },
            set: { themePrefs.setMode($0) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            stickyHeader
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(Array(skinRows.enumerated()), id: \.offset) { _, rowSkins in
                        HStack(spacing: 10) {
                            ForEach(rowSkins, id: \.self) { skin in
                                skinOptionCard(skin)
                            }
                            if rowSkins.count == 1 {
                                Color.clear.frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
        }
        .background {
            HapiCanvasBackground()
                .opacity(theme.hasCustomSkin ? 1 : 0)
                .ignoresSafeArea()
        }
        .navigationTitle("Skin")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var stickyHeader: some View {
        let previewTheme = themePrefs.mode.hapiTheme(
            systemColorScheme: colorScheme,
            skin: themePrefs.skin
        )
        return VStack(spacing: 10) {
            livePreviewCard(previewTheme)

            Picker("Theme", selection: themeModeBinding) {
                ForEach(ThemeMode.allCases, id: \.self) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 8) {
                ForEach(ThemeSkin.Category.allCases) { category in
                    let active = selectedCategory == category
                    Button {
                        selectedCategory = category
                    } label: {
                        Text(category.label)
                            .font(.caption.weight(active ? .semibold : .medium))
                            .foregroundStyle(active ? (theme.isDark && (theme.skin == .forestTales || theme.skin == .cyberMecha || theme.skin == .oceanDepths || theme.skin == .frostAurora || theme.skin == .royalObsidian || theme.skin == .eyeCarePaper || theme.skin == .eyeCareSage || theme.skin == .hollowAbyss || theme.skin == .vaultPhosphor) ? theme.background : Color.white) : theme.textSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                active
                                    ? AnyShapeStyle(theme.accent)
                                    : AnyShapeStyle(theme.surface.opacity(theme.hasCustomSkin ? 0.80 : 1.0)),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func livePreviewCard(_ previewTheme: HapiTheme) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: previewIcon(for: previewTheme.skin))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(previewTheme.accent)
                        .hapiAvatarFrame(size: 22, tint: previewTheme.popYellow)
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(verbatim: "M18 Game Demo")
                            .font(.system(.caption, design: previewTheme.hasCustomSkin ? .rounded : .default).weight(.semibold))
                            .foregroundStyle(previewTheme.textPrimary)
                            .lineLimit(1)
                        Text(verbatim: "Documents/game · 60fps locked")
                            .font(.caption2)
                            .foregroundStyle(previewTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    previewLiveBadge(for: previewTheme)
                }
                .padding(.leading, 12)
                .padding(.trailing, 10)
                .padding(.vertical, 7)
                .hapiGroupedRowChrome(
                    position: .top,
                    accentBarColor: previewTheme.popYellow,
                    isHighlighted: true,
                    dividerLeadingInset: 48
                )

                HStack(spacing: 10) {
                    Image(systemName: "terminal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(previewTheme.accent)
                        .hapiAvatarFrame(size: 22, tint: previewTheme.accent)
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(verbatim: "iOS Skin Gallery")
                            .font(.system(.caption, design: previewTheme.hasCustomSkin ? .rounded : .default).weight(.semibold))
                            .foregroundStyle(previewTheme.textPrimary)
                            .lineLimit(1)
                        Text(verbatim: "Projects/hapi · Ready")
                            .font(.caption2)
                            .foregroundStyle(previewTheme.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(verbatim: "3m")
                        .font(.caption2)
                        .foregroundStyle(previewTheme.textSecondary)
                }
                .padding(.leading, 12)
                .padding(.trailing, 10)
                .padding(.vertical, 7)
                .hapiGroupedRowChrome(
                    position: .bottom,
                    accentBarColor: previewTheme.accent,
                    isHighlighted: false,
                    dividerLeadingInset: 48
                )
            }

            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 5) {
                    Text(verbatim: "•")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(previewTheme.accent)
                    Text(verbatim: "Frameless clean reading")
                        .font(.caption2)
                        .foregroundStyle(previewTheme.textPrimary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(verbatim: "Build & deploy")
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .hapiUserBubbleChrome()
            }
        }
        .padding(11)
        .background {
            HapiCanvasBackground()
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(
            color: previewTheme.isDark ? Color.black.opacity(0.32) : Color.black.opacity(0.06),
            radius: 10,
            y: 3
        )
        .hapiTheme(previewTheme)
    }

    private func skinOptionCard(_ skin: ThemeSkin) -> some View {
        let selected = themePrefs.skin == skin
        let cardTheme = themePrefs.mode.hapiTheme(
            systemColorScheme: colorScheme,
            skin: skin
        )
        return Button {
            HapiHaptics.selection()
            themePrefs.setSkin(skin)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                // Mini palette strip showing real canvas background + accent pair
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(cardTheme.surface)
                        .frame(width: 18, height: 11)
                    Circle().fill(cardTheme.accent).frame(width: 10, height: 10)
                    Circle().fill(cardTheme.accentSecondary).frame(width: 10, height: 10)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(cardTheme.accent)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(
                    cardTheme.background,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )

                Text(skin.label)
                    .font(.system(.subheadline, design: skinFontDesign(for: skin)).weight(.semibold))
                    .foregroundStyle(theme.textPrimary)
                    .lineLimit(1)
                Text(skin.subtitle)
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
                    .lineLimit(2)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 92, maxHeight: 92, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.hasCustomSkin
                        ? theme.surface.opacity(selected ? 0.96 : (theme.isDark ? 0.78 : 0.86))
                        : Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? cardTheme.accent : Color.clear, lineWidth: 1.75)
            )
        }
        .buttonStyle(.plain)
    }

    private func skinFontDesign(for skin: ThemeSkin) -> Font.Design {
        switch skin {
        case .animePop, .cozyPixel, .forestTales: return .rounded
        default: return .default
        }
    }

    private func previewIcon(for skin: HapiTheme.Skin) -> String {
        switch skin {
        case .celestialRpg: return "sparkles"
        case .cozyPixel: return "shield.lefthalf.filled"
        case .retroPixel: return "gamecontroller.fill"
        case .cyberMecha: return "cpu.fill"
        case .sakuraShrine: return "camera.macro"
        case .forestTales: return "leaf.fill"
        case .oceanDepths: return "water.waves"
        case .sunsetArcade: return "sun.horizon.fill"
        case .frostAurora: return "snowflake"
        case .royalObsidian: return "crown.fill"
        case .eyeCarePaper: return "book.pages.fill"
        case .eyeCareSage: return "eye.fill"
        case .phantomCrimson: return "flame.fill"
        case .inkWuxia: return "mountain.2.fill"
        case .hollowAbyss: return "moon.stars.fill"
        case .candySwitch: return "heart.fill"
        case .synthwave: return "bolt.fill"
        case .vaultPhosphor: return "terminal.fill"
        case .animePop, .default: return "cube.transparent.fill"
        }
    }

    @ViewBuilder
    private func previewLiveBadge(for previewTheme: HapiTheme) -> some View {
        switch previewTheme.skin {
        case .default:
            Text(verbatim: "2m")
                .font(.caption2)
                .foregroundStyle(previewTheme.textSecondary)
        case .animePop:
            Text(verbatim: "LIVE")
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: 0x182238))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.popYellow, in: Capsule())
        case .celestialRpg:
            HStack(spacing: 3) {
                Circle().fill(previewTheme.success).frame(width: 5, height: 5)
                Text(verbatim: "LIVE")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .foregroundStyle(previewTheme.accent)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(previewTheme.accent.opacity(previewTheme.isDark ? 0.18 : 0.12), in: Capsule())
        case .cozyPixel:
            Text(verbatim: "◆ LIVE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accentSecondary, in: Capsule())
        case .retroPixel:
            Text(verbatim: "▸ LIVE")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accentSecondary, in: Capsule())
        case .cyberMecha:
            Text(verbatim: "LIVE")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(previewTheme.isDark ? Color(hex: 0x0B0E14) : Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .sakuraShrine:
            Text(verbatim: "✿ LIVE")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .forestTales:
            Text(verbatim: "✦ LIVE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(previewTheme.isDark ? Color(hex: 0x0C1712) : Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .oceanDepths:
            Text(verbatim: "≈ LIVE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(previewTheme.isDark ? Color(hex: 0x081520) : Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .sunsetArcade:
            Text(verbatim: "☀ LIVE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .frostAurora:
            Text(verbatim: "❄ LIVE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(previewTheme.isDark ? Color(hex: 0x0A121F) : Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .royalObsidian:
            Text(verbatim: "♛ LIVE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(previewTheme.isDark ? Color(hex: 0x100F0E) : Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .eyeCarePaper, .eyeCareSage:
            Text(verbatim: "LIVE")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(previewTheme.isDark ? previewTheme.background : Color(hex: 0xFAF7F0))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .phantomCrimson:
            Text(verbatim: "★ LIVE")
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .inkWuxia:
            Text(verbatim: "❖ LIVE")
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accentSecondary, in: Capsule())
        case .hollowAbyss:
            Text(verbatim: "✧ LIVE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(previewTheme.isDark ? Color(hex: 0x0C1018) : Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .candySwitch:
            Text(verbatim: "♥ LIVE")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .synthwave:
            Text(verbatim: "⚡ LIVE")
                .font(.system(size: 9, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        case .vaultPhosphor:
            Text(verbatim: "▸ LIVE")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(previewTheme.isDark ? Color(hex: 0x0A140E) : Color.white)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(previewTheme.accent, in: Capsule())
        }
    }
}
