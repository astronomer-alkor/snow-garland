import AppKit
import SpriteKit

/// A tractor with a blade that drives along the bottom of the screen and clears the drift.
final class Plow {
    let node = SKNode()
    let dir: CGFloat // +1 drives right, -1 drives left
    private(set) var x: CGFloat
    let speed: CGFloat = 170
    private let laneWidth: CGFloat
    /// Distance from the node origin to the front of the blade / to the rear end.
    private let front: CGFloat = 44
    private let rear: CGFloat = 34
    private let exhaust = CGPoint(x: 15.5, y: 41)
    private var wheels: [(node: SKSpriteNode, r: CGFloat)] = []
    private let mound = SKShapeNode()
    private var carried: CGFloat = 0
    private var puffTimer: CGFloat = 0
    private(set) var done = false

    init(laneWidth: CGFloat, dir: CGFloat = Bool.random() ? 1 : -1) {
        self.dir = dir
        self.laneWidth = laneWidth
        x = dir > 0 ? -rear - 10 : laneWidth + rear + 10
        node.zPosition = 9
        node.position = CGPoint(x: x, y: 0)
        let body = SKNode()
        node.addChild(body)

        let tractor = SKSpriteNode(texture: Plow.tractorTexture)
        tractor.size = Plow.tractorSize
        tractor.anchorPoint = Plow.tractorAnchor
        body.addChild(tractor)
        for (c, r) in [(CGPoint(x: -18, y: 13), CGFloat(13)), (CGPoint(x: 16, y: 9), CGFloat(9))] {
            let wh = SKSpriteNode(texture: Plow.wheelTexture, size: CGSize(width: 2 * r, height: 2 * r))
            wh.position = c
            body.addChild(wh)
            wheels.append((wh, r))
        }
        let beacon = SKSpriteNode(texture: Tex.glow, color: NSColor(calibratedRed: 1, green: 0.6, blue: 0.1, alpha: 1),
                                  size: CGSize(width: 16, height: 16))
        beacon.colorBlendFactor = 1
        beacon.position = CGPoint(x: -18, y: 51)
        beacon.run(.repeatForever(.sequence([.fadeAlpha(to: 0.15, duration: 0.35), .fadeAlpha(to: 1, duration: 0.35)])))
        body.addChild(beacon)
        body.stackChildrenInOrder()
        mound.zPosition = 0.1
        // The artwork faces right; flip it for driving left.
        body.xScale = dir

        mound.fillColor = NSColor(calibratedRed: 0.96, green: 0.98, blue: 1.0, alpha: 0.97)
        mound.strokeColor = NSColor(calibratedRed: 0.82, green: 0.88, blue: 0.97, alpha: 0.7)
        mound.lineWidth = 0.6
        node.addChild(mound)
    }

    var bladeX: CGFloat { x + dir * front }

    /// Advances; returns the x range the blade swept this frame (clamped to the screen).
    func step(dt: CGFloat, clock: CGFloat, puffLayer: SKNode) -> (CGFloat, CGFloat) {
        let before = bladeX
        x += dir * speed * dt
        node.position = CGPoint(x: x, y: abs(sin(clock * 17)) * 0.8) // engine judder
        for w in wheels { w.node.zRotation -= speed * dt / w.r } // local frame always faces forward
        if dir > 0 ? x - rear > laneWidth + 30 : x + rear < -30 { done = true }

        // Snow heaped in front of the blade.
        carried *= max(0, 1 - 0.6 * dt)
        let s = min(1, carried / 250)
        let mw = 6 + 16 * s, mh = 3 + 16 * s
        mound.path = s < 0.02 ? nil : CGPath(ellipseIn: CGRect(x: dir * (front - 2) - (dir > 0 ? 0 : mw), y: -mh * 0.35,
                                                             width: mw, height: mh), transform: nil)

        puffTimer += dt
        if puffTimer > 0.22 {
            puffTimer = 0
            let puff = SKSpriteNode(texture: Tex.flake, color: NSColor(calibratedWhite: 0.55, alpha: 1),
                                    size: CGSize(width: 6, height: 6))
            puff.colorBlendFactor = 1
            puff.alpha = 0.55
            puff.zPosition = 8.5
            puff.position = CGPoint(x: x + dir * exhaust.x, y: exhaust.y)
            puffLayer.addChild(puff)
            puff.run(.sequence([
                .group([.moveBy(x: -dir * 14, y: 22, duration: 1.3), .scale(to: 3, duration: 1.3), .fadeOut(withDuration: 1.3)]),
                .removeFromParent(),
            ]))
        }
        let lo = max(0, min(before, bladeX)), hi = min(laneWidth, max(before, bladeX))
        return lo > hi ? (0, -1) : (lo, hi)
    }

