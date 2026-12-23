import AppKit
import SpriteKit

/// Snowballs rolled with the cursor and stacked into snowmen.
/// Clicks pass through the overlay, so rolling is done by holding ⌥ Option and moving the cursor along
/// a snow drift; releasing ⌥ leaves the ball there, or stacks it if released on top of another ball.
final class SnowBall {
    let node = SKNode()
    let sprite = SKSpriteNode(texture: SnowBall.texture)
    let decor = SKNode()
    var r: CGFloat { didSet { sprite.size = CGSize(width: 2 * r, height: 2 * r) } }
    var pile: Pile
    var offsetX: CGFloat // relative to pile.originX
    weak var below: SnowBall?
    weak var above: SnowBall?
    var dropT: CGFloat = 1 // 0→1 settling animation when stacked

    init(pile: Pile, x: CGFloat, r: CGFloat) {
        self.pile = pile
        self.offsetX = x - pile.originX
        self.r = r
        sprite.size = CGSize(width: 2 * r, height: 2 * r)
        node.addChild(sprite)
        node.addChild(decor)
        decor.zPosition = 0.1
        node.zPosition = 6.5
    }

    var x: CGFloat { below?.x ?? pile.originX + offsetX }

    /// Resting position (y of center); nil when the spot is hidden (covered by a window).
    var restY: CGFloat? {
        if let b = below, let by = b.restY { return by + b.r + r * 0.78 }
        guard below == nil, let top = pile.surfaceY(at: x) else { return nil }
        return min(top, pile.baseY + 3) + r - 1.5
    }

    static let texture: SKTexture = drawTexture(size: CGSize(width: 48, height: 48)) { c in
        let cs = CGColorSpaceCreateDeviceRGB()
        c.addEllipse(in: CGRect(x: 0.5, y: 0.5, width: 47, height: 47))
        c.clip()
        let g = CGGradient(colorsSpace: cs, colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 1),
            CGColor(red: 0.93, green: 0.96, blue: 1, alpha: 1),
            CGColor(red: 0.74, green: 0.82, blue: 0.93, alpha: 1),
        ] as CFArray, locations: [0, 0.55, 1])!
        c.drawRadialGradient(g, startCenter: CGPoint(x: 18, y: 31), startRadius: 0,
                             endCenter: CGPoint(x: 24, y: 24), endRadius: 26, options: [.drawsAfterEndLocation])
        var rng = SplitMix(seed: 42)
        for _ in 0..<40 { // lumps so rolling is visible
            c.setFillColor(CGColor(red: 0.78, green: 0.85, blue: 0.95, alpha: CGFloat(rng.next(0.25, 0.6))))
            let d = CGFloat(rng.next(1.5, 4))
            c.fillEllipse(in: CGRect(x: rng.next(4, 42), y: rng.next(4, 42), width: d, height: d))
        }
    }
}

final class SnowmanWorkshop {
    let node = SKNode()
    private(set) var balls: [SnowBall] = []
    private var rolling: SnowBall?
    private let minR: CGFloat = 4, maxR: CGFloat = 26

    var isRolling: Bool { rolling != nil }

    /// `piles` are the surfaces balls can roll on. Returns nothing; positions nodes.
    func update(dt: CGFloat, mouse: CGPoint, optionDown: Bool, piles: [Pile]) {
        if optionDown {
            if rolling == nil { startRolling(mouse: mouse, piles: piles) }
            if let b = rolling { roll(b, toward: mouse.x, dt: dt) }
        } else if let b = rolling {
            rolling = nil
            release(b)
        }
        layout(dt: dt)
    }

    private func startRolling(mouse: CGPoint, piles: [Pile]) {
        for p in piles {
            guard let top = p.surfaceY(at: mouse.x), mouse.y >= p.baseY - 6, mouse.y <= top + 45 else { continue }
            let b = SnowBall(pile: p, x: mouse.x, r: minR)
            node.addChild(b.node)
            balls.append(b)
            rolling = b
            return
        }
    }

