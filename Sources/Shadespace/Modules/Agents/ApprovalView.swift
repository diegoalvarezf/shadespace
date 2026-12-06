import SwiftUI

/// Claude Code is asking for permission: what it wants to do and the answers, right in the island.
struct ApprovalView: View {
    let approval: PendingApproval
    let queued: Int
    @EnvironmentObject var modules: ModuleRegistry
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.shield.fill")
                    .foregroundStyle(Dibo.alertColor)
                Text("\(approval.project) wants to")
                    .foregroundStyle(.white.opacity(0.5))
                Text(approval.toolName)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                if queued > 0 {
                    Text("+\(queued)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.4))
                }
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let left = max(0, AgentSessionStore.approvalWait - ctx.date.timeIntervalSince(approval.receivedAt))
                    Text("\(Int(left))s")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.3))
                }
            }
            .font(.system(size: 11))

            Text(approval.detail ?? approval.summary)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(3)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.06)))

            HStack(spacing: 6) {
                answer("Allow", key: "Allow once", style: .primary) { decide(.allow) }
                if approval.canAlwaysAllow {
                    answer("Always", key: "Allow and don't ask again for this", style: .secondary) { decide(.always) }
                }
                answer("Deny", key: "Deny", style: .danger) { decide(.deny) }
                Spacer()
                Button("In terminal") { decide(.terminal) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.4))
                    .help("Answer in Claude Code's terminal instead")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private enum Style { case primary, secondary, danger }

    private func answer(_ title: String, key help: String, style: Style, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(style == .primary ? Color.black : .white.opacity(0.9))
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(
                    Capsule().fill(
                        style == .primary ? settings.botColor.color
                            : style == .danger ? Color.red.opacity(0.35) : Color.white.opacity(0.12)
                    )
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func decide(_ decision: PendingApproval.Decision) {
        modules.agents.decide(approval, decision)
    }
}
