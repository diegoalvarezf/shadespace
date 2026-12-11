import AppKit
import Combine
import CoreGraphics

/// The notch pet. Decides where the bot is, what it is doing and which face it makes, from
/// the Pomodoro, coding agents, music, your activity and its own life stats.
///
/// Positions are abstract (a side of the notch, a fraction along the expanded strip); the view
/// turns them into points and animates between them.
@MainActor
final class BotCompanion: ObservableObject {
    enum Side { case left, right }

    /// Where it hangs out besides its usual spot: below the camera (collapsed) or sitting on
    /// the bottom edge of the card (expanded).
    enum Spot { case usual, below }

    /// Side of the camera housing the bot sits on while the island is collapsed.
    @Published private(set) var side: Side = .left
    /// True while it crosses behind the camera to the other side; both sides are shown.
    @Published private(set) var crossing = false
    /// 0…1 how far it is ducking behind the camera housing while peeking.
    @Published private(set) var peek: CGFloat = 0
    /// 0…1 position along the strip below the header while the island is expanded.
    @Published private(set) var stripPosition: CGFloat = 0.1
    @Published private(set) var walking = false
    @Published private(set) var spot: Spot = .usual
    /// Vertical jump offset in points (negative is up).
    @Published private(set) var jump: CGFloat = 0
    @Published private(set) var scale: CGFloat = 1
    /// Turned into a tomato for a moment.
    @Published private(set) var isTomato = false
    /// Horizontal shake offset and tilt (degrees), for being annoyed or dizzy.
    @Published private(set) var shake: CGFloat = 0
    @Published private(set) var tilt: Double = 0
    /// Full-turn rotation for the flip trick, in degrees.
    @Published private(set) var spin: Double = 0
    /// Data bits waiting on the strip for him to eat, as strip positions.
    @Published private(set) var bits: [CGFloat] = []
    /// Food you gave him, waiting on the strip, as a strip position.
    @Published private(set) var food: CGFloat?
    /// How far his legs are out: 0 tucked away … 4 standing. They only come out to walk.
    @Published private(set) var legRows = 0
    /// Where Dibo is: in the notch, in your hand, or out on the desktop.
    enum Place { case notch, held, desktop }
    @Published private(set) var place: Place = .notch
    /// Slow, eased moves (ducking behind the camera) instead of a walk or a spring.
    @Published private(set) var gliding = false

    /// What he's saying right now, shown in a speech bubble.
    @Published private(set) var speech: String?
    /// Teleport glitch on his notch self.
    @Published private(set) var glitch: DiboGlitch?
    /// Screen locked or displays asleep: his animations stop until you're back.
    @Published private(set) var animationsPaused = false

    /// His window for life outside the notch.
    private(set) lazy var desktop = DesktopDibo(companion: self)
    /// Where the pointer is, relative to him: -1, 0 or 1 on each axis.
    @Published private(set) var gazeX = 0
    @Published private(set) var gazeY = 0

    /// His position on screen, kept up to date by the view so the eyes can follow the pointer.
    var screenPoint: CGPoint?
    private var lastPointerMove = Date.distantPast
    /// How long the current walk takes, so the view animates it at walking pace.
    @Published private(set) var moveDuration: Double = 0.5
    @Published private(set) var look = 0
    @Published private(set) var asleep = false
    @Published private(set) var life = BotLife.load()
    /// Short reaction (greeting, celebration) that overrides the everyday face.
    @Published private(set) var reaction: Dibo.Mood?

    /// Walking speed along the expanded strip, in strip widths per second.
    private static let stripSpeed: CGFloat = 0.35
    /// No keyboard or mouse input for this long and the bot falls asleep.
    private static let sleepAfterIdle: TimeInterval = 10 * 60

