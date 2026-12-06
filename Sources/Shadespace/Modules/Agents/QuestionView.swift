import SwiftUI

/// Claude is asking you something: its questions, one at a time, with the options as buttons.
struct QuestionView: View {
    let question: PendingQuestion
    @EnvironmentObject var modules: ModuleRegistry
    @EnvironmentObject var settings: AppSettings
    @State private var index = 0
    @State private var answers: [[String]] = []
    @State private var selected: Set<String> = []

    var body: some View {
        let current = question.questions[min(index, question.questions.count - 1)]
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "questionmark.bubble.fill")
                    .foregroundStyle(Dibo.alertColor)
                Text("\(question.project) asks")
                    .foregroundStyle(.white.opacity(0.5))
                if let header = current.header {
                    Text(header)
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 6)
                        .frame(height: 16)
                        .background(Capsule().fill(.white.opacity(0.1)))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                if question.questions.count > 1 {
                    Text("\(index + 1)/\(question.questions.count)")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.35))
                }
            }
            .font(.system(size: 11))

            Text(current.text)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            // Options wrap onto a second row when they don't fit
            ScrollView(.vertical, showsIndicators: false) {
                FlowRow(spacing: 6) {
                    ForEach(current.options, id: \.label) { option in
                        optionButton(option, multi: current.multiSelect)
                    }
                }
            }

            HStack {
                if current.multiSelect {
                    Button(action: { next(with: Array(selected)) }) {
                        Text(index == question.questions.count - 1 ? "Send" : "Next")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 12)
                            .frame(height: 24)
                            .background(Capsule().fill(settings.botColor.color.opacity(selected.isEmpty ? 0.4 : 1)))
                    }
                    .buttonStyle(.plain)
                    .disabled(selected.isEmpty)
                }
                Spacer()
                Button("In terminal") { modules.agents.answer(question, with: nil) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.4))
                    .help("Answer in Claude Code's terminal instead")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .id(question.id)
    }

    private func optionButton(_ option: PendingQuestion.Question.Option, multi: Bool) -> some View {
        let isOn = selected.contains(option.label)
        return Button {
            if multi {
                if isOn { selected.remove(option.label) } else { selected.insert(option.label) }
            } else {
                next(with: [option.label])
            }
        } label: {
            HStack(spacing: 4) {
                if multi {
                    Image(systemName: isOn ? "checkmark.square.fill" : "square")
                        .font(.system(size: 10))
                }
                Text(option.label)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(isOn ? settings.botColor.color.opacity(0.35) : .white.opacity(0.1)))
        }
        .buttonStyle(.plain)
        .help(option.description ?? option.label)
    }

    /// Records this question's answer and moves on; after the last one, sends them all.
    private func next(with labels: [String]) {
        answers.append(labels)
        selected = []
        if answers.count == question.questions.count {
            modules.agents.answer(question, with: answers)
        } else {
            index += 1
        }
    }
}

/// Lays children out left to right, wrapping onto new rows.
private struct FlowRow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: width.isFinite ? width : x, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
