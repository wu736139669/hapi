import HapiClient
import HapiProtocol
import HapiUI
import Observation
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
///   (a running attached job takes the project's place; under a project header the project
///   gives way to a worktree or group summary). No preview, todo progress,
///   machine/path details or spinners. Disconnected rows are not dimmed;
/// - swipe actions: leading pin/mark-read, trailing archive or delete/reopen;
/// - long-press context menu → rename, pin (none/project/global), then
///   archive for active sessions or reopen/delete for inactive ones (web
///   `SessionActionMenu`), with optimistic store updates; failures land in
///   an alert.
struct SessionListView: View {
    @Environment(\.hapiTheme) private var theme
    @Environment(DisplayPrefs.self) private var displayPrefs
    @Environment(\.scenePhase) private var scenePhase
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
    @State private var dissolveTarget: GroupDissolvePrompt?
    /// Grouped rows kept while a pushed chat covers the list.
    @State private var frozenSnapshot: SessionListSectionSnapshot?
    /// Snapshot held while the user is actively dragging/decelerating the list,
    /// so background SSE churn never triggers mid-scroll diffing/hitches.
    @State private var scrollFrozenSnapshot: SessionListSectionSnapshot?
    /// Per-section overrides; nil means use the section's default. Kept
    /// in-memory like the web sidebar.
    @State private var collapseOverrides: [String: Bool] = [:]
    @State private var hasAppeared = false
    /// Single minute-granular clock shared by all visible row timestamps and
    /// attached-job labels, replacing per-row `TimelineView` timers.
    @State private var timeClock = RelativeTimeClock()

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
        listLifecycleBody
            .alert(
                model.actionErrorTitle ?? String(localized: "Action failed"),
                isPresented: Binding(
                    get: { model.actionError != nil },
                    set: { presented in
                        if !presented {
                            model.actionError = nil
                            model.actionErrorTitle = nil
                        }
                    }
                )
            ) {
                Button("OK") {
                    model.actionError = nil
                    model.actionErrorTitle = nil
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
            .alert(
                "Dissolve group",
                isPresented: Binding(
                    get: { dissolveTarget != nil },
                    set: { if !$0 { dissolveTarget = nil } }
                ),
                presenting: dissolveTarget
            ) { prompt in
                Button("Archive", role: .destructive) {
                    model.dissolveGroup(leaderId: prompt.leaderId)
                }
                Button("Cancel", role: .cancel) {}
            } message: { prompt in
                Text(prompt.description)
            }
    }

    private var listLifecycleBody: some View {
        // Leaf timestamp labels own their minute-tick reads; the list itself
        // only changes with the data.
        Group {
            sessionList
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            SessionFilterBar(
                model: model,
                isFrozen: frozenSnapshot != nil,
                detailSize: metrics.detailSize,
                warningColor: theme.warning
            )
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
        .task {
            await timeClock.run()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { timeClock.refreshNow() }
        }
        .onChange(of: model.interactionVersion) { _, _ in
            scrollFrozenSnapshot = nil
        }
        .onChange(of: model.isRefreshing) { _, _ in
            scrollFrozenSnapshot = nil
        }
        .task(id: model.searchQuery) {
            await model.runContentSearch()
        }
        .refreshable {
            await model.refresh()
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
            let snapshot = frozenSnapshot ?? scrollFrozenSnapshot ?? model.sectionSnapshot
            KeyedContent(key: ListRenderKey(
                snapshot: snapshot,
                selectable: selection != nil,
                theme: theme,
                filters: model.filters,
                metrics: metrics,
                collapseOverrides: collapseOverrides,
                order: model.order,
                mutedSessionIds: PushCoordinator.shared.mutedSessionIds,
                contentHits: model.contentSearchResults,
                isSearchingContent: model.isSearchingContent
            )) {
                list(snapshot)
            }
            .equatable()
            .onAppear {
                frozenSnapshot = nil
                scrollFrozenSnapshot = nil
                timeClock.refreshNow()
                if hasAppeared {
                    // Returning from a chat unfreezes the live stores; only
                    // hit REST when global SSE is not live or initial load failed.
                    Task { await model.refreshIfNeededOnReturn() }
                } else {
                    hasAppeared = true
                }
            }
            .onDisappear {
                frozenSnapshot = model.sectionSnapshot
                scrollFrozenSnapshot = nil
            }
        }
    }

    private func list(_ snapshot: SessionListSectionSnapshot) -> some View {
        List(selection: selection) {
            if snapshot.searching {
                Section {
                    ForEach(Array(snapshot.rows.enumerated()), id: \.element.id) { index, row in
                        equatableRowWithMembers(
                            row,
                            snapshot: snapshot,
                            detail: .projectMachine,
                            panelPosition: .forIndex(index, count: snapshot.rows.count)
                        )
                    }
                }
                .listSectionSeparator(theme.hasCustomSkin ? .hidden : .automatic)
                .listSectionSeparator(.hidden, edges: .top)
            } else {
                ForEach(snapshot.sections) { section in
                    sectionView(section, snapshot: snapshot)
                }
            }
            if !model.contentSearchResults.isEmpty {
                Section {
                    ForEach(model.contentSearchResults) { hit in
                        contentSearchRow(hit)
                            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                            .listRowSeparatorTint(theme.divider)
                    }
                } header: {
                    compactSectionHeader("Matching Messages")
                }
                .listSectionSeparator(.hidden, edges: .top)
            } else if model.isSearchingContent && snapshot.rows.isEmpty {
                Section {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Searching messages…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 8)
                }
                .listSectionSeparator(.hidden, edges: .top)
            }
        }
        .modifier(PlatformSessionListStyle())
        .scrollContentBackground(theme.hasCustomSkin ? .hidden : .automatic)
        .background {
            if theme.hasCustomSkin {
                HapiCanvasBackground().ignoresSafeArea()
            }
        }
        .modifier(ScrollPhaseFreezeModifier { scrolling in
            if scrolling {
                if scrollFrozenSnapshot == nil && frozenSnapshot == nil {
                    scrollFrozenSnapshot = model.sectionSnapshot
                }
            } else if scrollFrozenSnapshot != nil {
                scrollFrozenSnapshot = nil
            }
        })
        // The default plain header height leaves a blank band between
        // Pinned and Recent; headers size to their compact text instead.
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
            if snapshot.rows.isEmpty && model.contentSearchResults.isEmpty && !model.isSearchingContent {
                emptyState
                    .allowsHitTesting(false) // keep the pull-to-refresh gesture
            }
        }
    }

