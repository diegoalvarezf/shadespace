import SwiftUI

/// Dibo, the pixel robot from diegoalvarezf.dev, living in the notch. Same design as on the
/// website: antenna, outlined head with square eyes, neck and little legs, on a 16-unit grid,
/// with seasonal costumes. Faces follow his moods; the eyes follow the pointer.
struct Dibo: View {
    enum Mood: Equatable {
        /// Plain eyes, blinking (Pomodoro focus, everyday idle).
        case focus
        /// Happy ^ ^ with a bounce (Pomodoro break).
        case rest
        /// Closed eyes and floating z's (paused Pomodoro, asleep).
        case paused, sleep
        /// Jumping for joy.
        case celebrate
        /// Crying, and just sad.
        case sad, gloomy
        /// Agent activity: typing away, or waiting for you.
        case working, needsYou
        /// Everyday life as a companion.
        case dance, wave, eating
        /// His Pomodoro alter ego: a pixel tomato with the same face.
        case tomato
        /// Reactions to being clicked: a few times, then too many times.
        case annoyed, dizzy
    }

    var mood: Mood
    /// His colour while focused; breaks are green so the Pomodoro phase reads at a glance.
    var focusColor: Color = BotColor.cyan.color
    /// The expanded card can afford a slightly livelier timeline than the notch.
    var animated = false
    /// Where the eyes point, in grid units: -1, 0 or 1 on each axis.
    var look = 0
    var lookY = 0
    /// Steps with his legs while walking.
    var walking = false
    /// How far his legs are out, 0 (tucked away, sitting on his neck) to 4 (standing).
    var legs = 0
    var outfit: DiboOutfit? = nil
    /// Stops the animation entirely (screen locked or asleep: nobody's looking).
    var paused = false

    /// Width in grid units; rows run from -4 (room for hats) to 17 (his feet).
    static let columns = 16
    static let topRow = -4
    static let rows = 22

    private static let screen = Color(red: 0.05, green: 0.04, blue: 0.12) // #0d0b1e

    var body: some View {
        // Asleep he barely moves, so a slow timeline is enough
        let interval = mood == .sleep ? 0.4 : (animated || walking ? 0.08 : 0.12)
        TimelineView(.animation(minimumInterval: interval, paused: paused)) { ctx in
            let sprite = Self.sprite(mood: mood, time: ctx.date.timeIntervalSinceReferenceDate,
                                     look: look, lookY: lookY, walking: walking, legs: legs, outfit: outfit)
            let accent = Self.accent(for: mood, focusColor: focusColor)
            Canvas(rendersAsynchronously: false) { context, size in
                // Half-point steps are whole device pixels on Retina, so the art stays crisp
                let fit = min(size.width / CGFloat(Self.columns), size.height / CGFloat(Self.rows))
                let cell = max(1, (fit * 2).rounded(.down) / 2)
                let originX = ((size.width - cell * CGFloat(Self.columns)) / 2).rounded(.down)
                // Feet on the bottom edge
                let originY = (size.height - cell * CGFloat(Self.rows)).rounded(.down)
                for pixel in sprite {
                    let rect = CGRect(x: originX + CGFloat(pixel.x) * cell,
                                      y: originY + CGFloat(pixel.y - Self.topRow) * cell,
                                      width: cell, height: cell)
                    context.fill(Path(rect), with: .color(pixel.ink.color(accent: accent)))
                }
            }
        }
        .aspectRatio(CGFloat(Self.columns) / CGFloat(Self.rows), contentMode: .fit)
    }

    static let restColor = Color(red: 0, green: 1, blue: 0.53)      // #00ff87
    static let pausedColor = Color(white: 0.6)
    static let alertColor = Color(red: 1, green: 0.88, blue: 0)     // #ffe000
    static let angryColor = Color(red: 1, green: 0.235, blue: 0.557) // #ff3c8e

    static func accent(for mood: Mood, focusColor: Color) -> Color {
        switch mood {
        case .rest:   return restColor
        case .paused: return pausedColor
        default:      return focusColor
        }
    }

    // MARK: - Sprite

    fileprivate enum Ink {
        case accent, dim, faint, screen, custom(Color)

        func color(accent: Color) -> Color {
            switch self {
            case .accent:            return accent
            case .dim:               return accent.opacity(0.4)
            case .faint:             return accent.opacity(0.6)
            case .screen:            return Dibo.screen
            case .custom(let color): return color
            }
        }
    }

