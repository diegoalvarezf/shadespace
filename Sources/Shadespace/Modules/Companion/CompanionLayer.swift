import SwiftUI

/// Draws the companion bot on top of the island, at a point derived from the companion's
/// abstract position: beside the camera while collapsed, on the strip below the header
/// while expanded. Moves are animated, so it walks, crosses and ducks smoothly.
/// Only the bot itself takes clicks; the rest of the layer lets them through.
struct CompanionLayer: View {
    /// A seat offered by the current page, in the canvas coordinate space.
    var perch: CGRect?
    @EnvironmentObject var state: ShadespaceState
    @EnvironmentObject var modules: ModuleRegistry
    @EnvironmentObject var settings: AppSettings
    /// Observed on its own, so his blinks and glances redraw only him, not the whole island.
    @ObservedObject var companion: BotCompanion

    var body: some View {
        // While he's carried or on the desktop this copy stays (so a drag that started here
        // keeps going) but is invisible; his desktop window draws him instead
        let shown = settings.companionEnabled || state.agentsActive || state.pomodoroActive
        let home = companion.place == .notch
        GeometryReader { geo in
            if shown {
                let point = position(in: geo.size, companion: companion)
                // Seated in a page's spot it stays put, whatever its stroll routine is doing
                let walking = companion.walking && !(state.isExpanded && perch != nil)
                let seated = state.isExpanded && perch != nil
                // 1.5 pt per grid unit on the notch and strip; bigger when a page seats him
                let height: CGFloat = seated ? max(perch!.height, Self.height) : Self.height
                let eyes = companion.eyes
                ZStack {
                    // Bits waiting on the strip for him to eat
                    ForEach(Array(companion.bits.enumerated()), id: \.offset) { _, bit in
                        Rectangle()
                            .fill(BotColor.gold.color)
                            .frame(width: 3, height: 3)
                            .position(stripPoint(bit, in: geo.size, feetLevel: true))
                            .transition(.scale.combined(with: .opacity))
                    }
                    // Food you gave him, dropping onto the strip
                    if let food = companion.food, state.isExpanded {
                        Rectangle()
                            .fill(Dibo.angryColor)
                            .frame(width: 4.5, height: 4.5)
                            .position(stripPoint(food, in: geo.size, feetLevel: true))
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Dibo(mood: companion.mood, focusColor: settings.botColor.color,
                         look: eyes.x, lookY: eyes.y, walking: walking,
                         legs: seated ? 0 : companion.legRows, outfit: DiboLook.current.outfit,
                         paused: companion.animationsPaused)
                        .frame(width: height * CGFloat(Dibo.columns) / CGFloat(Dibo.rows), height: height)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) { companion.teleportToDesktop() }
                        .onTapGesture { companion.poke() }
                        // Pick him up: he can be dropped elsewhere in the notch or out on the desktop
                        .gesture(
                            DragGesture(minimumDistance: 3)
                                .onChanged { _ in companion.carry(to: NSEvent.mouseLocation, fromDesktop: false) }
                                .onEnded { _ in companion.letGo(at: NSEvent.mouseLocation) }
                        )
                        .scaleEffect(companion.scale, anchor: .bottom)
                        .rotationEffect(.degrees(companion.tilt + companion.spin), anchor: .center)
                        .offset(x: companion.shake, y: companion.jump)
                        .animation(.spring(response: 0.22, dampingFraction: 0.5), value: companion.tilt)
                        .animation(.easeInOut(duration: 0.35), value: companion.spin)
                        .animation(.linear(duration: 0.05), value: companion.shake)
                        .animation(.spring(response: 0.3, dampingFraction: 0.45), value: companion.scale)
                        .animation(.spring(response: 0.25, dampingFraction: 0.5), value: companion.jump)
                        .position(point)
                        .diboGlitch(companion.glitch)
                        .opacity(home ? 1 : 0)
                        .allowsHitTesting(companion.place != .desktop)
                        .animation(walking
                                   ? .linear(duration: companion.moveDuration)
                                   : companion.gliding
                                   ? .easeInOut(duration: companion.moveDuration)
                                   : .spring(response: 0.45, dampingFraction: 0.78),
                                   value: point)
                        .onAppear { report(point) }
                        .onChange(of: point) { _, new in report(new) }
                }
                // His speech bubble: below the island when it's closed, beside him when open
                .overlay {
                    if home, let speech = companion.speech {
                        DiboBubble(text: speech, color: settings.botColor.color)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: 200)
                            .position(bubblePoint(near: point, in: geo.size))
                    }
                }
                .animation(.easeOut(duration: 0.2), value: companion.speech)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: companion.bits)
                .animation(.spring(response: 0.35, dampingFraction: 0.55), value: companion.food)
                    .transition(.opacity)
            }
        }
    }

    /// Where his bubble goes: under the closed island, next to his side; over the card's
    /// content, beside him, when the island is open.
    private func bubblePoint(near bot: CGPoint, in canvas: CGSize) -> CGPoint {
        let island = state.islandSize
        let x = min(max(bot.x, 110), canvas.width - 110)
        if state.isExpanded {
            return CGPoint(x: x, y: bot.y + Self.height / 2 + 22)
        }
        return CGPoint(x: x, y: island.height + 24)
    }

    /// His height in points: 22 grid rows at 1.5 pt, hat room included.
    private static let height: CGFloat = 33

    /// Tells the companion where he is on screen, so his eyes can follow the pointer.
    private func report(_ point: CGPoint) {
        let canvas = NotchGeometry.canvasRect(on: state.screen)
        modules.companion.screenPoint = CGPoint(x: canvas.minX + point.x, y: canvas.maxY - point.y)
    }

    /// A point on the strip below the header, at a 0…1 position; at his feet or his centre.
    private func stripPoint(_ position: CGFloat, in canvas: CGSize, feetLevel: Bool = false) -> CGPoint {
        let width = NotchGeometry.expandedSize(on: state.screen).width
        let physH = NotchGeometry.physicalNotchHeight(on: state.screen)
        let left = canvas.width / 2 - width / 2 + 26
        let usable = width - 52 - 90
        let floor = physH + NotchGeometry.liveStripHeight
        return CGPoint(x: left + usable * position, y: feetLevel ? floor - 3 : floor - Self.height / 2)
    }

    /// Canvas point for the bot's current perch (the centre of his frame).
    private func position(in canvas: CGSize, companion: BotCompanion) -> CGPoint {
        let screen = state.screen
        let hasNotch = NotchGeometry.hasNotch(screen)
        let notchW = hasNotch ? NotchGeometry.physicalNotchWidth(on: screen) : 0
        let centerX = canvas.width / 2

        if state.isExpanded, let perch {
            return CGPoint(x: perch.midX, y: perch.midY)
        }
        if state.isExpanded {
            let width = NotchGeometry.expandedSize(on: screen).width
            if companion.spot == .below {
                // Sitting on the card's bottom edge, half hanging out of it
                let left = centerX - width / 2 + 34
                let usable = width - 68
                return CGPoint(x: left + usable * companion.stripPosition,
                               y: NotchGeometry.expandedSize(on: screen).height - 6)
            }
            if hasNotch {
                // Stroll along the strip below the camera, feet on its floor, leaving room
                // for the vitals on the right
                return stripPoint(companion.stripPosition, in: canvas)
            }
            // No camera housing: the header's middle is free
            let usable: CGFloat = 160
            return CGPoint(x: centerX - usable / 2 + usable * companion.stripPosition,
                           y: NotchGeometry.collapsedRect(on: screen).height / 2)
        }

        let ext = NotchGeometry.companionExtension(on: screen)
        let sign: CGFloat = companion.side == .left ? -1 : 1
        // Ducking slides him until half his body is behind the camera housing
        let perch = notchW / 2 + ext / 2 - companion.peek * (ext / 2)
        let earsHeight = NotchGeometry.earsHeight(on: screen)
        // Hanging below the camera: just under its row, peeking down at the screen
        let y = companion.spot == .below ? earsHeight + Self.height / 2 : earsHeight / 2
        return CGPoint(x: centerX + sign * perch, y: y)
    }
}

