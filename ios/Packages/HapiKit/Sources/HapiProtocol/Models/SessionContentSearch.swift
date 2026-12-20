import Foundation

/// One message hit from the hub's opt-in content search
/// (`SessionContentMatch`, `shared/src/apiTypes.ts`).
public struct SessionContentMatch: Codable, Equatable, Identifiable, Sendable {
    public var messageId: String
    /// `user` or `assistant`.
    public var role: String
    public var seq: Int
    public var createdAt: Int
    /// Hub-composed surrounding text (markup stripped, bounded).
    public var snippet: String
    /// The indexed message exceeded the search index budget.
    public var truncated: Bool

    public var id: String { messageId }

    public init(
        messageId: String,
        role: String,
        seq: Int,
        createdAt: Int,
        snippet: String,
        truncated: Bool
    ) {
        self.messageId = messageId
        self.role = role
        self.seq = seq
        self.createdAt = createdAt
        self.snippet = snippet
        self.truncated = truncated
    }
}

public struct SessionContentSearchResult: Codable, Equatable, Sendable {
    public var session: SessionSummary
    public var match: SessionContentMatch

    public init(session: SessionSummary, match: SessionContentMatch) {
        self.session = session
        self.match = match
    }
}

/// `POST /api/sessions/content-search` (`SessionContentSearchResponse`).
public struct SessionContentSearchResponse: Codable, Equatable, Sendable {
    public var results: [SessionContentSearchResult]
    /// True when the query may miss content omitted by an indexing
    /// optimization (the list surfaces a hint rather than hiding results).
    public var hasPotentiallyIncompleteResults: Bool

    public init(
        results: [SessionContentSearchResult],
        hasPotentiallyIncompleteResults: Bool
    ) {
        self.results = results
        self.hasPotentiallyIncompleteResults = hasPotentiallyIncompleteResults
    }
}
