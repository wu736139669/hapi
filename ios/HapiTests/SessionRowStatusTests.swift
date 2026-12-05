import HapiClient
import HapiProtocol
import XCTest
@testable import Hapi

@MainActor
final class SessionRowStatusTests: XCTestCase {
    func testAuthoritativeKindsDetermineAttentionWithoutGuessingFromTools() {
        let cases: [([PendingRequestKind], SessionRowStatus)] = [
            ([.input], .needsReply(7)),
            ([.permission], .needsApproval(7)),
            ([.input, .permission], .needsAttention(7)),
            ([.permission, .input], .needsAttention(7)),
            ([], .needsAttention(7)),
        ]
        for (kinds, expected) in cases {
            var summary = HomeFilterTestData.summary("a", machine: "mac")
            summary.pendingRequestsCount = 7
            summary.pendingRequestKinds = kinds
            // Deliberately misleading and capped: neither its length nor
            // its first tool can replace the authoritative total/kinds.
            summary.pendingRequests = [.init(id: "r", kind: .input, tool: "request_user_input", since: 0)]
            XCTAssertEqual(SessionRowStatus(summary: summary), expected)
            XCTAssertEqual(SessionRowStatus(summary: summary)?.count, 7)
        }
    }

    func testPendingSurvivesDisconnectionAndActivityStaysOnTheBadge() {
        var summary = HomeFilterTestData.summary("a", machine: nil)
        summary.thinking = true
        XCTAssertNil(SessionRowStatus(summary: summary), "Work is the presence badge, not an attention symbol")
        XCTAssertEqual(SessionPresence(summary: summary), .working)
        summary.pendingRequestsCount = 1
        summary.pendingRequestKinds = [.input]
        XCTAssertEqual(SessionRowStatus(summary: summary), .needsReply(1))
        XCTAssertEqual(SessionPresence(summary: summary), .working, "A request does not hide the working badge")
        summary.active = false
        XCTAssertEqual(SessionRowStatus(summary: summary), .needsReply(1))
        XCTAssertEqual(SessionPresence(summary: summary), .stopped, "Stale thinking does not imply activity")
        summary.pendingRequestsCount = 0
        XCTAssertNil(SessionRowStatus(summary: summary), "Stale kinds do not imply a pending request")
    }

    /// Web #2296: every state has its own mark, none is an absent badge.
    func testPresenceGivesEveryStateItsOwnMark() {
        var summary = HomeFilterTestData.summary("a", machine: nil)
        XCTAssertEqual(SessionPresence(summary: summary), .waiting)
        summary.backgroundTaskCount = 2
        XCTAssertEqual(SessionPresence(summary: summary), .background)
        summary.thinking = true
        XCTAssertEqual(SessionPresence(summary: summary), .working, "A turn outranks background tasks")
        summary.active = false
        XCTAssertEqual(SessionPresence(summary: summary), .stopped)
        summary.thinking = false
        XCTAssertEqual(SessionPresence(summary: summary), .stopped, "Background counts need a connected CLI")
        XCTAssertEqual([SessionPresence.working, .background, .waiting, .stopped].map(\.pulses),
                       [true, true, false, false])
    }

    /// Work that outlives the agent keeps the row live (web #1404 / #2296).
    func testRunningAttachedJobIsWorkEvenWhenTheAgentIsGone() {
        var summary = HomeFilterTestData.summary("a", machine: nil)
        summary.active = false
        summary.attachedJob = AttachedJob(key: "k", label: "Import", heartbeatAt: 0, startedAt: 0, updatedAt: 0)
        XCTAssertEqual(SessionPresence(summary: summary), .working)
        summary.active = true
        XCTAssertEqual(SessionPresence(summary: summary), .working)
        summary.backgroundTaskCount = 1
        XCTAssertEqual(SessionPresence(summary: summary), .background, "Same precedence as web")
        summary.backgroundTaskCount = 0
        summary.active = false
        summary.attachedJob?.status = .completed
        XCTAssertEqual(SessionPresence(summary: summary), .stopped, "A finished job is not work")
    }

    func testAttachedJobLineSaysProgressAndElapsedAndAdmitsStaleness() {
        let minute = 60_000
        var job = AttachedJob(key: "k", label: "Import", done: 12, total: 30, unit: "files",
                              heartbeatAt: 0, startedAt: 0, updatedAt: 0)
        job.heartbeatAt = 184 * minute
        XCTAssertEqual(AttachedJobLine.text(job, nowMs: 185 * minute),
                       "Import · 40% · 12/30 files · 3h 5m")
        job.remaining = 18
        job.heartbeatAt = 5 * minute
        XCTAssertEqual(AttachedJobLine.text(job, nowMs: 5 * minute), "Import · 18 files left · 5m",
                       "Remaining wins, as on web")
        job.remaining = nil
        job.total = nil
        job.heartbeatAt = 0
        XCTAssertEqual(AttachedJobLine.text(job, nowMs: 0), "Import · <1m")
        XCTAssertEqual(AttachedJobLine.text(job, nowMs: 20 * minute), "Import · no heartbeat 20m",
                       "A frozen job is not passed off as live")
    }

