import AppKit
import Combine
import SwiftUI

/// Dibo out of the notch: a small floating window that carries him while you drag him, and
/// lets him live on the desktop once you drop him there. As on the website, he falls to the
/// bottom of the screen (by parachute from high up), strolls about, rides springs, headbutts
/// bricks, travels through pipes, eats bits, teleports with a glitch, and talks.
@MainActor
final class DesktopDibo: ObservableObject {
    /// Points per grid unit on the desktop: a little bigger than in the notch.
    static let cell: CGFloat = 2
    static var diboSize: CGSize {
        CGSize(width: CGFloat(Dibo.columns) * cell, height: CGFloat(Dibo.rows) * cell)
    }
    /// Room above him for the parachute and his speech bubble.
    static let windowSize = CGSize(width: 220, height: diboSize.height + 110)
    private static let walkSpeed: CGFloat = 70
    private static let bigScale: CGFloat = 1.6

    @Published private(set) var walking = false
    @Published private(set) var look = 0
    /// Tucked away except while he walks.
    @Published private(set) var legRows = 0
    @Published private(set) var held = false
    @Published private(set) var parachute = false
    @Published private(set) var sway: Double = 0
    @Published private(set) var spin: Double = 0
    @Published private(set) var scale: CGFloat = 1
    @Published private(set) var glitch: DiboGlitch?

    private let panel: NSPanel
    private weak var companion: BotCompanion?
    private var routine: Task<Void, Never>?
    private var bigUntil: Date?
    /// Offset between the pointer and his centre while he's carried.
    private var grabOffset = CGSize.zero

