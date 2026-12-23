import AppKit
import SpriteKit

/// Santa on a sleigh pulled by reindeer, flying across the upper part of the screen
/// with a sparkling trail. All artwork is drawn in code, facing right.
final class SantaFlight {
    let node = SKNode()
    let dir: CGFloat
    private var x: CGFloat
    private let baseY: CGFloat
    private let speed: CGFloat = 230
    private let width: CGFloat
    private let sceneWidth: CGFloat
    private var t: CGFloat = 0
    private var sparkleTimer: CGFloat = 0
    private let group = SKNode()
    private var deer: [SKSpriteNode] = []
    private let reins = SKShapeNode()
    private(set) var done = false

    init(sceneSize: CGSize, topLimit: CGFloat) {
        dir = Bool.random() ? 1 : -1
        sceneWidth = sceneSize.width
        baseY = CGFloat.random(in: (topLimit * 0.62)...(topLimit * 0.82))
        node.zPosition = 9.5
        node.addChild(group)
        group.xScale = dir

        let sleigh = SKSpriteNode(texture: SantaFlight.sleighTexture, size: SantaFlight.sleighSize)
        sleigh.anchorPoint = CGPoint(x: 0, y: 0)
        group.addChild(sleigh)

        reins.strokeColor = NSColor(calibratedRed: 0.85, green: 0.7, blue: 0.3, alpha: 0.9)
        reins.lineWidth = 1
        group.addChild(reins)

        // Three reindeer ahead of the sleigh; the leader has a glowing red nose.
        for i in 0..<3 {
            let d = SKSpriteNode(texture: SantaFlight.deerFrames[0], size: SantaFlight.deerSize)
            d.anchorPoint = .zero
            d.position = CGPoint(x: 62 + CGFloat(i) * 40, y: 14)
            d.run(.repeatForever(.animate(with: SantaFlight.deerFrames, timePerFrame: 0.16)))
            group.addChild(d)
            deer.append(d)
            if i == 2 {
                let nose = SKSpriteNode(texture: Tex.glow, color: .red, size: CGSize(width: 14, height: 14))
                nose.colorBlendFactor = 1
                nose.position = CGPoint(x: 37, y: 26)
                nose.run(.repeatForever(.sequence([.fadeAlpha(to: 0.4, duration: 0.5), .fadeAlpha(to: 1, duration: 0.5)])))
                nose.zPosition = 0.001
                d.addChild(nose)
            }
        }
        group.stackChildrenInOrder()
        width = 62 + 3 * 40 + 6
        x = dir > 0 ? -width - 20 : sceneWidth + width + 20
        node.position = CGPoint(x: x, y: baseY)
    }

    func step(dt: CGFloat, trailLayer: SKNode) {
        t += dt
        x += dir * speed * dt
        node.position = CGPoint(x: x, y: baseY + sin(t * 1.3) * 14) // gentle swoop
        // Reindeer bob out of phase; reins follow.
        let path = CGMutablePath()
        for (i, d) in deer.enumerated() {
            d.position.y = 14 + sin(t * 6 + CGFloat(i) * 1.1) * 2.5
            let from = i == 0 ? CGPoint(x: 52, y: 24) : CGPoint(x: deer[i - 1].position.x + 30, y: deer[i - 1].position.y + 12)
            path.move(to: from)
            path.addLine(to: CGPoint(x: d.position.x + 6, y: d.position.y + 12))
        }
        reins.path = path

        // Sparkle trail from the back of the sleigh.
        sparkleTimer += dt
        while sparkleTimer > 0.025 {
            sparkleTimer -= 0.025
            let colors: [NSColor] = [.white, NSColor(calibratedRed: 1, green: 0.85, blue: 0.4, alpha: 1),
                                     NSColor(calibratedRed: 0.7, green: 0.85, blue: 1, alpha: 1)]
            let sz = CGFloat.random(in: 4...9)
            let s = SKSpriteNode(texture: Tex.glow, color: colors.randomElement()!, size: CGSize(width: sz, height: sz))
            s.colorBlendFactor = 1
            s.position = CGPoint(x: node.position.x + dir * .random(in: -4...6), y: node.position.y + .random(in: 6...22))
            s.zPosition = 9.4
            trailLayer.addChild(s)
            let life = Double.random(in: 0.9...1.6)
            s.run(.sequence([
                .group([.moveBy(x: .random(in: -10...10), y: -.random(in: 20...50), duration: life),
                        .fadeOut(withDuration: life), .scale(to: 0.3, duration: life)]),
                .removeFromParent(),
            ]))
        }
        // Node origin is the back of the sleigh; the team extends `width` ahead of it.
        if dir > 0 ? x > sceneWidth + 40 : x < -40 { done = true }
    }

