import HapiClient
import HapiProtocol
import HapiUI
import SwiftUI
import UIKit

/// The session list (A-M2a) — standalone screen: navigation and hub chrome
/// stay outside; taps surface through `onOpenSession`.
///
/// Inventory (mirrors the web sidebar semantics via the Android port):
/// - an active-filter summary, pull-to-refresh, empty/loading states;
///   home owns the filter menu and connection notice;
/// - pinned section first (the sort already puts globalPinned/pinned rows on
///   top; a header makes the boundary visible);
/// - rows follow the persisted order (Active first and the sort key, within
///   the pin tiers), except while searching;
/// - per row: a two-line-tall flavor icon whose presence badge gives every
///   state its own mark (working / background / waiting / stopped); title with trailing
///   relative `updatedAt` (unread: semibold title + accent time, no dot so
///   the badge stays the only dot); a quiet second line has project left and an attention symbol right
///   (a running attached job takes the project's place). No preview, todo progress,
///   machine/path details or spinners. Disconnected rows are not dimmed;
/// - swipe actions: leading pin/mark-read, trailing archive or delete/reopen;
/// - long-press context menu → rename, pin (none/project/global), then
///   archive for active sessions or reopen/delete for inactive ones (web
///   `SessionActionMenu`), with optimistic store updates; failures land in
///   an alert.
struct SessionListView: View {
    @Environment(\.hapiTheme) private var theme
    @Environment(DisplayPrefs.self) private var displayPrefs
    @ScaledMetric(relativeTo: .body) private var baseTitleSize: CGFloat = 17
    @ScaledMetric(relativeTo: .footnote) private var baseDetailSize: CGFloat = 13
    @ScaledMetric(relativeTo: .footnote) private var baseHeaderSize: CGFloat = 13
    @ScaledMetric(relativeTo: .body) private var baseIconSize: CGFloat = 30
    @ScaledMetric(relativeTo: .footnote) private var baseStatusSlotSize: CGFloat = 16
    let model: SessionListModel
    var selection: Binding<String?>? = nil
    let onOpenSession: (String) -> Void
    var onNewSessionInDirectory: ((_ machineId: String?, _ directory: String) -> Void)? = nil

    @State private var renameTarget: SessionRowUI?
    @State private var renameText = ""
    @State private var deleteTarget: SessionRowUI?
    @State private var groupRowTarget: SessionRowUI?
    @State private var groupSectionTarget: SessionListSectionUI?
    @State private var groupText = ""
    /// Grouped rows kept while a pushed chat covers the list.
    @State private var frozenSnapshot: SessionListSnapshot?
    /// Per-section overrides; nil means use the section's default. Kept
    /// in-memory like the web sidebar.
    @State private var collapseOverrides: [String: Bool] = [:]
    @State private var hasAppeared = false

    private var listScale: CGFloat { CGFloat(displayPrefs.listFontScale) }

    private var metrics: SessionListMetrics {
        let scale = listScale
        #if targetEnvironment(macCatalyst)
        let baseInset: CGFloat = 6
        #else
        let baseInset: CGFloat = 12
        #endif
        return SessionListMetrics(
            titleSize: baseTitleSize * scale,
            detailSize: baseDetailSize * scale,
            headerSize: baseHeaderSize * scale,
            iconSize: baseIconSize * scale,
            statusSlotSize: baseStatusSlotSize * scale,
            iconSpacing: 12 * scale,
            rowVerticalInset: baseInset * scale,
            bucketDotSize: max(5, 6 * scale),
            bucketLabelSize: baseHeaderSize * scale * 0.9
        )
    }