    func addCarried(_ amount: CGFloat) { carried += amount }

    // MARK: Artwork (drawn once in code, facing right)

    static let tractorSize = CGSize(width: 82, height: 58)
    /// Canvas spans x -36…46, y 0…58; node origin is the ground point under the middle.
    static let tractorAnchor = CGPoint(x: 36.0 / 82.0, y: 0)

    static let tractorTexture: SKTexture = drawTexture(size: tractorSize) { c in
        c.translateBy(x: 36, y: 0)
        let orange = CGColor(red: 0.95, green: 0.52, blue: 0.12, alpha: 1)
        let darkOrange = CGColor(red: 0.75, green: 0.36, blue: 0.08, alpha: 1)
        let dark = CGColor(red: 0.16, green: 0.17, blue: 0.19, alpha: 1)
        let steel = CGColor(red: 0.55, green: 0.58, blue: 0.62, alpha: 1)
        let glass = CGColor(red: 0.62, green: 0.82, blue: 0.95, alpha: 0.95)
        let yellow = CGColor(red: 1.0, green: 0.80, blue: 0.15, alpha: 1)

        func rect(_ r: CGRect, _ col: CGColor, radius: CGFloat = 2) {
            c.setFillColor(col)
            c.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
            c.fillPath()
        }
        // chassis + hood + cabin
        rect(CGRect(x: -31, y: 10, width: 56, height: 9), darkOrange)
        rect(CGRect(x: -5, y: 15, width: 30, height: 16), orange, radius: 4)
        rect(CGRect(x: 0, y: 18, width: 22, height: 2), darkOrange, radius: 1) // hood grille lines
        rect(CGRect(x: 0, y: 23, width: 22, height: 2), darkOrange, radius: 1)
        rect(CGRect(x: -33, y: 15, width: 30, height: 31), orange, radius: 3)
        rect(CGRect(x: -29, y: 28, width: 22, height: 15), glass, radius: 2)
        rect(CGRect(x: -35, y: 45, width: 34, height: 4), dark, radius: 2)
        rect(CGRect(x: -20, y: 49, width: 4, height: 3), dark, radius: 1) // beacon base
        // exhaust pipe
        rect(CGRect(x: 14, y: 30, width: 3, height: 11), dark, radius: 1)
        // blade arm and blade
        rect(CGRect(x: 23, y: 8, width: 12, height: 4), steel, radius: 1)
        c.setFillColor(yellow)
        c.move(to: CGPoint(x: 34, y: 0))
        c.addLine(to: CGPoint(x: 42, y: 0))
        c.addQuadCurve(to: CGPoint(x: 44, y: 26), control: CGPoint(x: 38, y: 12))
        c.addLine(to: CGPoint(x: 37, y: 26))
        c.addQuadCurve(to: CGPoint(x: 34, y: 0), control: CGPoint(x: 33, y: 12))
        c.fillPath()
        c.setStrokeColor(dark)
        c.setLineWidth(1)
        for y in stride(from: CGFloat(4), to: 26, by: 7) { // hazard stripes
            c.move(to: CGPoint(x: 35, y: y))
            c.addLine(to: CGPoint(x: 42, y: y + 4))
        }
        c.strokePath()
    }

    static let wheelTexture: SKTexture = drawTexture(size: CGSize(width: 32, height: 32)) { c in
        let ctr = CGPoint(x: 16, y: 16)
        c.setFillColor(CGColor(red: 0.12, green: 0.12, blue: 0.13, alpha: 1))
        c.fillEllipse(in: CGRect(x: 0, y: 0, width: 32, height: 32))
        c.setFillColor(CGColor(red: 0.95, green: 0.75, blue: 0.2, alpha: 1))
        c.fillEllipse(in: CGRect(x: 8, y: 8, width: 16, height: 16))
        c.setStrokeColor(CGColor(red: 0.12, green: 0.12, blue: 0.13, alpha: 1))
        c.setLineWidth(2)
        for i in 0..<4 { // spokes so rotation is visible
            let a = CGFloat(i) * .pi / 4
            c.move(to: CGPoint(x: ctr.x + cos(a) * 7, y: ctr.y + sin(a) * 7))
            c.addLine(to: CGPoint(x: ctr.x - cos(a) * 7, y: ctr.y - sin(a) * 7))
        }
        c.strokePath()
        c.setFillColor(CGColor(red: 0.3, green: 0.3, blue: 0.32, alpha: 1))
        c.fillEllipse(in: CGRect(x: 13, y: 13, width: 6, height: 6))
    }
}
