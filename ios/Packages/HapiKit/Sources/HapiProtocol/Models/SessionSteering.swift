import Foundation

/// Which flavors accept a "Steer" (soft mid-turn delivery) — port of
/// `shared/src/modes.ts` `isSteeringSupportedForSession`.
///
/// Native gating only: whether a turn is currently steerable is a separate
/// check (`Session.agentState.steeringActive` / `thinking`). The web hides the
/// Steer affordance entirely for unsupported flavors; showing it there only
/// produces a guaranteed hub error.
public enum SessionSteering {
    /// Flavors with any steering capability.
    private static let supportedFlavors: Set<String> = [
        "agy", "claude", "codex", "cursor", "opencode", "pi", "dsh",
    ]

    /// Session-aware gate. Cursor's legacy stream-json sessions advertise the
    /// flavor but cannot steer; Antigravity only steers on `agy acp`.
    public static func isSupported(_ metadata: SessionMetadata?) -> Bool {
        isSupported(
            flavor: metadata?.flavor,
            agyProtocol: metadata?.agyProtocol,
            cursorSessionProtocol: metadata?.cursorSessionProtocol,
            cursorSessionId: metadata?.cursorSessionId
        )
    }

    /// List-row gate: summaries carry only the flavor, so protocol markers
    /// fall back to "unknown ⇒ supported", matching the web's compat fallback.
    public static func isSupported(_ metadata: SessionSummaryMetadata?) -> Bool {
        isSupported(
            flavor: metadata?.flavor,
            agyProtocol: nil,
            cursorSessionProtocol: nil,
            cursorSessionId: nil
        )
    }

    static func isSupported(
        flavor rawFlavor: String?,
        agyProtocol: String?,
        cursorSessionProtocol: String?,
        cursorSessionId: String?
    ) -> Bool {
        guard let flavor = rawFlavor.map({ $0.lowercased() }) else { return false }
        guard supportedFlavors.contains(flavor) else { return false }
        switch flavor {
        case "agy":
            return agyProtocol == "acp"
        case "cursor":
            if cursorSessionProtocol == "stream-json" { return false }
            return cursorSessionProtocol == "acp" || cursorSessionId == nil
        default:
            return true
        }
    }

    /// Whether the provider reports an active steerable turn. Follows the
    /// per-flavor signal the web uses: `thinking` for pi, `steeringActive`
    /// for everyone else.
    public static func hasActiveTurn(_ session: Session?) -> Bool {
        guard let session, isSupported(session.metadata) else { return false }
        if session.metadata?.flavor?.lowercased() == "pi" {
            return session.thinking
        }
        return session.agentState?.steeringActive == true
    }
}