    init(companion: BotCompanion) {
        self.companion = companion
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.windowSize),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        // Above the notch panel, so he stays visible while carried across it
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 4)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: DesktopDiboView(desktop: self, companion: companion))
    }

    var isVisible: Bool { panel.isVisible }

    /// Screen point of his centre (he stands at the bottom-centre of his window).
    var center: CGPoint {
        CGPoint(x: panel.frame.midX, y: panel.frame.minY + Self.diboSize.height / 2)
    }

    // MARK: - Carrying

    /// Picked up at a screen point (from the notch or from the desktop).
    func pickUp(at point: CGPoint, grabbedAt grab: CGPoint? = nil) {
        routine?.cancel()
        held = true
        walking = false
        parachute = false
        glitch = nil
        if let grab { grabOffset = CGSize(width: grab.x - point.x, height: grab.y - point.y) }
        place(centerAt: CGPoint(x: point.x + grabOffset.width, y: point.y + grabOffset.height))
        panel.orderFrontRegardless()
    }

    func carry(to point: CGPoint) {
        place(centerAt: CGPoint(x: point.x + grabOffset.width, y: point.y + grabOffset.height))
    }

    /// Let go on the desktop: he falls to the bottom of the screen and starts living there.
    func drop() {
        held = false
        grabOffset = .zero
        Task { await fall() }
    }

    func hide() {
        routine?.cancel()
        held = false
        parachute = false
        panel.orderOut(nil)
    }

    // MARK: - Teleporting

    /// Glitches in at a point on the desktop floor, coming from the notch.
    func teleportIn(atX x: CGFloat, on screen: NSScreen) async {
        routine?.cancel()
        glitch = .gone
        place(centerAt: CGPoint(x: x, y: floorY(on: screen)))
        panel.orderFrontRegardless()
        await DiboGlitch.play(.in) { self.glitch = $0 }
        startRoutine()
    }

    /// Glitches out of the desktop (on his way back to the notch).
    func teleportOut() async {
        routine?.cancel()
        await DiboGlitch.play(.out) { self.glitch = $0 }
        hide()
        glitch = nil
    }

    /// Jumps to another spot on the floor in a glitch.
    private func teleportAcross() async {
        let frame = screenUnderHim.visibleFrame
        let x = CGFloat.random(in: (frame.minX + 60)...(frame.maxX - 60))
        companion?.say(.teleport)
        await DiboGlitch.play(.out) { self.glitch = $0 }
        place(centerAt: CGPoint(x: x, y: center.y))
        await DiboGlitch.play(.in) { self.glitch = $0 }
    }

    // MARK: - Falling

    private func fall() async {
        let screen = screenUnderHim
        let floor = floorY(on: screen)
        let height = max(0, center.y - floor)
        if height > 260 {
            // A short drop, then the parachute opens
            await move(to: CGPoint(x: center.x, y: center.y - 50), duration: 0.25, timing: .easeIn)
            await floatDown(toX: center.x, floorY: floor)
            companion?.say(.landedSoft)
        } else {
            await move(to: CGPoint(x: center.x, y: floor), duration: max(0.12, sqrt(Double(height)) / 30),
                       timing: .easeIn)
            companion?.landed()
            if height > 80 { companion?.say(.landedHard) }
        }
        startRoutine()
    }

    /// Opens the parachute and floats down, drifting toward `x` and swaying.
    private func floatDown(toX x: CGFloat, floorY floor: CGFloat) async {
        parachute = true
        companion?.say(.parachute)
        let duration = max(1.2, Double(center.y - floor) / 85)
        let swayTask = Task {
            for angle in [9.0, -9, 7, -7, 4, 0] {
                sway = angle
                try? await Task.sleep(for: .seconds(duration / 6))
            }
        }
        await move(to: CGPoint(x: x, y: floor), duration: duration, timing: .linear)
        swayTask.cancel()
        sway = 0
        parachute = false
    }

    // MARK: - Everyday life on the desktop

    private func startRoutine() {
        routine?.cancel()
        routine = Task { [weak self] in
            await self?.tuckLegsSoon()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 4...9)))
                guard let self, !Task.isCancelled, !self.held,
                      self.companion?.asleep == false else { continue }
                if let bigUntil = self.bigUntil, Date() > bigUntil { await self.shrinkBack() }
                // While you focus he stays where he is
                if self.companion?.isFocusing == true {
                    await self.glance()
                    continue
                }
                switch Double.random(in: 0..<1) {
                case ..<0.32: await self.stroll()
                case ..<0.44: await self.hop()
                case ..<0.54: await self.viaSpring()
                case ..<0.64: await self.viaBrick()
                case ..<0.74: await self.viaPipes()
                case ..<0.84: await self.collectBits()
                case ..<0.9:  await self.teleportAcross()
                default:      await self.glance()
                }
            }
        }
    }

    private func stroll() async {
        let frame = screenUnderHim.visibleFrame
        let target = clampX(center.x + CGFloat.random(in: -220...220), in: frame)
        await walk(to: target)
    }

    private func walk(to x: CGFloat) async {
        let distance = abs(x - center.x)
        guard distance > 6 else { return }
        legRows = 4
        look = x > center.x ? 1 : -1
        walking = true
        await move(to: CGPoint(x: x, y: center.y), duration: Double(distance / Self.walkSpeed), timing: .linear)
        walking = false
        look = 0
        await tuckLegsSoon()
    }

    private func hop(height: CGFloat = 14) async {
        let ground = center.y
        await move(to: CGPoint(x: center.x, y: ground + height), duration: 0.16, timing: .easeOut)
        await move(to: CGPoint(x: center.x, y: ground), duration: 0.18, timing: .easeIn)
        await tuckLegsSoon()
    }

    private func glance() async {
        look = Bool.random() ? -1 : 1
        try? await Task.sleep(for: .seconds(1.2))
        look = 0
    }

    /// A spring: he steps on it, gets launched very high, flips and floats down by parachute.
    private func viaSpring() async {
        let screen = screenUnderHim
        let frame = screen.visibleFrame
        let floor = floorY(on: screen)
        let at = clampX(center.x + (Bool.random() ? 90 : -90), in: frame)
        let spring = DiboPropWindow(.spring(squashed: false))
        spring.show(at: CGPoint(x: at, y: frame.minY))
        companion?.say(.spring)
        try? await Task.sleep(for: .seconds(0.4))
        await walk(to: at + (at > center.x ? -24 : 24))
        // Onto the pad, squash, launch
        await move(to: CGPoint(x: at, y: floor + 18), duration: 0.3, timing: .easeOut)
        spring.update(.spring(squashed: true))
        await move(to: CGPoint(x: at, y: floor + 10), duration: 0.15, timing: .linear)
        try? await Task.sleep(for: .seconds(0.25))
        spring.update(.spring(squashed: false))
        let top = min(frame.maxY - 140, floor + 480)
        let land = clampX(at - 160 * (Bool.random() ? 1 : -1), in: frame)
        spin -= 360
        await move(to: CGPoint(x: at - 20, y: top), duration: 0.7, timing: .easeOut)
        DiboLook.change() // a quick change mid-flip, as on the website
        companion?.objectWillChange.send()
        Task { try? await Task.sleep(for: .seconds(0.3)); await spring.close() }
        await floatDown(toX: land, floorY: floor)
        await tuckLegsSoon()
    }

    /// A brick appears overhead; he headbutts it, a battery pops out and he grows for a while.
    private func viaBrick() async {
        let floor = floorY(on: screenUnderHim)
        let brickBottom = center.y + Self.diboSize.height / 2 * scale + 34
        let brick = DiboPropWindow(.brick(used: false))
        brick.show(at: CGPoint(x: center.x, y: brickBottom))
        try? await Task.sleep(for: .seconds(0.6))
        // Jump, headbutt
        await move(to: CGPoint(x: center.x, y: floor + 26), duration: 0.18, timing: .easeOut)
        brick.update(.brick(used: true))
        await brick.move(to: CGPoint(x: center.x, y: brickBottom + 6), duration: 0.08)
        await brick.move(to: CGPoint(x: center.x, y: brickBottom), duration: 0.1)
        await move(to: CGPoint(x: center.x, y: floor), duration: 0.18, timing: .easeIn)
        // The battery rises out of the brick, then drops onto his head
        let battery = DiboPropWindow(.battery)
        battery.show(at: CGPoint(x: center.x, y: brickBottom))
        await battery.move(to: CGPoint(x: center.x, y: brickBottom + 26), duration: 0.35, timing: .easeOut)
        await battery.move(to: CGPoint(x: center.x, y: center.y + Self.diboSize.height / 2 - 6),
                           duration: 0.4, timing: .easeIn)
        await battery.close(fading: false)
        companion?.say(.battery)
        scale = Self.bigScale
        bigUntil = Date().addingTimeInterval(20)
        await brick.close()
        await tuckLegsSoon()
    }

    private func shrinkBack() async {
        scale = 1
        bigUntil = nil
        try? await Task.sleep(for: .seconds(0.3))
    }

    /// Down one pipe, up another further along.
    private func viaPipes() async {
        let screen = screenUnderHim
        let frame = screen.visibleFrame
        let floor = floorY(on: screen)
        let a = clampX(center.x + 40, in: frame)
        let b = clampX(a + CGFloat.random(in: 160...320) * (a > frame.midX ? -1 : 1), in: frame)
        let first = DiboPropWindow(.pipe, inFront: true)
        first.show(at: CGPoint(x: a, y: frame.minY))
        companion?.say(.pipe)
        try? await Task.sleep(for: .seconds(0.4))
        await walk(to: a - 30)
        // Up onto the rim, then sink until he's hidden inside
        await move(to: CGPoint(x: a, y: floor + DiboProp.pipe.size.height + 4), duration: 0.35, timing: .easeOut)
        await move(to: CGPoint(x: a, y: floor - 10), duration: 0.5, timing: .easeIn)
        let second = DiboPropWindow(.pipe, inFront: true)
        second.show(at: CGPoint(x: b, y: frame.minY))
        // Travelling through the pipes is a teleport: he glitches across
        await DiboGlitch.play(.out) { self.glitch = $0 }
        place(centerAt: CGPoint(x: b, y: floor - 10))
        await first.close()
        await DiboGlitch.play(.in) { self.glitch = $0 }
        await move(to: CGPoint(x: b, y: floor + DiboProp.pipe.size.height + 4), duration: 0.45, timing: .easeOut)
        await move(to: CGPoint(x: clampX(b + 34, in: frame), y: floor), duration: 0.35, timing: .easeIn)
        await second.close()
        await tuckLegsSoon()
    }

    /// A row of data bits along the floor; he walks through them, eating each one.
    private func collectBits() async {
        let screen = screenUnderHim
        let frame = screen.visibleFrame
        let direction: CGFloat = center.x > frame.midX ? -1 : 1
        let positions = (1...4).map { clampX(center.x + direction * CGFloat($0) * 46, in: frame) }
        var bits = positions.map { x -> DiboPropWindow in
            let bit = DiboPropWindow(.bit)
            bit.show(at: CGPoint(x: x, y: frame.minY + 6))
            return bit
        }
        companion?.say(.bits)
        try? await Task.sleep(for: .seconds(0.5))
        for x in positions {
            await walk(to: x)
            if !bits.isEmpty { await bits.removeFirst().close(fading: false) }
            companion?.react(.eating, for: 0.5)
            try? await Task.sleep(for: .seconds(0.35))
        }
        for bit in bits { await bit.close() }
    }

    private func tuckLegsSoon() async {
        try? await Task.sleep(for: .seconds(0.8))
        guard !walking else { return }
        legRows = 2
        try? await Task.sleep(for: .seconds(0.06))
        legRows = 0
    }

    // MARK: - Window helpers

    private var screenUnderHim: NSScreen {
        NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main ?? NSScreen.screens[0]
    }

    /// His centre when standing on the bottom of the screen (above the Dock).
    private func floorY(on screen: NSScreen) -> CGFloat {
        screen.visibleFrame.minY + Self.diboSize.height / 2 - 2
    }

    private func clampX(_ x: CGFloat, in frame: NSRect) -> CGFloat {
        min(max(x, frame.minX + 40), frame.maxX - 40)
    }

    private func origin(forCenter point: CGPoint) -> NSPoint {
        NSPoint(x: point.x - Self.windowSize.width / 2, y: point.y - Self.diboSize.height / 2)
    }

    private func place(centerAt point: CGPoint) {
        panel.setFrameOrigin(origin(forCenter: point))
    }

    private func move(to point: CGPoint, duration: Double, timing: CAMediaTimingFunctionName) async {
        let frame = NSRect(origin: origin(forCenter: point), size: Self.windowSize)
        await withCheckedContinuation { continuation in
            NSAnimationContext.runAnimationGroup { context in
                context.duration = duration
                context.timingFunction = CAMediaTimingFunction(name: timing)
                panel.animator().setFrame(frame, display: true)
            } completionHandler: {
                continuation.resume()
            }
        }
    }
}

