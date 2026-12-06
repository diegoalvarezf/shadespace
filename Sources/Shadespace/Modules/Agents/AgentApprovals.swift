import Foundation

/// A Claude Code permission request waiting for an answer from the notch.
struct PendingApproval: Identifiable {
    enum Decision: Equatable {
        case allow
        case deny
        /// Allow, and save the rules Claude Code itself suggested so it doesn't ask again.
        case always
        /// Let Claude Code ask in the terminal as usual.
        case terminal
    }

    let id = UUID()
    let sessionID: String
    let project: String
    let toolName: String
    /// One line saying what it wants to do, e.g. "Bash · npm test".
    let summary: String
    /// The command, file or URL in full, for the details line.
    let detail: String?
    /// Claude Code's own `permission_suggestions`, applied as-is for "Always".
    let suggestions: [[String: Any]]
    let receivedAt = Date()

    var canAlwaysAllow: Bool { !suggestions.isEmpty }

    init(event: AgentEvent) {
        sessionID = event.sessionID
        project = event.projectName
        toolName = event.toolName ?? "Tool"
        summary = event.toolStep(withChanges: false)
        let input = event.toolInput
        detail = (input["command"] as? String)
            ?? (input["file_path"] as? String)
            ?? (input["url"] as? String)
            ?? (input["pattern"] as? String)
        suggestions = event.raw["permission_suggestions"] as? [[String: Any]] ?? []
    }

    /// The hook's response body for a decision, as the hooks reference describes for
    /// PermissionRequest. nil means "no decision": Claude Code carries on and asks in the terminal.
    func response(for decision: Decision) -> Data? {
        var choice: [String: Any]
        switch decision {
        case .allow:
            choice = ["behavior": "allow"]
        case .always:
            choice = ["behavior": "allow"]
            if !suggestions.isEmpty { choice["updatedPermissions"] = suggestions }
        case .deny:
            choice = ["behavior": "deny", "message": "Denied from the Shadespace notch."]
        case .terminal:
            return nil
        }
        let body: [String: Any] = [
            "hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": choice],
        ]
        return try? JSONSerialization.data(withJSONObject: body)
    }
}

extension AgentSessionStore {
    /// How long a request waits on the notch before Claude Code falls back to the terminal.
    /// The PermissionRequest hook's own timeout is a little longer (see the installer).
    nonisolated static let approvalWait: TimeInterval = 120
}
