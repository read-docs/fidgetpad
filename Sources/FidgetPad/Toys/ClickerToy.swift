import AppKit

/// A pen clicker. Pressing builds up light ticks, then the plunger snaps down and
/// latches. Press again to release it. Hysteresis keeps it from chattering.
final class ClickerToy: Toy {
    let id = "clicker"
    let title = "Clicker"
    let hint = "Press to click it down, press again to release."

    private let snapForce = 0.6
    private let releaseForce = 0.2
    private let tickStep = 0.15
    private var force: Double = 0
    private var latched = false
    private var engaged = false        // this press already crossed the snap point
    private var lastLevel = 0
    private var count = 0
    private var shown: Double = 0      // animated plunger depth 0…1

    func fingers(_ fingers: [Finger]) {}

    func press(_ force: Double) {
        self.force = force
        if !engaged {
            let level = Int(force / tickStep)
            if level > lastLevel && force < snapForce {
                Feedback.shared.fire(.tick, weight: Float(0.25 + 0.12 * Double(level)), sound: false)
            }
            lastLevel = max(lastLevel, level)
            if force >= snapForce {
                engaged = true
                latched.toggle()
                if latched { count += 1; Feedback.shared.fire(.pop, weight: 1) }
                else { Feedback.shared.fire(.thud, weight: 0.8) }
            }
        }
        if force < releaseForce {
            if engaged { Feedback.shared.fire(.bump, weight: 0.4) }
            engaged = false
            lastLevel = Int(force / tickStep)
        }
    }

    func step(dt: Double) {
        // Depth: pressing squishes the plunger; a latched plunger rests half-way in.
        let pressDepth = min(1, force / snapForce)
        let target = max(latched ? 0.55 : 0, engaged ? 1 : pressDepth * 0.8)
        shown += (target - shown) * min(1, dt * 30)
    }

    func draw(_ ctx: CGContext) {
        let cx = ToySpace.center.x - 70
        let bodyTop: CGFloat = 150
        let body = CGRect(x: cx - 22, y: 30, width: 44, height: bodyTop - 30)
        Draw.roundRect(ctx, body, radius: 14, fill: Palette.surface)
        // Plunger: sticks out 60 at rest, sinks as it's pressed.
        let out = 60 - 40 * CGFloat(shown)
        let plunger = CGRect(x: cx - 12, y: bodyTop - 8, width: 24, height: out + 8)
        Draw.roundRect(ctx, plunger, radius: 10, fill: latched ? Palette.accent : Palette.line)
        // Clip on the side.
        Draw.roundRect(ctx, CGRect(x: cx + 22, y: 70, width: 8, height: 70), radius: 4, fill: Palette.line)

        Draw.text("\(count)", at: CGPoint(x: ToySpace.center.x + 80, y: ToySpace.center.y + 10), size: 54,
                  color: Palette.ink, weight: .ultraLight, in: ctx)
        Draw.text("clicks", at: CGPoint(x: ToySpace.center.x + 80, y: ToySpace.center.y - 30), size: 11, in: ctx)
    }
}