    // MARK: Artwork

    static let sleighSize = CGSize(width: 64, height: 50)
    static let deerSize = CGSize(width: 40, height: 34)

    static let sleighTexture: SKTexture = drawTexture(size: sleighSize) { c in
        let red = CGColor(red: 0.80, green: 0.10, blue: 0.12, alpha: 1)
        let darkRed = CGColor(red: 0.55, green: 0.05, blue: 0.08, alpha: 1)
        let gold = CGColor(red: 0.95, green: 0.78, blue: 0.30, alpha: 1)
        let white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        let skin = CGColor(red: 0.98, green: 0.80, blue: 0.68, alpha: 1)
        let sack = CGColor(red: 0.55, green: 0.38, blue: 0.22, alpha: 1)

        // Gift sack behind Santa
        c.setFillColor(sack)
        c.fillEllipse(in: CGRect(x: 3, y: 16, width: 20, height: 22))
        c.setFillColor(CGColor(red: 0.2, green: 0.6, blue: 0.3, alpha: 1))
        c.fill(CGRect(x: 8, y: 34, width: 7, height: 6)) // a present peeking out
        // Santa: coat, head, beard, hat
        c.setFillColor(red)
        c.fillEllipse(in: CGRect(x: 20, y: 16, width: 20, height: 24))
        c.setFillColor(skin)
        c.fillEllipse(in: CGRect(x: 25, y: 33, width: 11, height: 10))
        c.setFillColor(white)
        c.fillEllipse(in: CGRect(x: 24, y: 27, width: 14, height: 11)) // beard
        c.setFillColor(red)
        c.move(to: CGPoint(x: 24, y: 41)); c.addLine(to: CGPoint(x: 37, y: 41)); c.addLine(to: CGPoint(x: 22, y: 49)); c.fillPath()
        c.setFillColor(white)
        c.fill(CGRect(x: 23.5, y: 39.5, width: 14, height: 3)) // hat trim
        c.fillEllipse(in: CGRect(x: 19.5, y: 46, width: 5, height: 5)) // pompom
        // Sleigh body
        c.setFillColor(red)
        c.move(to: CGPoint(x: 2, y: 26))
        c.addLine(to: CGPoint(x: 6, y: 10))
        c.addLine(to: CGPoint(x: 46, y: 10))
        c.addQuadCurve(to: CGPoint(x: 56, y: 26), control: CGPoint(x: 56, y: 12))
        c.addLine(to: CGPoint(x: 50, y: 26))
        c.addQuadCurve(to: CGPoint(x: 44, y: 18), control: CGPoint(x: 48, y: 18))
        c.addLine(to: CGPoint(x: 10, y: 18))
        c.addLine(to: CGPoint(x: 8, y: 26))
        c.closePath()
        c.fillPath()
        c.setFillColor(darkRed)
        c.fill(CGRect(x: 8, y: 10, width: 38, height: 3))
        c.setStrokeColor(gold)
        c.setLineWidth(1.4)
        c.move(to: CGPoint(x: 7, y: 21)); c.addLine(to: CGPoint(x: 46, y: 21)); c.strokePath() // trim
        // Runner
        c.setLineWidth(2)
        c.move(to: CGPoint(x: 0, y: 6))
        c.addLine(to: CGPoint(x: 50, y: 4))
        c.addQuadCurve(to: CGPoint(x: 60, y: 12), control: CGPoint(x: 62, y: 4))
        c.strokePath()
        c.setLineWidth(1.4)
        for xx in [12.0, 38.0] { c.move(to: CGPoint(x: xx, y: 5)); c.addLine(to: CGPoint(x: xx, y: 10)); c.strokePath() }
    }