    fileprivate struct Pixel {
        let x: Int
        let y: Int
        let ink: Ink
    }

    private static func sprite(mood: Mood, time t: Double, look: Int, lookY: Int,
                               walking: Bool, legs: Int, outfit: DiboOutfit?) -> [Pixel] {
        let tick = Int(t * 8)
        var dy = 0
        var dx = 0
        var antennaSway = 0

        switch mood {
        case .focus:
            // A short hop every ten seconds
            let loop = t.truncatingRemainder(dividingBy: 10)
            if loop >= 8.2 && loop < 8.8 { dy = tick % 2 == 0 ? -1 : 0 }
        case .rest, .wave:
            // Happy bounce, as on the website
            dy = (tick / 3) % 2 == 0 ? 0 : -1
            if mood == .wave { antennaSway = tick % 2 == 0 ? -1 : 1 }
        case .celebrate:
            // Jumping for joy
            dy = (tick / 2) % 2 == 0 ? -2 : 0
        case .needsYou:
            dy = (tick / 2) % 2 == 0 ? 0 : -1
        case .dance:
            dx = (tick / 2) % 2 == 0 ? -1 : 1
            dy = tick % 2 == 0 ? 0 : -1
            antennaSway = -dx
        case .dizzy:
            dx = (tick / 2) % 2 == 0 ? -1 : 1
        default:
            break
        }
        if walking { dy = tick % 2 == 0 ? 0 : -1 }

        // With his legs tucked away the body sits lower, on the ground
        let legRows = min(max(legs, 0), 4)
        var lift = 0
        var pixels: [Pixel] = []
        func put(_ x: Int, _ y: Int, _ ink: Ink, moves: Bool = true) {
            let px = moves ? x + dx : x
            let py = moves ? y + dy + lift : y
            guard (0..<columns).contains(px), (topRow..<(topRow + rows)).contains(py) else { return }
            pixels.append(Pixel(x: px, y: py, ink: ink))
        }
        func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ ink: Ink, moves: Bool = true) {
            for row in y..<(y + h) { for col in x..<(x + w) { put(col, row, ink, moves: moves) } }
        }

        if mood == .tomato {
            drawTomato(time: t, look: look, rect: rect)
            return pixels
        }

        // Legs under the neck, popping out a row at a time; while walking they take turns stepping
        if legRows > 0 {
            let full = legRows == 4
            let leftUp = full && walking && tick % 4 < 2
            let rightUp = full && walking && tick % 4 >= 2
            let top = 18 - legRows
            if top <= 16 {
                rect(5, top - (leftUp ? 1 : 0), 2, 17 - top, .faint)
                rect(9, top - (rightUp ? 1 : 0), 2, 17 - top, .faint)
            }
            rect(4, 17 - (leftUp ? 1 : 0), 3, 1, .accent)
            rect(9, 17 - (rightUp ? 1 : 0), 3, 1, .accent)
        }
        lift = 4 - legRows

        // Antenna (under the hat when he wears one; the tip sways when dancing or waving)
        if outfit?.antenna ?? true {
            rect(7 + antennaSway, 0, 2, 1, .accent)
            rect(7, 1, 2, 2, .accent)
        }

        // Head: dark screen with a one-pixel outline
        rect(2, 3, 12, 9, .screen)
        for x in 2...13 { put(x, 3, .accent); put(x, 11, .accent) }
        for y in 3...11 { put(2, y, .accent); put(13, y, .accent) }

        // Costume over the head, under the eyes (hats)
        for piece in outfit?.under ?? [] { rect(piece.x, piece.y, piece.w, piece.h, .custom(piece.color)) }

