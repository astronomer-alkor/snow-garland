import AppKit
import SpriteKit

/// New Year fireworks over the whole screen: rockets, several kinds of bursts and the number of the
/// year written in sparks. The screen dims a little while they last.
final class FireworksShow {
    let node = SKNode()
    private(set) var done = false

    private struct Spark {
        let node: SKSpriteNode
        var x, y, vx, vy: CGFloat
        var age: CGFloat = 0
        let life: CGFloat
        let drag, gravity, width: CGFloat
        let twinkles: Bool
        /// Sparks that draw the year fly to a point and hang there for a while.
        var target: CGPoint?
        var from = CGPoint.zero
    }
    private struct Rocket {
        let node: SKSpriteNode
        let from, to: CGPoint
        var age: CGFloat = 0
        let time: CGFloat
        let burst: () -> Void
    }

    private let size: CGSize
    private let duration: CGFloat
    private let density: CGFloat
    private let year: Int
    private var t: CGFloat = 0
    private var nextRocket: CGFloat = 0.3
    private var yearLaunched = false
    private var yearUntil: CGFloat = 0
    private var stopping = false
    private var sparks: [Spark] = []
    private var rockets: [Rocket] = []
    private let dim: SKSpriteNode

    /// `density` below 1 means fewer sparks (Low Power Mode).
    init(size: CGSize, year: Int, duration: CGFloat, density: CGFloat = 1) {
        self.size = size
        self.year = year
        self.duration = duration
        self.density = density
        node.zPosition = 20
        dim = SKSpriteNode(color: .black, size: size)
        dim.anchorPoint = .zero
        dim.alpha = 0
        dim.zPosition = -1
        dim.run(.fadeAlpha(to: 0.5, duration: 1.2))
        node.addChild(dim)
    }

    /// No new rockets; what is in the air burns out.
    func stop() {
        guard !stopping else { return }
        stopping = true
        dim.run(.sequence([.wait(forDuration: 1.8), .fadeOut(withDuration: 1.5)]))
    }

    func step(dt: CGFloat) {
        t += dt
        if t >= duration { stop() }
        if !stopping {
            if !yearLaunched && t > 2.2 { launchYear() }
            nextRocket -= dt
            if nextRocket <= 0 {
                launch()
                // The last seconds are the finale.
                nextRocket = t > duration - 7 ? .random(in: 0.10...0.24) : .random(in: 0.25...0.7)
            }
        }
        stepRockets(dt)
        stepSparks(dt)
        if stopping && rockets.isEmpty && sparks.isEmpty && dim.alpha < 0.01 { done = true }
    }

    // MARK: Rockets

    private static let palette: [NSColor] = [
        NSColor(calibratedRed: 1.00, green: 0.30, blue: 0.28, alpha: 1), NSColor(calibratedRed: 1.00, green: 0.78, blue: 0.32, alpha: 1),
        NSColor(calibratedRed: 0.36, green: 0.95, blue: 0.52, alpha: 1), NSColor(calibratedRed: 0.36, green: 0.66, blue: 1.00, alpha: 1),
        NSColor(calibratedRed: 0.80, green: 0.48, blue: 1.00, alpha: 1), NSColor(calibratedRed: 1.00, green: 0.50, blue: 0.78, alpha: 1),
    ]
    private static let gold = NSColor(calibratedRed: 1, green: 0.76, blue: 0.38, alpha: 1)

    private func launch() {
        // While the year is up, stay at the sides so that it can be read.
        let x: CGFloat = t < yearUntil
            ? (Bool.random() ? .random(in: 0.05...0.2) : .random(in: 0.8...0.95))
            : .random(in: 0.1...0.9)
        let to = CGPoint(x: size.width * x, y: size.height * .random(in: 0.5...0.86))
        rocket(to: to) { [weak self] in self?.burst(at: to) }
    }

    private func launchYear() {
        yearLaunched = true
        yearUntil = t + 6
        let to = CGPoint(x: size.width / 2, y: size.height * 0.68)
        rocket(to: to) { [weak self] in self?.burstYear(at: to) }
    }