    func testReadingDoesNotResolveAttentionAndResolutionKeepsTheProject() async throws {
        var summary = HomeFilterTestData.summary("a", machine: "mac")
        summary.metadata?.summary = .init(text: "Keep the session context visible")
        summary.contentRevision = 1
        summary.pendingRequestsCount = 2
        summary.pendingRequestKinds = [.permission]
        let sessions = HomeFilterTestSessions([summary])
        let model = HomeFilterTestData.model(sessions: sessions)
        XCTAssertTrue(model.rows[0].unread)
        XCTAssertEqual(model.rows[0].status, .needsApproval(2))

        model.markAllRead()
        try await Task.sleep(for: .milliseconds(30))
        XCTAssertFalse(model.rows[0].unread)
        XCTAssertEqual(model.rows[0].status, .needsApproval(2))
        XCTAssertEqual(model.rows[0].project, "workspace/hapi")

        sessions.sessions[0].pendingRequestsCount = 0
        sessions.sessions[0].pendingRequestKinds = []
        XCTAssertNil(model.rows[0].status)
        XCTAssertEqual(model.rows[0].project, "workspace/hapi")
        sessions.sessions[0].thinking = true
        XCTAssertNil(model.rows[0].status)
        XCTAssertEqual(model.rows[0].presence, .working)
        sessions.sessions[0].updatedAt += 1
        XCTAssertFalse(model.rows[0].unread, "Metadata changes do not create unread output")
    }

    func testMissingMetadataDoesNotCreatePlaceholderContent() {
        var summary = HomeFilterTestData.summary("a", machine: nil)
        summary.metadata = nil
        let model = HomeFilterTestData.model(sessions: HomeFilterTestSessions([summary]))
        XCTAssertNil(model.rows[0].status)
        XCTAssertNil(model.rows[0].project)
    }

    /// Working rows keep their spinner while a pending approval is shown;
    /// web draws both (spinner in the meta cluster, request symbol by the
    /// title).
    func testWorkSpinnerCoexistsWithAttentionAndIgnoresDisconnection() {
        func row(_ summary: SessionSummary) -> SessionRowUI {
            SessionRowUI(
                summary: summary, title: "t", project: nil, machine: nil, worktree: nil,
                flavor: nil, unread: false, shared: false,
                contentSnippet: nil, contentSearchTruncated: false
            )
        }
        var summary = HomeFilterTestData.summary("a", machine: nil)
        summary.thinking = true
        summary.pendingRequestsCount = 1
        summary.pendingRequestKinds = [.permission]
        XCTAssertEqual(row(summary).status, .needsApproval(1))
        XCTAssertTrue(row(summary).showsWorkSpinner)
        summary.thinking = false
        summary.backgroundTaskCount = 2
        XCTAssertTrue(row(summary).showsWorkSpinner)
        summary.backgroundTaskCount = 0
        XCTAssertFalse(row(summary).showsWorkSpinner)
        summary.active = false
        summary.backgroundTaskCount = 3
        XCTAssertFalse(row(summary).showsWorkSpinner,
                       "A disconnected session's stale background count is not work")
    }

    /// Web `getGroupDisplayName`: the last two path components, so the row's
    /// second line reads like the H5 sidebar (`Projects/hapi`).
    func testProjectLabelIsTheLastTwoPathComponentsIncludingWorktreesAndWindowsPaths() {
        var summary = HomeFilterTestData.summary("a", machine: "mac")
        XCTAssertEqual(SessionListModel.projectLabel(summary), "workspace/hapi")
        summary.metadata?.path = "/workspace/Projects/hapi"
        XCTAssertEqual(SessionListModel.projectLabel(summary), "Projects/hapi")
        summary.metadata?.path = "C:\\workspace\\hapi\\"
        XCTAssertEqual(SessionListModel.projectLabel(summary), "workspace/hapi")
        summary.metadata?.path = "/tmp/checkouts/generated-branch"
        summary.metadata?.worktree = .init(basePath: "/workspace/moras-orbit", branch: "feature", name: "generated-branch")
        XCTAssertEqual(SessionListModel.projectLabel(summary), "workspace/moras-orbit",
                       "The owning project wins over the temporary checkout name")
        summary.metadata?.worktree = nil
        summary.metadata?.path = "/"
        XCTAssertNil(SessionListModel.projectLabel(summary))
        summary.metadata?.path = "hapi"
        XCTAssertEqual(SessionListModel.projectLabel(summary), "hapi")
    }

    func testRelativeAgeUsesTheH5Buckets() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let ms = Int(now.timeIntervalSince1970 * 1000)
        func bucket(_ offsetMs: Int) -> RelativeAgeBucket {
            RelativeAgeBucket(now: now, thenEpochMs: ms - offsetMs)
        }
        XCTAssertEqual(bucket(30_000), .justNow)
        XCTAssertEqual(bucket(5 * 60_000), .minutes(5))
        XCTAssertEqual(bucket(10 * 3_600_000), .hours(10))
        XCTAssertEqual(bucket(2 * 86_400_000), .days(2))
        // Seconds are accepted, like the web (`value < 1e12` ⇒ seconds).
        XCTAssertEqual(RelativeAgeBucket(now: now, thenEpochMs: ms / 1000 - 5 * 60), .minutes(5))
        // A week or older shows the absolute day, as on web.
        XCTAssertEqual(bucket(8 * 86_400_000), .absolute)
        let old = formatRelativeAge(now: now, thenEpochMs: ms - 8 * 86_400_000)
        XCTAssertEqual(old.count, 10, "Expected yyyy/MM/dd, got \(old)")
        XCTAssertTrue(old.hasPrefix("20"), "Expected yyyy/MM/dd, got \(old)")
    }

    func testStatusCopyIsHumanFacing() {
        XCTAssertEqual(SessionRowStatus.needsReply(1).titleKey, "Needs reply")
        XCTAssertEqual(SessionRowStatus.needsApproval(2).titleKey, "Needs approval")
        XCTAssertEqual(SessionRowStatus.needsAttention(7).titleKey, "Needs attention")
        XCTAssertEqual(SessionPresence.working.titleKey, "Running")
        XCTAssertEqual(SessionPresence.background.titleKey, "Background tasks running")
        XCTAssertEqual(SessionPresence.waiting.titleKey, "Connected")
        XCTAssertEqual(SessionPresence.stopped.titleKey, "Stopped")
    }
}
