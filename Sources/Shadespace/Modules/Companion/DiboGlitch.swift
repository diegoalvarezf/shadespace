import SwiftUI

/// The website's teleport glitch: random slices, flicker, sideways jitter and a pink/cyan
/// split. Going out he breaks apart; coming in he builds up again from the top down.
struct DiboGlitch: Equatable {
    var opacity: Double = 1
    var jitter: CGFloat = 0
    /// Fractions of his height cut away at the top and bottom.
    var clipTop: CGFloat = 0
    var clipBottom: CGFloat = 0

    static let gone = DiboGlitch(opacity: 0)

    enum Direction { case out, `in` }

    /// Plays the glitch frame by frame through `apply`; nil at the end means "no effect".
    @MainActor
    static func play(_ direction: Direction, apply: (DiboGlitch?) -> Void) async {
        let frames = direction == .out ? 10 : 16
        for i in 0...frames {
            let k = Double(i) / Double(frames)
            let shown = direction == .out ? 1 - k : k
            let flicker = Double.random(in: 0..<1) < 0.3
            let jitterScale = 1 - abs(shown - 0.5) * 0.8
            var frame = DiboGlitch(
                opacity: flicker ? shown * 0.3 : 0.25 + shown * 0.75,
                jitter: CGFloat.random(in: -3...3) * CGFloat(jitterScale)
            )
            if direction == .in {
                frame.clipBottom = CGFloat(1 - shown)
            } else {
                frame.clipTop = CGFloat.random(in: 0...0.4) * CGFloat(k)
                frame.clipBottom = CGFloat.random(in: 0...0.4) * CGFloat(k)
            }
            apply(frame)
            try? await Task.sleep(for: .milliseconds(direction == .out ? 45 : 55))
        }
        apply(direction == .out ? .gone : nil)
    }
}

extension View {
    /// Applies a glitch frame: pink and cyan ghosts, slices and jitter.
    @ViewBuilder
    func diboGlitch(_ glitch: DiboGlitch?) -> some View {
        if let glitch {
            self
                .shadow(color: BotColor.hex(0xff3c8e), radius: 0, x: 2)
                .shadow(color: BotColor.hex(0x00e5ff), radius: 0, x: -2)
                .mask(
                    GeometryReader { geo in
                        Rectangle()
                            .frame(height: max(0, geo.size.height * (1 - glitch.clipTop - glitch.clipBottom)))
                            .offset(y: geo.size.height * glitch.clipTop)
                    }
                )
                .offset(x: glitch.jitter)
                .opacity(glitch.opacity)
        } else {
            self
        }
    }
}

/// Dibo's speech bubble: dark, with a border in his colour, like on the website.
struct DiboBubble: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.92))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(BotColor.hex(0x0d0b1e))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(color, lineWidth: 1.5))
            )
            .frame(maxWidth: 200)
            .transition(.scale(scale: 0.9, anchor: .bottom).combined(with: .opacity))
    }
}