    private func roll(_ b: SnowBall, toward tx: CGFloat, dt: CGFloat) {
        let x = b.x
        var step = max(-380 * dt, min(380 * dt, tx - x))
        // Stay on the visible part of the drift.
        if b.pile.surfaceY(at: x + step) == nil { step = 0 }
        guard abs(step) > 0.05 else { return }
        b.offsetX += step
        b.sprite.zRotation -= step / b.r
        // Gather snow from the drift under the ball (leaves a track) and grow.
        let gathered = b.pile.clear(from: b.x - 2, to: b.x + 2)
        let growth = abs(step) * 0.035 + gathered * 0.04
        b.r = min(maxR, b.r + growth * (1 - b.r / (maxR + 4)))
    }

    private func release(_ b: SnowBall) {
        if b.r < 6.5 { poof(b); return }
        // Stack onto a ball below if released over one (top of a stack, not smaller than this ball).
        if let base = balls.first(where: { $0 !== b && $0.above == nil && $0.pile === b.pile
                                           && abs($0.x - b.x) < $0.r * 1.1 && b.r <= $0.r * 1.1 && stackHeight($0) < 3 }) {
            b.below = base
            base.above = b
            b.dropT = 0
            b.sprite.zRotation = 0
            decorate(stackBottom(base))
        }
    }

    private func stackBottom(_ b: SnowBall) -> SnowBall { var s = b; while let d = s.below { s = d }; return s }
    private func stackHeight(_ b: SnowBall) -> Int { var n = 1; var s = stackBottom(b); while let u = s.above { n += 1; s = u }; return n }

    private func layout(dt: CGFloat) {
        for b in balls {
            guard let y = b.restY else { b.node.isHidden = true; continue }
            b.node.isHidden = false
            if b.dropT < 1 {
                b.dropT = min(1, b.dropT + dt * 4)
                let k = 1 - b.dropT
                b.node.position = CGPoint(x: b.x, y: y + 18 * k * k)
            } else {
                b.node.position = CGPoint(x: b.x, y: y)
            }
        }
    }

