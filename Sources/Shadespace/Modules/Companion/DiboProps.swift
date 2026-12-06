import AppKit
import SwiftUI

/// Scenery for Dibo's adventures on the desktop, drawn as on the website: a parachute, a
/// spring, a brick with a battery inside, pipes and data bits. Pixel art on small grids.
enum DiboProp: Equatable {
    case parachute
    case spring(squashed: Bool)
    case brick(used: Bool)
    case battery
    case pipe
    case bit

    /// Grid size in units.
    var grid: CGSize {
        switch self {
        case .parachute: return CGSize(width: 18, height: 13)
        case .spring:    return CGSize(width: 12, height: 10)
        case .brick:     return CGSize(width: 10, height: 10)
        case .battery:   return CGSize(width: 6, height: 10)
        case .pipe:      return CGSize(width: 20, height: 18)
        case .bit:       return CGSize(width: 6, height: 6)
        }
    }

    /// Size on screen at 2 pt per unit, like the website.
    var size: CGSize { CGSize(width: grid.width * 2, height: grid.height * 2) }

    fileprivate struct Rect {
        let x, y, w, h: CGFloat
        let color: Color
        var opacity: Double = 1
    }

    private static let pink = BotColor.hex(0xff3c8e)
    private static let cyan = BotColor.hex(0x00e5ff)
    private static let green = BotColor.hex(0x00ff87)
    private static let gold = BotColor.hex(0xffe000)
    private static let silver = BotColor.hex(0xc8c8e0)
    private static let ink = BotColor.hex(0x0d0b1e)

    fileprivate var rects: [Rect] {
        switch self {
        case .parachute:
            return [
                Rect(x: 5, y: 0, w: 8, h: 1, color: Self.pink), Rect(x: 3, y: 1, w: 12, h: 1, color: Self.pink),
                Rect(x: 2, y: 2, w: 14, h: 1, color: Self.pink), Rect(x: 1, y: 3, w: 16, h: 2, color: Self.pink),
                // stripes
                Rect(x: 6, y: 0, w: 2, h: 5, color: Self.cyan), Rect(x: 10, y: 0, w: 2, h: 5, color: Self.cyan),
                // scalloped edge
                Rect(x: 1, y: 5, w: 2, h: 1, color: Self.pink), Rect(x: 8, y: 5, w: 2, h: 1, color: Self.pink),
                Rect(x: 15, y: 5, w: 2, h: 1, color: Self.pink),
            ]
        case .spring(let squashed):
            let h: CGFloat = squashed ? 6 : 10
            var rects = [Rect(x: 1, y: 10 - h, w: 10, h: 2, color: Self.pink)]
            for i in 0..<Int(h - 3) {
                rects.append(Rect(x: i % 2 == 1 ? 3 : 4, y: 10 - h + 2 + CGFloat(i), w: 5, h: 1,
                                  color: Self.silver, opacity: 0.8))
            }
            rects.append(Rect(x: 2, y: 9, w: 8, h: 1, color: Self.silver))
            return rects
        case .brick(let used):
            let fill = used ? BotColor.hex(0x3a2f52) : Self.pink
            let line = used ? BotColor.hex(0x24203a) : Self.ink
            var rects = [Rect(x: 0, y: 0, w: 10, h: 10, color: fill)]
            // mortar
            rects += [Rect(x: 0, y: 3, w: 10, h: 1, color: line), Rect(x: 0, y: 6, w: 10, h: 1, color: line),
                      Rect(x: 4, y: 0, w: 1, h: 3, color: line), Rect(x: 2, y: 4, w: 1, h: 2, color: line),
                      Rect(x: 7, y: 4, w: 1, h: 2, color: line), Rect(x: 5, y: 7, w: 1, h: 3, color: line)]
            // outline
            rects += [Rect(x: 0, y: 0, w: 10, h: 1, color: line), Rect(x: 0, y: 9, w: 10, h: 1, color: line),
                      Rect(x: 0, y: 0, w: 1, h: 10, color: line), Rect(x: 9, y: 0, w: 1, h: 10, color: line)]
            if !used { rects.append(Rect(x: 1, y: 1, w: 2, h: 1, color: .white, opacity: 0.35)) }
            return rects
        case .battery:
            return [
                Rect(x: 2, y: 0, w: 2, h: 1, color: Self.gold),
                Rect(x: 0, y: 1, w: 6, h: 9, color: Self.gold), Rect(x: 1, y: 2, w: 4, h: 7, color: Self.ink),
                Rect(x: 1, y: 6, w: 4, h: 3, color: Self.gold), Rect(x: 1, y: 4, w: 4, h: 1, color: Self.gold, opacity: 0.6),
            ]
        case .pipe:
            return [
                // body
                Rect(x: 2, y: 5, w: 16, h: 13, color: Self.green), Rect(x: 3, y: 6, w: 14, h: 12, color: Self.ink),
                Rect(x: 4, y: 7, w: 2, h: 10, color: Self.green, opacity: 0.45),
                Rect(x: 14, y: 7, w: 1, h: 10, color: Self.green, opacity: 0.2),
                // rim
                Rect(x: 0, y: 0, w: 20, h: 6, color: Self.green), Rect(x: 1, y: 1, w: 18, h: 4, color: Self.ink),
                Rect(x: 2, y: 2, w: 2, h: 2, color: Self.green, opacity: 0.45),
                Rect(x: 16, y: 2, w: 1, h: 2, color: Self.green, opacity: 0.2),
            ]
        case .bit:
            return [
                Rect(x: 2, y: 0, w: 2, h: 1, color: Self.cyan), Rect(x: 1, y: 1, w: 4, h: 1, color: Self.cyan),
                Rect(x: 0, y: 2, w: 6, h: 2, color: Self.cyan), Rect(x: 1, y: 4, w: 4, h: 1, color: Self.cyan),
                Rect(x: 2, y: 5, w: 2, h: 1, color: Self.cyan), Rect(x: 1, y: 2, w: 1, h: 1, color: .white, opacity: 0.6),
            ]
        }
    }
}

