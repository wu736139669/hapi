import HapiProtocol

/// Web `filterConciseChatBlocks` port: keep what the user said and what the
/// agent finally answered; drop the tool/reasoning/progress work in between.
/// Anything that needs the user — pending approvals, questions, plan
/// proposals, terminal errors — stays visible.
enum ConciseChatView {
    private static let planProposalTools: Set<String> = [
        "exitplanmode", "cursorcreateplan",
    ]

    static func filter(_ blocks: [VisibleChatBlock]) -> [VisibleChatBlock] {
        var output: [VisibleChatBlock] = []
        var round: [VisibleChatBlock] = []
        for visible in blocks {
            if isUserBoundary(visible) {
                filterRound(round, into: &output)
                round = []
                output.append(visible)
            } else {
                round.append(visible)
            }
        }
        filterRound(round, into: &output)
        return output
    }

    private static func isUserBoundary(_ visible: VisibleChatBlock) -> Bool {
        guard case .block(let block) = visible else { return false }
        switch block {
        case .userText:
            return true
        case .cliOutput(let output):
            return output.source == .user
        default:
            return false
        }
    }

    /// Agent text after the round's last tool/reasoning is the reply; text
    /// before it narrates work in progress and is dropped.
    private static func filterRound(
        _ round: [VisibleChatBlock],
        into output: inout [VisibleChatBlock]
    ) {
        var lastWorkIndex = -1
        for index in round.indices.reversed() {
            switch round[index] {
            case .toolGroup:
                lastWorkIndex = index
            case .block(.toolCall), .block(.agentReasoning):
                lastWorkIndex = index
            default:
                continue
            }
            break
        }

        for (index, visible) in round.enumerated() {
            switch visible {
            case .toolGroup:
                continue
            case .block(.agentText):
                if index > lastWorkIndex { output.append(visible) }
            case .block(.agentReasoning):
                continue
            case .block(.toolCall(let tool)):
                if isVisibleTool(tool) { output.append(visible) }
            case .block(.agentEvent(let event)):
                if isVisibleEvent(event.event) { output.append(visible) }
            default:
                output.append(visible)
            }
        }
    }

    private static func isVisibleTool(_ block: ToolCallBlock) -> Bool {
        if isAskUserQuestionToolName(block.tool.name)
            || isRequestUserInputToolName(block.tool.name)
            || block.tool.name == "CodexPermission"
            || hasPendingPermission(block) {
            return true
        }
        if planProposalTools.contains(normalizeToolName(block.tool.name)) {
            return true
        }
        // User-initiated Codex shell commands are user input, not agent work.
        let input = block.tool.input?.chatObject
        let source = input?["command_source"]?.chatString
            ?? input?["commandSource"]?.chatString
        return block.tool.name == "CodexBash"
            && source?.lowercased() == "usershell"
    }

    private static func hasPendingPermission(_ block: ToolCallBlock) -> Bool {
        if block.tool.permission?.status == .pending { return true }
        return block.children.contains { child in
            guard let tool = child.asToolCall else { return false }
            return hasPendingPermission(tool)
        }
    }

    private static func isVisibleEvent(_ event: AgentEvent) -> Bool {
        switch event.kind {
        case .error, .message, .limitReached, .recap,
             .threadGoalUpdated, .threadGoalCleared:
            return true
        case .apiError:
            // Only the terminal failure matters; retries are transient noise.
            guard let attempt = event["retryAttempt"]?.chatNumber,
                  let maxRetries = event["maxRetries"]?.chatNumber,
                  maxRetries > 0 else { return false }
            return attempt >= maxRetries
        default:
            return false
        }
    }

    private static func normalizeToolName(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }
}
