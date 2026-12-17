import HapiClient
import HapiProtocol
import HapiUI
import SwiftUI
import UIKit

/// Full session metadata behind the deliberately compact nav subtitle:
/// the subtitle only has room for project + machine on a phone.
struct SessionInfoView: View {
    private enum UsageState {
        case loading
        case loaded(SessionUsageResponse)
        case failed
    }

    let header: ChatHeaderUI
    let sessionId: String
    let status: String
    let api: APIClient
    var latestUsage: LatestUsage? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var usageState: UsageState = .loading
    @State private var copiedValue: String?
    @State private var copyResetTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    row("Status", value: status)
                    if let path = header.projectPath {
                        row("Project", value: path, copyable: true)
                    } else if let project = header.project {
                        row("Project", value: project)
                    }
                    if let machine = header.machine {
                        row("Machine", value: machine)
                    }
                    if let worktree = header.worktree {
                        row("Worktree", value: worktree)
                    }
                }
                Section {
                    if let model = header.model {
                        row("Model", value: model)
                    }
                    if let effort = header.effort {
                        row("Effort", value: effort)
                    }
                    row("Session ID", value: sessionId, copyable: true)
                }
                if let latestUsage {
                    currentContextSection(latestUsage)
                }
                tokenUsageSections
            }
            .hapiScreenSkinBackground()
            .navigationTitle(header.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task(id: sessionId) {
                await loadUsage()
            }
        }
    }

    @ViewBuilder
    private func currentContextSection(_ usage: LatestUsage) -> some View {
        Section("Current context") {
            let used = UsageMath.formatTokens(Int(usage.contextSize.rounded()))
            if let window = usage.contextWindow, window > 0 {
                let windowStr = UsageMath.formatTokens(Int(window.rounded()))
                let pct = Int(min(100, max(0, (usage.contextSize / window) * 100)).rounded())
                row("Context used", value: "\(used) / \(windowStr) (\(pct)%)")
                let remaining = max(0, Int((window - usage.contextSize).rounded()))
                row("Remaining", value: UsageMath.formatTokens(remaining))
            } else {
                row("Context used", value: used)
            }
            if usage.cacheRead > 0 {
                row("Last cache read", value: UsageMath.formatTokens(Int(usage.cacheRead.rounded())))
            }
        }
    }

    @ViewBuilder
    private var tokenUsageSections: some View {
        switch usageState {
        case .loading:
            Section("Token usage") {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading token usage…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        case .failed:
            Section("Token usage") {
                Text("Token usage unavailable.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        case .loaded(let usage):
            Section {
                if usage.totals.requests == 0 && usage.totals.totalTokens == 0 {
                    Text("No token usage recorded for this session.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    row("Total tokens", value: UsageMath.formatTokens(usage.totals.totalTokens))
                    row("Uncached", value: UsageMath.formatTokens(usage.totals.uncachedTokens))
                    row("Input", value: UsageMath.formatTokens(usage.totals.inputTokens))
                    row("Output", value: UsageMath.formatTokens(usage.totals.outputTokens))
                    row("Cache read", value: UsageMath.formatTokens(usage.totals.cacheReadTokens))
                    if usage.totals.cacheCreationTokens > 0 {
                        row("Cache creation", value: UsageMath.formatTokens(usage.totals.cacheCreationTokens))
                    }
                    row("Cache hit rate", value: UsageMath.cacheHitRate(usage.totals))
                    row("Requests", value: UsageMath.formatTokens(usage.totals.requests))
                }
            } header: {
                Text("Token usage")
            } footer: {
                Text("Cumulative across all requests in this session, including prompt cache reads.")
            }
            if !usage.byModel.isEmpty {
                Section("By model") {
                    ForEach(usage.byModel, id: \.key) { bucket in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(verbatim: bucket.key)
                                    .font(.subheadline)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 8)
                                Text(verbatim: UsageMath.formatTokens(bucket.totalTokens))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            Text(String(
                                format: String(localized: "%lld requests · in %@ · out %@"),
                                Int64(bucket.requests),
                                UsageMath.formatTokens(bucket.inputTokens),
                                UsageMath.formatTokens(bucket.outputTokens)
                            ))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    private func loadUsage() async {
        usageState = .loading
        do {
            let response = try await api.sessionUsage(sessionId: sessionId)
            guard !Task.isCancelled else { return }
            usageState = .loaded(response)
        } catch {
            guard !Task.isCancelled else { return }
            usageState = .failed
        }
    }

    private func copyValue(_ value: String) {
        UIPasteboard.general.string = value
        HapiHaptics.light()
        copiedValue = value
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            if copiedValue == value {
                copiedValue = nil
            }
        }
    }

    @ViewBuilder
    private func row(_ label: LocalizedStringKey, value: String, copyable: Bool = false) -> some View {
        let isCopied = copyable && copiedValue == value
        LabeledContent {
            HStack(spacing: 8) {
                Text(verbatim: value)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                if copyable {
                    Button {
                        copyValue(value)
                    } label: {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .foregroundStyle(isCopied ? .green : .accentColor)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(isCopied ? Text("Copied") : Text("Copy"))
                }
            }
        } label: {
            Text(label)
        }
    }
}
