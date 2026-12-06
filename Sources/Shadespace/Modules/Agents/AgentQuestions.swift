import Foundation

/// Claude Code's AskUserQuestion, waiting for answers from the notch.
///
/// Answered through a PreToolUse hook, as the hooks reference describes: `permissionDecision`
/// "allow" with `updatedInput` holding the original questions plus an `answers` object that
/// maps each question's text to the chosen label (several labels joined with commas).
struct PendingQuestion: Identifiable {
    struct Question: Equatable {
        struct Option: Equatable {
            let label: String
            let description: String?
        }

        let text: String
        let header: String?
        let options: [Option]
        let multiSelect: Bool
    }

    let id = UUID()
    let sessionID: String
    let project: String
    let questions: [Question]
    /// The tool's input as Claude sent it; the answer echoes it back with `answers` added.
    let input: [String: Any]
    let receivedAt = Date()

    init?(event: AgentEvent) {
        guard event.toolName == "AskUserQuestion",
              let raw = event.toolInput["questions"] as? [[String: Any]], !raw.isEmpty else { return nil }
        sessionID = event.sessionID
        project = event.projectName
        input = event.toolInput
        questions = raw.compactMap { item in
            guard let text = item["question"] as? String else { return nil }
            let options = (item["options"] as? [[String: Any]] ?? []).compactMap { option -> Question.Option? in
                guard let label = option["label"] as? String else { return nil }
                return Question.Option(label: label, description: option["description"] as? String)
            }
            return Question(text: text, header: item["header"] as? String, options: options,
                            multiSelect: item["multiSelect"] as? Bool ?? false)
        }
        guard !questions.isEmpty else { return nil }
    }

    /// The hook's response for the chosen labels, one list per question in order.
    /// nil (no answers) leaves the question to the terminal.
    func response(answers chosen: [[String]]?) -> Data? {
        guard let chosen, chosen.count == questions.count, chosen.allSatisfy({ !$0.isEmpty }) else { return nil }
        var answers: [String: String] = [:]
        for (question, labels) in zip(questions, chosen) {
            answers[question.text] = labels.joined(separator: ", ")
        }
        var updated = input
        updated["answers"] = answers
        let body: [String: Any] = [
            "hookSpecificOutput": [
                "hookEventName": "PreToolUse",
                "permissionDecision": "allow",
                "updatedInput": updated,
            ],
        ]
        return try? JSONSerialization.data(withJSONObject: body)
    }
}
