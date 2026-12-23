import SpriteKit

enum Garland {
    static let palette: [NSColor] = [
        NSColor(calibratedRed: 1.00, green: 0.22, blue: 0.22, alpha: 1), // red
        NSColor(calibratedRed: 1.00, green: 0.80, blue: 0.25, alpha: 1), // warm gold
        NSColor(calibratedRed: 0.25, green: 0.95, blue: 0.40, alpha: 1), // green
        NSColor(calibratedRed: 0.30, green: 0.60, blue: 1.00, alpha: 1), // blue
        NSColor(calibratedRed: 1.00, green: 0.35, blue: 0.80, alpha: 1), // pink
        NSColor(calibratedRed: 1.00, green: 0.55, blue: 0.15, alpha: 1), // orange
    ]
    static let wireColor = NSColor(calibratedRed: 0.10, green: 0.20, blue: 0.13, alpha: 0.9)

    /// Builds a sagging string of bulbs. Local coords: x in 0...width along the edge, y = 0 is the edge,
    /// the string hangs below. Only parts with x inside `visible` are drawn.
    static func build(width: CGFloat, visible: [Span], spanTarget: CGFloat = 140, sagMax: CGFloat = 13, wave: Bool = false) -> SKNode {
        let node = SKNode()
        guard width > 40 else { return node }
        let n = max(1, Int((width / spanTarget).rounded()))
        let span = width / CGFloat(n)
        let sag = min(sagMax, span * 0.1)
        func y(_ x: CGFloat) -> CGFloat {
            let t = x.truncatingRemainder(dividingBy: span) / span
            let u = 2 * t - 1
            return -sag * (1 - u * u) - 1.5
        }
        func shown(_ x: CGFloat) -> Bool { visible.contains { x >= $0.lo && x <= $0.hi } }

        let path = CGMutablePath()
        var drawing = false
        var x: CGFloat = 0
        while x <= width {
            if shown(x) {
                let p = CGPoint(x: x, y: y(x))
                if drawing { path.addLine(to: p) } else { path.move(to: p); drawing = true }
            } else { drawing = false }
            x += 3
        }
        let wire = SKShapeNode(path: path)
        wire.strokeColor = wireColor
        wire.lineWidth = 1.3
        wire.isAntialiased = true
        node.addChild(wire)

        let spacing: CGFloat = 24
        let count = max(1, Int(width / spacing))
        let offset = (width - CGFloat(count - 1) * spacing) / 2
        let colorShift = Int.random(in: 0..<palette.count)
        for k in 0..<count {
            let bx = offset + CGFloat(k) * spacing
            guard shown(bx) else { continue }
            let bulb = makeBulb(color: palette[(k + colorShift) % palette.count], index: k, wave: wave)
            bulb.position = CGPoint(x: bx, y: y(bx) - 4)
            bulb.zPosition = 0.01
            node.addChild(bulb)
        }
        return node
    }

    private static func makeBulb(color: NSColor, index: Int, wave: Bool) -> SKNode {
        let b = SKNode()

        let glow = SKSpriteNode(texture: Tex.glow, color: color, size: CGSize(width: 26, height: 26))
        glow.colorBlendFactor = 1
        glow.alpha = 0.7
        glow.position = CGPoint(x: 0, y: -1)
        b.addChild(glow)

        let socket = SKSpriteNode(color: wireColor, size: CGSize(width: 3, height: 3))
        socket.position = CGPoint(x: 0, y: 3.5)
        b.addChild(socket)

        let core = SKSpriteNode(texture: Tex.bulb, color: color, size: CGSize(width: 6, height: 8.5))
        core.colorBlendFactor = 0.9
        b.addChild(core)

        let hi = SKSpriteNode(texture: Tex.bulb, color: .white, size: CGSize(width: 1.8, height: 2.4))
        hi.alpha = 0.8
        hi.position = CGPoint(x: -1, y: 1)
        b.addChild(hi)

        b.stackChildrenInOrder()

        if wave {
            // Running light: every bulb has the same rhythm, phase-shifted along the string.
            let fade = SKAction.fadeAlpha(to: 0.3, duration: 0.7)
            let back = SKAction.fadeAlpha(to: 1, duration: 0.7)
            fade.timingMode = .easeInEaseOut
            back.timingMode = .easeInEaseOut
            b.run(.sequence([
                .wait(forDuration: Double(index % 20) * 0.1),
                .repeatForever(.sequence([fade, back, .wait(forDuration: 0.6)])),
            ]))
        } else {
            let low = CGFloat.random(in: 0.3...0.55)
            let fade = SKAction.fadeAlpha(to: low, duration: .random(in: 0.7...2.2))
            let back = SKAction.fadeAlpha(to: 1, duration: .random(in: 0.6...1.8))
            fade.timingMode = .easeInEaseOut
            back.timingMode = .easeInEaseOut
            b.run(.sequence([
                .wait(forDuration: .random(in: 0...2)),
                .repeatForever(.sequence([fade, back, .wait(forDuration: .random(in: 0...1.2))])),
            ]))
        }
        return b
    }
}