/// Dibo's well-being (food and mood together) and energy, with a button to feed him.
struct CompanionVitals: View {
    @ObservedObject var companion: BotCompanion
    private var life: BotLife { companion.life }

    var body: some View {
        HStack(spacing: 7) {
            // Hungry or sad both pull this down; the tooltip tells which
            meter(symbol: "heart.fill", value: min(life.fullness, life.happiness),
                  color: Color(red: 1, green: 0.4, blue: 0.55))
            meter(symbol: "bolt.fill", value: life.energy, color: Color(red: 1, green: 0.8, blue: 0.25))
            Button(action: companion.feed) {
                // A pixel of his food, like the one on the website
                Rectangle()
                    .fill(Dibo.angryColor)
                    .frame(width: 6, height: 6)
                    .frame(width: 18, height: 16)
                    .background(Capsule().fill(.white.opacity(life.isHungry ? 0.18 : 0.08)))
            }
            .buttonStyle(.plain)
            .help("Feed Dibo")
        }
        .help("Food \(Int(life.fullness * 100))% · Mood \(Int(life.happiness * 100))% · Energy \(Int(life.energy * 100))%")
    }

    /// Five pixel-like segments.
    private func meter(symbol: String, value: Double, color: Color) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 8))
                .foregroundStyle(color)
            HStack(spacing: 1) {
                ForEach(0..<5, id: \.self) { i in
                    Rectangle()
                        .fill(Double(i) < (value * 5).rounded() ? color : .white.opacity(0.12))
                        .frame(width: 3, height: 6)
                }
            }
        }
    }
}

/// An empty spot a page offers the companion. The bot walks over and sits in it while the
/// page is visible, so there is only ever one bot on screen.
struct BotPerch: View {
    static let space = "island-canvas"

    struct Key: PreferenceKey {
        static let defaultValue: CGRect? = nil
        static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
            value = value ?? nextValue()
        }
    }

    var body: some View {
        GeometryReader { geo in
            Color.clear.preference(key: Key.self, value: geo.frame(in: .named(Self.space)))
        }
    }
}
