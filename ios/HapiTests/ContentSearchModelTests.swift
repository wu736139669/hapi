import HapiClient
import XCTest
@testable import Hapi
@testable import HapiProtocol

@MainActor
final class ContentSearchModelTests: XCTestCase {
    private actor Probe {
        private(set) var queries: [String] = []
        private(set) var idLists: [[String]] = []

        func record(query: String, ids: [String]) {
            queries.append(query)
            idLists.append(ids)
        }
    }

    private func waitUntil(
        _ condition: @escaping @MainActor () -> Bool
    ) async throws {
        for _ in 0..<60 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("condition did not settle")
    }

    func testContentScopeScopesTheRequestAndRendersServerOrder() async throws {
        let sessions = HomeFilterTestSessions([
            HomeFilterTestData.summary("a", machine: "mac"),
            HomeFilterTestData.summary("b", machine: "mac"),
            HomeFilterTestData.summary("c", machine: "debian"),
        ])
        let probe = Probe()
        let matchA = SessionContentMatch(
            messageId: "m-a",
            role: "user",
            seq: 10,
            createdAt: 100,
            snippet: "…needle in a…",
            truncated: false
        )
        let matchB = SessionContentMatch(
            messageId: "m-b",
            role: "assistant",
            seq: 20,
            createdAt: 200,
            snippet: "…needle in b…",
            truncated: true
        )
        let response = SessionContentSearchResponse(
            results: [
                SessionContentSearchResult(
                    session: HomeFilterTestData.summary("b", machine: "mac"),
                    match: matchB
                ),
                SessionContentSearchResult(
                    session: HomeFilterTestData.summary("a", machine: "mac"),
                    match: matchA
                ),
            ],
            hasPotentiallyIncompleteResults: false
        )
        let model = SessionListModel(
            sessionStore: sessions,
            machineStore: HomeFilterTestMachines(),
            lastSeenStore: LastSeenStore(),
            hubUrl: "test",
            contentSearch: { query, ids in
                await probe.record(query: query, ids: ids)
                return response
            }
        )

        model.searchScope = .content
        model.searchQuery = "needle"
        try await waitUntil { !model.contentSearchLoading && model.contentSearchResponse != nil }

        let recorded = await probe.queries
        XCTAssertEqual(recorded, ["needle"])
        let ids = await probe.idLists.first ?? []
        XCTAssertEqual(Set(ids), ["a", "b", "c"])
        XCTAssertEqual(model.rows.map(\.id), ["b", "a"], "Server relevance order wins")
        XCTAssertEqual(model.rows.first?.contentSnippet, "…needle in b…")
        XCTAssertEqual(model.rows.first?.contentSearchTruncated, true)
        XCTAssertEqual(model.contentSearchMatch(for: "a")?.messageId, "m-a")
        XCTAssertTrue(model.isSearching)

        // Back to metadata scope: the hub search state is discarded.
        model.searchScope = .metadata
        XCTAssertNil(model.contentSearchResponse)
        XCTAssertNil(model.contentSearchMatch(for: "a"))
        model.searchQuery = ""
        XCTAssertFalse(model.isSearching)
    }

    func testContentScopeScopesTheRequestToTheActiveMachineFilter() async throws {
        let sessions = HomeFilterTestSessions([
            HomeFilterTestData.summary("a", machine: "mac"),
            HomeFilterTestData.summary("b", machine: "debian"),
        ])
        let probe = Probe()
        let model = SessionListModel(
            sessionStore: sessions,
            machineStore: HomeFilterTestMachines(),
            lastSeenStore: LastSeenStore(),
            hubUrl: "test",
            contentSearch: { query, ids in
                await probe.record(query: query, ids: ids)
                return SessionContentSearchResponse(
                    results: [],
                    hasPotentiallyIncompleteResults: false
                )
            }
        )
        model.selectMachine("mac")
        model.searchScope = .content
        model.searchQuery = "needle"
        try await waitUntil { !model.contentSearchLoading }

        let ids = await probe.idLists.first ?? []
        XCTAssertEqual(ids, ["a"])
        XCTAssertTrue(model.rows.isEmpty)
    }
}
