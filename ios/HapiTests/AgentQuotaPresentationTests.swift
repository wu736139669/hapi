import XCTest
@testable import Hapi
@testable import HapiProtocol

final class AgentQuotaPresentationTests: XCTestCase {
    private func account(
        agent: String = "claude",
        status: String = "ok",
        buckets: [AgentQuotaBucket]
    ) -> AgentQuotaAccount {
        AgentQuotaAccount(
            agent: agent,
            available: true,
            status: status,
            buckets: buckets,
            updatedAt: 1
        )
    }

    private func bucket(_ id: String, window: String?, group: String? = nil) -> AgentQuotaBucket {
        AgentQuotaBucket(
            id: id,
            label: id,
            group: group,
            window: window,
            usedPercent: 42,
            remainingPercent: 58
        )
    }

    func testSelectsTheAgentFiveHourAndWeeklyWindowsInOrder() {
        let response = AgentQuotasResponse(
            accounts: [account(buckets: [
                bucket("weekly", window: "weekly"),
                bucket("grouped", window: "5h", group: "opus"),
                bucket("five-hour", window: "5h")
            ])],
            fetchedAt: 1
        )
        let buckets = AgentQuotaPresentation.buckets(in: response, flavor: "claude")
        XCTAssertEqual(buckets.map(\.id), ["five-hour", "weekly"])
    }

    func testHidesNonOKAccountsAndOtherFlavors() {
        let failed = AgentQuotasResponse(
            accounts: [account(status: "unauthenticated", buckets: [bucket("5h", window: "5h")])],
            fetchedAt: 1
        )
        XCTAssertTrue(AgentQuotaPresentation.buckets(in: failed, flavor: "claude").isEmpty)
        XCTAssertTrue(AgentQuotaPresentation.buckets(in: failed, flavor: "codex").isEmpty)
        XCTAssertTrue(AgentQuotaPresentation.buckets(in: nil, flavor: "claude").isEmpty)
    }

    func testCompactCountdownKeepsTheTwoLargestUnits() {
        XCTAssertEqual(AgentQuotaPresentation.compactCountdown(ms: (2 * 24 + 14) * 60 * 60_000), "2d14h")
        XCTAssertEqual(AgentQuotaPresentation.compactCountdown(ms: 48 * 60 * 60_000), "2d")
        XCTAssertEqual(AgentQuotaPresentation.compactCountdown(ms: (2 * 60 + 13) * 60_000), "2h13m")
        XCTAssertEqual(AgentQuotaPresentation.compactCountdown(ms: 3 * 60 * 60_000), "3h")
        XCTAssertEqual(AgentQuotaPresentation.compactCountdown(ms: 35 * 60_000), "35m")
        XCTAssertEqual(AgentQuotaPresentation.compactCountdown(ms: 0), "1m")
    }

    func testShortWindowLabels() {
        XCTAssertEqual(AgentQuotaPresentation.shortWindow("weekly"), "7d")
        XCTAssertEqual(AgentQuotaPresentation.shortWindow("5h"), "5h")
        XCTAssertEqual(AgentQuotaPresentation.shortWindow("monthly"), "monthly")
        XCTAssertNil(AgentQuotaPresentation.shortWindow(nil))
    }
}