    var body: some View {
        // Rows own their minute-tick age labels; the list itself only
        // changes with the data.
        Group {
            sessionList
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if let summary = model.filterSummary {
                    SessionFilterSummary(summary: summary, onClear: model.clearFilters)
                }
                if model.contentSearchIncomplete {
                    Text("Some matches may be missing for this query.")
                        .font(.system(size: metrics.detailSize))
                        .foregroundStyle(theme.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                }
            }
        }
        .onChange(of: model.machineFilterIds, initial: true) { _, _ in
            model.reconcileFilters()
        }
        .onChange(of: model.selectedSessionId, initial: true) { _, sessionId in
            expandSelectedSection(sessionId)
        }
        .task {
            // Explicit fetch on entry: the snapshot may be stale and a
            // `resume: ok` handshake deliberately skips the REST resync.
            if selection != nil {
                await model.refreshOnFirstAppearance()
            } else {
                await model.refresh()
            }
        }
        .refreshable {
            await model.refresh()
        }
        .alert(
            "Action failed",
            isPresented: Binding(
                get: { model.actionError != nil },
                set: { presented in
                    if !presented {
                        model.actionError = nil
                    }
                }
            )
        ) {
            Button("OK") {
                model.actionError = nil
            }
        } message: {
            Text(model.actionError ?? "")
        }
        .alert(
            "Rename Session",
            isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            ),
            presenting: renameTarget
        ) { row in
            TextField("Session name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                // An untouched title must not freeze an agent-generated one.
                if name != row.title {
                    model.renameSession(sessionId: row.id, name: name)
                }
            }
            .disabled(!SessionNameRules.isValid(renameText))
        }
        .alert(
            "Rename Group",
            isPresented: Binding(
                get: { groupSectionTarget != nil },
                set: { if !$0 { groupSectionTarget = nil } }
            ),
            presenting: groupSectionTarget
        ) { section in
            TextField("Group name", text: $groupText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = groupText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty && name != section.groupName {
                    model.renameGroup(from: section.groupName, to: name)
                }
            }
        }
        .alert(
            "Delete Session",
            isPresented: Binding(
                get: { deleteTarget != nil },
                set: { if !$0 { deleteTarget = nil } }
            ),
            presenting: deleteTarget
        ) { row in
            Button("Delete", role: .destructive) {
                model.deleteSession(sessionId: row.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { row in
            Text(SessionNameRules.deleteMessage(title: row.title))
        }
        .sheet(item: $groupRowTarget) { row in
            GroupPickerSheet(
                names: model.existingGroupNames,
                current: row.summary.metadata?.group,
                onSelect: { name in
                    model.setGroup(sessionId: row.id, group: name)
                }
            )
        }
    }

    // MARK: - List

    /// Covered by a pushed chat, the list keeps its last grouped snapshot: on
    /// a large hub every streaming session would otherwise rebuild and diff
    /// thousands of rows nobody sees (~80 ms main-thread stalls while
    /// scrolling the chat). A side-by-side split never disappears and stays
    /// live; returning refreshes once.
    @ViewBuilder
    private var sessionList: some View {
        // The disk snapshot is an offline fallback. During the first online
        // sync, keep it out of the live surface so SSE replay cannot animate
        // the list from an old history to the current server state.
        if !model.hasRefreshedOnce && !model.isOffline {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            let snapshot = frozenSnapshot ?? model.snapshot
            KeyedContent(key: ListRenderKey(
                snapshot: snapshot,
                selectable: selection != nil,
                theme: theme,
                filters: model.filters,
                metrics: metrics,
                collapseOverrides: collapseOverrides,
                order: model.order,
                mutedSessionIds: PushCoordinator.shared.mutedSessionIds
            )) {
                list(snapshot)
            }
            .equatable()
            .onAppear {
                frozenSnapshot = nil
                if hasAppeared {
                    // Returning from a chat unfreezes the live stores; only
                    // hit REST when global SSE is not live or initial load failed.
                    Task { await model.refreshIfNeededOnReturn() }
                } else {
                    hasAppeared = true
                }
            }
            .onDisappear { frozenSnapshot = model.snapshot }
        }
    }

    private func list(_ snapshot: SessionListSnapshot) -> some View {
        List(selection: selection) {
            if snapshot.searching {
                Section {
                    ForEach(Array(snapshot.rows.enumerated()), id: \.element.id) { index, row in
                        equatableRow(
                            row,
                            detail: .projectMachine,
                            panelPosition: .forIndex(index, count: snapshot.rows.count)
                        )
                    }
                }
                .listSectionSeparator(theme.hasCustomSkin ? .hidden : .automatic)
                .listSectionSeparator(.hidden, edges: .top)
            } else {
                ForEach(snapshot.sections) { section in
                    sectionView(section)
                }
            }
        }
        .modifier(PlatformSessionListStyle())
        .scrollContentBackground(theme.hasCustomSkin ? .hidden : .automatic)
        .background {
            if theme.hasCustomSkin {
                HapiCanvasBackground().ignoresSafeArea()
            }
        }
        .environment(\.defaultMinListHeaderHeight, 0)
        .environment(\.defaultMinListRowHeight, theme.hasCustomSkin ? 0 : 44)
        .listSectionSpacing(theme.hasCustomSkin ? .custom(2) : .default)
        // An explicit filter, order, or skin change rebuilds the underlying
        // UICollectionView cleanly so changing listSectionSpacing /
        // defaultMinListRowHeight / listRowInsets never triggers UIKit's
        // recursive self-sizing layout assertion.
        .id(ListIdentity(filters: model.filters, order: model.order, skin: theme.skin))
        .accessibilityIdentifier("home.sessions")
        .overlay {
            if snapshot.rows.isEmpty {
                emptyState
                    .allowsHitTesting(false) // keep the pull-to-refresh gesture
            }
        }
    }

    @ViewBuilder
    private func sectionView(_ section: SessionListSectionUI) -> some View {
        let collapsed = isCollapsed(section)
        Section {
            if !collapsed {
                if section.kind == .inProgress || section.kind == .active {
                    if section.buckets.count > 1 {
                        ForEach(section.buckets) { bucket in
                            BucketHeader(
                                bucket: bucket.bucket,
                                count: bucket.rows.count,
                                metrics: metrics
                            )
                            ForEach(Array(bucket.rows.enumerated()), id: \.element.id) { index, row in
                                equatableRow(
                                    row,
                                    detail: .projectMachine,
                                    panelPosition: .forIndex(index, count: bucket.rows.count)
                                )
                            }
                        }
                    } else if let bucket = section.buckets.first {
                        // One bucket only: the section header already names
                        // the state, so the extra status dot/label is noise.
                        ForEach(Array(bucket.rows.enumerated()), id: \.element.id) { index, row in
                            equatableRow(
                                row,
                                detail: .projectMachine,
                                panelPosition: .forIndex(index, count: bucket.rows.count)
                            )
                        }
                    }
                } else {
                    ForEach(Array(section.rows.enumerated()), id: \.element.id) { index, row in
                        equatableRow(
                            row,
                            detail: section.kind == .directory ? .worktree : .projectMachine,
                            panelPosition: .forIndex(index, count: section.rows.count)
                        )
                    }
                }
            }
        } header: {
            sectionHeader(section, collapsed: collapsed)
        }
        .listSectionSeparator(theme.hasCustomSkin ? .hidden : .automatic)
        .listSectionSeparator(.hidden, edges: .top)
    }

    /// The List evaluates every row's content (offscreen ones included) on
    /// each list change, so one streaming session cost O(all rows) per
    /// update. Rows compare only what they draw and skip unchanged content.
    /// List row traits (`listRowInsets`, `listRowSeparator`, `listRowBackground`,
    /// swipe/context menus) MUST sit outside `EquatableView` (`KeyedContent`)
    /// so SwiftUI's `List` always honors tight card spacing and hidden dividers.
    private func equatableRow(
        _ row: SessionRowUI,
        detail: SessionRowDetail,
        panelPosition: HapiPanelPosition
    ) -> some View {
        let isMuted = PushCoordinator.shared.isSessionMuted(row.id)
        return KeyedContent(key: RowRenderKey(
            row: row,
            detail: detail,
            metrics: metrics,
            selectable: selection != nil,
            theme: theme,
            isMuted: isMuted,
            panelPosition: panelPosition
        )) {
            rowCell(row, detail: detail, isMuted: isMuted, panelPosition: panelPosition)
        }
        .equatable()
        .listRowInsets(theme.hasCustomSkin
            ? EdgeInsets(
                top: 0,
                leading: 12,
                bottom: panelPosition.isBottom ? 4 : 0,
                trailing: 12
            )
            : EdgeInsets(
                top: metrics.rowVerticalInset,
                leading: 16,
                bottom: metrics.rowVerticalInset,
                trailing: 16
            )
        )
        .listRowSeparator(theme.hasCustomSkin ? .hidden : .visible)
        .listRowSeparatorTint(theme.hasCustomSkin ? .clear : theme.divider)
        .listRowBackground(theme.hasCustomSkin ? Color.clear : nil)
        .swipeActions(edge: .leading) {
            leadingSwipeActions(row)
        }
        .swipeActions(edge: .trailing) {
            trailingSwipeActions(row)
        }
        .contextMenu {
            contextMenuActions(row)
        }
    }

    private func rowCell(
        _ row: SessionRowUI,
        detail: SessionRowDetail,
        isMuted: Bool,
        panelPosition: HapiPanelPosition
    ) -> some View {
        Group {
            if selection != nil {
                NavigationLink(value: row.id) {
                    rowLabel(row, detail: detail, isMuted: isMuted, panelPosition: panelPosition)
                }
                .tag(row.id)
            } else {
                Button {
                    onOpenSession(row.id)
                } label: {
                    rowLabel(row, detail: detail, isMuted: isMuted, panelPosition: panelPosition)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Filters open groups by default, but an explicit header tap still wins.
    /// The previous "force open + disabled header" combination made taps look
    /// broken whenever a machine/unread filter was active.
    private func isCollapsed(_ section: SessionListSectionUI) -> Bool {
        if let override = collapseOverrides[section.id] { return override }
        return model.hasActiveFilters ? false : section.defaultCollapsed
    }

    private func toggle(_ section: SessionListSectionUI) {
        withAnimation(.easeInOut(duration: 0.2)) {
            collapseOverrides[section.id] = !isCollapsed(section)
        }
    }

    private func expandSelectedSection(_ sessionId: String?) {
        guard let sessionId,
              let section = model.sections.first(where: { $0.contains(sessionId) }),
              isCollapsed(section) else { return }
        collapseOverrides[section.id] = false
    }

    private func sectionHeader(_ section: SessionListSectionUI, collapsed: Bool) -> some View {
        HStack(spacing: 6) {
            Button {
                toggle(section)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: metrics.headerSize * 0.75, weight: .semibold))
                        .rotationEffect(.degrees(collapsed ? 0 : 90))
                        .frame(width: 10)
                    sectionIcon(section)
                    sectionTitle(section)
                        .font(.system(
                            size: metrics.headerSize,
                            weight: .semibold,
                            design: theme.hasCustomSkin ? .rounded : .default
                        ))
                        .lineLimit(1)
                    if theme.hasCustomSkin {
                        sectionSkinBadge(section)
                        Spacer(minLength: 0)
                    } else {
                        Text("(\(section.totalCount))")
                            .font(.system(size: metrics.headerSize, weight: .regular))
                            .monospacedDigit()
                        Spacer(minLength: 0)
                    }
                }
                .foregroundStyle(theme.hasCustomSkin ? theme.textPrimary : theme.textSecondary)
                .textCase(nil)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(sectionAccessibilityLabel(section)))

            if let onNewSessionInDirectory,
               section.kind == .directory,
               let path = section.projectPath,
               !path.isEmpty,
               path != "Other" {
                Button {
                    onNewSessionInDirectory(section.machineId, path)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: metrics.headerSize * 0.8, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textSecondary)
                .accessibilityLabel(Text("New session in this directory"))
            }

            if section.kind == .userGroup {
                Button {
                    groupText = section.groupName
                    groupSectionTarget = section
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: metrics.headerSize * 0.8, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textSecondary)
                .accessibilityLabel(Text("Rename Group"))
                Button {
                    model.dissolveGroup(section.groupName)
                } label: {
                    Image(systemName: "xmark.circle")
                        .font(.system(size: metrics.headerSize * 0.8, weight: .semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.textSecondary)
                .accessibilityLabel(Text("Dissolve Group"))
            }
        }
        .listRowInsets(EdgeInsets(
            top: theme.hasCustomSkin ? 5 : 4,
            leading: theme.hasCustomSkin ? 14 : 16,
            bottom: theme.hasCustomSkin ? 2 : 4,
            trailing: theme.hasCustomSkin ? 14 : 16
        ))
        .listRowBackground(theme.hasCustomSkin ? Color.clear : nil)
    }

    @ViewBuilder
    private func sectionSkinBadge(_ section: SessionListSectionUI) -> some View {
        let isLiveSection = section.kind == .inProgress
        let liveText: String = switch theme.skin {
        case .celestialRpg, .forestTales: "✦ \(section.totalCount) LIVE"
        case .cozyPixel: "◆ \(section.totalCount) LIVE"
        case .retroPixel: "▸ \(section.totalCount) LIVE"
        case .sakuraShrine: "✿ \(section.totalCount) LIVE"
        case .oceanDepths: "≈ \(section.totalCount) LIVE"
        case .sunsetArcade: "☀ \(section.totalCount) LIVE"
        case .frostAurora: "❄ \(section.totalCount) LIVE"
        case .royalObsidian: "♛ \(section.totalCount) LIVE"
        case .phantomCrimson: "★ \(section.totalCount) LIVE"
        case .inkWuxia: "❖ \(section.totalCount) LIVE"
        case .hollowAbyss: "✧ \(section.totalCount) LIVE"
        case .candySwitch: "♥ \(section.totalCount) LIVE"
        case .synthwave: "⚡ \(section.totalCount) LIVE"
        case .vaultPhosphor: "▸ \(section.totalCount) LIVE"
        case .animePop, .cyberMecha, .eyeCarePaper, .eyeCareSage, .default: "\(section.totalCount) LIVE"
        }
        let liveBg: Color = switch theme.skin {
        case .animePop, .celestialRpg, .cozyPixel, .retroPixel, .inkWuxia, .default:
            theme.accentSecondary
        default:
            theme.accent
        }
        let liveFg: Color = (theme.isDark && (
            theme.skin == .forestTales || theme.skin == .cyberMecha ||
            theme.skin == .oceanDepths || theme.skin == .frostAurora ||
            theme.skin == .royalObsidian || theme.skin == .eyeCarePaper ||
            theme.skin == .eyeCareSage || theme.skin == .hollowAbyss ||
            theme.skin == .vaultPhosphor
        ))
            ? theme.background
            : Color.white
        Text(isLiveSection ? liveText : "\(section.totalCount)")
            .font(.system(size: metrics.headerSize * 0.80, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(isLiveSection ? liveFg : theme.accent)
            .padding(.horizontal, isLiveSection ? 8 : 7)
            .padding(.vertical, 2)
            .background(
                isLiveSection
                    ? liveBg
                    : theme.accent.opacity(theme.isDark ? 0.16 : 0.11),
                in: Capsule()
            )
    }

    @ViewBuilder
    private func sectionTitle(_ section: SessionListSectionUI) -> some View {
        switch section.kind {
        case .personalPinned:
            Text("My sessions")
        case .globalPinned:
            Text("Pinned")
        case .inProgress:
            Text("In progress")
        case .active:
            Text("Active sessions")
        case .userGroup:
            Text(verbatim: section.groupName)
        case .directory:
            Text(verbatim: directoryTitle(section))
        }
    }

    private func directoryTitle(_ section: SessionListSectionUI) -> String {
        let base: String
        if let name = section.directoryName, name != "Other" {
            base = name
        } else {
            base = String(localized: "Other")
        }
        guard model.showsMachineFilter,
              model.activeMachineFilter == nil,
              let machine = section.machineLabel else { return base }
        return "\(base) · \(machine)"
    }

    private func sectionAccessibilityLabel(_ section: SessionListSectionUI) -> String {
        let title: String = switch section.kind {
        case .personalPinned: String(localized: "My sessions")
        case .globalPinned: String(localized: "Pinned")
        case .inProgress: String(localized: "In progress")
        case .active: String(localized: "Active sessions")
        case .userGroup: section.groupName
        case .directory: directoryTitle(section)
        }
        return "\(title), \(section.totalCount)"
    }

    @ViewBuilder
    private func sectionIcon(_ section: SessionListSectionUI) -> some View {
        switch section.kind {
        case .personalPinned:
            Image(systemName: "person.crop.circle")
                .font(.system(size: metrics.headerSize))
        case .globalPinned:
            Image(systemName: "pin.fill")
                .font(.system(size: metrics.headerSize))
        case .inProgress:
            Image(systemName: "circle.fill")
                .font(.system(size: metrics.bucketDotSize))
                .foregroundStyle(theme.success)
        case .active:
            Image(systemName: "circle.fill")
                .font(.system(size: metrics.bucketDotSize))
                .foregroundStyle(theme.textSecondary)
        case .userGroup:
            Image(systemName: "rectangle.stack")
                .font(.system(size: metrics.headerSize))
        case .directory:
            Image(systemName: "folder")
                .font(.system(size: metrics.headerSize))
        }
    }

    /// Leading swipe: the quick toggles (pin, read), as in Mail.
    @ViewBuilder
    private func leadingSwipeActions(_ row: SessionRowUI) -> some View {
        let isPinned = row.summary.pinned == true || row.summary.globalPinned == true
        Button {
            model.setPinMode(sessionId: row.id, mode: isPinned ? .none : .project)
        } label: {
            Label(isPinned ? "Unpin" : "Pin to Project",
                  systemImage: isPinned ? "pin.slash.fill" : "pin.fill")
        }
        .tint(.orange)
        if row.unread {
            Button {
                model.markRead(sessionId: row.id)
            } label: {
                Label("Mark as Read", systemImage: "envelope.open.fill")
            }
            .tint(theme.accent)
        }
    }

    /// Trailing swipe mirrors the context menu's lifecycle actions: the hub
    /// archives live sessions only; inactive ones are deleted or reopened.
    @ViewBuilder
    private func trailingSwipeActions(_ row: SessionRowUI) -> some View {
        let isMuted = PushCoordinator.shared.isSessionMuted(row.id)
        if row.summary.active {
            Button {
                model.archiveSession(sessionId: row.id)
            } label: {
                Label("Archive", systemImage: "archivebox.fill")
            }
            .tint(.indigo)
        } else {
            // Not role: .destructive — that removes the row before the
            // confirmation alert has a chance to cancel.
            Button {
                deleteTarget = row
            } label: {
                Label("Delete…", systemImage: "trash.fill")
            }
            .tint(.red)
            Button {
                model.reopenSession(sessionId: row.id) { sessionId in
                    onOpenSession(sessionId)
                }
            } label: {
                Label("Reopen", systemImage: "arrow.clockwise")
            }
            .tint(.gray)
        }
        Button {
            PushCoordinator.shared.toggleSessionMuted(row.id)
        } label: {
            Label(
                isMuted ? "Unmute" : "Mute",
                systemImage: isMuted ? "bell.fill" : "bell.slash.fill"
            )
        }
        .tint(.purple)
    }

    private func popAccentColor(for row: SessionRowUI) -> Color {
        if row.presence == .working { return theme.popYellow }
        if row.status != nil { return theme.accentSecondary }
        if row.summary.metadata?.lifecycleState == "archived" { return theme.textHint.opacity(0.45) }
        if row.summary.pinned == true || row.summary.globalPinned == true { return theme.accentSecondary }
        if row.unread { return theme.accent }
        let hash = row.id.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        return abs(hash) % 2 == 0 ? theme.accent : theme.popPurple
    }

    private func rowLabel(
        _ row: SessionRowUI,
        detail: SessionRowDetail,
        isMuted: Bool,
        panelPosition: HapiPanelPosition
    ) -> some View {
        Group {
            if theme.hasCustomSkin {
                let accentColor = popAccentColor(for: row)
                let leadingPad: CGFloat = theme.skin == .animePop ? 13 : 11
                let dividerLeading = leadingPad + (metrics.iconSize + 6) + metrics.iconSpacing
                SessionRowView(
                    row: row,
                    metrics: metrics,
                    detail: detail,
                    isMuted: isMuted,
                    popAccent: accentColor
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, leadingPad)
                .padding(.trailing, 11)
                .padding(.vertical, 8.5)
                .hapiGroupedRowChrome(
                    position: panelPosition,
                    accentBarColor: accentColor,
                    isHighlighted: row.presence == .working,
                    dividerLeadingInset: dividerLeading
                )
                .contentShape(Rectangle())
            } else {
                SessionRowView(row: row, metrics: metrics, detail: detail, isMuted: isMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
        }
    }

    @ViewBuilder
    private func contextMenuActions(_ row: SessionRowUI) -> some View {
        let summary = row.summary
        let isMuted = PushCoordinator.shared.isSessionMuted(row.id)
        Button {
            PushCoordinator.shared.toggleSessionMuted(row.id)
        } label: {
            Label(
                isMuted ? "Unmute notifications" : "Mute notifications",
                systemImage: isMuted ? "bell" : "bell.slash"
            )
        }
        if model.isPersonallyPinned(row.id) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    model.togglePersonalPin(sessionId: row.id)
                }
            } label: {
                Label("Remove from my sessions", systemImage: "person.crop.circle.badge.minus")
            }
        } else {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    model.togglePersonalPin(sessionId: row.id)
                }
            } label: {
                Label("Mark as my session", systemImage: "person.crop.circle.badge.plus")
            }
        }
        Button {
            renameText = row.title
            renameTarget = row
        } label: {
            Label("Rename…", systemImage: "pencil")
        }
        Button {
            groupText = summary.metadata?.group ?? ""
            groupRowTarget = row
        } label: {
            Label(summary.metadata?.group == nil ? "Add to Group…" : "Change Group…", systemImage: "rectangle.stack")
        }
        if summary.metadata?.group != nil {
            Button {
                model.setGroup(sessionId: row.id, group: nil)
            } label: {
                Label("Remove from Group", systemImage: "rectangle.stack.badge.minus")
            }
        }
        if let pullRequest = row.pullRequest, let url = URL(string: pullRequest.url) {
            Button {
                UIApplication.shared.open(url)
            } label: {
                Label("Open pull request", systemImage: "arrow.up.right.square")
            }
        }
        Button {
            UIPasteboard.general.string = SessionCitation.referenceText(
                title: row.title,
                sessionId: row.id
            )
        } label: {
            Label("Copy reference", systemImage: "doc.on.doc")
        }
        if summary.pinned == true || summary.globalPinned == true {
            Button {
                model.setPinMode(sessionId: row.id, mode: .none)
            } label: {
                Label("Unpin", systemImage: "pin.slash")
            }
        }
        if summary.pinned != true {
            Button {
                model.setPinMode(sessionId: row.id, mode: .project)
            } label: {
                Label("Pin to Project", systemImage: "pin")
            }
        }
        if summary.globalPinned != true {
            Button {
                model.setPinMode(sessionId: row.id, mode: .global)
            } label: {
                Label("Pin Globally", systemImage: "pin.circle")
            }
        }
        // The hub archives live sessions only (409 for an inactive one);
        // inactive history is reopened or deleted instead.
        if summary.active {
            Button(role: .destructive) {
                model.archiveSession(sessionId: row.id)
            } label: {
                Label("Archive", systemImage: "archivebox")
            }
        } else {
            Button {
                model.reopenSession(sessionId: row.id) { sessionId in
                    onOpenSession(sessionId)
                }
            } label: {
                Label("Reopen", systemImage: "arrow.clockwise")
            }
            Button(role: .destructive) {
                deleteTarget = row
            } label: {
                Label("Delete…", systemImage: "trash")
            }
        }
    }

    // MARK: - Chrome

    @ViewBuilder
    private var emptyState: some View {
        if !model.hasLoaded && !model.isOffline {
            ContentUnavailableView {
                Label("Loading sessions…", systemImage: "arrow.triangle.2.circlepath")
            } description: {
                Text("Fetching the session list from the hub.")
            }
        } else if model.isOffline {
            ContentUnavailableView {
                Label("Hub unreachable", systemImage: "wifi.slash")
            } description: {
                Text("Pull to retry once you are back online.")
            }
        } else if model.contentSearchLoading {
            ContentUnavailableView {
                Label("Searching conversation history…", systemImage: "text.magnifyingglass")
            } description: {
                Text("This can take a moment on a large hub.")
            }
        } else if model.contentSearchFailed {
            ContentUnavailableView {
                Label("Content search failed", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Pull to retry, or switch to session search.")
            }
        } else if model.isSearching {
            ContentUnavailableView.search(text: model.searchQuery)
        } else if model.hasActiveFilters {
            ContentUnavailableView {
                Label("No matching sessions", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("Clear the filters to see every session.")
            }
        } else {
            ContentUnavailableView {
                Label("No sessions yet", systemImage: "tray")
            } description: {
                Text("Start an agent with the hapi CLI and it will appear here.")
            }
        }
    }
}

// MARK: - Row

/// Re-renders `content` only when `key` changes. List and row content
/// capture only stable references (the model, state setters, the open
/// callback), so an equal key can keep the previous content.
private struct KeyedContent<Key: Equatable, Content: View>: View, Equatable {
    let key: Key
    @ViewBuilder let content: () -> Content

    var body: some View { content() }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.key == rhs.key }
}

struct SessionListMetrics: Equatable {
    let titleSize: CGFloat
    let detailSize: CGFloat
    let headerSize: CGFloat
    let iconSize: CGFloat
    let statusSlotSize: CGFloat
    let iconSpacing: CGFloat
    let rowVerticalInset: CGFloat
    let bucketDotSize: CGFloat
    let bucketLabelSize: CGFloat
}

enum SessionRowDetail: Equatable {
    case projectMachine
    case worktree
}

private struct RowRenderKey: Equatable {
    let row: SessionRowUI
    let detail: SessionRowDetail
    let metrics: SessionListMetrics
    let selectable: Bool
    let theme: HapiTheme
    let isMuted: Bool
    let panelPosition: HapiPanelPosition
}

private struct ListRenderKey: Equatable {
    let snapshot: SessionListSnapshot
    let selectable: Bool
    let theme: HapiTheme
    let filters: SessionListFilters
    let metrics: SessionListMetrics
    /// Without this, the equatable list wrapper reuses the old content and a
    /// header tap appears to do nothing until the next data update.
    let collapseOverrides: [String: Bool]
    let order: SessionListOrder
    let mutedSessionIds: Set<String>
}

private struct BucketHeader: View {
    let bucket: SessionListBucket
    let count: Int
    let metrics: SessionListMetrics
    @Environment(\.hapiTheme) private var theme

    var body: some View {
        HStack(spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "circle.fill")
                    .font(.system(size: metrics.bucketDotSize))
                    .foregroundStyle(color)
                Text(label)
                    .font(.system(size: metrics.bucketLabelSize, weight: .semibold, design: theme.hasCustomSkin ? .rounded : .default))
                Text(theme.hasCustomSkin ? "\(count)" : "(\(count))")
                    .font(.system(size: metrics.bucketLabelSize, weight: theme.hasCustomSkin ? .medium : .regular))
                    .monospacedDigit()
            }
            .padding(.horizontal, theme.hasCustomSkin ? 8 : 0)
            .padding(.vertical, theme.hasCustomSkin ? 2 : 0)
            .background {
                if theme.hasCustomSkin {
                    Capsule()
                        .fill(theme.surface.opacity(theme.isDark ? 0.55 : 0.65))
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.textSecondary)
        .listRowInsets(EdgeInsets(
            top: theme.hasCustomSkin ? 2 : 2,
            leading: theme.hasCustomSkin ? 14 : 16,
            bottom: theme.hasCustomSkin ? 2 : 2,
            trailing: theme.hasCustomSkin ? 14 : 16
        ))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .selectionDisabled()
    }

    private var label: LocalizedStringKey {
        switch bucket {
        case .working: return "Running"
        case .pending: return "Pending"
        case .active: return "Active"
        case .idle: return "Idle"
        }
    }

    private var color: Color {
        switch bucket {
        case .working: return theme.success
        case .pending: return theme.warning
        case .active, .idle: return theme.textSecondary
        }
    }

}

private struct ListIdentity: Hashable {
    let filters: SessionListFilters
    let order: SessionListOrder
    let skin: HapiTheme.Skin
}

struct SessionRowView: View {
    @Environment(\.hapiTheme) private var theme

    let row: SessionRowUI
    let metrics: SessionListMetrics
    let detail: SessionRowDetail
    var isMuted: Bool = false
    var popAccent: Color? = nil

    var body: some View {
        HStack(alignment: .center, spacing: metrics.iconSpacing) {
            agentIcon
            VStack(alignment: .leading, spacing: 3) {
                titleLine
                detailLine
            }
        }
        // Separators start under the text column, matching H5's inset hairline.
        .alignmentGuide(.listRowSeparatorLeading) { _ in metrics.iconSize + metrics.iconSpacing }
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityState)
        .accessibilityIdentifier("home.session.\(row.id)")
    }

    /// The agent owns the leading column; its presence badge carries the
    /// session state instead of dimming disconnected rows. H5 draws the
    /// brand mark bare on the row — no tile behind it.
    private var agentIcon: some View {
        AgentFlavorIconView(flavor: row.flavor, size: metrics.iconSize * (theme.hasCustomSkin ? 0.74 : 0.86))
            .hapiAvatarFrame(size: metrics.iconSize, tint: popAccent, isArchived: isArchived)
            // Archived rows read as clearly inactive: desaturated icon and a
            // quieter title/detail, like the web sidebar's archived treatment.
            .saturation(isArchived ? 0 : 1)
            .opacity(isArchived ? 0.55 : 1)
            .overlay(alignment: .bottomTrailing) {
                SessionPresenceBadge(presence: row.presence, size: metrics.iconSize * 0.3)
                    .offset(x: 2, y: 2)
            }
    }

    private var hasTitleBadge: Bool {
        row.status != nil
            || row.presence == .working
            || row.presence == .background
            || (row.unread && !isArchived)
    }

    private var badgeFontDesign: Font.Design {
        switch theme.skin {
        case .retroPixel, .cyberMecha, .vaultPhosphor: .monospaced
        default: .rounded
        }
    }

    private var titleLine: some View {
        HStack(spacing: 6) {
            Text(verbatim: row.title)
                .font(.system(
                    size: metrics.titleSize,
                    weight: (row.unread && !isArchived) ? .semibold : (theme.hasCustomSkin ? .medium : .regular),
                    design: (theme.skin == .animePop || theme.skin == .cozyPixel || theme.skin == .forestTales) ? .rounded : .default
                ))
                .foregroundStyle(isArchived ? theme.textSecondary : theme.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if isMuted {
                Image(systemName: "bell.slash.fill")
                    .font(.system(size: metrics.detailSize * 0.88))
                    .foregroundStyle(theme.textSecondary)
                    .fixedSize()
                    .layoutPriority(1)
                    .accessibilityLabel(Text("Notifications muted"))
            }
            if row.shared {
                SessionSharedBadge(size: metrics.detailSize)
                    .layoutPriority(1)
            }
            if let status = row.status {
                attentionBadge(status)
                    .fixedSize()
                    .layoutPriority(1)
            } else if row.presence == .working {
                skinLiveBadge
                    .fixedSize()
                    .layoutPriority(1)
            } else if row.presence == .background {
                backgroundJobBadge
                    .fixedSize()
                    .layoutPriority(1)
            } else if row.unread && !isArchived {
                unreadBadge
                    .fixedSize()
                    .layoutPriority(1)
            } else if theme.hasCustomSkin {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    Text(verbatim: formatRelativeAge(now: context.date, thenEpochMs: row.summary.updatedAt))
                }
                .font(.system(size: max(11, metrics.detailSize * 0.92), weight: .regular))
                .foregroundStyle(isArchived ? theme.textHint : theme.textSecondary)
                .monospacedDigit()
                .fixedSize()
                .layoutPriority(1)
            }
        }
    }

    private func attentionBadge(_ status: SessionRowStatus) -> some View {
        let label: String = switch status {
        case .needsApproval(let count):
            count > 1 ? "! APPROVE \(count)" : "! APPROVE"
        case .needsReply(let count):
            count > 1 ? "? REPLY \(count)" : "? REPLY"
        case .needsAttention(let count):
            count > 1 ? "! ACTION \(count)" : "! ACTION"
        }
        return Text(verbatim: label)
            .font(.system(size: max(9.5, metrics.detailSize * 0.78), weight: .bold, design: badgeFontDesign))
            .foregroundStyle(theme.isDark ? Color(hex: 0x1A1205) : Color.white)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(theme.warning, in: Capsule())
            .accessibilityLabel(statusAccessibilityText(status))
    }

    private var backgroundJobBadge: some View {
        let count = row.summary.backgroundTaskCount
        let label = count > 1 ? "BG \(count)" : "BG"
        return HStack(spacing: 3) {
            Image(systemName: "terminal.fill")
                .font(.system(size: max(8.5, metrics.detailSize * 0.68), weight: .semibold))
            Text(verbatim: label)
                .font(.system(size: max(9.5, metrics.detailSize * 0.78), weight: .bold, design: badgeFontDesign))
        }
        .foregroundStyle(theme.accent)
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(theme.accent.opacity(theme.isDark ? 0.22 : 0.13), in: Capsule())
        .accessibilityLabel(Text("Background tasks: \(max(count, 1))"))
    }

    private var unreadBadge: some View {
        HStack(spacing: 3.5) {
            Circle()
                .fill(theme.accent)
                .frame(width: 5, height: 5)
            Text(verbatim: "NEW")
                .font(.system(size: max(9.0, metrics.detailSize * 0.74), weight: .bold, design: badgeFontDesign))
                .foregroundStyle(theme.accent)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(theme.accent.opacity(theme.isDark ? 0.18 : 0.11), in: Capsule())
        .accessibilityLabel(Text("Unread"))
    }

    @ViewBuilder
    private var skinLiveBadge: some View {
        switch theme.skin {
        case .celestialRpg:
            HStack(spacing: 4) {
                Circle()
                    .fill(theme.success)
                    .frame(width: 5.5, height: 5.5)
                Text(verbatim: "LIVE")
                    .font(.system(size: max(9.5, metrics.detailSize * 0.78), weight: .bold, design: .rounded))
                    .foregroundStyle(theme.accent)
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(theme.accent.opacity(theme.isDark ? 0.18 : 0.12), in: Capsule())
        case .cozyPixel:
            Text(verbatim: "◆ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.78), weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accentSecondary, in: Capsule())
        case .retroPixel:
            Text(verbatim: "▸ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.78), weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accentSecondary, in: Capsule())
        case .cyberMecha:
            Text(verbatim: "LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.78), weight: .bold, design: .monospaced))
                .foregroundStyle(theme.isDark ? Color(hex: 0x0B0E14) : Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .sakuraShrine:
            Text(verbatim: "✿ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .forestTales:
            Text(verbatim: "✦ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .bold, design: .rounded))
                .foregroundStyle(theme.isDark ? Color(hex: 0x0C1712) : Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .oceanDepths:
            Text(verbatim: "≈ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .bold, design: .rounded))
                .foregroundStyle(theme.isDark ? Color(hex: 0x081520) : Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .sunsetArcade:
            Text(verbatim: "☀ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .frostAurora:
            Text(verbatim: "❄ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .bold, design: .rounded))
                .foregroundStyle(theme.isDark ? Color(hex: 0x0A121F) : Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .royalObsidian:
            Text(verbatim: "♛ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .bold, design: .rounded))
                .foregroundStyle(theme.isDark ? Color(hex: 0x100F0E) : Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .eyeCarePaper, .eyeCareSage:
            Text(verbatim: "LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .semibold, design: .rounded))
                .foregroundStyle(theme.isDark ? theme.background : Color(hex: 0xFAF7F0))
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .phantomCrimson:
            Text(verbatim: "★ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .inkWuxia:
            Text(verbatim: "❖ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .semibold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accentSecondary, in: Capsule())
        case .hollowAbyss:
            Text(verbatim: "✧ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .bold, design: .rounded))
                .foregroundStyle(theme.isDark ? Color(hex: 0x0C1018) : Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .candySwitch:
            Text(verbatim: "♥ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .bold, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .synthwave:
            Text(verbatim: "⚡ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.80), weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .vaultPhosphor:
            Text(verbatim: "▸ LIVE")
                .font(.system(size: max(9.5, metrics.detailSize * 0.78), weight: .bold, design: .monospaced))
                .foregroundStyle(theme.isDark ? Color(hex: 0x0A140E) : Color.white)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(theme.accent, in: Capsule())
        case .animePop:
            Text(verbatim: "LIVE")
                .font(.system(size: max(10, metrics.detailSize * 0.82), weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: 0x182238))
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(theme.popYellow, in: Capsule())
        case .default:
            HStack(spacing: 4) {
                Circle()
                    .fill(theme.success)
                    .frame(width: 5.5, height: 5.5)
                Text(verbatim: "LIVE")
                    .font(.system(size: max(9.5, metrics.detailSize * 0.78), weight: .bold, design: .rounded))
                    .foregroundStyle(theme.accent)
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(theme.accent.opacity(theme.isDark ? 0.20 : 0.12), in: Capsule())
        }
    }

    /// Project/machine in pinned and bucket sections; worktree name inside a
    /// folder group. Routine activity lives on the icon badge; the same name
    /// that the H5 row shows (last two path components) keeps the two apps
    /// readable side by side.
    private var detailLine: some View {
        HStack(alignment: .center, spacing: 6) {
            if let snippet = row.contentSnippet {
                HStack(spacing: 4) {
                    Image(systemName: "text.magnifyingglass")
                        .font(.system(size: metrics.detailSize * 0.85))
                        .accessibilityHidden(true)
                    Text(verbatim: snippet)
                        .lineLimit(1)
                    if row.contentSearchTruncated {
                        Image(systemName: "info.circle")
                            .font(.system(size: metrics.detailSize * 0.8))
                            .accessibilityLabel(Text("The indexed message was truncated"))
                    }
                }
            } else if let job = row.runningJob {
                AttachedJobLine(job: job)
            } else {
                // Keep the same text line height when metadata is missing,
                // so the row height does not jump.
                Text(verbatim: detailText ?? " ")
                    .lineLimit(1)
                    .accessibilityHidden(detailText == nil)
            }
            Spacer(minLength: 8)
            if let pullRequest = row.pullRequest {
                pullRequestBadge(pullRequest)
            }
            if row.showsWorkSpinner {
                // Drawn, not a UIKit ProgressView: the system control stops
                // animating when a List cell is reconfigured, which is why
                // the old indicator looked stuck on many rows.
                SessionSpinner(color: spinnerColor, lineWidth: max(1.3, metrics.statusSlotSize * 0.11))
                    .frame(width: metrics.statusSlotSize, height: metrics.statusSlotSize)
                    .fixedSize()
                    .layoutPriority(1)
            }
            if isArchived {
                Image(systemName: "archivebox")
                    .font(.system(size: metrics.detailSize * 0.9))
                    .frame(width: metrics.statusSlotSize, height: metrics.statusSlotSize)
                    .fixedSize()
                    .layoutPriority(1)
                    .accessibilityLabel(Text("Archived"))
            }
            // Unread is a semibold title plus an accent timestamp, not a
            // dot: the presence badge is the row's only dot.
            // Minute ticks redraw only this label, not the list.
            if !theme.hasCustomSkin || hasTitleBadge {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    Text(verbatim: formatRelativeAge(now: context.date, thenEpochMs: row.summary.updatedAt))
                }
                .font(.system(size: metrics.detailSize, weight: row.unread && !isArchived ? .semibold : .regular))
                .foregroundStyle(isArchived ? theme.textHint : (row.unread ? theme.link : theme.textSecondary))
                .monospacedDigit()
                .fixedSize()
            }
        }
        .font(.system(size: metrics.detailSize))
        .foregroundStyle(isArchived ? theme.textHint : theme.textSecondary)
    }

    /// Primary linked GitHub PR beside the attention slot. Read-only in the
    /// row (the list row owns the tap); the context menu opens the URL.
    private func pullRequestBadge(_ badge: PullRequestBadge) -> some View {
        Text(verbatim: "#\(badge.number)")
            .font(.system(size: metrics.detailSize * 0.9, weight: .medium))
            .foregroundStyle(pullRequestColor(badge.state))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(theme.surface, in: Capsule())
            .fixedSize()
            .layoutPriority(1)
            .accessibilityLabel(Text("Pull request #\(badge.number)"))
    }

    private func pullRequestColor(_ state: PullRequestBadgeState) -> Color {
        switch state {
        case .merged: return .purple
        case .closed, .draft: return theme.textSecondary
        case .failing: return theme.warning
        case .pending: return theme.accent
        case .ready: return theme.success
        case .linked: return theme.textSecondary
        }
    }

    /// Thinking rows get the green spinner; background-only work gets the
    /// blue one. Pending attention keeps its symbol beside the title and no
    /// longer suppresses the spinner — a working session can wait for an
    /// approval at the same time.
    private var spinnerColor: Color {
        row.summary.thinking ? theme.success : SessionPresenceBadge.backgroundWorkColor
    }

    /// Archived sessions stay in their directory section (so history remains
    /// reachable) but must not read as live. Web parity: desaturated icon,
    /// secondary title, hint-coloured detail/timestamp.
    private var isArchived: Bool {
        row.summary.metadata?.lifecycleState == "archived"
    }

    private var accessibilityState: Text {
        if isArchived { return Text("Archived") }
        return row.unread ? Text("Unread") : Text(verbatim: "")
    }

    private var detailText: String? {
        switch detail {
        case .projectMachine:
            let text = [row.project, row.machine]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            return text.isEmpty ? nil : text
        case .worktree:
            return row.worktree
        }
    }

    /// Keep the exact request count available to VoiceOver without adding
    /// another visible number or badge to every waiting conversation.
    private func statusAccessibilityText(_ status: SessionRowStatus) -> Text {
        let title = Text(LocalizedStringKey(status.titleKey))
        if status.count > 1 {
            return Text("\(title) · \(status.count) requests")
        }
        return title
    }
}

/// A running attached job on the row's second line (web `SessionRowSummary`
/// job line, without the bar): label, then remaining or percent, then
/// elapsed wall time — never an ETA. After 15 minutes without a heartbeat it
/// turns amber and says so instead of passing frozen progress off as live.
struct AttachedJobLine: View {
    @Environment(\.hapiTheme) private var theme
    let job: AttachedJob

    var body: some View {
        // Minute ticks: elapsed and stale age are minute-granular.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let nowMs = Int(context.date.timeIntervalSince1970 * 1000)
            let stale = job.isStale(nowMs: nowMs)
            Text(verbatim: Self.text(job, nowMs: nowMs))
                .lineLimit(1)
                .foregroundStyle(stale ? staleColor : theme.success)
        }
    }

    private var staleColor: Color {
        theme.isDark ? theme.warning : Color(hex: 0x9A6700)
    }

    static func text(_ job: AttachedJob, nowMs: Int) -> String {
        var parts = [job.label]
        let unit = job.unit.map { " \($0)" } ?? ""
        if let remaining = job.remaining {
            parts.append(String(format: String(localized: "%@ left"), formatJobQuantity(remaining) + unit))
        } else if let percent = job.percent, let done = job.done, let total = job.total {
            parts.append("\(percent)%")
            parts.append("\(formatJobQuantity(done))/\(formatJobQuantity(total))\(unit)")
        }
        if job.isStale(nowMs: nowMs) {
            parts.append(String(format: String(localized: "no heartbeat %@"),
                                formatCompactElapsed(ms: max(0, nowMs - job.heartbeatAt))))
        } else {
            parts.append(formatCompactElapsed(ms: max(0, nowMs - job.startedAt)))
        }
        return parts.joined(separator: " · ")
    }
}

/// Web presence badge (#2296) at native size: shape carries the state and
/// colour keeps its old meaning. Solid green = working, solid blue =
/// background tasks only (both pulse), green ring = connected and waiting,
/// power mark = stopped or archived. The background-coloured halo separates
/// it from the agent icon.
struct SessionPresenceBadge: View {
    @Environment(\.hapiTheme) private var theme
    let presence: SessionPresence
    let size: CGFloat

    /// Tailwind blue-400, web's background-work colour in both themes.
    static let backgroundWorkColor = Color(hex: 0x60A5FA)

    var body: some View {
        mark
            .frame(width: size, height: size)
            .padding(2)
            .background(Circle().fill(theme.hasCustomSkin ? theme.surface : theme.background))
            .accessibilityElement()
            .accessibilityLabel(Text(LocalizedStringKey(presence.titleKey)))
    }

    @ViewBuilder
    private var mark: some View {
        switch presence {
        case .working, .background:
            // SF Symbol so the system pulse animates it; the still marks
            // (ring, power) never run an animation.
            Image(systemName: "circle.fill")
                .resizable()
                .foregroundStyle(presence == .working ? theme.success : Self.backgroundWorkColor)
                .symbolEffect(.pulse, options: .repeating, isActive: presence.pulses)
        case .waiting:
            Circle()
                .strokeBorder(theme.success, lineWidth: max(1.5, size * 0.2))
        case .stopped:
            // Drawn heavier than the other symbols: it renders at ~9pt.
            Image(systemName: "power")
                .font(.system(size: size, weight: .heavy))
                .foregroundStyle(theme.textHint)
        }
    }
}

// MARK: - Rename / delete copy (shared by the list and the chat menu)

enum SessionNameRules {
    /// Hub `PATCH /sessions/:id` accepts 1–255 characters.
    static func isValid(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed.utf16.count <= 255
    }

    static func deleteMessage(title: String) -> String {
        String(format: String(localized: "Delete “%@”? This can't be undone."), title)
    }
}

// MARK: - Recent-directory chip (used by NewSessionView)

struct FilterChip: View {
    let label: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.footnote)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    selected
                        ? AnyShapeStyle(.tint.opacity(0.18))
                        : AnyShapeStyle(Color.secondary.opacity(0.12)),
                    in: Capsule()
                )
                .foregroundStyle(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Mac windows get the native sidebar list (vibrant background, rounded
/// accent selection, hover); touch layouts keep the plain list.
private struct PlatformSessionListStyle: ViewModifier {
    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        content.listStyle(.sidebar)
        #else
        content.listStyle(.plain)
        #endif
    }
}

/// Presented on demand (not inside any row's context-menu builder): building
/// a menu per row forced every cell to rebuild it on each render, which made
/// scrolling janky on large hubs. A sheet is created only when the user taps
/// "Add to Group".
private struct GroupPickerSheet: View {
    let names: [String]
    let current: String?
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    private var trimmedNewName: String {
        newName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            List {
                if !names.isEmpty {
                    Section("Existing groups") {
                        ForEach(names, id: \.self) { name in
                            Button {
                                onSelect(name)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(verbatim: name)
                                    Spacer(minLength: 8)
                                    if name == current {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(.tint)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                        }
                    }
                }
                Section("New group") {
                    TextField("Group name", text: $newName)
                    Button("Create") {
                        onSelect(trimmedNewName)
                        dismiss()
                    }
                    .disabled(trimmedNewName.isEmpty)
                }
            }
            .navigationTitle("Choose Group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