/// Draws a prop crisply at any size.
struct DiboPropView: View {
    let prop: DiboProp

    var body: some View {
        Canvas { context, size in
            let unit = min(size.width / prop.grid.width, size.height / prop.grid.height)
            for rect in prop.rects {
                let frame = CGRect(x: rect.x * unit, y: rect.y * unit, width: rect.w * unit, height: rect.h * unit)
                context.fill(Path(frame), with: .color(rect.color.opacity(rect.opacity)))
            }
            if prop == .parachute {
                // Three lines from the canopy down to his antenna
                var lines = Path()
                for (from, to) in [(2.0, 8.0), (9.0, 9.0), (16.0, 10.0)] {
                    lines.move(to: CGPoint(x: from * unit, y: 6 * unit))
                    lines.addLine(to: CGPoint(x: to * unit, y: 13 * unit))
                }
                context.stroke(lines, with: .color(BotColor.hex(0xc8c8e0).opacity(0.8)), lineWidth: unit / 2)
            }
        }
        .frame(width: prop.size.width, height: prop.size.height)
    }
}

/// A prop in its own little floating window, placed by its bottom-centre on screen.
@MainActor
final class DiboPropWindow {
    private let panel: NSPanel
    private let host: NSHostingView<DiboPropView>
    private(set) var prop: DiboProp

    /// `inFront` puts it above Dibo (pipes he hides inside), otherwise just below him.
    init(_ prop: DiboProp, inFront: Bool = false) {
        self.prop = prop
        host = NSHostingView(rootView: DiboPropView(prop: prop))
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: prop.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + (inFront ? 5 : 3))
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentView = host
    }

    var bottomCenter: CGPoint { CGPoint(x: panel.frame.midX, y: panel.frame.minY) }

    func show(at bottomCenter: CGPoint) {
        place(bottomCenter)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    func update(_ prop: DiboProp) {
        self.prop = prop
        let bottom = bottomCenter
        host.rootView = DiboPropView(prop: prop)
        panel.setContentSize(prop.size)
        place(bottom)
    }

    func move(to bottomCenter: CGPoint, duration: Double, timing: CAMediaTimingFunctionName = .easeInEaseOut) async {
        let frame = NSRect(origin: NSPoint(x: bottomCenter.x - prop.size.width / 2, y: bottomCenter.y), size: prop.size)
        await withCheckedContinuation { continuation in
            NSAnimationContext.runAnimationGroup { context in
                context.duration = duration
                context.timingFunction = CAMediaTimingFunction(name: timing)
                panel.animator().setFrame(frame, display: true)
            } completionHandler: { continuation.resume() }
        }
    }

    func close(fading: Bool = true) async {
        if fading {
            await withCheckedContinuation { continuation in
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.25
                    panel.animator().alphaValue = 0
                } completionHandler: { continuation.resume() }
            }
        }
        panel.orderOut(nil)
    }

    private func place(_ bottomCenter: CGPoint) {
        panel.setFrameOrigin(NSPoint(x: bottomCenter.x - prop.size.width / 2, y: bottomCenter.y))
    }
}