    private func rocket(to: CGPoint, burst: @escaping () -> Void) {
        let n = sprite(FireworksShow.gold, width: 5)
        n.size = CGSize(width: 46, height: 5)
        node.addChild(n)
        let from = CGPoint(x: to.x + .random(in: -60...60), y: -10)
        rockets.append(Rocket(node: n, from: from, to: to, time: .random(in: 0.9...1.25), burst: burst))
    }

    private func stepRockets(_ dt: CGFloat) {
        var i = 0
        while i < rockets.count {
            rockets[i].age += dt
            let r = rockets[i]
            let k = min(1, r.age / r.time)
            let e = 1 - (1 - k) * (1 - k) // slows down towards the top
            r.node.position = CGPoint(x: r.from.x + (r.to.x - r.from.x) * e, y: r.from.y + (r.to.y - r.from.y) * e)
            r.node.zRotation = atan2(r.to.y - r.from.y, r.to.x - r.from.x)
            r.node.size.width = 10 + 44 * (1 - k)
            if k >= 1 {
                r.node.removeFromParent()
                rockets.remove(at: i)
                r.burst()
            } else { i += 1 }
        }
    }

    // MARK: Bursts

    private func burst(at p: CGPoint) {
        let c = FireworksShow.palette.randomElement()!
        flash(at: p, color: c)
        switch Int.random(in: 0..<10) {
        case 0...3: // ball
            shell(at: p, count: 120, speed: .random(in: 330...450), color: c)
        case 4...6: // two colours, one inside the other
            shell(at: p, count: 90, speed: 430, color: c)
            shell(at: p, count: 50, speed: 215, color: FireworksShow.palette.randomElement()!)
        case 7: // tilted ring with a core
            let tilt = CGFloat.random(in: 0.25...0.6), turn = CGFloat.random(in: -0.6...0.6)
            let n = max(12, Int(54 * density))
            for i in 0..<n {
                let a = CGFloat(i) / CGFloat(n) * 2 * .pi
                let x = cos(a) * 400, y = sin(a) * 400 * tilt
                spark(at: p, vx: x * cos(turn) - y * sin(turn), vy: x * sin(turn) + y * cos(turn), color: c, life: 1.7)
            }
            shell(at: p, count: 40, speed: 170, color: FireworksShow.gold)
        default: // golden willow: slow to fade, falls in long threads
            shell(at: p, count: 110, speed: 340, color: FireworksShow.gold, life: 3.0, drag: 1.5, gravity: 95, twinkles: true)
        }
    }

    /// Sparks spread evenly over a sphere, seen from the side.
    private func shell(at p: CGPoint, count: Int, speed: CGFloat, color: NSColor, life: CGFloat = 1.7,
                       drag: CGFloat = 2.0, gravity: CGFloat = 70, twinkles: Bool = false) {
        for _ in 0..<max(8, Int(CGFloat(count) * density)) {
            let z = CGFloat.random(in: -1...1), a = CGFloat.random(in: 0...(2 * .pi)), r = (1 - z * z).squareRoot()
            let v = speed * .random(in: 0.92...1.06)
            spark(at: p, vx: r * cos(a) * v, vy: r * sin(a) * v, color: color, life: life * .random(in: 0.8...1.1),
                  drag: drag, gravity: gravity, twinkles: twinkles)
        }
    }

    private func burstYear(at p: CGPoint) {
        flash(at: p, color: FireworksShow.gold)
        let points = FireworksShow.points(of: String(year), width: min(size.width * 0.55, 760), step: density < 1 ? 15 : 10.5)
        for q in points {
            spark(at: p, vx: 0, vy: 0, color: FireworksShow.gold, life: .random(in: 5.0...5.8), width: 13, twinkles: true,
                  target: CGPoint(x: p.x + q.x, y: p.y + q.y))
        }
    }

    private func flash(at p: CGPoint, color: NSColor) {
        let f = sprite(color, width: 560)
        f.position = p
        f.alpha = 0.75
        node.addChild(f)
        f.run(.sequence([.group([.fadeOut(withDuration: 0.45), .scale(to: 1.5, duration: 0.45)]), .removeFromParent()]))
    }

    private func sprite(_ color: NSColor, width: CGFloat) -> SKSpriteNode {
        let s = SKSpriteNode(texture: Tex.glow, color: color, size: CGSize(width: width, height: width))
        s.colorBlendFactor = 1
        s.blendMode = .add
        return s
    }