        // Eyes by mood
        let blink = t.truncatingRemainder(dividingBy: 3.7) < 0.15
        let gx = min(max(look, -1), 1)
        let gy = min(max(lookY, -1), 1)
        switch mood {
        case .focus, .celebrate:
            if blink && mood == .focus {
                rect(4 + gx, 8 + gy, 3, 1, .accent)
                rect(9 + gx, 8 + gy, 3, 1, .accent)
            } else {
                rect(4 + gx, 6 + gy, 3, 3, .accent)
                rect(9 + gx, 6 + gy, 3, 3, .accent)
            }
        case .rest, .wave, .dance:
            // ^ ^
            for ex in [4, 9] {
                put(ex, 7, .accent); rect(ex + 1, 6, 1, 2, .accent); put(ex + 2, 7, .accent)
            }
        case .sad, .gloomy:
            rect(4, 8, 3, 1, .accent)
            rect(9, 8, 3, 1, .accent)
            if mood == .sad {
                // Tears falling from both eyes, out of step
                rect(5, 9 + tick % 3, 1, 1, .faint)
                rect(10, 9 + (tick + 1) % 3, 1, 1, .faint)
            }
        case .paused, .sleep:
            rect(4, 8, 3, 1, .faint)
            rect(9, 8, 3, 1, .faint)
            // Floating z's
            let lift = Int(t * 1.5) % 3
            if lift != 2 {
                let z = Ink.custom(alertColor)
                rect(13, 1 - lift, 2, 1, z, moves: false)
                put(14, 2 - lift, z, moves: false)
                rect(13, 3 - lift, 2, 1, z, moves: false)
            }
        case .eating:
            // Winking left eye, chomping mouth, food sliding in from the right
            if tick % 4 < 2 { rect(4, 7, 3, 1, .accent) }
            rect(9, 6, 3, 3, .accent)
            if tick % 2 == 0 { rect(5, 10, 2, 1, .faint) } else { rect(8, 10, 2, 1, .faint) }
            let slide = tick % 4
            if slide < 3 { rect(13 - slide * 2, 9, 2, 2, .custom(angryColor)) }
        case .annoyed:
            // Angry: pink eyes with the inner corners pulled down
            let pink = Ink.custom(angryColor)
            put(4 + gx, 6, pink); rect(4 + gx, 7, 3, 2, pink)
            put(11 + gx, 6, pink); rect(9 + gx, 7, 3, 2, pink)
        case .dizzy:
            // X eyes
            for ex in [4, 9] {
                put(ex, 6, .accent); put(ex + 2, 6, .accent); put(ex + 1, 7, .accent)
                put(ex, 8, .accent); put(ex + 2, 8, .accent)
            }
        case .working:
            // Eyes on the keys, keystrokes flickering along the bottom of the screen
            rect(4, 7 + (blink ? 1 : 0), 3, blink ? 1 : 2, .accent)
            rect(9, 7 + (blink ? 1 : 0), 3, blink ? 1 : 2, .accent)
            put(4 + (tick * 3) % 8, 10, .dim)
            put(4 + (tick * 5 + 3) % 8, 10, .dim)
        case .needsYou:
            rect(4, 6, 3, 3, .accent)
            rect(9, 6, 3, 3, .accent)
            // A blinking "!" beside the antenna
            if tick % 4 < 3 {
                let mark = Ink.custom(alertColor)
                rect(14, -1, 2, 3, mark, moves: false)
                rect(14, 3, 2, 1, mark, moves: false)
            }
        case .tomato:
            break
        }

        // Neck
        rect(6, 12, 4, 2, .dim)

        // Costume pieces worn on the face (glasses, a red nose)
        for piece in outfit?.over ?? [] { rect(piece.x, piece.y, piece.w, piece.h, .custom(piece.color)) }
        return pixels
    }

    /// Round red body, a leafy crown and Dibo's own eyes.
    private static func drawTomato(time t: Double, look: Int,
                                   rect: (Int, Int, Int, Int, Ink, Bool) -> Void) {
        let red = Ink.custom(Color(red: 1, green: 0.33, blue: 0.27))
        let shade = Ink.custom(Color(red: 0.8, green: 0.18, blue: 0.16))
        let leaf = Ink.custom(Color(red: 0.36, green: 0.8, blue: 0.35))
        let face = Ink.custom(Color(red: 0.25, green: 0.04, blue: 0.05))

        rect(7, 1, 2, 1, leaf, true)
        rect(5, 2, 2, 1, leaf, true); rect(9, 2, 2, 1, leaf, true)
        rect(6, 3, 4, 1, leaf, true)

        let rows: [(Int, Int, Int)] = [(4, 4, 8), (5, 3, 10), (6, 2, 12), (7, 2, 12), (8, 2, 12),
                                       (9, 2, 12), (10, 2, 12), (11, 3, 10), (12, 4, 8)]
        for (y, x, w) in rows { rect(x, y, w, 1, y >= 11 ? shade : red, true) }
        rect(4, 5, 1, 1, .custom(.white.opacity(0.7)), true)
        rect(3, 6, 1, 1, .custom(.white.opacity(0.7)), true)

        let blink = t.truncatingRemainder(dividingBy: 3.7) < 0.15
        for x in [5, 9] {
            rect(x + look, blink ? 8 : 7, 2, blink ? 1 : 2, face, true)
        }
        rect(7, 10, 2, 1, face, true)

        // Little legs, like his own
        rect(5, 13, 2, 3, red, true); rect(4, 16, 3, 1, shade, true)
        rect(9, 13, 2, 3, red, true); rect(9, 16, 3, 1, shade, true)
    }
}