    /// Two galloping frames.
    static let deerFrames: [SKTexture] = [0, 1].map { frame in
        drawTexture(size: deerSize) { c in
            let brown = CGColor(red: 0.55, green: 0.36, blue: 0.20, alpha: 1)
            let dark = CGColor(red: 0.35, green: 0.22, blue: 0.12, alpha: 1)
            let antler = CGColor(red: 0.80, green: 0.68, blue: 0.48, alpha: 1)
            c.setFillColor(brown)
            c.fillEllipse(in: CGRect(x: 6, y: 9, width: 24, height: 11)) // body
            c.move(to: CGPoint(x: 26, y: 16)); c.addLine(to: CGPoint(x: 31, y: 25)); c.addLine(to: CGPoint(x: 35, y: 23))
            c.addLine(to: CGPoint(x: 29, y: 13)); c.fillPath() // neck
            c.fillEllipse(in: CGRect(x: 29, y: 21, width: 9, height: 6)) // head
            c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
            c.fillEllipse(in: CGRect(x: 4, y: 15, width: 4, height: 4)) // tail
            c.setStrokeColor(antler)
            c.setLineWidth(1.3)
            c.move(to: CGPoint(x: 31, y: 26)); c.addLine(to: CGPoint(x: 28, y: 32)); c.strokePath()
            c.move(to: CGPoint(x: 29.5, y: 29)); c.addLine(to: CGPoint(x: 26, y: 31)); c.strokePath()
            c.move(to: CGPoint(x: 33, y: 26)); c.addLine(to: CGPoint(x: 34, y: 32)); c.strokePath()
            c.move(to: CGPoint(x: 33.5, y: 29.5)); c.addLine(to: CGPoint(x: 37, y: 31)); c.strokePath()
            // legs: stretched (frame 0) or tucked (frame 1)
            c.setStrokeColor(dark)
            c.setLineWidth(1.8)
            let legs: [(CGPoint, CGPoint)] = frame == 0
                ? [(CGPoint(x: 10, y: 11), CGPoint(x: 3, y: 3)), (CGPoint(x: 13, y: 11), CGPoint(x: 7, y: 2)),
                   (CGPoint(x: 25, y: 11), CGPoint(x: 33, y: 4)), (CGPoint(x: 27, y: 11), CGPoint(x: 36, y: 6))]
                : [(CGPoint(x: 10, y: 11), CGPoint(x: 13, y: 3)), (CGPoint(x: 13, y: 11), CGPoint(x: 16, y: 4)),
                   (CGPoint(x: 25, y: 11), CGPoint(x: 21, y: 3)), (CGPoint(x: 27, y: 11), CGPoint(x: 24, y: 4))]
            for (a, b) in legs { c.move(to: a); c.addLine(to: b) }
            c.strokePath()
        }
    }
}

/// Renders a small piece of artwork at 3x into a texture (y up, like SpriteKit).
func drawTexture(size: CGSize, scale: CGFloat = 3, _ body: (CGContext) -> Void) -> SKTexture {
    let w = Int(size.width * scale), h = Int(size.height * scale)
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: scale, y: scale)
    ctx.setLineCap(.round)
    body(ctx)
    return SKTexture(cgImage: ctx.makeImage()!)
}