    private func spark(at p: CGPoint, vx: CGFloat, vy: CGFloat, color: NSColor, life: CGFloat, drag: CGFloat = 2.0,
                       gravity: CGFloat = 70, width: CGFloat = 9, twinkles: Bool = false, target: CGPoint? = nil) {
        let n = SKSpriteNode(texture: Tex.spark, color: color, size: CGSize(width: width, height: width))
        n.colorBlendFactor = 0.8 // keeps the middle whiter than the edge
        n.blendMode = .add
        n.position = p
        node.addChild(n)
        sparks.append(Spark(node: n, x: p.x, y: p.y, vx: vx, vy: vy, life: life, drag: drag, gravity: gravity,
                            width: width, twinkles: twinkles, target: target, from: p))
    }

    private func stepSparks(_ dt: CGFloat) {
        var i = 0
        while i < sparks.count {
            var s = sparks[i]
            s.age += dt
            if s.age >= s.life {
                s.node.removeFromParent()
                sparks[i] = sparks[sparks.count - 1]
                sparks.removeLast()
                continue
            }
            let k = s.age / s.life
            if let q = s.target {
                if k < 0.72 {
                    let e = 1 - pow(1 - min(1, s.age / 0.8), 3)
                    s.x = s.from.x + (q.x - s.from.x) * e
                    s.y = s.from.y + (q.y - s.from.y) * e
                } else { // lets go and falls
                    s.target = nil
                    s.vx = .random(in: -14...14)
                    s.vy = 0
                }
            } else {
                let f = exp(-s.drag * dt)
                s.vx *= f
                s.vy = s.vy * f - s.gravity * dt
                s.x += s.vx * dt
                s.y += s.vy * dt
            }
            let v = s.target == nil ? hypot(s.vx, s.vy) : 0
            s.node.position = CGPoint(x: s.x, y: s.y)
            s.node.size = CGSize(width: s.width + v * 0.13, height: s.width) // a fast spark is a streak
            if v > 1 { s.node.zRotation = atan2(s.vy, s.vx) }
            var a = 1 - max(0, (k - 0.45) / 0.55)
            if s.twinkles && k > 0.3 { a *= .random(in: 0.45...1) }
            s.node.alpha = a
            sparks[i] = s
            i += 1
        }
    }

    /// Points that fill the text, relative to its centre.
    private static func points(of text: String, width: CGFloat, step: CGFloat) -> [CGPoint] {
        let font = NSFont.systemFont(ofSize: 100, weight: .bold)
        let str = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor.white, .kern: 6])
        let box = str.size()
        let w = Int(ceil(box.width)), h = Int(ceil(box.height))
        guard w > 0, h > 0, let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return [] }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        str.draw(at: .zero)
        NSGraphicsContext.restoreGraphicsState()
        guard let data = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        let scale = width / CGFloat(w), d = step / scale
        var out: [CGPoint] = []
        for y in stride(from: d / 2, to: CGFloat(h), by: d) {
            for x in stride(from: d / 2, to: CGFloat(w), by: d) where data[(h - 1 - Int(y)) * w + Int(x)] > 128 {
                out.append(CGPoint(x: (x - CGFloat(w) / 2) * scale + .random(in: -1...1), y: (y - CGFloat(h) / 2) * scale + .random(in: -1...1)))
            }
        }
        return out
    }
}

/// When the New Year comes, and how long is left.
enum NewYear {
    private static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }

    static func year(_ now: Date) -> Int { calendar.component(.year, from: now) }

    /// The year to write in the sky: the coming one in December, otherwise the current one.
    static func yearToShow(_ now: Date) -> Int {
        let c = calendar.dateComponents([.year, .month], from: now)
        return c.month == 12 ? c.year! + 1 : c.year!
    }

    /// Seconds since the current year began.
    static func sinceStart(_ now: Date) -> TimeInterval {
        now.timeIntervalSince(calendar.date(from: DateComponents(year: year(now)))!)
    }

    /// Time left for the menu bar, on December 31 only.
    static func countdown(_ now: Date) -> String? {
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        guard c.month == 12, c.day == 31, let next = calendar.date(from: DateComponents(year: c.year! + 1)) else { return nil }
        let s = Int(ceil(next.timeIntervalSince(now)))
        let left = s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
        return "\(c.year! + 1): \(left)"
    }
}