    private weak var state: ShadespaceState?
    private weak var modules: ModuleRegistry?
    private var cancellables = Set<AnyCancellable>()
    private var behaviorTask: Task<Void, Never>?
    private var reactionTask: Task<Void, Never>?
    private var vitalsTimer: Timer?
    private var lastAttention = Date.distantPast
    private var recentClicks: [Date] = []
    private var pokeTask: Task<Void, Never>?
    private var lastMusicReward = Date()
    private var tuckTask: Task<Void, Never>?
    private var speechTask: Task<Void, Never>?
    private var lastSpoke = Date.distantPast
    private var lastNarration = Date.distantPast
    private var lastNarratedKind: String?
    private var lastChatter = Date()
    private var lastHungerLine = Date.distantPast
    /// While a scripted scene runs (feeding, clicks), the everyday routine waits.
    private var scripted = false

    init(state: ShadespaceState) {
        self.state = state
    }

    /// Starts life once the other modules exist.
    func start(modules: ModuleRegistry) {
        self.modules = modules
        life.advance(to: Date(), asleep: false)
        Task { await self.sayHello() }

        bindEvents(modules)
        watchScreen()
        behaviorTask = Task { [weak self] in await self?.liveLoop() }

        vitalsTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkVitals() }
        }
    }

    // MARK: - Face

    /// The face to draw right now: an agent that needs you, then reactions (clicks, results),
    /// then work and timers, then everyday life.
    var mood: Dibo.Mood {
        let session = state?.agentsActive == true ? modules?.agents.primarySession : nil
        // An agent waiting for you beats everything, even being clicked
        if let session, session.status == .needsInput { return session.botMood }
        if let reaction { return reaction }
        if let session { return session.botMood }
        if isTomato { return .tomato }
        if state?.pomodoroActive == true, let modules { return modules.pomodoro.mood }
        // Busy alongside you while a summary or a conversion runs
        switch state?.mode {
        case .aiReading, .fileConverting: return .working
        default: break
        }
        if asleep { return .sleep }
        if life.isStarving { return .sad }
        if modules?.nowPlaying.track?.isPlaying == true { return .dance }
        if life.isHungry || life.isGloomy { return .gloomy }
        return .focus
    }

    /// A Pomodoro is running: he keeps still wherever he is.
    var isFocusing: Bool { state?.pomodoroActive == true }

    /// Whether the bot may wander off its perch (not while timers or agents are on display).
    private var isFree: Bool {
        guard let state else { return false }
        return !state.agentsActive && !state.pomodoroActive && state.alert == nil
    }

    // MARK: - Events

    private func bindEvents(_ modules: ModuleRegistry) {
        guard let state else { return }

        // Pomodoro results arrive as island alerts
        state.$alert
            .compactMap { $0 }
            .sink { [weak self] alert in
                switch alert {
                case .pomodoro(finished: .focus, next: _): self?.record(.focusCompleted)
                case .pomodoroSkipped:                      self?.record(.focusSkipped)
                case .pomodoro(finished: _, next: .focus):  self?.say(.breakOver, force: true)
                case .trayAdded:                            self?.say(.trayAdded)
                default: break
                }
            }
            .store(in: &cancellables)

        modules.agents.onResult = { [weak self] status in
            self?.lastNarratedKind = nil
            self?.record(status == .finished ? .agentFinished : .agentFailed)
        }
        modules.agents.onActivity = { [weak self] event in self?.narrate(event) }

        // Opening the island counts as attention, and wakes it up
        state.$isExpanded
            .removeDuplicates()
            .sink { [weak self] expanded in
                guard let self, expanded else { return }
                if self.asleep { self.wake() }
                if Date().timeIntervalSince(self.lastAttention) > 5 * 60 {
                    self.lastAttention = Date()
                    self.record(.attention)
                }
            }
            .store(in: &cancellables)

        // A summary or a converted file is ready: he cheers
        state.$mode
            .removeDuplicates()
            .sink { [weak self] mode in
                switch mode {
                case .aiSummary:
                    self?.react(.celebrate, for: 2)
                    self?.say(.summaryReady, force: true)
                case .fileConversionDone:
                    self?.react(.celebrate, for: 2)
                    self?.say(.converted)
                case .fileConversionError:             self?.react(.sad, for: 2)
                default: break
                }
            }
            .store(in: &cancellables)

        // A new focus session: it turns into a tomato for a moment
        modules.pomodoro.$status
            .removeDuplicates()
            .scan((PomodoroTimer.Status.idle, PomodoroTimer.Status.idle)) { ($0.1, $1) }
            .sink { [weak self] previous, current in
                // Only when a session starts from scratch, not when resuming a pause
                guard let self, previous == .idle, case .running = current,
                      modules.pomodoro.phase == .focus else { return }
                self.say(.focusStart, force: true)
                Task { await self.turnIntoTomato(for: 3) }
            }
            .store(in: &cancellables)

        // An agent starts waiting for you: he tells you
        modules.agents.objectWillChange
            .receive(on: RunLoop.main)
            .map { [weak modules] in modules?.agents.needsInput ?? false }
            .removeDuplicates()
            .filter { $0 }
            .sink { [weak self] _ in self?.say(.agentNeedsYou, force: true) }
            .store(in: &cancellables)

        // Activities pin the bot to the left side, next to the countdown or agent line
        state.$agentsActive.combineLatest(state.$pomodoroActive)
            .sink { [weak self] agents, pomodoro in
                guard let self, agents || pomodoro else { return }
                if self.asleep { self.wake() }
                self.crossing = false
                self.peek = 0
                self.spot = .usual
                self.side = .left
                self.publishGeometry()
            }
            .store(in: &cancellables)
    }

    private func record(_ event: BotLife.Event) {
        life.record(event)
        life.save()
        switch event {
        case .focusCompleted, .agentFinished:
            say(event == .focusCompleted ? .focusDone : .agentDone, force: true)
            Task { await self.eatThenCheer() }
        case .focusSkipped, .agentFailed:
            say(event == .focusSkipped ? .focusSkipped : .agentFailed, force: true)
            react(.sad, for: 3)
        default: break
        }
    }

    func react(_ mood: Dibo.Mood, for seconds: TimeInterval) {
        reactionTask?.cancel()
        reaction = mood
        reactionTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.reaction = nil
        }
    }

    // MARK: - Clicks

    /// Being clicked: happy at first, annoyed after a few clicks, dizzy if you keep going.
    func poke() {
        let now = Date()
        recentClicks = recentClicks.filter { now.timeIntervalSince($0) < 2.5 } + [now]
        if asleep { asleep = false }

        pokeTask?.cancel()
        let clicks = recentClicks.count
        pokeTask = Task { [weak self] in
            guard let self else { return }
            switch clicks {
            case ...2:
                self.react(.wave, for: 1.5)
                if now.timeIntervalSince(self.lastAttention) > 60 {
                    self.lastAttention = now
                    self.record(.attention)
                }
                await self.bigJump(height: 8)
            case 3...5:
                self.react(.annoyed, for: 2.5)
                self.say(.angry, force: true)
                await self.shakeHead()
            default:
                self.recentClicks = []
                self.react(.dizzy, for: 3.5)
                self.say(.dizzy, force: true)
                await self.wobble(for: 3.2)
            }
        }
    }

    private func shakeHead() async {
        for offset: CGFloat in [-3, 3, -3, 3, -2, 2, 0] {
            guard !Task.isCancelled else { break }
            shake = offset
            try? await Task.sleep(for: .seconds(0.05))
        }
        shake = 0
    }

    private func wobble(for seconds: TimeInterval) async {
        let end = Date().addingTimeInterval(seconds)
        var right = true
        while Date() < end, !Task.isCancelled {
            tilt = right ? 12 : -12
            right.toggle()
            try? await Task.sleep(for: .seconds(0.25))
        }
        tilt = 0
    }

    // MARK: - Screen

    /// Pauses his animations while the screen is locked or the displays sleep.
    private func watchScreen() {
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        let pause: [(NotificationCenter, Notification.Name, Bool)] = [
            (workspace, NSWorkspace.screensDidSleepNotification, true),
            (workspace, NSWorkspace.screensDidWakeNotification, false),
            (workspace, NSWorkspace.sessionDidResignActiveNotification, true),
            (workspace, NSWorkspace.sessionDidBecomeActiveNotification, false),
            (distributed, Notification.Name("com.apple.screenIsLocked"), true),
            (distributed, Notification.Name("com.apple.screenIsUnlocked"), false),
        ]
        for (center, name, paused) in pause {
            center.publisher(for: name)
                .receive(on: RunLoop.main)
                .sink { [weak self] _ in self?.animationsPaused = paused }
                .store(in: &cancellables)
        }
    }

    // MARK: - Vitals and sleep

    private func checkVitals() {
        life.advance(to: Date(), asleep: asleep)
        life.save()

        if modules?.nowPlaying.track?.isPlaying == true, Date().timeIntervalSince(lastMusicReward) > 5 * 60 {
            lastMusicReward = Date()
            life.record(.musicListened)
        }

        let idle = Self.secondsSinceLastInput()
        if !asleep, life.isHungry, Date().timeIntervalSince(lastHungerLine) > 20 * 60 {
            lastHungerLine = Date()
            say(life.isStarving ? .starving : .hungry)
        }
        // Now and then, while you're around, he says something of his own
        if !asleep, idle < 60, Date().timeIntervalSince(lastChatter) > Double.random(in: 8...16) * 60 {
            lastChatter = Date()
            let roll = Double.random(in: 0..<1)
            if roll < 0.45, DiboSeason.of(Date()) != nil {
                say(.seasonal)
            } else if roll < 0.6, AppSettings.shared.botColor == .orange
                        || (AppSettings.shared.botColor == .auto && DiboLook.current.color == BotColor.orange.color) {
                say(.orange)
            } else {
                say(.idleChatter)
            }
        }
        let busy = state?.agentsActive == true || state?.pomodoroActive == true
            || modules?.nowPlaying.track?.isPlaying == true
        if !asleep, !busy, idle > Self.sleepAfterIdle || life.isTired {
            fallAsleep()
        } else if asleep, busy || (idle < 30 && !life.isTired) {
            wake()
        }
    }

    private func fallAsleep() {
        asleep = true
        walking = false
        look = 0
        peek = 0
        say(.sleeping, force: true)
        Task { await tuckLegs() }
    }

    private func wake() {
        asleep = false
        react(.wave, for: 2)
        say(.woke, force: true)
    }

    private static func secondsSinceLastInput() -> TimeInterval {
        // kCGAnyInputEventType: any keyboard, mouse or trackpad event
        guard let anyInput = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
    }

    // MARK: - Everyday behavior

    /// Picks a small action every few seconds: glance around, peek behind the camera,
    /// cross to the other side, or stroll along the strip when the island is open.
    private func liveLoop() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Double.random(in: 3...7)))
            guard !Task.isCancelled, !asleep, !scripted, reaction == nil, place == .notch,
                  let state else { continue }

            let roll = Double.random(in: 0..<1)
            if state.isExpanded, !state.pomodoroActive {
                if spot == .below {
                    // Down on the card's bottom edge: walk along it, then climb back up
                    switch roll {
                    case ..<0.45: await stroll()
                    case ..<0.75: await climbUp()
                    case ..<0.85: await bigJump(height: 10)
                    default:      await glance()
                    }
                } else {
                    switch roll {
                    case ..<0.3:  await stroll()
                    case ..<0.45: await jumpDown()
                    case ..<0.54: await bigJump(height: 12)
                    case ..<0.6:  await grow()
                    case ..<0.65: await turnIntoTomato(for: 3)
                    case ..<0.75: await collectBits()
                    case ..<0.81: await flip()
                    default:      await glance()
                    }
                }
                continue
            }

            if spot == .below { spot = .usual }
            // During a Pomodoro he keeps still: a glance now and then, nothing that jumps
            if state.pomodoroActive {
                if roll < 0.3 { await glance() }
                continue
            }
            switch roll {
            case ..<0.32:
                await glance()
            case ..<0.42 where isFree || state.agentsActive || state.pomodoroActive:
                await peekBehindCamera(for: Double.random(in: 1.2...2.2))
            case ..<0.52 where isFree:
                await crossToOtherSide()
            case ..<0.62 where isFree:
                // A longer stay, half hidden behind the camera
                await peekBehindCamera(for: Double.random(in: 3...7))
            case ..<0.7:
                await bigJump(height: 4)
            case ..<0.77 where isFree:
                await hangBelowCamera()
            case ..<0.8 where isFree:
                await turnIntoTomato(for: 2.5)
            default:
                break // just stand there, blinking
            }
        }
    }

    private func bigJump(height: CGFloat) async {
        jump = -height
        try? await Task.sleep(for: .seconds(0.22))
        jump = 0
        try? await Task.sleep(for: .seconds(0.5))
        tuckLegsSoon()
    }

    private func grow() async {
        scale = 1.5
        try? await Task.sleep(for: .seconds(Double.random(in: 1...1.6)))
        scale = 1
        try? await Task.sleep(for: .seconds(0.4))
    }

    /// Shrinks into a puff, comes back as a tomato, and later turns back into itself.
    func turnIntoTomato(for seconds: TimeInterval) async {
        guard !isTomato else { return }
        scale = 0.2
        try? await Task.sleep(for: .seconds(0.15))
        isTomato = true
        scale = 1
        try? await Task.sleep(for: .seconds(seconds))
        scale = 0.2
        try? await Task.sleep(for: .seconds(0.15))
        isTomato = false
        scale = 1
    }

    /// Hops down from the strip to the card's bottom edge.
    private func jumpDown() async {
        jump = -8
        try? await Task.sleep(for: .seconds(0.18))
        jump = 0
        spot = .below
        try? await Task.sleep(for: .seconds(0.6))
        tuckLegsSoon()
    }

    /// Jumps back up from the bottom edge to the strip.
    private func climbUp() async {
        jump = -10
        try? await Task.sleep(for: .seconds(0.15))
        spot = .usual
        jump = 0
        try? await Task.sleep(for: .seconds(0.6))
        tuckLegsSoon()
    }

    /// Drops below the camera housing to look around, then climbs back up.
    private func hangBelowCamera() async {
        spot = .below
        look = side == .left ? 1 : -1
        try? await Task.sleep(for: .seconds(Double.random(in: 1.5...2.5)))
        look = 0
        spot = .usual
        try? await Task.sleep(for: .seconds(0.4))
        tuckLegsSoon()
    }

    private func glance() async {
        look = Bool.random() ? -1 : 1
        try? await Task.sleep(for: .seconds(Double.random(in: 0.8...1.8)))
        look = 0
    }

    /// Slides slowly until half his body is behind the camera housing, stays there peeking,
    /// then slides back out.
    private func peekBehindCamera(for seconds: TimeInterval) async {
        look = side == .left ? 1 : -1
        moveDuration = 0.9
        gliding = true
        peek = 1
        try? await Task.sleep(for: .seconds(moveDuration))
        look = side == .left ? -1 : 1 // peeking back out at you
        try? await Task.sleep(for: .seconds(seconds))
        look = 0
        peek = 0
        try? await Task.sleep(for: .seconds(moveDuration))
        gliding = false
    }

    private func crossToOtherSide() async {
        // Show both sides, walk behind the camera, then shrink to the new side
        crossing = true
        publishGeometry()
        await extendLegs()
        try? await Task.sleep(for: .seconds(0.2))
        moveDuration = 1.6
        walking = true
        look = side == .left ? 1 : -1
        side = side == .left ? .right : .left
        try? await Task.sleep(for: .seconds(moveDuration))
        walking = false
        look = 0
        try? await Task.sleep(for: .seconds(0.3))
        crossing = false
        publishGeometry()
        tuckLegsSoon()
    }

    private func stroll() async {
        let target = CGFloat.random(in: 0...1)
        guard abs(target - stripPosition) > 0.08 else { return await glance() }
        await walk(to: target)
    }

    // MARK: - Scenes

    /// First appearance: two happy hops, as on the website.
    private func sayHello() async {
        react(.wave, for: 2)
        say(.hello, force: true)
        await bigJump(height: 6)
        await bigJump(height: 6)
    }

    /// A reward: he eats it, then cheers.
    private func eatThenCheer() async {
        react(.eating, for: 1.8)
        try? await Task.sleep(for: .seconds(1.8))
        react(.celebrate, for: 1.5)
    }

    /// A few data bits pop up along the strip and he walks over to eat each one.
    private func collectBits() async {
        bits = (0..<3).map { _ in CGFloat.random(in: 0.05...0.95) }
            .sorted { abs($0 - stripPosition) < abs($1 - stripPosition) }
        try? await Task.sleep(for: .seconds(0.6))
        while let next = bits.first, !Task.isCancelled, state?.isExpanded == true {
            await walk(to: next)
            bits.removeFirst()
            react(.eating, for: 0.7)
            try? await Task.sleep(for: .seconds(0.75))
        }
        bits = []
    }

    /// A high jump with a full turn in the air; he lands in his other costume.
    private func flip() async {
        jump = -16
        spin += 360
        try? await Task.sleep(for: .seconds(0.25))
        DiboLook.change()
        objectWillChange.send()
        try? await Task.sleep(for: .seconds(0.1))
        jump = 0
        try? await Task.sleep(for: .seconds(0.6))
    }

    private func walk(to target: CGFloat) async {
        let distance = abs(target - stripPosition)
        guard distance > 0.01 else { return }
        await extendLegs()
        look = target > stripPosition ? 1 : -1
        moveDuration = Double(distance / Self.stripSpeed)
        walking = true
        stripPosition = target
        try? await Task.sleep(for: .seconds(moveDuration))
        walking = false
        look = 0
        tuckLegsSoon()
    }

    // MARK: - Feeding

    /// You give him food. With the island open it drops onto the strip and he goes for it.
    func feed() {
        guard food == nil else { return }
        scripted = true
        if asleep { asleep = false }
        Task {
            defer { scripted = false }
            if state?.isExpanded == true {
                if spot == .below { await climbUp() }
                let spotToDrop = CGFloat.random(in: 0.05...0.95)
                food = spotToDrop
                try? await Task.sleep(for: .seconds(0.5))
                await walk(to: spotToDrop)
                food = nil
            }
            react(.eating, for: 1.8)
            say(.fed, force: true)
            life.record(.fed)
            life.save()
            try? await Task.sleep(for: .seconds(1.8))
            react(.rest, for: 1.5)
            await bigJump(height: 6)
        }
    }

    // MARK: - Speech

    /// Shows a line in his speech bubble for a moment. In the notch he only talks about your
    /// agents; out on the desktop he says more, but unforced lines stay rare.
    func say(_ line: DiboLine, force: Bool = false) {
        guard place != .notch || line.isAboutAgents else { return }
        guard force || Date().timeIntervalSince(lastSpoke) > 30 else { return }
        show(line.text)
    }

    /// Tells you, in plain words, what Claude is up to. Only when the kind of work changes,
    /// and not more than once every little while, so it reads like a translator, not a feed.
    func narrate(_ event: AgentEvent) {
        guard let (kind, text) = AgentNarration.line(for: event) else { return }
        let now = Date()
        guard kind != lastNarratedKind, now.timeIntervalSince(lastNarration) > Self.narrationGap else { return }
        lastNarratedKind = kind
        lastNarration = now
        show(text)
    }

    private static let narrationGap: TimeInterval = 20

    private func show(_ text: String) {
        // Quiet while you focus: no bubbles during a Pomodoro
        guard state?.pomodoroActive != true, !text.isEmpty else { return }
        lastSpoke = Date()
        speechTask?.cancel()
        speech = text
        speechTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2 + Double(text.count) * 0.045))
            guard !Task.isCancelled else { return }
            self?.speech = nil
        }
    }

    // MARK: - Carrying

    /// Dragged by the pointer, from the notch or from the desktop.
    func carry(to point: CGPoint, fromDesktop: Bool) {
        if place != .held {
            scripted = true
            if asleep { asleep = false }
            let grab = fromDesktop ? desktop.center : (screenPoint ?? point)
            place = .held
            state?.carryingDibo = true
            publishGeometry()
            desktop.pickUp(at: point, grabbedAt: grab)
        } else {
            desktop.carry(to: point)
        }
    }

    /// Dropped: back into the notch if over it, otherwise onto the desktop.
    func letGo(at point: CGPoint) {
        guard place == .held, let state else { return }
        state.carryingDibo = false
        if state.hotZoneRect.insetBy(dx: -20, dy: -20).contains(point) {
            settleInNotch(at: point)
        } else {
            place = .desktop
            publishGeometry()
            desktop.drop()
            scripted = false
        }
    }

    /// Back on the ground after a fall.
    func landed() {
        react(.dizzy, for: 0.8)
    }

    /// Double-clicked on the desktop: he glitches out there and back into the notch.
    func sendHome() {
        guard place == .desktop else { return }
        scripted = true
        say(.teleport, force: true)
        Task {
            await desktop.teleportOut()
            glitch = .gone
            place = .notch
            publishGeometry()
            await DiboGlitch.play(.in) { self.glitch = $0 }
            scripted = false
            await sayHello()
        }
    }

    /// Double-clicked in the notch: he glitches out and reappears down on the desktop.
    func teleportToDesktop() {
        guard place == .notch, let state else { return }
        scripted = true
        say(.teleport, force: true)
        Task {
            await DiboGlitch.play(.out) { self.glitch = $0 }
            place = .desktop
            publishGeometry()
            let screen = state.screen
            let x = CGFloat.random(in: (screen.visibleFrame.minX + 80)...(screen.visibleFrame.maxX - 80))
            await desktop.teleportIn(atX: x, on: screen)
            glitch = nil
            scripted = false
        }
    }

    private func settleInNotch(at point: CGPoint) {
        guard let state else { return }
        let canvas = NotchGeometry.canvasRect(on: state.screen)
        if state.isExpanded {
            // Where along the strip he was dropped
            let width = NotchGeometry.expandedSize(on: state.screen).width
            let left = canvas.midX - width / 2 + 26
            let usable = width - 52 - 90
            stripPosition = min(max((point.x - left) / usable, 0), 1)
            spot = .usual
        } else {
            side = point.x < canvas.midX ? .left : .right
        }
        desktop.hide()
        place = .notch
        publishGeometry()
        scripted = false
        Task { await bigJump(height: 6) }
    }

    // MARK: - Legs

    /// Pops his legs out a row at a time, like on the website.
    private func extendLegs() async {
        tuckTask?.cancel()
        while legRows < 4 {
            legRows = min(4, legRows + 2)
            try? await Task.sleep(for: .seconds(0.06))
        }
    }

    private func tuckLegs() async {
        while legRows > 0 {
            legRows = max(0, legRows - 2)
            try? await Task.sleep(for: .seconds(0.06))
        }
    }

    /// Tucks his legs away once he has stood still for a moment.
    private func tuckLegsSoon() {
        tuckTask?.cancel()
        tuckTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.8))
            guard let self, !Task.isCancelled, !self.walking else { return }
            await self.tuckLegs()
        }
    }

    // MARK: - Eyes

    /// Eyes follow the pointer, as on the website: one grid step toward it, and straight
    /// ahead when it's right on top of him.
    func pointerMoved(to point: NSPoint) {
        guard let me = screenPoint else { return }
        lastPointerMove = Date()
        let dx = point.x - me.x
        let dy = me.y - point.y // screen y grows upward; the grid grows downward
        let near = hypot(dx, dy) < 24
        let gx = near || abs(dx) < abs(dy) * 0.5 ? 0 : (dx > 0 ? 1 : -1)
        let gy = near || abs(dy) < abs(dx) * 0.5 ? 0 : (dy > 0 ? 1 : -1)
        if gx != gazeX { gazeX = gx }
        if gy != gazeY { gazeY = gy }
    }

    /// Where to look right now: at the pointer while it's moving, else wherever he's walking.
    var eyes: (x: Int, y: Int) {
        if walking { return (look, 0) }
        if Date().timeIntervalSince(lastPointerMove) < 3 { return (gazeX, gazeY) }
        return (look, 0)
    }

    private func publishGeometry() {
        state?.companionSide = side
        state?.companionCrossing = crossing
        // Away from the notch: the island goes back to hiding inside it
        state?.companionHidden = place != .notch
    }
}