// MARK: - Colours, seasons and costumes (as on the website)

/// Dibo's colours. Cyan is his own; Auto picks the day's look like the website does.
enum BotColor: String, CaseIterable {
    case auto, cyan, orange, pink, green, gold, purple, red, silver

    var title: String {
        self == .auto ? "Auto (like the website)" : rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }

    var color: Color {
        switch self {
        case .auto:   return DiboLook.current.color
        case .cyan:   return Self.hex(0x00e5ff)
        case .orange: return Self.hex(0xff7900)
        case .pink:   return Self.hex(0xff3c8e)
        case .green:  return Self.hex(0x00ff87)
        case .gold:   return Self.hex(0xffe000)
        case .purple: return Self.hex(0xa78bfa)
        case .red:    return Self.hex(0xff3c5a)
        case .silver: return Self.hex(0xc8c8e0)
        }
    }

    static func hex(_ value: Int) -> Color {
        Color(red: Double((value >> 16) & 0xff) / 255,
              green: Double((value >> 8) & 0xff) / 255,
              blue: Double(value & 0xff) / 255)
    }
}

/// Times of the year Dibo dresses up for.
enum DiboSeason {
    case halloween, xmas, newyear, valentine, summer

    static func of(_ date: Date) -> DiboSeason? {
        let calendar = Calendar.current
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        if (month == 10 && day >= 24) || (month == 11 && day <= 2) { return .halloween }
        if (month == 12 && day >= 31) || (month == 1 && day <= 2) { return .newyear }
        if month == 12 || (month == 1 && day <= 6) { return .xmas }
        if month == 2 && (12...15).contains(day) { return .valentine }
        if month == 7 || month == 8 { return .summer }
        return nil
    }
}

/// A costume on Dibo's grid: `under` is drawn over his head but under his eyes (hats),
/// `over` on top of everything (glasses, a nose). Hats may reach up to row -4.
struct DiboOutfit: Equatable {
    struct Piece: Equatable {
        let x, y, w, h: Int
        let color: Color
    }

    var antenna: Bool
    var under: [Piece] = []
    var over: [Piece] = []

    private static func p(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ hex: Int) -> Piece {
        Piece(x: x, y: y, w: w, h: h, color: BotColor.hex(hex))
    }