    @ViewBuilder
    private func sectionView(
        _ section: SessionListSectionUI,
        snapshot: SessionListSectionSnapshot
    ) -> some View {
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
                                equatableRowWithMembers(
                                    row,
                                    snapshot: snapshot,
                                    detail: .projectMachine,
                                    panelPosition: .forIndex(index, count: bucket.rows.count)
                                )
                            }
                        }
                    } else if let bucket = section.buckets.first {
                        // One bucket only: the section header already names
                        // the state, so the extra status dot/label is noise.
                        ForEach(Array(bucket.rows.enumerated()), id: \.element.id) { index, row in
                            equatableRowWithMembers(
                                row,
                                snapshot: snapshot,
                                detail: .projectMachine,
                                panelPosition: .forIndex(index, count: bucket.rows.count)
                            )
                        }
                    }
                } else {
                    ForEach(Array(section.rows.enumerated()), id: \.element.id) { index, row in
                        equatableRowWithMembers(
                            row,
                            snapshot: snapshot,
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

    @ViewBuilder
    private func equatableRowWithMembers(
        _ row: SessionRowUI,
        snapshot: SessionListSectionSnapshot,
        detail: SessionRowDetail,
        panelPosition: HapiPanelPosition
    ) -> some View {
        let group = snapshot.groupSummaries[row.id]
        let canDissolve = snapshot.canDissolveLeaderIds.contains(row.id)
        let members = snapshot.expandedMembersByLeader[row.id] ?? []
        equatableRow(
            row,
            detail: detail,
            panelPosition: panelPosition,
            group: group,
            canDissolve: canDissolve
        )
        ForEach(members) { member in
            equatableMemberRow(member, detail: detail)
        }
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
        panelPosition: HapiPanelPosition,
        group: SessionGroupSummaryUI? = nil,
        canDissolve: Bool = false
    ) -> some View {
        let isMuted = PushCoordinator.shared.isSessionMuted(row.id)
        let membersBelow = group?.isExpanded == true
        return KeyedContent(key: RowRenderKey(
            row: row,
            detail: detail,
            metrics: metrics,
            selectable: selection != nil,
            theme: theme,
            isMuted: isMuted,
            panelPosition: panelPosition,
            group: group,
            memberIsLast: nil
        )) {
            rowCell(
                row,
                detail: detail,
                isMuted: isMuted,
                panelPosition: panelPosition,
                group: group,
                member: nil
            )
        }
        .equatable()
        .listRowInsets(theme.hasCustomSkin
            ? EdgeInsets(
                top: 0,
                leading: 12,
                bottom: panelPosition.isBottom && !membersBelow ? 4 : 0,
                trailing: 12
            )
            : EdgeInsets(
                top: metrics.rowVerticalInset,
                leading: 16,
                bottom: membersBelow ? Self.attachedLeaderBottomInset : metrics.rowVerticalInset,
                trailing: 16
            )
        )
        .listRowSeparator(theme.hasCustomSkin || membersBelow ? .hidden : .visible)
        .listRowSeparatorTint(theme.hasCustomSkin ? .clear : theme.divider)
        .listRowBackground(theme.hasCustomSkin ? Color.clear : nil)
        .swipeActions(edge: .leading) {
            leadingSwipeActions(row)
        }
        .swipeActions(edge: .trailing) {
            trailingSwipeActions(row)
        }
        .contextMenu {
            contextMenuActions(row, allowDissolveGroup: canDissolve)
        }
    }

    private func equatableMemberRow(
        _ member: SessionMemberRowUI,
        detail: SessionRowDetail
    ) -> some View {
        let isMuted = PushCoordinator.shared.isSessionMuted(member.row.id)
        let panelPosition: HapiPanelPosition = member.isLast ? .bottom : .middle
        return KeyedContent(key: RowRenderKey(
            row: member.row,
            detail: detail,
            metrics: metrics,
            selectable: selection != nil,
            theme: theme,
            isMuted: isMuted,
            panelPosition: panelPosition,
            group: nil,
            memberIsLast: member.isLast
        )) {
            rowCell(
                member.row,
                detail: detail,
                isMuted: isMuted,
                panelPosition: panelPosition,
                group: nil,
                member: member
            )
        }
        .equatable()
        .listRowInsets(theme.hasCustomSkin
            ? EdgeInsets(
                top: 0,
                leading: 24,
                bottom: member.isLast ? 4 : 0,
                trailing: 12
            )
            : EdgeInsets(
                top: Self.memberVerticalInset,
                leading: SessionRowView.memberLeading,
                bottom: member.isLast ? metrics.rowVerticalInset : Self.memberVerticalInset,
                trailing: 16
            )
        )
        .listRowSeparator(theme.hasCustomSkin ? .hidden : (member.isLast ? .automatic : .hidden), edges: .bottom)
        .listRowSeparatorTint(theme.hasCustomSkin ? .clear : theme.divider)
        .listRowBackground(theme.hasCustomSkin ? Color.clear : nil)
        .swipeActions(edge: .leading) {
            leadingSwipeActions(member.row)
        }
        .swipeActions(edge: .trailing) {
            trailingSwipeActions(member.row)
        }
        .contextMenu {
            contextMenuActions(member.row, allowDissolveGroup: false)
        }
    }

    private func rowCell(
        _ row: SessionRowUI,
        detail: SessionRowDetail,
        isMuted: Bool,
        panelPosition: HapiPanelPosition,
        group: SessionGroupSummaryUI?,
        member: SessionMemberRowUI?
    ) -> some View {
        Group {
            if selection != nil {
                NavigationLink(value: row.id) {
                    rowLabel(row, detail: detail, isMuted: isMuted, panelPosition: panelPosition, group: group, member: member)
                }
                .tag(row.id)
            } else {
                Button {
                    onOpenSession(row.id)
                } label: {
                    rowLabel(row, detail: detail, isMuted: isMuted, panelPosition: panelPosition, group: group, member: member)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private static var memberVerticalInset: CGFloat {
        #if targetEnvironment(macCatalyst)
        4
        #else
        8
        #endif
    }

    private static var attachedLeaderBottomInset: CGFloat {
        #if targetEnvironment(macCatalyst)
        2
        #else
        4
        #endif
    }

    private func contentSearchRow(_ hit: SessionContentSearchHit) -> some View {
        Button {
            onOpenSession(hit.session.id)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(verbatim: SessionListModel.sessionTitle(hit.session))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(hit.match.role == "user" ? String(localized: "You") : String(localized: "Agent"))
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
                Text(hit.match.snippet)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func compactSectionHeader(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(theme.textSecondary)
            .textCase(nil)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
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
        panelPosition: HapiPanelPosition,
        group: SessionGroupSummaryUI? = nil,
        member: SessionMemberRowUI? = nil
    ) -> some View {
        let onToggleGroup: (() -> Void)? = group.map { group in
            { model.toggleMemberList(leaderId: row.id, currentlyOpen: group.isExpanded) }
        }
        let memberPosition: SessionRowView.MemberPosition? = member.map { $0.isLast ? .last : .inner }
        return Group {
            if theme.hasCustomSkin {
                let accentColor = popAccentColor(for: row)
                let leadingPad: CGFloat = theme.skin == .animePop ? 13 : 11
                let dividerLeading = leadingPad + (metrics.iconSize + 6) + metrics.iconSpacing
                SessionRowView(
                    row: row,
                    metrics: metrics,
                    detail: detail,
                    timeClock: timeClock,
                    isMuted: isMuted,
                    popAccent: accentColor,
                    group: group,
                    onToggleGroup: onToggleGroup,
                    member: memberPosition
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
                SessionRowView(
                    row: row,
                    metrics: metrics,
                    detail: detail,
                    timeClock: timeClock,
                    isMuted: isMuted,
                    group: group,
                    onToggleGroup: onToggleGroup,
                    member: memberPosition
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
        }
    }

    @ViewBuilder
    private func contextMenuActions(_ row: SessionRowUI, allowDissolveGroup: Bool) -> some View {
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
        if allowDissolveGroup {
            Divider()
            Button(role: .destructive) {
                dissolveTarget = model.dissolvePrompt(forLeaderId: row.id)
            } label: {
                Label("Dissolve group", systemImage: "archivebox.circle")
            }
            .disabled(model.dissolvingLeaderIds.contains(row.id))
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

/// Visual-only equality key for a row: non-visual `SessionSummary` metadata
/// churn (`activeAt`, `todoProgress`, `model`, watermarks, etc.) never
/// invalidates the rendered row.
private struct RowRenderKey: Equatable {
    let id: String
    let title: String
    let project: String?
    let machine: String?
    let worktree: String?
    let flavorAssetName: String?
    let presence: SessionPresence
    let status: SessionRowStatus?
    let unread: Bool
    let shared: Bool
    let pullRequest: PullRequestBadge?
    let showsWorkSpinner: Bool
    let isArchived: Bool
    let updatedAt: Int
    let runningJob: AttachedJob?
    let contentSnippet: String?
    let contentSearchTruncated: Bool
    let detail: SessionRowDetail
    let metrics: SessionListMetrics
    let selectable: Bool
    let theme: HapiTheme
    let isMuted: Bool
    let panelPosition: HapiPanelPosition
    let group: SessionGroupSummaryUI?
    let memberIsLast: Bool?

    init(
        row: SessionRowUI,
        detail: SessionRowDetail,
        metrics: SessionListMetrics,
        selectable: Bool,
        theme: HapiTheme,
        isMuted: Bool,
        panelPosition: HapiPanelPosition,
        group: SessionGroupSummaryUI?,
        memberIsLast: Bool?
    ) {
        self.id = row.id
        self.title = row.title
        self.project = row.project
        self.machine = row.machine
        self.worktree = row.worktree
        self.flavorAssetName = row.flavorAssetName
        self.presence = row.presence
        self.status = row.status
        self.unread = row.unread
        self.shared = row.shared
        self.pullRequest = row.pullRequest
        self.showsWorkSpinner = row.showsWorkSpinner
        self.isArchived = row.summary.metadata?.lifecycleState == "archived"
        self.updatedAt = row.summary.updatedAt
        self.runningJob = row.runningJob
        self.contentSnippet = row.contentSnippet
        self.contentSearchTruncated = row.contentSearchTruncated
        self.detail = detail
        self.metrics = metrics
        self.selectable = selectable
        self.theme = theme
        self.isMuted = isMuted
        self.panelPosition = panelPosition
        self.group = group
        self.memberIsLast = memberIsLast
    }
}

/// Single minute-granular wall clock shared by all visible session rows so
/// cell reuse never instantiates/tears down per-row `TimelineView` timers.
@MainActor @Observable
final class RelativeTimeClock {
    private(set) var nowMs: Int = Int(Date().timeIntervalSince1970 * 1000)

    func refreshNow() {
        let current = Int(Date().timeIntervalSince1970 * 1000)
        if current / 60_000 != nowMs / 60_000 || abs(current - nowMs) >= 60_000 {
            nowMs = current
        }
    }

    func run() async {
        while !Task.isCancelled {
            let now = Date().timeIntervalSince1970
            let nextMinuteDelay = max(1, 60 - now.truncatingRemainder(dividingBy: 60))
            try? await Task.sleep(for: .seconds(nextMinuteDelay))
            guard !Task.isCancelled else { return }
            nowMs = Int(Date().timeIntervalSince1970 * 1000)
        }
    }
}

/// Isolated filter summary & reconciliation view so `SessionListView.body`
/// does not observe `machineFilterIds` or `filterSummary` while covered.
private struct SessionFilterBar: View {
    let model: SessionListModel
    let isFrozen: Bool
    let detailSize: CGFloat
    let warningColor: Color

    var body: some View {
        if !isFrozen {
            VStack(spacing: 0) {
                if let summary = model.filterSummary {
                    SessionFilterSummary(summary: summary, onClear: model.clearFilters)
                }
                if model.contentSearchIncomplete {
                    Text("Some matches may be missing for this query.")
                        .font(.system(size: detailSize))
                        .foregroundStyle(warningColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 4)
                }
            }
            .onChange(of: model.machineFilterIds, initial: true) { _, _ in
                model.reconcileFilters()
            }
        }
    }
}

private struct ScrollPhaseFreezeModifier: ViewModifier {
    let onScrollActiveChanged: (Bool) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollPhaseChange { _, newPhase in
                onScrollActiveChanged(newPhase == .interacting || newPhase == .decelerating)
            }
        } else {
            content
        }
    }
}

private struct ListRenderKey: Equatable {
    let snapshot: SessionListSectionSnapshot
    let selectable: Bool
    let theme: HapiTheme
    let filters: SessionListFilters
    let metrics: SessionListMetrics
    /// Without this, the equatable list wrapper reuses the old content and a
    /// header tap appears to do nothing until the next data update.
    let collapseOverrides: [String: Bool]
    let order: SessionListOrder
    let mutedSessionIds: Set<String>
    let contentHits: [SessionContentSearchHit]
    let isSearchingContent: Bool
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
    var timeClock: RelativeTimeClock? = nil
    var isMuted: Bool = false
    var popAccent: Color? = nil
    /// Set on a group leader: its member summary joins the detail line.
    var group: SessionGroupSummaryUI? = nil
    var onToggleGroup: (() -> Void)? = nil
    /// Set on a nested group member, which draws as a compact row.
    var member: MemberPosition? = nil

    enum MemberPosition {
        /// Hides its separator, so the members read as one block.
        case inner
        /// Its separator closes the group at the top-level inset.
        case last
    }

    /// Top-level row leading inset, which the member indent builds on.
    static let rowLeading: CGFloat = 16
    /// Members start under the leader's title (`16 + 30 icon + 12 spacing`):
    /// the indent marks them as nested.
    static let memberLeading: CGFloat = rowLeading + 30 + 12
    /// Member icons are 80% of a top-level icon (24pt at the default size).
    private static let memberIconScale: CGFloat = 0.8

    private var rowIconSize: CGFloat {
        member == nil ? metrics.iconSize : metrics.iconSize * Self.memberIconScale
    }

    /// Separators start under the text column, as in Mail and Messages; the
    /// last member's lines up with the top-level rows' to close the group.
    private var separatorLeading: CGFloat {
        switch member {
        case .last: Self.rowLeading + metrics.iconSize + metrics.iconSpacing - Self.memberLeading
        case .inner, nil: rowIconSize + metrics.iconSpacing
        }
    }

    /// Unread members of a folded group, rolled up onto the leader as in a
    /// Mail thread; an open group shows them on the member rows instead.
    private var foldedUnreadMembers: Int {
        guard let group, !group.isExpanded else { return 0 }
        return group.status.unread
    }

    private var showsUnread: Bool { (row.unread || foldedUnreadMembers > 0) && !isArchived }

    var body: some View {
        HStack(alignment: .center, spacing: metrics.iconSpacing) {
            agentIcon
            VStack(alignment: .leading, spacing: 3) {
                titleLine
                detailLine
            }
        }
        // Separators start under the text column, matching H5's inset hairline.
        .alignmentGuide(.listRowSeparatorLeading) { _ in separatorLeading }
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityState)
        .modifier(GroupToggleAccessibilityAction(group: group, onToggle: onToggleGroup))
        .accessibilityIdentifier("home.session.\(row.id)")
    }

    /// The agent owns the leading column; its presence badge carries the
    /// session state instead of dimming disconnected rows. H5 draws the
    /// brand mark bare on the row — no tile behind it.
    private var agentIcon: some View {
        AgentFlavorIconView(flavor: row.flavor, size: rowIconSize * (theme.hasCustomSkin ? 0.74 : 0.86))
            .hapiAvatarFrame(size: rowIconSize, tint: popAccent, isArchived: isArchived)
            // Archived rows read as clearly inactive: desaturated icon and a
            // quieter title/detail, like the web sidebar's archived treatment.
            .saturation(isArchived ? 0 : 1)
            .opacity(isArchived ? 0.55 : 1)
            .overlay(alignment: .bottomTrailing) {
                SessionPresenceBadge(presence: row.presence, size: metrics.iconSize * 0.3, theme: theme)
                    .offset(x: 2, y: 2)
            }
    }

    private var hasTitleBadge: Bool {
        row.status != nil
            || row.presence == .working
            || row.presence == .background
            || showsUnread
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
                    size: member == nil ? metrics.titleSize : metrics.titleSize * 0.9,
                    weight: showsUnread ? .semibold : (theme.hasCustomSkin ? .medium : .regular),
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
            } else if showsUnread {
                unreadBadge
                    .fixedSize()
                    .layoutPriority(1)
            } else if theme.hasCustomSkin {
                RelativeAgeLabel(clock: timeClock, updatedAtMs: row.summary.updatedAt)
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
    /// readable side by side. A group leader adds its member summary here.
    private var detailLine: some View {
        HStack(alignment: .center, spacing: 6) {
            HStack(alignment: .center, spacing: 4) {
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
                    AttachedJobLine(job: job, theme: theme, clock: timeClock)
                } else if group == nil || detailText != nil {
                    // Keep the same text line height when metadata is missing,
                    // so the row height does not jump.
                    Text(verbatim: detailText ?? " ")
                        .lineLimit(1)
                        .accessibilityHidden(detailText == nil)
                }
                if let group {
                    if row.contentSnippet != nil || row.runningJob != nil || detailText != nil {
                        Text(verbatim: "·")
                            .foregroundStyle(theme.textHint)
                    }
                    SessionGroupSummaryView(group: group, theme: theme, onToggle: onToggleGroup)
                        .layoutPriority(1)
                        .accessibilityIdentifier("home.group.members.\(row.id)")
                }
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
            // Minute ticks redraw only this leaf label, not the row or list.
            if !theme.hasCustomSkin || hasTitleBadge {
                RelativeAgeLabel(clock: timeClock, updatedAtMs: row.summary.updatedAt)
                    .font(.system(size: metrics.detailSize, weight: showsUnread ? .semibold : .regular))
                    .foregroundStyle(isArchived ? theme.textHint : (showsUnread ? theme.link : theme.textSecondary))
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
        if row.unread { return Text("Unread") }
        if foldedUnreadMembers > 0 { return Text("\(Int64(foldedUnreadMembers)) unread") }
        return Text(verbatim: "")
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

/// A group leader's member summary on its detail line: `2 members ·
/// 1 working ›`. Tapping it folds or unfolds the members; the rest of the
/// row still opens the leader. A borderless button keeps its own hit region
/// inside the row's button / navigation link.
///
/// Only `waiting` (needs the user) is coloured; routine activity already
/// shows on each icon badge and unread rolls up onto the leader's title.
/// An open group drops the counts, since its member rows show them.
/// Leaf timestamp view reading the shared `RelativeTimeClock`.
private struct RelativeAgeLabel: View {
    let clock: RelativeTimeClock?
    let updatedAtMs: Int

    var body: some View {
        let nowMs = clock?.nowMs ?? Int(Date().timeIntervalSince1970 * 1000)
        if let units = formatRelativeAgeUnits(deltaMs: nowMs - updatedAtMs) {
            Text(verbatim: units)
        } else {
            Text("now")
        }
    }
}

struct SessionGroupSummaryView: View {
    let group: SessionGroupSummaryUI
    let theme: HapiTheme
    let onToggle: (() -> Void)?

    var body: some View {
        if group.isExpandable, let onToggle {
            Button(action: onToggle) {
                label
                    // A taller hit target than the footnote line, without
                    // growing the row.
                    .padding(.vertical, Self.hitPadding)
                    .padding(.trailing, Self.hitPadding)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .padding(.vertical, -Self.hitPadding)
            .padding(.trailing, -Self.hitPadding)
            .accessibilityValue(group.isExpanded ? Text("Expanded") : Text("Collapsed"))
        } else {
            label
        }
    }

    private var label: some View {
        HStack(alignment: .center, spacing: 4) {
            summaryText
                .lineLimit(1)
            if group.isDissolving {
                ProgressView()
                    .controlSize(.mini)
            } else if group.isExpandable {
                // Down/up says "fold in place"; a trailing `›` would read as
                // navigation, which the rest of the row already does.
                Image(systemName: group.isExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(theme.textHint)
            }
        }
    }

    private var summaryText: Text {
        var text = Text("\(Int64(group.memberCount)) members")
            .foregroundStyle(theme.textSecondary)
        guard !group.isExpanded else { return text }
        let sep = Text(verbatim: " · ").foregroundStyle(theme.textHint)
        if group.status.waiting > 0 {
            let part = Text("\(Int64(group.status.waiting)) waiting").foregroundStyle(attentionColor)
            text = Text("\(text)\(sep)\(part)")
        }
        if group.status.working > 0 {
            let part = Text("\(Int64(group.status.working)) working").foregroundStyle(theme.textSecondary)
            text = Text("\(text)\(sep)\(part)")
        }
        return text
    }

    private var attentionColor: Color {
        theme.isDark ? theme.warning : Color(hex: 0x9A6700)
    }

    private static var hitPadding: CGFloat {
        #if targetEnvironment(macCatalyst)
        4
        #else
        10
        #endif
    }
}

/// The leader row is one combined accessibility element, so the member
/// fold is offered as a named action on it instead of a nested button.
private struct GroupToggleAccessibilityAction: ViewModifier {
    let group: SessionGroupSummaryUI?
    let onToggle: (() -> Void)?

    func body(content: Content) -> some View {
        if let group, group.isExpandable, let onToggle {
            content.accessibilityAction(named: group.isExpanded ? Text("Hide members") : Text("Show members")) {
                onToggle()
            }
        } else {
            content
        }
    }
}

/// A running attached job on the row's second line (web `SessionRowSummary`
/// job line, without the bar): label, then remaining or percent, then
/// elapsed wall time — never an ETA. After 15 minutes without a heartbeat it
/// turns amber and says so instead of passing frozen progress off as live.
struct AttachedJobLine: View {
    let job: AttachedJob
    let theme: HapiTheme
    var clock: RelativeTimeClock? = nil

    var body: some View {
        let nowMs = clock?.nowMs ?? Int(Date().timeIntervalSince1970 * 1000)
        let stale = job.isStale(nowMs: nowMs)
        Text(verbatim: Self.text(job, nowMs: nowMs))
            .lineLimit(1)
            .foregroundStyle(stale ? staleColor : theme.success)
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
    let presence: SessionPresence
    let size: CGFloat
    let theme: HapiTheme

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