/// Dibo in his desktop window: drag to carry him, click to poke, double-click to send him home.
private struct DesktopDiboView: View {
    @ObservedObject var desktop: DesktopDibo
    @ObservedObject var companion: BotCompanion
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        let color = settings.botColor.color
        VStack(spacing: 2) {
            Spacer(minLength: 0)
            if let speech = companion.speech {
                DiboBubble(text: speech, color: color)
            }
            ZStack(alignment: .bottom) {
                if desktop.parachute {
                    DiboPropView(prop: .parachute)
                        .offset(y: -DesktopDibo.diboSize.height + 14)
                        .transition(.scale(scale: 0, anchor: .bottom))
                }
                Dibo(mood: desktop.held ? .focus : companion.mood, focusColor: color,
                     look: desktop.held ? 0 : desktop.look, lookY: desktop.held ? 1 : 0,
                     walking: desktop.walking, legs: desktop.legRows,
                     outfit: DiboLook.current.outfit, paused: companion.animationsPaused)
                    .frame(width: DesktopDibo.diboSize.width, height: DesktopDibo.diboSize.height)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { companion.sendHome() }
                    .onTapGesture { companion.poke() }
                    .gesture(
                        DragGesture(minimumDistance: 3)
                            .onChanged { _ in companion.carry(to: NSEvent.mouseLocation, fromDesktop: true) }
                            .onEnded { _ in companion.letGo(at: NSEvent.mouseLocation) }
                    )
                    .scaleEffect(desktop.scale, anchor: .bottom)
                    .rotationEffect(.degrees(desktop.spin), anchor: .center)
                    .diboGlitch(desktop.glitch)
            }
            .rotationEffect(.degrees(desktop.sway), anchor: .top)
        }
        .frame(width: DesktopDibo.windowSize.width, height: DesktopDibo.windowSize.height)
        .animation(.spring(response: 0.3, dampingFraction: 0.5), value: desktop.scale)
        .animation(.easeInOut(duration: 0.6), value: desktop.spin)
        .animation(.easeInOut(duration: 0.3), value: desktop.sway)
        .animation(.easeOut(duration: 0.25), value: desktop.parachute)
        .animation(.easeOut(duration: 0.2), value: companion.speech)
    }
}