    /// Two balls: a face. Three: hat, scarf, buttons and twig arms.
    private func decorate(_ bottom: SnowBall) {
        var stack = [bottom]
        while let u = stack.last?.above { stack.append(u) }
        for b in stack { b.decor.removeAllChildren() }
        guard stack.count >= 2, let head = stack.last else { return }
        let dark = NSColor(calibratedRed: 0.12, green: 0.12, blue: 0.14, alpha: 1)
        let r = head.r
        func dot(_ p: CGPoint, _ d: CGFloat, _ col: NSColor, in n: SKNode) {
            let s = SKShapeNode(circleOfRadius: d / 2)
            s.fillColor = col
            s.strokeColor = .clear
            s.position = p
            n.addChild(s)
        }
        // Face: coal eyes, carrot nose, smile.
        dot(CGPoint(x: -r * 0.32, y: r * 0.22), max(1.6, r * 0.16), dark, in: head.decor)
        dot(CGPoint(x: r * 0.18, y: r * 0.22), max(1.6, r * 0.16), dark, in: head.decor)
        let nose = SKShapeNode()
        let np = CGMutablePath()
        np.move(to: CGPoint(x: -r * 0.05, y: r * 0.05)); np.addLine(to: CGPoint(x: r * 0.85, y: -r * 0.05))
        np.addLine(to: CGPoint(x: -r * 0.05, y: -r * 0.17)); np.closeSubpath()
        nose.path = np
        nose.fillColor = NSColor(calibratedRed: 1, green: 0.5, blue: 0.1, alpha: 1)
        nose.strokeColor = .clear
        head.decor.addChild(nose)
        for i in 0..<5 {
            let a = CGFloat.pi * (1.2 + 0.15 * CGFloat(i))
            dot(CGPoint(x: cos(a) * r * 0.5 - r * 0.05, y: sin(a) * r * 0.5 + r * 0.05), max(1, r * 0.09), dark, in: head.decor)
        }
        head.decor.stackChildrenInOrder()
        guard stack.count >= 3 else { return }
        let body = stack[stack.count - 2]
        let br = body.r
        // Top hat.
        let hat = SKShapeNode(rect: CGRect(x: -r * 0.55, y: r * 0.7, width: r * 1.1, height: r * 0.85), cornerRadius: 1)
        hat.fillColor = dark; hat.strokeColor = .clear
        let brim = SKShapeNode(rect: CGRect(x: -r * 0.85, y: r * 0.62, width: r * 1.7, height: r * 0.18), cornerRadius: 1)
        brim.fillColor = dark; brim.strokeColor = .clear
        let band = SKShapeNode(rect: CGRect(x: -r * 0.55, y: r * 0.8, width: r * 1.1, height: r * 0.16))
        band.fillColor = NSColor(calibratedRed: 0.8, green: 0.1, blue: 0.12, alpha: 1); band.strokeColor = .clear
        head.decor.addChild(hat); head.decor.addChild(brim); head.decor.addChild(band)
        // Scarf where head meets body.
        let scarf = SKShapeNode(rect: CGRect(x: -r * 0.85, y: -r * 0.95, width: r * 1.7, height: r * 0.32), cornerRadius: r * 0.12)
        scarf.fillColor = NSColor(calibratedRed: 0.85, green: 0.12, blue: 0.15, alpha: 1); scarf.strokeColor = .clear
        let tail = SKShapeNode(rect: CGRect(x: r * 0.3, y: -r * 1.6, width: r * 0.3, height: r * 0.75), cornerRadius: r * 0.1)
        tail.fillColor = scarf.fillColor; tail.strokeColor = .clear
        head.decor.addChild(scarf); head.decor.addChild(tail)
        // Buttons and twig arms on the body.
        for i in 0..<3 { dot(CGPoint(x: 0, y: br * (0.45 - 0.38 * CGFloat(i))), max(1.6, br * 0.13), dark, in: body.decor) }
        let arms = SKShapeNode()
        let ap = CGMutablePath()
        for s: CGFloat in [-1, 1] {
            let root = CGPoint(x: s * br * 0.8, y: br * 0.25)
            let tip = CGPoint(x: s * br * 1.9, y: br * 0.85)
            ap.move(to: root); ap.addLine(to: tip)
            let mid = CGPoint(x: (root.x + tip.x) / 2 + s * br * 0.25, y: (root.y + tip.y) / 2 + br * 0.05)
            ap.move(to: mid); ap.addLine(to: CGPoint(x: mid.x + s * br * 0.25, y: mid.y + br * 0.4))
        }
        arms.path = ap
        arms.strokeColor = NSColor(calibratedRed: 0.4, green: 0.26, blue: 0.14, alpha: 1)
        arms.lineWidth = max(1.2, br * 0.08)
        arms.lineCap = .round
        body.decor.addChild(arms)
        head.decor.stackChildrenInOrder()
        body.decor.stackChildrenInOrder()
    }

    private func poof(_ b: SnowBall) {
        if b.below != nil { b.below?.above = nil }
        if let u = b.above { u.below = nil; poof(u) }
        balls.removeAll { $0 === b }
        if rolling === b { rolling = nil }
        b.node.run(.sequence([.group([.scale(to: 1.4, duration: 0.25), .fadeOut(withDuration: 0.25)]), .removeFromParent()]))
    }

    /// The surface under these balls is gone (window resized/closed, snow cleared): they tumble down.
    func drop(on pile: Pile) {
        for b in balls where b.pile === pile {
            balls.removeAll { $0 === b }
            if rolling === b { rolling = nil }
            b.node.run(.sequence([
                .group([.moveBy(x: .random(in: -30...30), y: -140, duration: 0.7), .rotate(byAngle: .random(in: -3...3), duration: 0.7),
                        .fadeOut(withDuration: 0.7)]),
                .removeFromParent(),
            ]))
        }
    }

    func removeAll() {
        for b in balls { b.node.removeFromParent() }
        balls.removeAll()
        rolling = nil
    }
}
