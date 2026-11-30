import XCTest
@testable import Hapi
@testable import HapiProtocol

final class PullRequestBadgeTests: XCTestCase {
    private func ref(
        openState: String? = "open",
        checks: String? = nil,
        merge: String? = nil
    ) -> ExternalRef {
        ExternalRef(
            kind: "github_pr",
            repo: "tiann/hapi",
            number: 1163,
            url: "https://github.com/tiann/hapi/pull/1163",
            role: "primary",
            source: "user",
            openState: openState,
            checks: checks,
            merge: merge
        )
    }

    func testTerminalOpenStateWinsOverForgeHealth() {
        XCTAssertEqual(PullRequestBadge(ref(openState: "merged", checks: "fail", merge: "conflicting"))?.state, .merged)
        XCTAssertEqual(PullRequestBadge(ref(openState: "closed"))?.state, .closed)
        XCTAssertEqual(PullRequestBadge(ref(openState: "draft"))?.state, .draft)
    }

    func testForgeHealthPrecedence() {
        XCTAssertEqual(PullRequestBadge(ref(checks: "fail"))?.state, .failing)
        XCTAssertEqual(PullRequestBadge(ref(merge: "conflicting"))?.state, .failing)
        XCTAssertEqual(PullRequestBadge(ref(merge: "blocked"))?.state, .failing)
        XCTAssertEqual(PullRequestBadge(ref(checks: "pending"))?.state, .pending)
        XCTAssertEqual(PullRequestBadge(ref(merge: "behind"))?.state, .pending)
        XCTAssertEqual(PullRequestBadge(ref(checks: "pass", merge: "clean"))?.state, .ready)
        XCTAssertEqual(PullRequestBadge(ref())?.state, .linked)
    }

    func testBadgeRequiresAResolvableIdentityAndFormatsTheReference() {
        XCTAssertNil(PullRequestBadge(nil))
        XCTAssertNil(PullRequestBadge(ExternalRef(kind: "github_pr", role: "primary")))
        let badge = PullRequestBadge(ref())
        XCTAssertEqual(badge?.reference, "tiann/hapi#1163")
        let noRepo = PullRequestBadge(ExternalRef(
            kind: "github_pr",
            number: 7,
            url: "https://example.com/pull/7",
            role: "primary"
        ))
        XCTAssertEqual(noRepo?.reference, "#7")
    }

    func testNonPrimaryOrUnknownKindsAreIgnored() {
        let secondary = ExternalRef(kind: "github_pr", number: 1, url: "https://x/1", role: "secondary")
        XCTAssertFalse(secondary.isPrimaryGithubPullRequest)
        let future = ExternalRef(kind: "linear_issue", number: 1, url: "https://x/1", role: "primary")
        XCTAssertFalse(future.isPrimaryGithubPullRequest)
    }
}
