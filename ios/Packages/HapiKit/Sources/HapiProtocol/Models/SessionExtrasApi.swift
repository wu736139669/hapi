import Foundation

// MARK: - Content Search (`GET /api/sessions/content-search` & `/:id/content-search`)

public struct SessionContentSearchHit: Codable, Equatable, Identifiable, Sendable {
    public let session: SessionSummary
    public let match: SessionContentMatch

    public var id: String { "\(session.id):\(match.messageId)" }

    public init(session: SessionSummary, match: SessionContentMatch) {
        self.session = session
        self.match = match
    }
}

public struct SessionsContentSearchResponse: Codable, Equatable, Sendable {
    public let results: [SessionContentSearchHit]
    public let hasPotentiallyIncompleteResults: Bool

    public init(results: [SessionContentSearchHit], hasPotentiallyIncompleteResults: Bool = false) {
        self.results = results
        self.hasPotentiallyIncompleteResults = hasPotentiallyIncompleteResults
    }
}

public struct SessionContentMatchesResponse: Codable, Equatable, Sendable {
    public let matches: [SessionContentMatch]
    public let total: Int
    public let hasPotentiallyIncompleteResults: Bool

    public init(matches: [SessionContentMatch], total: Int, hasPotentiallyIncompleteResults: Bool = false) {
        self.matches = matches
        self.total = total
        self.hasPotentiallyIncompleteResults = hasPotentiallyIncompleteResults
    }
}

// MARK: - External Refs & PR Chip (`GET /api/sessions/:id/external-refs`)

public struct SessionExternalRefsResponse: Codable, Equatable, Sendable {
    public let externalRefs: [ExternalRef]

    public init(externalRefs: [ExternalRef]) {
        self.externalRefs = externalRefs
    }
}

/// Presentation tone matching `shared/src/prChipDisplay.ts`.
public enum PrChipTone: String, Equatable, Sendable {
    case ok
    case pending
    case needsWork = "needs_work"
    case merged
    case muted
    case unknown
}

/// Resolved GitHub PR chip metadata for display above the chat composer.
public struct PrChipDisplay: Equatable, Sendable {
    public let repo: String
    public let number: Int
    public let url: String
    public let label: String?
    public let tone: PrChipTone
    public let stale: Bool

    public init(
        repo: String,
        number: Int,
        url: String,
        label: String?,
        tone: PrChipTone,
        stale: Bool
    ) {
        self.repo = repo
        self.number = number
        self.url = url
        self.label = label
        self.tone = tone
        self.stale = stale
    }

    public static let defaultStaleMs = 2 * 60 * 60 * 1_000

    /// Pick the primary GitHub PR ref (or first GitHub PR ref if none marked primary).
    public static func primary(
        from refs: [ExternalRef],
        staleMs: Int = defaultStaleMs,
        nowMs: Int = Int(Date().timeIntervalSince1970 * 1_000)
    ) -> PrChipDisplay? {
        let prs = refs.filter { $0.kind == "github_pr" }
        guard let chosen = prs.first(where: { $0.role == "primary" }) ?? prs.first else {
            return nil
        }
        return resolve(from: chosen, staleMs: staleMs, nowMs: nowMs)
    }

    /// Resolve display tone & label from a cached forge snapshot (`prChipDisplay.ts` parity).
    public static func resolve(
        from ref: ExternalRef,
        staleMs: Int = defaultStaleMs,
        nowMs: Int = Int(Date().timeIntervalSince1970 * 1_000)
    ) -> PrChipDisplay {
        let hasSnapshot = ref.openState != nil || ref.checks != nil || ref.merge != nil || ref.estateCode != nil
        let stale: Bool
        if hasSnapshot {
            if let checkedAt = ref.statusCheckedAt {
                stale = (nowMs - checkedAt) > staleMs
            } else {
                stale = true
            }
        } else {
            stale = false
        }

        let resolved = resolveForge(ref)
        let repo = ref.repo ?? ""
        let number = ref.number ?? 0
        let url = ref.url ?? ""
        if !hasSnapshot {
            return PrChipDisplay(repo: repo, number: number, url: url, label: nil, tone: .muted, stale: false)
        }
        if stale {
            return PrChipDisplay(repo: repo, number: number, url: url, label: resolved?.label, tone: .unknown, stale: true)
        }
        return PrChipDisplay(
            repo: repo,
            number: number,
            url: url,
            label: resolved?.label,
            tone: resolved?.tone ?? .muted,
            stale: false
        )
    }

    private static func resolveForge(_ ref: ExternalRef) -> (tone: PrChipTone, label: String)? {
        // Terminal states first: merged/closed/draft take precedence over stale checks/merge flags.
        switch ref.openState {
        case "merged": return (.merged, "merged")
        case "closed": return (.muted, "closed")
        case "draft": return (.muted, "draft")
        default: break
        }
        if ref.checks == "fail" { return (.needsWork, "checks failed") }
        if ref.merge == "conflicting" { return (.needsWork, "conflicts") }
        if ref.merge == "blocked" { return (.needsWork, "merge blocked") }
        if ref.checks == "pending" { return (.pending, "checks running") }
        if ref.merge == "unstable" { return (.pending, "unstable") }
        if ref.merge == "behind" { return (.pending, "behind base") }
        if ref.merge == "clean" && ref.checks == "pass" { return (.ok, "ready to merge") }
        if ref.merge == "clean" { return (.ok, "mergeable") }
        if ref.checks == "pass" { return (.ok, "checks passed") }
        if ref.openState == "open" { return (.ok, "open") }
        return nil
    }
}
