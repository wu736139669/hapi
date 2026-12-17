import Foundation
import HapiProtocol

/// Owner-only dashboard endpoints (A-M4d). Both answer `403` unless the JWT
/// namespace is `default`
/// (`docs/api/client-contract/rest.md#usage--storage-owner-only`).
extension APIClient {
    /// `GET /api/usage/summary?range=7d|30d|all&timeZone=<IANA>` — token-usage
    /// dashboard aggregates. The hub validates `timeZone` (400 when invalid)
    /// and buckets `daily` by that zone's calendar days.
    public func usageSummary(
        range: String = "7d",
        timeZone: String = "UTC",
        includeSessions: Bool = false
    ) async throws -> UsageSummaryResponse {
        var query = [
            URLQueryItem(name: "range", value: range),
            URLQueryItem(name: "timeZone", value: timeZone),
        ]
        if includeSessions {
            query.append(URLQueryItem(name: "includeSessions", value: "1"))
        }
        return try await request(.get, "/api/usage/summary", query: query)
    }

    /// `GET /api/usage/quotas?refresh=1` — CLI account quotas across online machines.
    public func usageQuotas(refresh: Bool = false) async throws -> UsageQuotasResponse {
        var query: [URLQueryItem] = []
        if refresh {
            query.append(URLQueryItem(name: "refresh", value: "1"))
        }
        return try await request(.get, "/api/usage/quotas", query: query)
    }

    /// `GET /api/usage/sessions/:sessionId` — cumulative token totals for one session.
    public func sessionUsage(sessionId: String) async throws -> SessionUsageResponse {
        try await request(.get, "/api/usage/sessions/\(encodePathComponent(sessionId))")
    }

    /// `GET /api/storage/sqlite` — hub db/wal/shm file sizes.
    public func sqliteStorageUsage() async throws -> SqliteStorageUsageResponse {
        try await request(.get, "/api/storage/sqlite")
    }
}
