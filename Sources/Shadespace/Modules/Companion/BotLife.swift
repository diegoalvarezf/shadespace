import Foundation

/// Dibo's vital signs, all in 0…1: how happy, how rested and how fed he is. They drift with
/// time and react to what you do; they never reach a state he can't recover from.
struct BotLife: Codable, Equatable {
    var happiness: Double = 0.7
    var energy: Double = 0.8
    /// 1 = full, 0 = starving. Feeding him fills it up.
    var fullness: Double = 0.8
    var updatedAt = Date()

    init(happiness: Double = 0.7, energy: Double = 0.8, fullness: Double = 0.8, updatedAt: Date = Date()) {
        self.happiness = happiness
        self.energy = energy
        self.fullness = fullness
        self.updatedAt = updatedAt
    }

    // Saved lives from before he could eat have no fullness yet
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        happiness = try container.decode(Double.self, forKey: .happiness)
        energy = try container.decode(Double.self, forKey: .energy)
        fullness = try container.decodeIfPresent(Double.self, forKey: .fullness) ?? 0.8
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }

    /// Things that happen around the bot.
    enum Event {
        case focusCompleted, focusSkipped
        case agentFinished, agentFailed
        case musicListened      // a few minutes of music
        case attention          // hovered or opened the island
        case fed
    }

    // Per-hour drift
    private static let happinessDecay = 0.03
    private static let energyDecayAwake = 0.04
    private static let energyGainAsleep = 0.2
    /// Hungry again after the better part of a working day.
    private static let hungerPerHour = 0.1

    var isTired: Bool { energy < 0.15 }
    var isGloomy: Bool { happiness < 0.3 }
    var isHungry: Bool { fullness < 0.35 }
    var isStarving: Bool { fullness < 0.15 }

    /// Applies the time passed since the last update.
    mutating func advance(to now: Date, asleep: Bool) {
        let hours = max(0, now.timeIntervalSince(updatedAt) / 3600)
        happiness -= Self.happinessDecay * hours
        energy += (asleep ? Self.energyGainAsleep : -Self.energyDecayAwake) * hours
        fullness -= Self.hungerPerHour * hours
        clamp()
        updatedAt = now
    }

    mutating func record(_ event: Event) {
        switch event {
        case .focusCompleted: happiness += 0.15; energy -= 0.05
        case .focusSkipped:   happiness -= 0.1
        case .agentFinished:  happiness += 0.05
        case .agentFailed:    happiness -= 0.05
        case .musicListened:  happiness += 0.02
        case .attention:      happiness += 0.01
        case .fed:            fullness += 0.35; happiness += 0.03
        }
        clamp()
    }

    private mutating func clamp() {
        // A small floor keeps the bot recoverable: neglected, never gone
        happiness = min(max(happiness, 0.05), 1)
        energy = min(max(energy, 0.05), 1)
        fullness = min(max(fullness, 0.05), 1)
    }

    // MARK: - Persistence

    private static let key = "companion.life"

    static func load() -> BotLife {
        guard let data = UserDefaults.standard.data(forKey: key),
              let life = try? JSONDecoder().decode(BotLife.self, from: data) else { return BotLife() }
        return life
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
