import AppKit
import SpriteKit

/// Frost patterns that creep in from the screen corners while the mouse is idle and thaw when the
/// cursor moves (faster near the corner, like breathing on glass).
final class FrostLayer {
    let node = SKNode()
    private var corners: [(sprite: SKSpriteNode, anchor: CGPoint, level: CGFloat)] = []
    private var idle: CGFloat = 0
    private var lastMouse: CGPoint?
    static let size: CGFloat = 380

    /// Seconds of inactivity before frost starts and seconds to grow fully.
    private let startAfter: CGFloat = 25
    private let growTime: CGFloat = 150

    init(sceneSize: CGSize, topInset: CGFloat) {
        node.zPosition = 3
        let s = FrostLayer.size
        // bottom-left, bottom-right, top-left, top-right (top ones sit under the menu bar)
        let top = sceneSize.height - topInset
        let specs: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: 0, y: 0), 1, 1), (CGPoint(x: sceneSize.width, y: 0), -1, 1),
            (CGPoint(x: 0, y: top), 1, -1), (CGPoint(x: sceneSize.width, y: top), -1, -1),
        ]
        for (i, (p, sx, sy)) in specs.enumerated() {
            let sp = SKSpriteNode(texture: FrostLayer.textures[i % FrostLayer.textures.count], size: CGSize(width: s, height: s))
            sp.anchorPoint = .zero
            sp.xScale = sx
            sp.yScale = sy
            sp.position = p
            sp.alpha = 0
            node.addChild(sp)
            corners.append((sp, p, 0))
        }
    }

    func update(dt: CGFloat, mouse: CGPoint) {
        let moved = lastMouse.map { hypot(mouse.x - $0.x, mouse.y - $0.y) } ?? 0
        lastMouse = mouse
        idle = moved > 0.5 ? 0 : idle + dt
        for i in corners.indices {
            var c = corners[i]
            if idle > startAfter {
                c.level = min(1, c.level + dt / growTime)
            } else if moved > 0.5 {
                // Thaw: quick near the corner, slow elsewhere.
                let d = hypot(mouse.x - c.anchor.x, mouse.y - c.anchor.y)
                let near = max(0, 1 - d / (FrostLayer.size * 1.1))
                c.level = max(0, c.level - dt * (0.08 + 2.5 * near * min(1, moved / 8)))
            }
            // Grow outward from the corner: scale and fade together.
            let k = c.level
            c.sprite.alpha = 0.75 * min(1, k * 1.6)
            let scale = 0.35 + 0.65 * k
            c.sprite.xScale = (c.sprite.xScale < 0 ? -1 : 1) * scale
            c.sprite.yScale = (c.sprite.yScale < 0 ? -1 : 1) * scale
            corners[i] = c
        }
    }

    // MARK: Procedural frost texture

    static let textures: [SKTexture] = (0..<2).map { seed in makeTexture(seed: UInt64(seed) &+ 7) }

    private static func makeTexture(seed: UInt64) -> SKTexture {
        var rng = SplitMix(seed: seed)
        let s = FrostLayer.size
        return drawTexture(size: CGSize(width: s, height: s), scale: 2) { c in
            // Soft icy haze in the corner.
            let cs = CGColorSpaceCreateDeviceRGB()
            let haze = CGGradient(colorsSpace: cs, colors: [
                CGColor(red: 0.92, green: 0.96, blue: 1, alpha: 0.55),
                CGColor(red: 0.85, green: 0.92, blue: 1, alpha: 0.18),
                CGColor(red: 0.85, green: 0.92, blue: 1, alpha: 0),
            ] as CFArray, locations: [0, 0.45, 1])!
            c.drawRadialGradient(haze, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: s * 0.75, options: [])

            c.setShadow(offset: .zero, blur: 3, color: CGColor(red: 0.8, green: 0.9, blue: 1, alpha: 0.9))
            // Dendritic ice ferns growing from the corner region.
            func branch(_ p: CGPoint, _ angle: CGFloat, _ len: CGFloat, _ depth: Int) {
                guard depth < 5, len > 4 else { return }
                let end = CGPoint(x: p.x + cos(angle) * len, y: p.y + sin(angle) * len)
                c.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.75 - CGFloat(depth) * 0.12))
                c.setLineWidth(max(0.5, 1.8 - CGFloat(depth) * 0.35))
                c.move(to: p); c.addLine(to: end); c.strokePath()
                let n = Int(len / 9)
                for k in 1...max(1, n) {
                    let t = CGFloat(k) / CGFloat(n + 1)
                    let q = CGPoint(x: p.x + (end.x - p.x) * t, y: p.y + (end.y - p.y) * t)
                    let side: CGFloat = k % 2 == 0 ? 1 : -1
                    let sub = len * (0.38 - t * 0.2) * CGFloat(rng.next(0.7, 1.2))
                    branch(q, angle + side * .pi / 3 * CGFloat(rng.next(0.8, 1.1)), sub, depth + 1)
                }
            }
            for _ in 0..<14 {
                let start = CGPoint(x: CGFloat(rng.next(0, 0.35)) * s, y: CGFloat(rng.next(0, 0.35)) * s)
                let ang = CGFloat(rng.next(0.05, 1.5))
                branch(start, ang, s * CGFloat(rng.next(0.25, 0.55)), 0)
            }
            // Sparkly ice crystals.
            c.setShadow(offset: .zero, blur: 0, color: nil)
            for _ in 0..<260 {
                let r = s * CGFloat(pow(rng.next(0, 1), 1.8)) * 0.8
                let a = CGFloat(rng.next(0, .pi / 2))
                let p = CGPoint(x: cos(a) * r, y: sin(a) * r)
                c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: CGFloat(rng.next(0.2, 0.8))))
                let d = CGFloat(rng.next(0.6, 2))
                c.fillEllipse(in: CGRect(x: p.x, y: p.y, width: d, height: d))
            }
        }
    }
}

/// Small deterministic RNG so the frost looks the same every launch.
struct SplitMix {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func nextUInt() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func next(_ lo: Double, _ hi: Double) -> Double {
        lo + (hi - lo) * Double(nextUInt() >> 11) / Double(1 << 53)
    }
}