    static let witch = DiboOutfit(antenna: false, under: [
        p(1, 2, 14, 1, 0x7a3cff), p(4, 1, 8, 1, 0xff9d00), p(5, 0, 6, 1, 0x7a3cff),
        p(6, -1, 4, 1, 0x7a3cff), p(7, -2, 3, 1, 0x7a3cff), p(9, -3, 2, 1, 0x7a3cff),
    ])
    static let pumpkin = DiboOutfit(antenna: false, under: [
        p(7, -2, 2, 1, 0x00ff87), p(4, -1, 8, 1, 0xff9d00), p(3, 0, 10, 3, 0xff9d00),
        p(6, -1, 1, 4, 0xc86f00), p(9, -1, 1, 4, 0xc86f00), p(5, 0, 1, 1, 0x0d0b1e),
        p(10, 0, 1, 1, 0x0d0b1e), p(6, 2, 4, 1, 0x0d0b1e),
    ])
    static let santa = DiboOutfit(antenna: false, under: [
        p(2, 2, 12, 1, 0xf0f0f0), p(3, 1, 10, 1, 0xff3c5a), p(4, 0, 8, 1, 0xff3c5a),
        p(6, -1, 6, 1, 0xff3c5a), p(9, -2, 4, 1, 0xff3c5a), p(12, -3, 2, 2, 0xf0f0f0),
    ])
    static let reindeer = DiboOutfit(antenna: false, under: [
        p(4, 0, 1, 3, 0xb07040), p(3, -2, 1, 3, 0xb07040), p(5, -1, 1, 1, 0xb07040),
        p(11, 0, 1, 3, 0xb07040), p(12, -2, 1, 3, 0xb07040), p(10, -1, 1, 1, 0xb07040),
    ], over: [p(7, 9, 2, 2, 0xff3c5a)])
    static let party = DiboOutfit(antenna: false, under: [
        p(5, 2, 6, 1, 0x00e5ff), p(6, 1, 4, 1, 0xff3c8e), p(7, 0, 2, 1, 0x00e5ff),
        p(7, -1, 2, 1, 0xff3c8e), p(7, -3, 2, 2, 0xffe000),
    ])
    static let topHat = DiboOutfit(antenna: false, under: [
        p(3, 2, 10, 1, 0x3a3a5a), p(5, -3, 6, 5, 0x3a3a5a), p(5, 0, 6, 1, 0xffe000), p(6, -2, 1, 2, 0x5a5a80),
    ])
    static let heart = DiboOutfit(antenna: false, under: [
        p(7, 0, 2, 3, 0x00e5ff), p(5, -4, 2, 1, 0xff3c8e), p(9, -4, 2, 1, 0xff3c8e),
        p(5, -3, 6, 1, 0xff3c8e), p(6, -2, 4, 1, 0xff3c8e), p(7, -1, 2, 1, 0xff3c8e),
    ])
    static let bow = DiboOutfit(antenna: true, under: [
        p(3, 1, 3, 3, 0xff3c8e), p(10, 1, 3, 3, 0xff3c8e), p(6, 2, 4, 1, 0xff3c8e),
    ])
    static let sunglasses = DiboOutfit(antenna: true, over: [
        p(3, 6, 4, 3, 0x000000), p(9, 6, 4, 3, 0x000000), p(7, 6, 2, 1, 0x000000),
        p(4, 6, 1, 1, 0x00e5ff), p(10, 6, 1, 1, 0x00e5ff),
    ])
    static let strawHat = DiboOutfit(antenna: false, under: [
        p(0, 2, 16, 1, 0xf2c14e), p(4, 0, 8, 2, 0xf2c14e), p(4, 1, 8, 1, 0xff3c5a), p(5, -1, 6, 1, 0xf2c14e),
    ])

    static func pair(for season: DiboSeason) -> [DiboOutfit] {
        switch season {
        case .halloween: return [witch, pumpkin]
        case .xmas:      return [santa, reindeer]
        case .newyear:   return [party, topHat]
        case .valentine: return [heart, bow]
        case .summer:    return [sunglasses, strawHat]
        }
    }
}

/// Today's look: which of the season's two costumes he wears and what colour he's painted.
/// Random per launch, like a visit to the website; `change()` re-rolls it.
struct DiboLook {
    var outfitIndex: Int
    var color: Color

    private(set) static var current = DiboLook.roll()

    var outfit: DiboOutfit? {
        DiboSeason.of(Date()).map { DiboOutfit.pair(for: $0)[outfitIndex % 2] }
    }

    static func change() {
        current = DiboLook(outfitIndex: current.outfitIndex + 1, color: pickColor())
    }

    private static func roll() -> DiboLook {
        DiboLook(outfitIndex: Int.random(in: 0...1), color: pickColor())
    }

    /// Each season has colours that suit it; the rest of the year he's now and then orange,
    /// sometimes another of the site's colours, and otherwise his own cyan.
    private static func pickColor() -> Color {
        var roll = Double.random(in: 0..<1)
        if let season = DiboSeason.of(Date()) {
            let chances: [(BotColor, Double)]
            switch season {
            case .halloween: chances = [(.orange, 0.5), (.purple, 0.2)]
            case .xmas:      chances = [(.red, 0.35), (.green, 0.35)]
            case .newyear:   chances = [(.gold, 0.45), (.silver, 0.2)]
            case .valentine: chances = [(.pink, 0.45), (.red, 0.25)]
            case .summer:    chances = [(.gold, 0.3), (.green, 0.2), (.orange, 0.1)]
            }
            for (color, chance) in chances {
                if roll < chance { return color.color }
                roll -= chance
            }
            return BotColor.cyan.color
        }
        if roll < 0.15 { return BotColor.orange.color }
        if roll < 0.4 { return [BotColor.pink, .green, .gold, .purple].randomElement()!.color }
        return BotColor.cyan.color
    }
}
