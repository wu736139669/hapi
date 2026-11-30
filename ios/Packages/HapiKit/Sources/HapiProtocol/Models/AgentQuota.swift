import Foundation

/// One rate-limit window reported by a runner's quota RPC
/// (`AgentQuotaBucketSchema`, `shared/src/apiTypes.ts`).
public struct AgentQuotaBucket: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var group: String?
    /// Wire window key: `5h`, `weekly`, … (`nil` for account-wide buckets).
    public var window: String?
    public var usedPercent: Double
    public var remainingPercent: Double
    /// Epoch ms; nil when the provider does not expose a reset.
    public var resetsAt: Int?

    public init(
        id: String,
        label: String,
        group: String? = nil,
        window: String? = nil,
        usedPercent: Double,
        remainingPercent: Double,
        resetsAt: Int? = nil
    ) {
        self.id = id
        self.label = label
        self.group = group
        self.window = window
        self.usedPercent = usedPercent
        self.remainingPercent = remainingPercent
        self.resetsAt = resetsAt
    }
}

/// One agent account's quota snapshot (`AgentQuotaAccountSchema`).
public struct AgentQuotaAccount: Codable, Equatable, Sendable {
    /// Agent flavor id (`claude`, `codex`, …).
    public var agent: String
    public var available: Bool
    /// `ok`, `custom_provider`, `unauthenticated`, `unavailable`, `error`.
    public var status: String
    public var accountLabel: String?
    public var planLabel: String?
    public var creditsLabel: String?
    public var buckets: [AgentQuotaBucket]
    public var note: String?
    public var updatedAt: Int

    public init(
        agent: String,
        available: Bool,
        status: String,
        accountLabel: String? = nil,
        planLabel: String? = nil,
        creditsLabel: String? = nil,
        buckets: [AgentQuotaBucket],
        note: String? = nil,
        updatedAt: Int
    ) {
        self.agent = agent
        self.available = available
        self.status = status
        self.accountLabel = accountLabel
        self.planLabel = planLabel
        self.creditsLabel = creditsLabel
        self.buckets = buckets
        self.note = note
        self.updatedAt = updatedAt
    }
}

/// `GET /api/machines/:id/agent-quotas` (`AgentQuotasResponseSchema`).
public struct AgentQuotasResponse: Codable, Equatable, Sendable {
    public var accounts: [AgentQuotaAccount]
    public var fetchedAt: Int

    public init(accounts: [AgentQuotaAccount], fetchedAt: Int) {
        self.accounts = accounts
        self.fetchedAt = fetchedAt
    }
}
