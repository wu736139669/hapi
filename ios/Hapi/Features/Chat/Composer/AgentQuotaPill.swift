import HapiClient
import HapiProtocol
import HapiUI
import SwiftUI

/// Pure selection/formatting for the composer quota readout (web
/// `selectComposerQuotaBuckets` + `formatCompactCountdown`).
enum AgentQuotaPresentation {
    /// Account-wide windows shown in the strip, in display order.
    static let windows: [(key: String, short: String)] = [
        ("5h", "5h"),
        ("weekly", "7d"),
    ]

    static func buckets(
        in response: AgentQuotasResponse?,
        flavor: String?
    ) -> [AgentQuotaBucket] {
        guard let response,
              let flavor,
              let account = response.accounts.first(where: { $0.agent == flavor }),
              account.status == "ok" else { return [] }
        return windows.compactMap { window in
            account.buckets.first { $0.group == nil && $0.window == window.key }
        }
    }

    static func shortWindow(_ window: String?) -> String? {
        guard let window else { return nil }
        return windows.first { $0.key == window }?.short ?? window
    }

    /// Two most significant units, e.g. `2d14h`, `2h13m`, `35m`.
    static func compactCountdown(ms: Int) -> String {
        let totalMinutes = max(1, Int(ceil(Double(ms) / 60_000)))
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60
        if days > 0 {
            return hours > 0 ? "\(days)d\(hours)h" : "\(days)d"
        }
        if hours > 0 {
            return minutes > 0 ? "\(hours)h\(minutes)m" : "\(hours)h"
        }
        return "\(minutes)m"
    }
}

/// Compact 5h/weekly plan-quota readout beside the context meter. Hidden
/// unless the runner advertises the RPC and the active agent reports an OK
/// account. Refreshes every two minutes while the chat is open; a failed
/// refetch keeps the previous numbers.
struct AgentQuotaPill: View {
    let model: ChatModel

    @Environment(\.hapiTheme) private var theme
    @Environment(\.hapiTypography) private var typography
    @State private var response: AgentQuotasResponse?

    private struct LoadKey: Equatable {
        let machineId: String?
        let flavor: String?
        let supported: Bool
    }

    private var loadKey: LoadKey {
        LoadKey(
            machineId: model.header.machineId,
            flavor: model.header.flavor,
            supported: model.header.supportsAgentQuotas
        )
    }

    private var buckets: [AgentQuotaBucket] {
        AgentQuotaPresentation.buckets(in: response, flavor: model.header.flavor)
    }

    var body: some View {
        Group {
            if !buckets.isEmpty {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    chip(now: context.date)
                }
            }
        }
        .task(id: loadKey) {
            response = nil
            guard loadKey.supported else { return }
            while !Task.isCancelled {
                let fresh = await model.loadAgentQuotas()
                guard !Task.isCancelled else { return }
                response = fresh
                try? await Task.sleep(for: .seconds(120))
            }
        }
    }

    private func chip(now: Date) -> some View {
        let nowMs = Int(now.timeIntervalSince1970 * 1000)
        let parts = buckets.map { bucket -> String in
            let head = "\(AgentQuotaPresentation.shortWindow(bucket.window) ?? bucket.label) \(Int(bucket.usedPercent.rounded()))%"
            guard let resetsAt = bucket.resetsAt, resetsAt > nowMs else { return head }
            return "\(head) (\(AgentQuotaPresentation.compactCountdown(ms: resetsAt - nowMs)))"
        }
        let summary = parts.joined(separator: " · ")
        let remaining = buckets.map(\.remainingPercent).min() ?? 100
        return Menu {
            ForEach(Array(buckets.enumerated()), id: \.element.id) { index, bucket in
                Text(verbatim: "\(bucket.label) · \(Int(bucket.usedPercent.rounded()))%")
                if let resetsAt = bucket.resetsAt {
                    Text(resetText(resetsAt: resetsAt, nowMs: nowMs))
                }
                if index < buckets.count - 1 {
                    Divider()
                }
            }
        } label: {
            Text(verbatim: summary)
                .foregroundStyle(tint(remaining: remaining))
                .lineLimit(1)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel(Text(verbatim: summary))
    }

    private func resetText(resetsAt: Int, nowMs: Int) -> String {
        if resetsAt > nowMs {
            return String(
                format: String(localized: "Resets in %@"),
                AgentQuotaPresentation.compactCountdown(ms: resetsAt - nowMs)
            )
        }
        return String(localized: "Resets soon")
    }

    private func tint(remaining: Double) -> Color {
        if remaining <= 5 { return theme.danger }
        if remaining <= 20 { return theme.warning }
        return theme.textSecondary
    }
}
